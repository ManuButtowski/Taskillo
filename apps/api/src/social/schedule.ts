// Cuadrante de un amigo (spec 008, contracts/api.md §6; research R3). Privacidad por construcción:
// 1. El SQL no trae lo que no se puede ver: título solo si el grupo vive y es visible; nombre y color
//    del grupo, igual; las tareas de un grupo vivo no visible en HIDDEN ni se seleccionan. Nunca se
//    leen notas, alarmas ni ids de grupo. Sin grupo o con grupo borrado → ocupado (`classifyTask`).
// 2. El motor de siempre: `occurrences(…, 'touches')` para el día pedido (la que empieza la víspera y
//    cruza la medianoche sale con su fecha de inicio). Sin completados: "hecha" no se comparte.
// 3. Salida en lista blanca, campo a campo, con un `crypto.randomUUID()` nuevo por elemento y
//    petición (ningún id real sale).
// 4. La ruta la valida en estricto (`respondStrict` con `FriendScheduleResponse`).
// Acceso y datos se leen en una transacción REPEATABLE READ READ ONLY: un único instante, y lo que se
// confirmó antes de la petición ya rige (FR-011).
import { randomUUID } from 'node:crypto';
import { sql } from 'drizzle-orm';
import type { Database } from '../db/client.js';
import { occurrences, type EngineException, type EngineTask, type RecurrenceType } from '../occurrences/engine.js';
import { decideAccess, resolveAccess, type AccessResult } from './access.js';
import { BUSY_COLOR, BUSY_TITLE, type FriendScheduleItemOut, type FriendScheduleOut } from './schemas.js';

type Db = Database['db'];

interface TaskRow {
  id: string;
  visible: boolean;
  title: string | null;
  group_name: string | null;
  color_hex: string | null;
  scheduled_date: string | null;
  start_time: string | null;
  duration_minutes: number | null;
  recurrence_type: RecurrenceType | null;
  recurrence_days: number[] | null;
  recurrence_start_date: string | null;
  recurrence_end_date: string | null;
}

interface ExceptionRow {
  task_id: string;
  occurrence_date: string;
  kind: 'SKIP' | 'MOVE';
  new_date: string | null;
  new_start_time: string | null;
  new_duration_minutes: number | null;
}

const hhmm = (t: string | null) => (t === null ? null : t.slice(0, 5));

/** Día anterior (YYYY-MM-DD), para acotar las tareas que pueden tocar el día pedido. */
function previousDay(date: string): string {
  const d = new Date(`${date}T00:00:00.000Z`);
  d.setUTCDate(d.getUTCDate() - 1);
  return d.toISOString().slice(0, 10);
}

const cmp = (a: string, b: string) => (a < b ? -1 : a > b ? 1 : 0);

/** Orden de R3: fecha, hora, duración (nulos primero), visibles antes que ocupados, título. */
function compareItems(a: FriendScheduleItemOut, b: FriendScheduleItemOut): number {
  const da = a.durationMinutes;
  const dbm = b.durationMinutes;
  return (
    cmp(a.date, b.date) ||
    cmp(a.startTime, b.startTime) ||
    (da === dbm ? 0 : da === null ? -1 : dbm === null ? 1 : da - dbm) ||
    (a.masked === b.masked ? 0 : a.masked ? 1 : -1) ||
    cmp(a.title, b.title)
  );
}

export async function friendSchedule(
  db: Db,
  viewerId: string,
  targetUserId: string,
  date: string,
): Promise<{ denied: Exclude<AccessResult, 'ok'> } | { schedule: FriendScheduleOut }> {
  return db.transaction(
    async (tx) => {
      const access = await resolveAccess(tx, viewerId, { userId: targetUserId });
      const decision = decideAccess('schedule', access.facts);
      if (decision !== 'ok') return { denied: decision };
      const ownerId = access.target!.id;
      const from = previousDay(date);

      // Solo tareas vivas con hora que pueden tocar [víspera, día]: puntuales de esos dos días o
      // recurrentes vigentes (las excepciones MOVE pueden traer una ocurrencia de otro día).
      const tasks = (await tx.execute(sql`
        SELECT t.id,
               (g.id IS NOT NULL AND g.is_visible_to_friends) AS visible,
               CASE WHEN g.id IS NOT NULL AND g.is_visible_to_friends THEN t.title END AS title,
               CASE WHEN g.id IS NOT NULL AND g.is_visible_to_friends THEN g.name END AS group_name,
               CASE WHEN g.id IS NOT NULL AND g.is_visible_to_friends THEN g.color_hex END AS color_hex,
               t.scheduled_date::text AS scheduled_date, t.start_time::text AS start_time, t.duration_minutes,
               t.recurrence_type, t.recurrence_days, t.recurrence_start_date::text AS recurrence_start_date,
               t.recurrence_end_date::text AS recurrence_end_date
        FROM tasks t
        LEFT JOIN task_groups g ON g.id = t.group_id AND g.user_id = t.user_id AND g.deleted_at IS NULL
        WHERE t.user_id = ${ownerId}::uuid
          AND t.deleted_at IS NULL
          AND NOT (g.id IS NOT NULL AND NOT g.is_visible_to_friends AND g.private_schedule_mode = 'HIDDEN')
          AND (
            (t.recurrence_type IS NULL AND t.start_time IS NOT NULL
               AND t.scheduled_date BETWEEN ${from}::date AND ${date}::date)
            OR (t.recurrence_type IS NOT NULL AND t.recurrence_start_date <= ${date}::date)
          )`)) as unknown as TaskRow[];

      const ids = tasks.filter((t) => t.recurrence_type !== null).map((t) => t.id);
      const exceptions =
        ids.length === 0
          ? []
          : ((await tx.execute(sql`
              SELECT e.task_id, e.occurrence_date::text AS occurrence_date, e.kind, e.new_date::text AS new_date,
                     e.new_start_time::text AS new_start_time, e.new_duration_minutes
              FROM task_exceptions e
              WHERE e.user_id = ${ownerId}::uuid AND e.deleted_at IS NULL
                AND e.task_id IN (${sql.join(
                  ids.map((id) => sql`${id}::uuid`),
                  sql`, `,
                )})`)) as unknown as ExceptionRow[]);

      const byId = new Map(tasks.map((t) => [t.id, t]));
      const engineTasks: EngineTask[] = tasks.map((t) => ({
        id: t.id,
        groupId: null,
        scheduledDate: t.scheduled_date,
        startTime: hhmm(t.start_time),
        durationMinutes: t.duration_minutes,
        recurrenceType: t.recurrence_type,
        recurrenceDays: t.recurrence_days,
        recurrenceStartDate: t.recurrence_start_date,
        recurrenceEndDate: t.recurrence_end_date,
      }));
      const engineExceptions: EngineException[] = exceptions.map((e) => ({
        taskId: e.task_id,
        occurrenceDate: e.occurrence_date,
        kind: e.kind,
        newDate: e.new_date,
        newStartTime: hhmm(e.new_start_time),
        newDurationMinutes: e.new_duration_minutes,
      }));

      const items: FriendScheduleItemOut[] = [];
      const range = { from: date, to: date };
      for (const o of occurrences({ tasks: engineTasks, exceptions: engineExceptions, completions: [] }, range, 'touches')) {
        if (o.startTime === null) continue;
        const t = byId.get(o.taskId)!;
        if (t.visible) {
          items.push({
            id: randomUUID(),
            masked: false,
            title: t.title!,
            date: o.date,
            startTime: o.startTime,
            durationMinutes: o.durationMinutes,
            groupName: t.group_name!,
            colorHex: t.color_hex!,
          });
        } else {
          items.push({
            id: randomUUID(),
            masked: true,
            title: BUSY_TITLE,
            date: o.date,
            startTime: o.startTime,
            durationMinutes: o.durationMinutes,
            colorHex: BUSY_COLOR,
          });
        }
      }
      items.sort(compareItems);
      return { schedule: { date, items } };
    },
    { isolationLevel: 'repeatable read', accessMode: 'read only' },
  );
}
