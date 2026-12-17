// Registro de entidades sincronizables (plan.md, data-model.md "Cómo añadir una entidad").
// push.ts, pull.ts y la purga recorren este registro: la 003 solo añade entradas (FR-012) y los
// ganchos de research R2 (`normalize`, `validate` con id, `onDeleted`).
//
// Privacidad (principio II): todo gancho filtra por el `user_id` del token y no distingue "no
// existe" de "es de otra cuenta" (grupo → sin grupo; tarea → `task_gone`).
import { sql, type SQL } from 'drizzle-orm';
import type { AnyPgTable } from 'drizzle-orm/pg-core';
import { recomputeCupDay } from '../cups/recompute.js';
import { taskCompletions, taskExceptions, taskGroups, tasks } from '../db/schema.js';
import { canPublish } from '../posts/publish-rule.js';
import { completionId, exceptionId } from './ids.js';
import type { SqlExecutor } from './lock.js';
import {
  TaskCompletionInput,
  TaskExceptionInput,
  TaskGroupInput,
  TaskInput,
  type SyncEntityName,
  type TaskCompletionInputValue,
  type TaskCompletionRowValue,
  type TaskExceptionInputValue,
  type TaskExceptionRowValue,
  type TaskGroupInputValue,
  type TaskGroupRowValue,
  type TaskInputValue,
  type TaskRowValue,
} from './schemas.js';
import type { z } from '@hono/zod-openapi';

/** `tombstone`: una fila borrada no vuelve a vivir. `revive`: una edición posterior la revive. */
export type DeletionPolicy = 'tombstone' | 'revive';

/** Valores de columna que escribe la API (nunca version, server_seq ni marcas de tiempo). */
export type EntityValues = Record<string, unknown>;

export interface RowProblem {
  code: string;
  message: string;
}

/** Contexto del push que reciben los ganchos (spec 007: el tope diario de copas). */
export interface PushContext {
  dailyCupCap: number;
}

export interface SyncEntityDef<Row = unknown, Input = unknown, Db = Record<string, unknown>> {
  /** Nombre de la entidad en `SyncEntity` y en `PushChange.entity`. */
  readonly name: SyncEntityName;
  /** Clave del array en `PullResponse`. */
  readonly pullKey: string;
  /** Campo de `PushChange` / `PushResult` que lleva la fila. */
  readonly pushField: string;
  readonly table: AnyPgTable;
  /** Esquema del campo de entrada del `push`. */
  readonly inputSchema: z.ZodType<Input>;
  readonly policy: DeletionPolicy;
  /** Fila de la BD → fila de la API (fechas en ISO, `serverSeq` como número). */
  toRow(db: Db): Row;
  /** Entrada normalizada → columnas a escribir (el `user_id` lo pone el servicio, del token). */
  toValues(input: Input): EntityValues;
  /** ¿La fila de la BD ya tiene este contenido? Si sí, el cambio es `unchanged` y no se escribe. */
  sameContent(db: Db, input: Input): boolean;
  /**
   * Ajustes con la BD o el reloj del servidor, tras el `safeParse` y antes de `validate`. La
   * comparación `sameContent` usa la entrada ya normalizada (research R2).
   */
  normalize?(tx: SqlExecutor, userId: string, id: string, input: Input): Promise<Input>;
  /** Validación contra la BD (id derivado, referencias a otras filas del usuario). */
  validate?(tx: SqlExecutor, userId: string, id: string, input: Input): Promise<RowProblem | null>;
  /** Efectos de un `delete` aplicado, en su mismo SAVEPOINT (cascadas lógicas, research R2). */
  onDeleted?(tx: SqlExecutor, userId: string, id: string): Promise<void>;
  /**
   * Efectos de cualquier escritura aplicada (alta, edición, revivir o borrado; `applied` o
   * `conflict`), en su mismo SAVEPOINT y tras `onDeleted`. Después el servicio relee la fila para
   * el resultado. Spec 007: el completado recalcula las copas de su día.
   */
  afterWrite?(tx: SqlExecutor, userId: string, id: string, ctx: PushContext): Promise<void>;
  /**
   * Condición extra para purgar una fila borrada hace más de 90 días (se añade al `WHERE` de la
   * purga; la tabla va sin alias, con su nombre). Spec 007: una tarea con completados no se purga.
   */
  readonly purgeGuard?: SQL;
}

/** Código de `rejected`: la tarea no existe para el usuario o está borrada (contracts/api.md). */
export const TASK_GONE = 'task_gone';
const VALIDATION = 'validation_error';

/** Filas de una consulta SQL (postgres-js devuelve un array). */
async function selectRows<T>(tx: SqlExecutor, query: SQL): Promise<T[]> {
  return (await tx.execute(query)) as unknown as T[];
}

const iso = (d: Date) => d.toISOString();
const isoOrNull = (d: Date | null) => (d ? d.toISOString() : null);
/** `time` de PostgreSQL (`HH:MM:SS`) → hora de reloj del contrato (`HH:MM`). */
const hhmm = (t: string | null) => (t === null ? null : t.slice(0, 5));
const sameDays = (a: readonly number[] | null, b: readonly number[] | null) =>
  a === null || b === null ? a === b : a.length === b.length && a.every((v, i) => v === b[i]);

// ---------------------------------------------------------------------------------------------
// Grupo (002)
// ---------------------------------------------------------------------------------------------

type TaskGroupDb = typeof taskGroups.$inferSelect;

const taskGroupDef: SyncEntityDef<TaskGroupRowValue, TaskGroupInputValue, TaskGroupDb> = {
  name: 'taskGroup',
  pullKey: 'taskGroups',
  pushField: 'taskGroup',
  table: taskGroups,
  inputSchema: TaskGroupInput,
  policy: 'tombstone',
  toRow: (r) => ({
    id: r.id,
    name: r.name,
    colorHex: r.colorHex,
    icon: r.icon,
    sortOrder: r.sortOrder,
    isVisibleInWidget: r.isVisibleInWidget,
    isVisibleToFriends: r.isVisibleToFriends,
    privateScheduleMode: r.privateScheduleMode,
    createdAt: iso(r.createdAt),
    updatedAt: iso(r.updatedAt),
    deletedAt: isoOrNull(r.deletedAt),
    version: r.version,
    serverSeq: Number(r.serverSeq),
  }),
  // `isVisibleInWidget` ausente o null no se escribe ni se compara (spec 006, R14): en un alta
  // vale el DEFAULT TRUE y en una edición se conserva el valor guardado.
  // Spec 008 (research R5): `isVisibleToFriends` y `privateScheduleMode` NUNCA se escriben desde
  // el push (ni están en TaskGroupInput): un dispositivo atrasado no puede volver a hacer visible
  // un grupo. Solo los cambia PATCH /groups/{groupId}/privacy (guardia en group-privacy.test.ts).
  toValues: (i) => ({
    name: i.name,
    colorHex: i.colorHex,
    icon: i.icon,
    sortOrder: i.sortOrder,
    ...(i.isVisibleInWidget == null ? {} : { isVisibleInWidget: i.isVisibleInWidget }),
  }),
  sameContent: (r, i) =>
    r.name === i.name &&
    r.colorHex === i.colorHex &&
    r.icon === i.icon &&
    r.sortOrder === i.sortOrder &&
    (i.isVisibleInWidget == null || r.isVisibleInWidget === i.isVisibleInWidget),
  // Las tareas vivas del grupo pasan a "sin grupo", también las que el dispositivo que borra no
  // conocía. Pasan por sync_touch() (nueva version y server_seq) y llegan por el pull.
  onDeleted: async (tx, userId, id) => {
    await tx.execute(sql`
      UPDATE tasks SET group_id = NULL
      WHERE group_id = ${id} AND user_id = ${userId} AND deleted_at IS NULL`);
  },
};

// ---------------------------------------------------------------------------------------------
// Tarea (003)
// ---------------------------------------------------------------------------------------------

type TaskDb = typeof tasks.$inferSelect;

const taskDef: SyncEntityDef<TaskRowValue, TaskInputValue, TaskDb> = {
  name: 'task',
  pullKey: 'tasks',
  pushField: 'task',
  table: tasks,
  inputSchema: TaskInput,
  policy: 'tombstone',
  toRow: (r) => ({
    id: r.id,
    groupId: r.groupId,
    title: r.title,
    notes: r.notes,
    scheduledDate: r.scheduledDate,
    startTime: hhmm(r.startTime),
    durationMinutes: r.durationMinutes,
    alarmOffsetMinutes: r.alarmOffsetMinutes,
    alarmTime: hhmm(r.alarmTime),
    recurrenceType: r.recurrenceType,
    recurrenceDays: r.recurrenceDays,
    recurrenceStartDate: r.recurrenceStartDate,
    recurrenceEndDate: r.recurrenceEndDate,
    createdAt: iso(r.createdAt),
    updatedAt: iso(r.updatedAt),
    deletedAt: isoOrNull(r.deletedAt),
    version: r.version,
    serverSeq: Number(r.serverSeq),
  }),
  toValues: (i) => ({
    groupId: i.groupId,
    title: i.title,
    notes: i.notes,
    scheduledDate: i.scheduledDate,
    startTime: i.startTime,
    durationMinutes: i.durationMinutes,
    alarmOffsetMinutes: i.alarmOffsetMinutes,
    alarmTime: i.alarmTime,
    recurrenceType: i.recurrenceType,
    recurrenceDays: i.recurrenceDays,
    recurrenceStartDate: i.recurrenceStartDate,
    recurrenceEndDate: i.recurrenceEndDate,
  }),
  sameContent: (r, i) =>
    r.groupId === i.groupId &&
    r.title === i.title &&
    r.notes === i.notes &&
    r.scheduledDate === i.scheduledDate &&
    hhmm(r.startTime) === i.startTime &&
    r.durationMinutes === i.durationMinutes &&
    r.alarmOffsetMinutes === i.alarmOffsetMinutes &&
    hhmm(r.alarmTime) === i.alarmTime &&
    r.recurrenceType === i.recurrenceType &&
    sameDays(r.recurrenceDays, i.recurrenceDays) &&
    r.recurrenceStartDate === i.recurrenceStartDate &&
    r.recurrenceEndDate === i.recurrenceEndDate,
  // Un grupo que no es un grupo vivo del usuario se guarda como "sin grupo" (D18 de la 002). El
  // resultado es el mismo si no existe, está borrado o es de otra cuenta. Con grupo vivo se usa
  // el id de la BD (forma canónica), para que `sameContent` no dependa de mayúsculas.
  normalize: async (tx, userId, _id, input) => {
    if (input.groupId === null) return input;
    const [group] = await selectRows<{ id: string }>(
      tx,
      sql`SELECT id FROM task_groups
          WHERE id = ${input.groupId} AND user_id = ${userId} AND deleted_at IS NULL`,
    );
    return { ...input, groupId: group ? group.id : null };
  },
  // Spec 007 (research R8): una tarea solo se purga cuando no le queda ningún completado, vivo o
  // desmarcado. Si no, la cascada de la FK se llevaría copas ya ganadas, y un desmarcado más
  // reciente que la marca de purga desaparecería sin que un dispositivo atrasado se enterase. Los
  // desmarcados se purgan solos a los 90 días (suben la marca) y la tarea cae en una pasada posterior.
  purgeGuard: sql`NOT EXISTS (SELECT 1 FROM task_completions c WHERE c.task_id = tasks.id)`,
  // Borrar una tarea borra sus excepciones vivas. Sus completados siguen vivos: conservan sus copas
  // (spec 007) aunque su tarea no exista en ningún cliente. Spec 009 (research R1): pierden la
  // publicación y la foto (su título ya no existe para el dueño y no debe seguir a la vista; el
  // disparador social borra los me gusta, comentarios y ocultaciones, y la recolección, la foto); el
  // comentario y la copa se conservan. Pasan por sync_touch y llegan por el pull.
  onDeleted: async (tx, userId, id) => {
    await tx.execute(sql`
      UPDATE task_exceptions SET deleted_at = now()
      WHERE task_id = ${id} AND user_id = ${userId} AND deleted_at IS NULL`);
    await tx.execute(sql`
      UPDATE task_completions SET published_at = NULL, post_id = NULL, photo_key = NULL
      WHERE task_id = ${id} AND user_id = ${userId} AND (published_at IS NOT NULL OR photo_key IS NOT NULL)`);
  },
};

// ---------------------------------------------------------------------------------------------
// Excepción y completado (003): id derivado (research R1) y tarea viva del usuario
// ---------------------------------------------------------------------------------------------

interface ParentTask {
  recurrence_type: string | null;
  start_time: string | null;
}

/** Tarea viva del usuario, o `null` si no existe, es de otra cuenta o está borrada (sin distinguir). */
async function liveOwnTask(tx: SqlExecutor, userId: string, taskId: string): Promise<ParentTask | null> {
  const [task] = await selectRows<ParentTask>(
    tx,
    sql`SELECT recurrence_type, start_time FROM tasks
        WHERE id = ${taskId} AND user_id = ${userId} AND deleted_at IS NULL`,
  );
  return task ?? null;
}

const NOT_DERIVED: RowProblem = { code: VALIDATION, message: 'el id no es el derivado de la tarea y la fecha' };
const GONE: RowProblem = { code: TASK_GONE, message: 'la tarea no existe o está borrada' };

type TaskExceptionDb = typeof taskExceptions.$inferSelect;

const taskExceptionDef: SyncEntityDef<TaskExceptionRowValue, TaskExceptionInputValue, TaskExceptionDb> = {
  name: 'taskException',
  pullKey: 'taskExceptions',
  pushField: 'taskException',
  table: taskExceptions,
  inputSchema: TaskExceptionInput,
  policy: 'revive',
  toRow: (r) => ({
    id: r.id,
    taskId: r.taskId,
    occurrenceDate: r.occurrenceDate,
    kind: r.kind,
    newDate: r.newDate,
    newStartTime: hhmm(r.newStartTime),
    newDurationMinutes: r.newDurationMinutes,
    createdAt: iso(r.createdAt),
    updatedAt: iso(r.updatedAt),
    deletedAt: isoOrNull(r.deletedAt),
    version: r.version,
    serverSeq: Number(r.serverSeq),
  }),
  // taskId y occurrenceDate no cambian nunca: el id es el derivado de los dos.
  toValues: (i) => ({
    taskId: i.taskId,
    occurrenceDate: i.occurrenceDate,
    kind: i.kind,
    newDate: i.newDate,
    newStartTime: i.newStartTime,
    newDurationMinutes: i.newDurationMinutes,
  }),
  sameContent: (r, i) =>
    r.kind === i.kind &&
    r.newDate === i.newDate &&
    hhmm(r.newStartTime) === i.newStartTime &&
    r.newDurationMinutes === i.newDurationMinutes,
  validate: async (tx, userId, id, i) => {
    if (id.toLowerCase() !== exceptionId(i.taskId, i.occurrenceDate)) return NOT_DERIVED;
    const task = await liveOwnTask(tx, userId, i.taskId);
    if (!task) return GONE;
    if (task.recurrence_type === null) {
      return { code: VALIDATION, message: 'solo las tareas recurrentes admiten excepciones' };
    }
    // Una duración efectiva exige hora de inicio efectiva (la de la excepción o la de la tarea).
    if (i.kind === 'MOVE' && i.newDurationMinutes !== null && i.newStartTime === null && task.start_time === null) {
      return { code: VALIDATION, message: 'la duración exige hora de inicio' };
    }
    return null;
  },
};

type TaskCompletionDb = typeof taskCompletions.$inferSelect;
/**
 * Entrada del completado tras `normalize`: lleva el día de copas y el día de recepción que calcula
 * el servidor y, spec 009, el comentario recortado y la decisión de publicar (`publish` ya con la
 * regla aplicada).
 */
type NormalizedCompletion = TaskCompletionInputValue & { cupDate?: string; receivedOn?: string };

const taskCompletionDef: SyncEntityDef<TaskCompletionRowValue, NormalizedCompletion, TaskCompletionDb> = {
  name: 'taskCompletion',
  pullKey: 'taskCompletions',
  pushField: 'taskCompletion',
  table: taskCompletions,
  inputSchema: TaskCompletionInput,
  policy: 'revive',
  toRow: (r) => ({
    id: r.id,
    taskId: r.taskId,
    occurrenceDate: r.occurrenceDate,
    completedAt: iso(r.completedAt),
    pointsAwarded: r.pointsAwarded,
    cupDate: r.cupDate,
    comment: r.comment,
    publishedAt: isoOrNull(r.publishedAt),
    postId: r.postId,
    // La clave de la foto nunca sale del servidor, ni al dueño (research R2).
    hasPhoto: r.photoKey !== null,
    createdAt: iso(r.createdAt),
    updatedAt: iso(r.updatedAt),
    deletedAt: isoOrNull(r.deletedAt),
    version: r.version,
    serverSeq: Number(r.serverSeq),
  }),
  // `cupDate` y `receivedOn` salen de `normalize` (nunca del cliente: no están en
  // TaskCompletionInput). La copa no se escribe aquí: la reparte cups_recompute_day.
  // Spec 009 (research R2): solo se llega aquí al dar de alta o revivir (sobre un completado vivo,
  // `sameContent` siempre da `unchanged`), así que `comment` y la publicación son los de quien
  // completa. `publish` llega ya con la regla aplicada por normalize; el id de la publicación y la
  // hora (en ms, como el cursor del timeline) los pone la base. photo_key nunca se escribe aquí.
  toValues: (i) => ({
    taskId: i.taskId,
    occurrenceDate: i.occurrenceDate,
    completedAt: new Date(i.completedAt),
    cupDate: i.cupDate,
    receivedOn: i.receivedOn,
    comment: i.comment ?? null,
    ...(i.publish === true
      ? { publishedAt: sql`date_trunc('milliseconds', now())`, postId: sql`gen_random_uuid()` }
      : {}),
  }),
  // Sin completedAt: completar dos veces la misma ocurrencia es `unchanged` y conserva la
  // primera hora (SC-005). Spec 009 (guardia, research R2): tampoco compara `comment` ni
  // `publish`: un dispositivo atrasado no puede volver a publicar algo retirado ni cambiar el
  // comentario; después del alta, eso va por /me/completions/{id}/….
  sameContent: (r, i) => r.taskId === i.taskId.toLowerCase() && r.occurrenceDate === i.occurrenceDate,
  // completedAt = min(completedAt, now()) con el reloj del servidor, en milisegundos como la API.
  // Spec 007 (research R2): en la misma consulta, el día de copas con la zona del perfil vigente al
  // aplicar el cambio. Solo se escribe en un alta o al revivir: un completado vivo es `unchanged`.
  // Spec 008 (research R4, FR-019): en la misma consulta, el día de hoy (now() de la base) en esa
  // zona: el día en que el servidor recibe el alta o el revivir. Nunca sale de la entrada del
  // cliente (se construye el objeto sin copiar campos desconocidos de `input`).
  // Spec 009 (research R2; privacidad.json → publicar): en la misma consulta, la tarea del usuario y
  // su grupo, para aplicar la regla de publicar cuando el servidor aplica el cambio (si el grupo dejó
  // de ser visible mientras el móvil estaba sin red, no se publica).
  normalize: async (tx, userId, _id, input) => {
    const [row] = await selectRows<{
      at: string;
      cup_date: string;
      received_on: string;
      task_alive: boolean;
      group_exists: boolean;
      group_alive: boolean;
      group_visible: boolean;
    }>(
      tx,
      sql`SELECT to_char(c.at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"') AS at,
                 to_char((c.at AT TIME ZONE u.timezone)::date, 'YYYY-MM-DD') AS cup_date,
                 to_char((now() AT TIME ZONE u.timezone)::date, 'YYYY-MM-DD') AS received_on,
                 (t.id IS NOT NULL AND t.deleted_at IS NULL) AS task_alive,
                 (g.id IS NOT NULL) AS group_exists,
                 (g.id IS NOT NULL AND g.deleted_at IS NULL) AS group_alive,
                 COALESCE(g.is_visible_to_friends, false) AS group_visible
          FROM (SELECT date_trunc('milliseconds', LEAST(${input.completedAt}::timestamptz, now())) AS at) c
          JOIN users u ON u.id = ${userId}
          LEFT JOIN tasks t ON t.id = ${input.taskId} AND t.user_id = u.id
          LEFT JOIN task_groups g ON g.id = t.group_id AND g.user_id = u.id`,
    );
    const r = row!;
    const publish =
      input.publish === true &&
      canPublish({
        taskAlive: r.task_alive,
        group: r.group_exists ? { alive: r.group_alive, visible: r.group_visible } : null,
      });
    return {
      taskId: input.taskId,
      occurrenceDate: input.occurrenceDate,
      completedAt: r.at,
      cupDate: r.cup_date,
      receivedOn: r.received_on,
      comment: input.comment ?? null,
      publish,
    };
  },
  validate: async (tx, userId, id, i) => {
    if (id.toLowerCase() !== completionId(i.taskId, i.occurrenceDate)) return NOT_DERIVED;
    if (!(await liveOwnTask(tx, userId, i.taskId))) return GONE;
    return null;
  },
  // Spec 007 (research R1): tras dar de alta, revivir o desmarcar, se reparte de nuevo su día. Al
  // revivir, el día viejo no cambia: la fila borrada ya valía 0. Las copas de otros completados que
  // cambien llegan por el pull (su UPDATE pasa por sync_touch).
  afterWrite: async (tx, userId, id, ctx) => {
    const [row] = await selectRows<{ cup_date: string }>(
      tx,
      sql`SELECT to_char(cup_date, 'YYYY-MM-DD') AS cup_date FROM task_completions
          WHERE id = ${id} AND user_id = ${userId}`,
    );
    if (row) await recomputeCupDay(tx, userId, row.cup_date, ctx.dailyCupCap);
  },
};

/**
 * Registro de la 003. Orden de la purga (purgar una tarea arrastra por la FK sus excepciones; desde
 * la 007 nunca completados, por `purgeGuard`); el `pull` ordena por `serverSeq` y no depende de él.
 */
export const SYNC_ENTITY_REGISTRY: readonly SyncEntityDef<any, any, any>[] = [
  taskGroupDef,
  taskDef,
  taskExceptionDef,
  taskCompletionDef,
];

export function getSyncEntity(name: string): SyncEntityDef<any, any, any> | undefined {
  return SYNC_ENTITY_REGISTRY.find((e) => e.name === name);
}
