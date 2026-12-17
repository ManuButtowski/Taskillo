// Datos de prueba de un amigo para las rutas sociales de lectura (cuadrante, oráculo, ranking).
// Siembra por SQL, desde un caso de `privacidad.json` → `cuadrante`, los grupos, tareas y excepciones
// del dueño; devuelve los ids reales por clave para que los tests puedan buscarlos en la respuesta.
import { randomUUID } from 'node:crypto';
import type { Database } from '../../src/db/client.js';
import { registerAccount, type Account } from '../support/accounts.js';
import type { TestApp } from '../support/app.js';
import { bearer, patchJson } from '../support/http.js';
import type { CasoCuadrante } from './privacidad.js';

type Sql = Database['client'];

export interface Seeded {
  groups: Map<string, string>;
  tasks: Map<string, string>;
  exceptions: string[];
}

/** Borra todo lo del dueño que la siembra crea (deja usuario, amistades y bloqueos). */
export async function clearOwnerData(sql: Sql, ownerId: string) {
  await sql`DELETE FROM task_completions WHERE user_id = ${ownerId}`;
  await sql`DELETE FROM task_exceptions WHERE user_id = ${ownerId}`;
  await sql`DELETE FROM tasks WHERE user_id = ${ownerId}`;
  await sql`DELETE FROM task_groups WHERE user_id = ${ownerId}`;
}

export async function seedSchedule(
  sql: Sql,
  ownerId: string,
  c: Pick<CasoCuadrante, 'grupos' | 'tareas' | 'excepciones'>,
): Promise<Seeded> {
  const groups = new Map<string, string>();
  const tasks = new Map<string, string>();
  const exceptions: string[] = [];
  let order = 0;
  for (const g of c.grupos) {
    const id = randomUUID();
    groups.set(g.clave, id);
    await sql`INSERT INTO task_groups (id, user_id, name, color_hex, sort_order, is_visible_to_friends, private_schedule_mode)
              VALUES (${id}, ${ownerId}, ${g.nombre}, ${g.color}, ${order++}, ${g.visible}, ${g.modo})`;
    if (g.borrado) await sql`UPDATE task_groups SET deleted_at = now() WHERE id = ${id}`;
  }
  for (const t of c.tareas) {
    const id = randomUUID();
    tasks.set(t.clave, id);
    const r = t.recurrencia;
    await sql`INSERT INTO tasks (id, user_id, group_id, title, notes, scheduled_date, start_time, duration_minutes,
                                 recurrence_type, recurrence_days, recurrence_start_date, recurrence_end_date)
              VALUES (${id}, ${ownerId}, ${t.grupo ? groups.get(t.grupo)! : null}, ${t.titulo}, ${t.notas},
                      ${t.fecha}, ${t.hora}, ${t.duracion}, ${r?.tipo ?? null},
                      ${r?.dias ? sql`${r.dias}::smallint[]` : null}, ${r?.desde ?? null}, ${r?.hasta ?? null})`;
  }
  for (const e of c.excepciones) {
    const id = randomUUID();
    exceptions.push(id);
    await sql`INSERT INTO task_exceptions (id, task_id, user_id, occurrence_date, kind, new_date, new_start_time, new_duration_minutes)
              VALUES (${id}, ${tasks.get(e.tarea)!}, ${ownerId}, ${e.fecha}, ${e.tipo}, ${e.nuevaFecha}, ${e.nuevaHora},
                      ${e.nuevaDuracion})`;
  }
  return { groups, tasks, exceptions };
}

/** Cuenta registrada por la API con lo social (y compartir) a elección. */
export async function socialAccount(t: TestApp, name: string, social = true, share = true, timezone?: string): Promise<Account> {
  const a = await registerAccount(t, `${name}@example.com`, { username: name });
  const res = await patchJson(
    t.app,
    '/me',
    { socialEnabled: social, shareSchedule: share, ...(timezone ? { timezone } : {}) },
    bearer(a.accessToken),
  );
  if (res.status !== 200) throw new Error(`PATCH /me de ${name}: ${res.status}`);
  return a;
}

/** Amistad aceptada por SQL (sin pasar por las rutas). */
export async function makeFriends(sql: Sql, a: string, b: string) {
  await sql`INSERT INTO friendships (id, requester_id, addressee_id, status, accepted_at)
            VALUES (${randomUUID()}, ${a}, ${b}, 'accepted', now())`;
}

const ARGON = '$argon2id$v=19$m=19456,t=2,p=1$c2FsdA$aGFzaA';

/** Usuario creado por SQL (sin sesión), con lo social y la zona a elección. */
export async function insertUser(
  sql: Sql,
  username: string,
  opts: { social?: boolean; share?: boolean; timezone?: string; displayName?: string } = {},
): Promise<string> {
  const id = randomUUID();
  await sql`INSERT INTO users (id, email, password_hash, username, display_name, timezone, social_enabled, share_schedule)
            VALUES (${id}, ${`${username}@example.com`}, ${ARGON}, ${username}, ${opts.displayName ?? `Nombre ${username}`},
                    ${opts.timezone ?? 'Europe/Madrid'}, ${opts.social ?? true}, ${opts.share ?? false})`;
  return id;
}

/** Tarea diaria viva del usuario (opcionalmente en un grupo), para colgarle completados. */
export async function insertTask(sql: Sql, userId: string, groupId: string | null = null, title = 'Tarea'): Promise<string> {
  const id = randomUUID();
  await sql`INSERT INTO tasks (id, user_id, group_id, title, recurrence_type, recurrence_start_date)
            VALUES (${id}, ${userId}, ${groupId}, ${title}, 'DAILY', '2000-01-01')`;
  return id;
}

/** Grupo del usuario por SQL. */
export async function insertGroup(
  sql: Sql,
  userId: string,
  name: string,
  opts: { color?: string; visible?: boolean; mode?: 'BUSY' | 'HIDDEN'; deleted?: boolean } = {},
): Promise<string> {
  const id = randomUUID();
  await sql`INSERT INTO task_groups (id, user_id, name, color_hex, is_visible_to_friends, private_schedule_mode, deleted_at)
            VALUES (${id}, ${userId}, ${name}, ${opts.color ?? '#3B82F6'}, ${opts.visible ?? false}, ${opts.mode ?? 'BUSY'},
                    ${opts.deleted ? sql`now()` : null})`;
  return id;
}

let occurrence = 0;
/**
 * Completado con su copa por SQL. `received_on` por defecto = `cup_date` (registrado a tiempo). El
 * `occurrence_date` es único por fila (no importa para las copas).
 */
export async function insertCup(
  sql: Sql,
  userId: string,
  taskId: string,
  cupDate: string,
  opts: { receivedOn?: string; points?: 0 | 1; deleted?: boolean; completedAt?: string } = {},
): Promise<string> {
  const id = randomUUID();
  const occ = new Date(Date.UTC(2000, 0, 1) + ++occurrence * 86_400_000).toISOString().slice(0, 10);
  await sql`INSERT INTO task_completions (id, task_id, user_id, occurrence_date, completed_at, points_awarded, cup_date, received_on, deleted_at)
            VALUES (${id}, ${taskId}, ${userId}, ${occ}, ${opts.completedAt ?? `${cupDate}T12:00:00Z`}, ${opts.points ?? 1},
                    ${cupDate}, ${opts.receivedOn ?? cupDate}, ${opts.deleted ? sql`now()` : null})`;
  return id;
}

/** `YYYY-MM-DD` desplazada `days` días. */
export function addDays(date: string, days: number): string {
  const d = new Date(`${date}T00:00:00.000Z`);
  d.setUTCDate(d.getUTCDate() + days);
  return d.toISOString().slice(0, 10);
}

/** Hoy en una zona IANA (como `(now() AT TIME ZONE tz)::date`). */
export function todayIn(timezone: string): string {
  return new Intl.DateTimeFormat('en-CA', { timeZone: timezone, year: 'numeric', month: '2-digit', day: '2-digit' }).format(new Date());
}
