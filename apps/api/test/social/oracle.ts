// Oráculo de privacidad (spec 008, research R3; FR-021, SC-001). Dado el cuerpo EN BRUTO de una
// respuesta y la base, reúne del dueño todo lo que no puede salir hacia un amigo y falla si cualquier
// cosa aparece en el texto (sin distinguir mayúsculas, y también en su forma escapada en JSON):
// - notas de todas las tareas (nunca se comparten);
// - título de las tareas que no son visibles (sin grupo, grupo borrado, no visible en Ocupado u Ocultas);
// - nombre y color de los grupos no visibles o borrados (el color, salvo que lo use también un grupo
//   visible: un color repetido no identifica a nadie);
// - todos los ids de tareas, grupos, excepciones y completados del dueño, y su id de usuario si se pide;
// - zona horaria y correo del dueño.
// Además, ningún UUID del cuerpo puede existir en ninguna de esas tablas ni ser el id de una persona.
// Lo usan el cuadrante (T012) y el desglose de copas (T015).
import { expect } from 'vitest';
import type { Database } from '../../src/db/client.js';

type Sql = Database['client'];

export interface OracleOptions {
  /** El id del dueño también está prohibido (el cuadrante no lo devuelve; el ranking sí). */
  forbidOwnerId?: boolean;
  /** Cadenas permitidas aunque el oráculo las reúna (p. ej. el color de ocupado). */
  allow?: string[];
}

export async function forbiddenStrings(sql: Sql, ownerId: string, opts: OracleOptions = {}): Promise<string[]> {
  const out = new Set<string>();
  const add = (s: string | null | undefined) => {
    if (s !== null && s !== undefined && s.trim().length > 0) out.add(s);
  };
  const [owner] = await sql<{ email: string; timezone: string }[]>`
    SELECT email::text AS email, timezone FROM users WHERE id = ${ownerId}`;
  add(owner?.email);
  add(owner?.timezone);
  if (opts.forbidOwnerId) add(ownerId);

  const groups = await sql<{ id: string; name: string; color_hex: string; shown: boolean }[]>`
    SELECT id, name, color_hex, (deleted_at IS NULL AND is_visible_to_friends) AS shown
    FROM task_groups WHERE user_id = ${ownerId}`;
  const shownColors = new Set(groups.filter((g) => g.shown).map((g) => g.color_hex.toUpperCase()));
  for (const g of groups) {
    add(g.id);
    if (g.shown) continue;
    add(g.name);
    if (!shownColors.has(g.color_hex.toUpperCase())) add(g.color_hex);
  }

  const tasks = await sql<{ id: string; title: string; notes: string | null; shown: boolean }[]>`
    SELECT t.id, t.title, t.notes, (g.id IS NOT NULL AND g.deleted_at IS NULL AND g.is_visible_to_friends) AS shown
    FROM tasks t LEFT JOIN task_groups g ON g.id = t.group_id
    WHERE t.user_id = ${ownerId}`;
  for (const t of tasks) {
    add(t.id);
    add(t.notes);
    if (!t.shown) add(t.title);
  }
  for (const r of await sql<{ id: string }[]>`SELECT id FROM task_exceptions WHERE user_id = ${ownerId}`) add(r.id);
  for (const r of await sql<{ id: string }[]>`SELECT id FROM task_completions WHERE user_id = ${ownerId}`) add(r.id);

  for (const a of opts.allow ?? []) out.delete(a);
  return [...out];
}

/** Lo que encuentra el oráculo en `text` (vacío = sin fugas). */
export async function oracleFindings(sql: Sql, ownerId: string, text: string, opts: OracleOptions = {}): Promise<string[]> {
  const haystack = text.toLowerCase();
  const found: string[] = [];
  for (const s of await forbiddenStrings(sql, ownerId, opts)) {
    const json = JSON.stringify(s).slice(1, -1);
    const forms = new Set(
      [s, json, json.replace(/\//g, '\\/'), json.replace(/[^\x20-\x7e]/g, (ch) => `\\u${ch.charCodeAt(0).toString(16).padStart(4, '0')}`)].map(
        (f) => f.toLowerCase(),
      ),
    );
    if ([...forms].some((f) => haystack.includes(f))) found.push(s);
  }
  const uuids = text.match(/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/gi) ?? [];
  for (const id of new Set(uuids.map((u) => u.toLowerCase()))) {
    if (!opts.forbidOwnerId && id === ownerId.toLowerCase()) continue;
    const [row] = await sql<{ n: string }[]>`
      SELECT (SELECT count(*) FROM tasks WHERE id = ${id}) + (SELECT count(*) FROM task_groups WHERE id = ${id})
           + (SELECT count(*) FROM task_exceptions WHERE id = ${id}) + (SELECT count(*) FROM task_completions WHERE id = ${id})
           + (SELECT count(*) FROM users WHERE id = ${id} AND id <> ${ownerId}) AS n`;
    if (Number(row!.n) > 0) found.push(`uuid existente: ${id}`);
  }
  return found;
}

/** Falla el test si el oráculo encuentra algo en `text`. */
export async function expectNoLeak(sql: Sql, ownerId: string, text: string, opts: OracleOptions = {}) {
  expect(await oracleFindings(sql, ownerId, text, opts)).toEqual([]);
}
