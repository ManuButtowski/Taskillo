// Timeline y detalle de una publicación (spec 009, contracts/api.md §3; research R6, R7 y R8). Privacidad
// por construcción:
// 1. El filtro va en el SQL (§5.5 punto 3, FR-010): solo publicaciones vivas (publicadas, completado
//    vivo) de tareas vivas con grupo vivo y visible, de amigos `accepted` con lo social encendido, sin
//    bloqueo en ningún sentido y no ocultas por quien mira. Las mías no salen en el timeline. Lo que no
//    pasa el filtro ni se selecciona: ni su título, ni su comentario, ni su foto.
// 2. Los conteos de me gusta y comentarios usan la regla de `privacidad.json` → `comentarios` (R8): cuenta
//    lo hecho por quien mira, o por alguien con lo social encendido y sin bloqueo en ningún sentido ni con
//    quien mira ni con el autor de la publicación.
// 3. La URL de la foto se firma solo para las filas que pasaron el filtro.
// 4. Salida en lista blanca, campo a campo (`TimelinePost`); la ruta la valida en estricto.
// Acceso y datos se leen en una transacción REPEATABLE READ READ ONLY: lo confirmado antes de la petición
// (grupo oculto, amistad eliminada, bloqueo, lo social apagado, retirada) ya rige (FR-012). Sin caché.
//
// Paginación por clave (`published_at DESC, post_id DESC`; cursor opaco con el instante en ms, que es la
// precisión con la que se guarda `published_at`): lo que se publica mientras se pagina queda por encima y
// no desplaza nada; no hay repeticiones ni huecos entre las que siguen publicadas (FR-011).
import { sql, type SQL } from 'drizzle-orm';
import type { Database } from '../db/client.js';
import { PHOTO_URL_TTL_SECONDS, type PhotoStorage } from '../photos/storage.js';
import { decideAccess, resolveAccess, type AccessResult } from '../social/access.js';
import type { TimelinePostOut } from './schemas.js';

type Db = Database['db'];
type Executor = Pick<Db, 'execute'>;

export const TIMELINE_PAGE_DEFAULT = 20;
export const TIMELINE_PAGE_MAX = 50;

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export interface TimelineCursor {
  /** `published_at` en milisegundos desde la época. */
  t: number;
  postId: string;
}

export function encodeCursor(c: TimelineCursor): string {
  return Buffer.from(JSON.stringify({ t: c.t, p: c.postId }), 'utf8').toString('base64url');
}

/** `null` si no es un cursor que haya podido emitir esta API (la ruta responde 422). */
export function decodeCursor(s: string): TimelineCursor | null {
  if (!/^[A-Za-z0-9_-]{1,200}$/.test(s)) return null;
  try {
    const v = JSON.parse(Buffer.from(s, 'base64url').toString('utf8')) as unknown;
    if (typeof v !== 'object' || v === null || Array.isArray(v)) return null;
    const { t, p } = v as { t?: unknown; p?: unknown };
    if (Object.keys(v).length !== 2) return null;
    if (typeof t !== 'number' || !Number.isSafeInteger(t) || t < 0) return null;
    if (typeof p !== 'string' || !UUID.test(p)) return null;
    return { t, postId: p.toLowerCase() };
  } catch {
    return null;
  }
}

interface PostRow {
  post_id: string;
  published_ms: string | number;
  published_at: Date | string;
  completed_at: Date | string;
  completed_on: string;
  comment: string | null;
  photo_key: string | null;
  author_id: string;
  username: string;
  display_name: string;
  task_title: string;
  group_name: string | null;
  color_hex: string | null;
  like_count: number;
  liked_by_me: boolean;
  comment_count: number;
}

/**
 * ¿Lo hecho por `actor` (me gusta o comentario) cuenta para quien mira `viewer` en la publicación de
 * `author`? Regla de `privacidad.json` → `comentarios` (R8).
 */
export function actorVisible(actor: SQL, viewer: string, author: SQL): SQL {
  return sql`(${actor} = ${viewer}::uuid OR (
      EXISTS (SELECT 1 FROM users au WHERE au.id = ${actor} AND au.social_enabled)
      AND NOT EXISTS (SELECT 1 FROM user_blocks xb
                      WHERE (xb.blocker_id = ${actor} AND xb.blocked_id IN (${viewer}::uuid, ${author}))
                         OR (xb.blocked_id = ${actor} AND xb.blocker_id IN (${viewer}::uuid, ${author})))))`;
}

/** Columnas de una publicación (`c` completado, `t` tarea, `g` grupo opcional, `u` autor). */
function postColumns(viewer: string): SQL {
  return sql`
    c.post_id, (extract(epoch FROM c.published_at) * 1000)::bigint AS published_ms, c.published_at,
    c.completed_at, to_char(c.cup_date, 'YYYY-MM-DD') AS completed_on, c.comment, c.photo_key,
    u.id AS author_id, u.username::text AS username, u.display_name,
    t.title AS task_title, g.name AS group_name, g.color_hex,
    (SELECT count(*)::int FROM post_likes l
      WHERE l.post_id = c.post_id AND ${actorVisible(sql`l.user_id`, viewer, sql`c.user_id`)}) AS like_count,
    EXISTS (SELECT 1 FROM post_likes ml WHERE ml.post_id = c.post_id AND ml.user_id = ${viewer}::uuid) AS liked_by_me,
    (SELECT count(*)::int FROM post_comments pc
      WHERE pc.post_id = c.post_id AND ${actorVisible(sql`pc.user_id`, viewer, sql`c.user_id`)}) AS comment_count`;
}

function toPost(row: PostRow, viewer: string, storage: PhotoStorage | null): TimelinePostOut {
  let photo: TimelinePostOut['photo'] = null;
  if (row.photo_key !== null && storage) {
    const signed = storage.presignGet(row.photo_key, PHOTO_URL_TTL_SECONDS);
    photo = { url: signed.url, expiresAt: signed.expiresAt.toISOString() };
  }
  return {
    postId: row.post_id,
    author: { userId: row.author_id, username: row.username, displayName: row.display_name },
    taskTitle: row.task_title,
    groupName: row.group_name,
    colorHex: row.color_hex,
    completedAt: new Date(row.completed_at).toISOString(),
    completedOn: row.completed_on,
    publishedAt: new Date(row.published_at).toISOString(),
    comment: row.comment,
    photo,
    likeCount: row.like_count,
    likedByMe: row.liked_by_me,
    commentCount: row.comment_count,
    isMine: row.author_id === viewer,
  };
}

/**
 * La consulta del timeline (la exporta para el test de EXPLAIN, T012). Recorre los amigos aceptados de
 * quien mira y, por cada uno, su índice de publicadas (`idx_task_completions_published`).
 */
export function timelineQuery(viewer: string, cursor: TimelineCursor | null, limit: number): SQL {
  const after = cursor
    ? sql`AND (c.published_at, c.post_id) < (timestamptz 'epoch' + ${cursor.t}::bigint * interval '1 millisecond', ${cursor.postId}::uuid)`
    : sql``;
  return sql`
    SELECT ${postColumns(viewer)}
    FROM friendships f
    JOIN users u ON u.id = CASE WHEN f.requester_id = ${viewer}::uuid THEN f.addressee_id ELSE f.requester_id END
    JOIN task_completions c ON c.user_id = u.id AND c.published_at IS NOT NULL AND c.deleted_at IS NULL
    JOIN tasks t ON t.id = c.task_id AND t.user_id = c.user_id AND t.deleted_at IS NULL
    JOIN task_groups g ON g.id = t.group_id AND g.user_id = t.user_id AND g.deleted_at IS NULL AND g.is_visible_to_friends
    WHERE (f.requester_id = ${viewer}::uuid OR f.addressee_id = ${viewer}::uuid)
      AND f.status = 'accepted'
      AND u.id <> ${viewer}::uuid
      AND u.social_enabled
      AND NOT EXISTS (SELECT 1 FROM user_blocks b
                      WHERE (b.blocker_id = ${viewer}::uuid AND b.blocked_id = u.id)
                         OR (b.blocker_id = u.id AND b.blocked_id = ${viewer}::uuid))
      AND NOT EXISTS (SELECT 1 FROM hidden_posts h WHERE h.user_id = ${viewer}::uuid AND h.post_id = c.post_id)
      ${after}
    ORDER BY c.published_at DESC, c.post_id DESC
    LIMIT ${limit + 1}`;
}

export type TimelineResult = { denied: 'social_disabled' } | { items: TimelinePostOut[]; nextCursor: string | null };

export async function readTimeline(
  db: Db,
  storage: PhotoStorage | null,
  viewer: string,
  cursor: TimelineCursor | null,
  limit: number,
): Promise<TimelineResult> {
  return db.transaction(
    async (tx) => {
      const [me] = (await tx.execute(sql`SELECT social_enabled FROM users WHERE id = ${viewer}::uuid`)) as unknown as Array<{
        social_enabled: boolean;
      }>;
      if (!me?.social_enabled) return { denied: 'social_disabled' as const };
      const rows = (await tx.execute(timelineQuery(viewer, cursor, limit))) as unknown as PostRow[];
      const page = rows.slice(0, limit);
      const last = page[page.length - 1];
      const nextCursor = rows.length > limit && last ? encodeCursor({ t: Number(last.published_ms), postId: last.post_id }) : null;
      return { items: page.map((r) => toPost(r, viewer, storage)), nextCursor };
    },
    { isolationLevel: 'repeatable read', accessMode: 'read only' },
  );
}

/** Acceso de `viewer` a la publicación (una sola sentencia, R6), dentro de la transacción `ex`. */
export async function postAccess(ex: Executor, viewer: string, postId: string): Promise<AccessResult> {
  const access = await resolveAccess(ex as Db, viewer, { postId });
  return decideAccess('post', access.facts);
}

export type PostResult = { denied: Exclude<AccessResult, 'ok'> } | { post: TimelinePostOut };

/** Detalle de una publicación (también la mía, aunque su grupo ya no sea visible), tras el acceso. */
export async function readPost(db: Db, storage: PhotoStorage | null, viewer: string, postId: string): Promise<PostResult> {
  return db.transaction(
    async (tx) => {
      const decision = await postAccess(tx, viewer, postId);
      if (decision !== 'ok') return { denied: decision };
      const [row] = (await tx.execute(sql`
        SELECT ${postColumns(viewer)}
        FROM task_completions c
        JOIN users u ON u.id = c.user_id
        JOIN tasks t ON t.id = c.task_id AND t.user_id = c.user_id
        -- Solo un grupo vivo (T029): uno borrado sale como null, como una tarea sin grupo.
        LEFT JOIN task_groups g ON g.id = t.group_id AND g.user_id = t.user_id AND g.deleted_at IS NULL
        WHERE c.post_id = ${postId}::uuid`)) as unknown as PostRow[];
      // El acceso ya dijo ok en este mismo instante: la fila existe.
      // Con REPEATABLE READ la fila que el acceso vio sigue ahí; sin ella (defensa), el 404 uniforme (T027).
      if (!row) return { denied: 'not_found' as const };
      return { post: toPost(row, viewer, storage) };
    },
    { isolationLevel: 'repeatable read', accessMode: 'read only' },
  );
}
