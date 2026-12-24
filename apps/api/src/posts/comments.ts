// Comentarios de una publicación (spec 009, contracts/api.md §4; research R8). Todo pasa antes por el
// acceso a la publicación (una sola sentencia): sin acceso, la ruta da el 404 uniforme.
// - Texto plano: se recorta; de 1 a 500 caracteres contados como puntos de código (como `char_length`);
//   sin caracteres de control salvo el salto de línea, con algún carácter visible y sin controles
//   bidireccionales (T028, `lib/text.ts`, casos en textos.json). Se guarda tal cual (`<b>` es texto).
// - Alta idempotente por `clientId` (UUIDv7 del cliente, principio III) con ámbito (publicación, autor,
//   clave): el mismo `clientId` mío en la misma publicación devuelve el comentario que ya hay (200, con su
//   texto original); en otra publicación o de otra persona nunca choca. El `commentId` público lo genera el
//   servidor (migración 0010, T026). No hay 409: con un id del cliente único en toda la tabla, el conflicto
//   decía si un comentario seguía existiendo en una publicación sin acceso (oráculo de existencia).
// - Quién ve un comentario (`privacidad.json` → `comentarios`, `isActorVisible` y su SQL `actorVisible`):
//   el mío siempre; el de otro, si tiene lo social encendido y no hay bloqueo en ningún sentido ni con
//   quien mira ni con el dueño de la publicación.
// - Borrar: 204 siempre que quien llama vea la publicación; solo borra si es el autor del comentario o el
//   dueño de la publicación.
// - Orden cronológico (`created_at, id`), paginado por clave con un cursor opaco (instante en µs e id).
import { sql } from 'drizzle-orm';
import type { Database } from '../db/client.js';
import { BIDI_CONTROL, hasVisibleChar } from '../lib/text.js';
import { decideAccess, resolveAccess, type AccessResult } from '../social/access.js';
import { unlessPostGone } from './post-gone.js';
import { actorVisible } from './timeline.js';

type Db = Database['db'];

export const COMMENT_MAX_CHARS = 500;
export const COMMENTS_PAGE_DEFAULT = 50;
export const COMMENT_INVALID_MESSAGE = 'El comentario debe tener entre 1 y 500 caracteres.';

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
/** Caracteres de control (C0 salvo el salto de línea, DEL y C1). */
// oxlint-disable-next-line no-control-regex -- busca esos caracteres a propósito
const CONTROL = /[\u0000-\u0009\u000B-\u001F\u007F-\u009F]/u;

/** Hechos de `privacidad.json` → `comentarios`. */
export interface CommentFacts {
  esMio: boolean;
  autorSocial: boolean;
  bloqueoConQuienMira: 'ninguno' | 'el' | 'yo' | 'mutuo';
  bloqueoConDuenio: 'ninguno' | 'el' | 'duenio' | 'mutuo';
}

/** Regla pura de quién ve un comentario o un me gusta (la misma que `actorVisible` en SQL). */
export function isActorVisible(f: CommentFacts): boolean {
  if (f.esMio) return true;
  return f.autorSocial && f.bloqueoConQuienMira === 'ninguno' && f.bloqueoConDuenio === 'ninguno';
}

/** El texto recortado si vale; `null` si no. */
export function normalizeCommentBody(body: string): string | null {
  const trimmed = body.trim();
  const length = [...trimmed].length;
  if (length < 1 || length > COMMENT_MAX_CHARS || CONTROL.test(trimmed)) return null;
  // T028 (textos.json): sin ningún carácter visible es vacío; con un control bidireccional, inválido.
  if (!hasVisibleChar(trimmed) || BIDI_CONTROL.test(trimmed)) return null;
  return trimmed;
}

export interface CommentCursor {
  /** `created_at` en microsegundos desde la época. */
  us: string;
  id: string;
}

export function encodeCommentCursor(c: CommentCursor): string {
  return Buffer.from(JSON.stringify({ u: c.us, i: c.id }), 'utf8').toString('base64url');
}

export function decodeCommentCursor(s: string): CommentCursor | null {
  if (!/^[A-Za-z0-9_-]{1,200}$/.test(s)) return null;
  try {
    const v = JSON.parse(Buffer.from(s, 'base64url').toString('utf8')) as unknown;
    if (typeof v !== 'object' || v === null || Array.isArray(v) || Object.keys(v).length !== 2) return null;
    const { u, i } = v as { u?: unknown; i?: unknown };
    if (typeof u !== 'string' || !/^\d{1,19}$/.test(u)) return null;
    if (typeof i !== 'string' || !UUID.test(i)) return null;
    return { us: u, id: i.toLowerCase() };
  } catch {
    return null;
  }
}

export interface PostCommentOut {
  commentId: string;
  author: { username: string; displayName: string; isMe: boolean };
  body: string;
  createdAt: string;
  canDelete: boolean;
}

interface CommentRow {
  id: string;
  user_id: string;
  post_id: string;
  username: string;
  display_name: string;
  body: string;
  created_at: Date | string;
  created_us: string;
  post_owner: string;
}

function toComment(r: CommentRow, viewer: string): PostCommentOut {
  return {
    commentId: r.id,
    author: { username: r.username, displayName: r.display_name, isMe: r.user_id === viewer },
    body: r.body,
    createdAt: new Date(r.created_at).toISOString(),
    canDelete: r.user_id === viewer || r.post_owner === viewer,
  };
}

const commentColumns = sql`
  pc.id, pc.user_id, pc.post_id, u.username::text AS username, u.display_name, pc.body, pc.created_at,
  (extract(epoch FROM pc.created_at) * 1000000)::bigint::text AS created_us, c.user_id AS post_owner`;

type Denied = { denied: Exclude<AccessResult, 'ok'> };

async function access(tx: Pick<Db, 'execute'>, viewer: string, postId: string): Promise<Denied | { author: string }> {
  const resolved = await resolveAccess(tx as Db, viewer, { postId });
  const decision = decideAccess('post', resolved.facts);
  if (decision !== 'ok') return { denied: decision };
  return { author: resolved.target!.id };
}

export async function listComments(
  db: Db,
  viewer: string,
  postId: string,
  cursor: CommentCursor | null,
  limit: number,
): Promise<Denied | { items: PostCommentOut[]; nextCursor: string | null }> {
  return db.transaction(
    async (tx) => {
      const a = await access(tx, viewer, postId);
      if ('denied' in a) return a;
      const after = cursor
        ? sql`AND (pc.created_at, pc.id) > (timestamptz 'epoch' + ${cursor.us}::bigint * interval '1 microsecond', ${cursor.id}::uuid)`
        : sql``;
      const rows = (await tx.execute(sql`
        SELECT ${commentColumns}
        FROM post_comments pc
        JOIN users u ON u.id = pc.user_id
        JOIN task_completions c ON c.post_id = pc.post_id
        WHERE pc.post_id = ${postId}::uuid
          AND ${actorVisible(sql`pc.user_id`, viewer, sql`c.user_id`)}
          ${after}
        ORDER BY pc.created_at, pc.id
        LIMIT ${limit + 1}`)) as unknown as CommentRow[];
      const page = rows.slice(0, limit);
      const last = page[page.length - 1];
      return {
        items: page.map((r) => toComment(r, viewer)),
        nextCursor: rows.length > limit && last ? encodeCommentCursor({ us: last.created_us, id: last.id }) : null,
      };
    },
    { isolationLevel: 'repeatable read', accessMode: 'read only' },
  );
}

export type AddCommentResult = Denied | { kind: 'created' | 'existing'; comment: PostCommentOut };

/**
 * `body` ya normalizado (`normalizeCommentBody`). `INSERT … ON CONFLICT ON CONSTRAINT
 * post_comments_client_key DO NOTHING` y lectura por (post_id, user_id, client_id): si dos altas con la misma
 * clave llegan a la vez, la segunda espera a que la primera confirme y lee su fila (READ COMMITTED: cada
 * sentencia ve lo confirmado). Si esa fila desaparece entre las dos sentencias (la borró su autor), se
 * vuelve a intentar el alta (hasta tres veces). Una retirada entre el acceso y el INSERT → 404 uniforme
 * (T027, `unlessPostGone`).
 */
export async function addComment(db: Db, viewer: string, postId: string, clientId: string, body: string): Promise<AddCommentResult> {
  return unlessPostGone(() => db.transaction(async (tx): Promise<AddCommentResult> => {
    const a = await access(tx, viewer, postId);
    if ('denied' in a) return a;
    for (let attempt = 0; attempt < 3; attempt++) {
      const inserted = (await tx.execute(sql`
        INSERT INTO post_comments (post_id, user_id, client_id, body)
        VALUES (${postId}::uuid, ${viewer}::uuid, ${clientId}::uuid, ${body})
        ON CONFLICT ON CONSTRAINT post_comments_client_key DO NOTHING
        RETURNING id`)) as unknown as Array<{ id: string }>;
      const [row] = (await tx.execute(sql`
        SELECT ${commentColumns}
        FROM post_comments pc
        JOIN users u ON u.id = pc.user_id
        JOIN task_completions c ON c.post_id = pc.post_id
        WHERE pc.post_id = ${postId}::uuid AND pc.user_id = ${viewer}::uuid AND pc.client_id = ${clientId}::uuid`)) as unknown as CommentRow[];
      if (row) return { kind: inserted.length > 0 ? ('created' as const) : ('existing' as const), comment: toComment(row, viewer) };
    }
    throw new Error('addComment: la fila del comentario desaparece una y otra vez');
  }));
}

/** 204 siempre que haya acceso; borra solo si soy el autor del comentario o el dueño de la publicación. */
export async function deleteComment(db: Db, viewer: string, postId: string, commentId: string): Promise<Denied | { ok: true }> {
  return db.transaction(async (tx) => {
    const a = await access(tx, viewer, postId);
    if ('denied' in a) return a;
    if (UUID.test(commentId)) {
      await tx.execute(sql`
        DELETE FROM post_comments
        WHERE id = ${commentId}::uuid AND post_id = ${postId}::uuid
          AND (user_id = ${viewer}::uuid OR ${a.author}::uuid = ${viewer}::uuid)`);
    }
    return { ok: true as const };
  });
}
