// Oráculo de privacidad de las publicaciones (spec 009, T009; research R7 y R12; FR-010, SC-001). Dado el
// cuerpo EN BRUTO de una respuesta (timeline o detalle) y la base, calcula por su cuenta, con SQL propio
// y sin usar el código de la API, qué publicaciones puede ver quien mira, y falla si en el texto aparece:
// - el título de la tarea, el comentario, el nombre del grupo o su color de una publicación que no ve
//   (el color, salvo que lo lleve también una publicación que sí ve: un color repetido no identifica);
// - una clave de foto fuera de la URL firmada de una publicación que ve (y ninguna de las que no ve);
// - las notas de cualquier tarea y el cuerpo de cualquier comentario de una publicación (el timeline y el
//   detalle no llevan comentarios);
// - el correo o la zona de cualquier persona;
// - cualquier UUID que no sea el postId o el id del autor de una publicación que ve (ningún id de
//   completado, tarea, grupo, comentario ni de otra persona).
// Las formas de búsqueda son las del oráculo de la 008 (`findStrings`).
import type { Database } from '../../src/db/client.js';
import { findStrings, uuidsIn } from '../social/oracle.js';

type Sql = Database['client'];

export interface PostOracleOptions {
  /** Las publicaciones propias de quien mira cuentan como visibles (detalle); en el timeline, no. */
  ownVisible?: boolean;
}

interface PostFactRow {
  post_id: string | null;
  completion_id: string;
  author_id: string;
  title: string;
  notes: string | null;
  comment: string | null;
  photo_key: string | null;
  group_name: string | null;
  color_hex: string | null;
  visible: boolean;
}

/** Publicaciones (y completados) de la base con su visibilidad para `viewer`, calculada aquí. */
export async function postFacts(sql: Sql, viewer: string, opts: PostOracleOptions = {}): Promise<PostFactRow[]> {
  return sql<PostFactRow[]>`
    SELECT c.post_id, c.id AS completion_id, c.user_id AS author_id, t.title, t.notes, c.comment, c.photo_key,
           g.name AS group_name, g.color_hex,
           (c.post_id IS NOT NULL AND c.published_at IS NOT NULL AND c.deleted_at IS NULL AND (
              (${opts.ownVisible ?? false} AND c.user_id = ${viewer})
              OR (c.user_id <> ${viewer}
                  AND t.deleted_at IS NULL
                  AND g.id IS NOT NULL AND g.deleted_at IS NULL AND g.is_visible_to_friends
                  AND (SELECT social_enabled FROM users WHERE id = ${viewer})
                  AND (SELECT social_enabled FROM users WHERE id = c.user_id)
                  AND EXISTS (SELECT 1 FROM friendships f WHERE f.status = 'accepted'
                              AND ((f.requester_id = ${viewer} AND f.addressee_id = c.user_id)
                                OR (f.addressee_id = ${viewer} AND f.requester_id = c.user_id)))
                  AND NOT EXISTS (SELECT 1 FROM user_blocks b
                                  WHERE (b.blocker_id = ${viewer} AND b.blocked_id = c.user_id)
                                     OR (b.blocked_id = ${viewer} AND b.blocker_id = c.user_id))
                  AND NOT EXISTS (SELECT 1 FROM hidden_posts h WHERE h.user_id = ${viewer} AND h.post_id = c.post_id)))) AS visible
    FROM task_completions c
    JOIN tasks t ON t.id = c.task_id
    LEFT JOIN task_groups g ON g.id = t.group_id`;
}

/** Lo que encuentra el oráculo en `text` (vacío = sin fugas). */
export async function postOracleFindings(sql: Sql, viewer: string, text: string, opts: PostOracleOptions = {}): Promise<string[]> {
  const facts = await postFacts(sql, viewer, opts);
  const visible = facts.filter((f) => f.visible);
  const shownStrings = new Set<string>();
  for (const f of visible) {
    for (const s of [f.title, f.comment, f.group_name, f.color_hex?.toUpperCase()]) if (s) shownStrings.add(s);
  }

  const forbidden = new Set<string>();
  const add = (s: string | null | undefined) => {
    if (s !== null && s !== undefined && s.trim().length > 0 && !shownStrings.has(s) && !shownStrings.has(s.toUpperCase())) forbidden.add(s);
  };
  for (const f of facts) {
    add(f.notes);
    if (f.visible) continue;
    add(f.title);
    add(f.comment);
    add(f.group_name);
    add(f.color_hex);
    if (f.photo_key) forbidden.add(f.photo_key);
  }
  for (const r of await sql<{ email: string; timezone: string }[]>`SELECT email::text AS email, timezone FROM users`) {
    forbidden.add(r.email);
    forbidden.add(r.timezone);
  }
  for (const r of await sql<{ body: string }[]>`SELECT body FROM post_comments`) forbidden.add(r.body);
  const found = findStrings(text, forbidden);

  // Las claves de las visibles, solo dentro de su URL firmada.
  const urls: string[] = [];
  try {
    const walk = (v: unknown) => {
      if (Array.isArray(v)) v.forEach(walk);
      else if (v !== null && typeof v === 'object') {
        for (const [k, x] of Object.entries(v)) {
          if (k === 'photo' && x !== null && typeof x === 'object' && typeof (x as { url?: unknown }).url === 'string') {
            urls.push((x as { url: string }).url);
          }
          walk(x);
        }
      }
    };
    walk(JSON.parse(text));
  } catch {
    // no es JSON
  }
  let outsideUrls = text;
  for (const u of urls) outsideUrls = outsideUrls.split(JSON.stringify(u).slice(1, -1)).join('');
  for (const k of findStrings(outsideUrls, visible.flatMap((f) => (f.photo_key ? [f.photo_key] : [])))) {
    found.push(`clave fuera de la URL: ${k}`);
  }

  const allowedIds = new Set(visible.flatMap((f) => [f.post_id!.toLowerCase(), f.author_id.toLowerCase()]));
  for (const id of uuidsIn(text)) if (!allowedIds.has(id)) found.push(`uuid no permitido: ${id}`);
  return found;
}
