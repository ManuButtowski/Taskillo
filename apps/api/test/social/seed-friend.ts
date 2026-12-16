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
