// Oráculo de privacidad (spec 008, research R3; FR-021, SC-001). Dado el cuerpo EN BRUTO de una
// respuesta y la base, reúne del dueño todo lo que no puede salir hacia un amigo y falla si cualquier
// cosa aparece en el texto (sin distinguir mayúsculas; también escapada en JSON, normalizada en NFD,
// sin espacios, recortada o, si es un uuid, sin guiones):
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

/** Sin mayúsculas ni marcas diacríticas (NFD sin combinantes): "MÉDICO" y "Me\u0301dico" → "medico". */
const fold = (x: string) => x.normalize('NFD').replace(/\p{M}/gu, '').toLowerCase();
/** Además sin espacios de ningún tipo. */
const squash = (x: string) => fold(x).replace(/\s+/gu, '');
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
/** Longitud mínima para buscar también un recorte (prefijo del 75 %): las centinela son largas. */
const TRUNCATE_FROM = 12;

/** Todas las cadenas del cuerpo ya decodificadas de JSON (resuelve cualquier escape). */
function jsonStrings(text: string): string[] {
  const out: string[] = [];
  const walk = (v: unknown) => {
    if (typeof v === 'string') out.push(v);
    else if (Array.isArray(v)) v.forEach(walk);
    else if (v !== null && typeof v === 'object') {
      for (const [k, x] of Object.entries(v)) {
        out.push(k);
        walk(x);
      }
    }
  };
  try {
    walk(JSON.parse(text));
  } catch {
    // no es JSON: solo el texto en bruto
  }
  return out;
}

/**
 * Lo que encuentra el oráculo en `text` (vacío = sin fugas). Busca cada cadena prohibida en el texto
 * en bruto y en sus cadenas JSON decodificadas, en estas formas: literal, escapada en JSON (`\/`,
 * `\uXXXX`), sin mayúsculas ni diacríticos (NFD), sin espacios, un uuid sin guiones y, si es larga,
 * recortada (su primer 75 %). Y ningún UUID del cuerpo (con o sin guiones) puede existir en la base.
 */
export async function oracleFindings(sql: Sql, ownerId: string, text: string, opts: OracleOptions = {}): Promise<string[]> {
  const found = findStrings(text, await forbiddenStrings(sql, ownerId, opts));
  for (const id of uuidsIn(text)) {
    if (!opts.forbidOwnerId && id === ownerId.toLowerCase()) continue;
    const [row] = await sql<{ n: string }[]>`
      SELECT (SELECT count(*) FROM tasks WHERE id = ${id}) + (SELECT count(*) FROM task_groups WHERE id = ${id})
           + (SELECT count(*) FROM task_exceptions WHERE id = ${id}) + (SELECT count(*) FROM task_completions WHERE id = ${id})
           + (SELECT count(*) FROM users WHERE id = ${id} AND id <> ${ownerId}) AS n`;
    if (Number(row!.n) > 0) found.push(`uuid existente: ${id}`);
  }
  return found;
}

/**
 * Las cadenas de `list` que aparecen en `text` en cualquiera de sus formas (literal, escapada en JSON,
 * sin mayúsculas ni diacríticos, sin espacios, un uuid sin guiones o recortada). Lo usa también el
 * oráculo de las publicaciones (test/posts/post-oracle.ts).
 */
export function findStrings(text: string, list: Iterable<string>): string[] {
  const raw = text.toLowerCase();
  const decoded = jsonStrings(text).join('\u0000');
  const haystacks = [raw, fold(text), squash(text), fold(decoded), squash(decoded)];
  const found: string[] = [];
  for (const s of list) {
    const json = JSON.stringify(s).slice(1, -1);
    const forms = new Set(
      [
        s,
        json,
        json.replace(/\//g, '\\/'),
        json.replace(/[^\x20-\x7e]/g, (ch) => `\\u${ch.charCodeAt(0).toString(16).padStart(4, '0')}`),
      ].map((f) => f.toLowerCase()),
    );
    for (const f of [fold(s), squash(s)]) forms.add(f);
    if (UUID.test(s)) forms.add(s.replace(/-/g, '').toLowerCase());
    const sq = squash(s);
    if (sq.length >= TRUNCATE_FROM) forms.add(sq.slice(0, Math.ceil(sq.length * 0.75)));
    if ([...forms].some((f) => f.length > 0 && haystacks.some((h) => h.includes(f)))) found.push(s);
  }
  return found;
}

/** Los UUID del cuerpo (con o sin guiones), en minúsculas y con guiones. */
export function uuidsIn(text: string): string[] {
  const dashed = text.match(/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/gi) ?? [];
  const bare = (text.match(/(?<![0-9a-f-])[0-9a-f]{32}(?![0-9a-f-])/gi) ?? []).map(
    (h) => `${h.slice(0, 8)}-${h.slice(8, 12)}-${h.slice(12, 16)}-${h.slice(16, 20)}-${h.slice(20)}`,
  );
  return [...new Set([...dashed, ...bare].map((u) => u.toLowerCase()))];
}

/** Falla el test si el oráculo encuentra algo en `text`. */
export async function expectNoLeak(sql: Sql, ownerId: string, text: string, opts: OracleOptions = {}) {
  expect(await oracleFindings(sql, ownerId, text, opts)).toEqual([]);
}
