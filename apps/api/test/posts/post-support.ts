// Datos de publicaciones por SQL para los tests del timeline, los me gusta y los comentarios (spec 009,
// bloque 3). Las publicaciones se crean como las deja la API al publicar: `published_at` truncado a
// milisegundos y un `post_id` aleatorio distinto del id del completado.
import { randomBytes, randomUUID } from 'node:crypto';
import type { Database } from '../../src/db/client.js';
import type { MemoryPhotoStorage } from '../../src/photos/memory-storage.js';
import type { TestApp } from '../support/app.js';
import { bearer } from '../support/http.js';
import { insertGroup, insertTask } from '../social/seed-friend.js';

type Sql = Database['client'];

export interface SeededPost {
  postId: string;
  completionId: string;
  taskId: string;
  groupId: string | null;
}

export interface PostOptions {
  /** Grupo existente; si no se da (y `group` no es null), se crea uno visible. */
  groupId?: string | null;
  group?: { name?: string; color?: string; visible?: boolean } | null;
  taskId?: string;
  title?: string;
  comment?: string | null;
  photoKey?: string | null;
  /** Instante de publicación (por defecto, ahora menos `ageMs`). */
  publishedAt?: Date;
  ageMs?: number;
  cupDate?: string;
}

let day = 0;

/** Una publicación viva de `authorId`. */
export async function insertPost(sql: Sql, authorId: string, o: PostOptions = {}): Promise<SeededPost> {
  let groupId = o.groupId;
  if (groupId === undefined) {
    groupId =
      o.group === null
        ? null
        : await insertGroup(sql, authorId, o.group?.name ?? 'Deporte', { color: o.group?.color ?? '#22C55E', visible: o.group?.visible ?? true });
  }
  const taskId = o.taskId ?? (await insertTask(sql, authorId, groupId, o.title ?? 'Correr'));
  const completionId = randomUUID();
  const postId = randomUUID();
  const occ = new Date(Date.UTC(2020, 0, 1) + ++day * 86_400_000).toISOString().slice(0, 10);
  const published = o.publishedAt ?? new Date(Date.now() - (o.ageMs ?? 0));
  const cup = o.cupDate ?? occ;
  await sql`INSERT INTO task_completions (id, task_id, user_id, occurrence_date, completed_at, cup_date, received_on,
                                          published_at, post_id, comment, photo_key)
            VALUES (${completionId}, ${taskId}, ${authorId}, ${occ}, ${published.toISOString()}, ${cup}, ${cup},
                    date_trunc('milliseconds', ${published.toISOString()}::timestamptz), ${postId}, ${o.comment ?? null}, ${o.photoKey ?? null})`;
  return { postId, completionId, taskId, groupId };
}

/** Una foto subida y enlazable de `ownerId` (en el almacenamiento en memoria y en photo_objects). */
export async function insertPhoto(sql: Sql, storage: MemoryPhotoStorage, ownerId: string): Promise<string> {
  const key = `p/${randomBytes(16).toString('base64url')}.webp`;
  await storage.put(key, new Uint8Array([0x52, 0x49, 0x46, 0x46, 1, 2, 3, 4]));
  await sql`INSERT INTO photo_objects (key, owner_id, byte_size, linked_at) VALUES (${key}, ${ownerId}, 8, now())`;
  return key;
}

export async function like(sql: Sql, postId: string, userId: string) {
  await sql`INSERT INTO post_likes (post_id, user_id) VALUES (${postId}, ${userId})`;
}

export async function commentOn(sql: Sql, postId: string, userId: string, body = '¡Bien!', createdAt?: Date) {
  const id = randomUUID();
  await sql`INSERT INTO post_comments (id, client_id, post_id, user_id, body, created_at)
            VALUES (${id}, ${randomUUID()}, ${postId}, ${userId}, ${body}, ${(createdAt ?? new Date()).toISOString()})`;
  return id;
}

export async function block(sql: Sql, blocker: string, blocked: string) {
  await sql`INSERT INTO user_blocks (blocker_id, blocked_id) VALUES (${blocker}, ${blocked})`;
}

export async function get(t: TestApp, accessToken: string, path: string) {
  const res = await t.app.request(`/api/v1${path}`, { headers: bearer(accessToken) });
  const text = await res.text();
  let json: unknown = null;
  try {
    json = JSON.parse(text);
  } catch {
    // sin cuerpo JSON
  }
  return { status: res.status, text, json: json as Record<string, unknown>, headers: res.headers };
}

export interface TimelineItem {
  postId: string;
  author: { userId: string; username: string; displayName: string };
  taskTitle: string;
  groupName: string | null;
  colorHex: string | null;
  completedAt: string;
  completedOn: string;
  publishedAt: string;
  comment: string | null;
  photo: { url: string; expiresAt: string } | null;
  likeCount: number;
  likedByMe: boolean;
  commentCount: number;
  isMine: boolean;
}

/** Todas las páginas del timeline de quien llama (falla si una página no es 200). */
export async function allPages(t: TestApp, accessToken: string, limit = 20, between?: (page: number) => Promise<void>) {
  const items: TimelineItem[] = [];
  let cursor: string | null = null;
  let page = 0;
  do {
    const q = `/timeline?limit=${limit}${cursor ? `&cursor=${cursor}` : ''}`;
    const r = await get(t, accessToken, q);
    if (r.status !== 200) throw new Error(`timeline ${r.status}: ${r.text}`);
    const body = r.json as unknown as { items: TimelineItem[]; nextCursor: string | null };
    items.push(...body.items);
    cursor = body.nextCursor;
    if (between && cursor) await between(++page);
  } while (cursor);
  return items;
}
