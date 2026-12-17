// Mi completado: publicar, retirar, comentario y quitar la foto (spec 009, contracts/api.md §2; research
// R2). Después del alta, la parte social se cambia con red por estas operaciones, nunca por el push (un
// dispositivo atrasado no puede volver a publicar algo retirado: guardia de la T003).
//
// Cada operación toma el cerrojo de sincronización del usuario y escribe con UPDATE sobre
// task_completions: sync_touch() pone nueva version y server_seq, y el disparador social borra me gusta,
// comentarios y ocultaciones cuando cambia el post_id. Solo el completado del usuario y vivo; si no,
// `not_found` (la ruta responde el 404 uniforme). Sin cambios, devuelve la fila tal cual.
import { and, eq, isNull, sql } from 'drizzle-orm';
import type { PgUpdateSetSource } from 'drizzle-orm/pg-core';
import type { Database } from '../db/client.js';
import { taskCompletions } from '../db/schema.js';
import { lockUserSync } from '../sync/lock.js';
import { canPublish } from './publish-rule.js';

type Db = Database['db'];
type Tx = Parameters<Parameters<Db['transaction']>[0]>[0];
export type CompletionDbRow = typeof taskCompletions.$inferSelect;

export type CompletionResult =
  | { kind: 'ok'; row: CompletionDbRow; changed: boolean }
  | { kind: 'not_found' }
  | { kind: 'group_not_visible' };

const NOT_FOUND = { kind: 'not_found' } as const;

function mine(userId: string, completionId: string) {
  return and(eq(taskCompletions.id, completionId), eq(taskCompletions.userId, userId), isNull(taskCompletions.deletedAt));
}

/** Bajo el cerrojo de sincronización: lee mi completado vivo (o `null`) y aplica `change`. */
async function withMyCompletion(
  db: Db,
  userId: string,
  completionId: string,
  change: (tx: Tx, row: CompletionDbRow) => Promise<CompletionResult>,
): Promise<CompletionResult> {
  return db.transaction(async (tx) => {
    await lockUserSync(tx, userId);
    const [row] = await tx.select().from(taskCompletions).where(mine(userId, completionId));
    if (!row) return NOT_FOUND;
    return change(tx, row);
  });
}

async function update(tx: Tx, userId: string, completionId: string, set: PgUpdateSetSource<typeof taskCompletions>): Promise<CompletionResult> {
  const [row] = await tx.update(taskCompletions).set(set).where(mine(userId, completionId)).returning();
  return row ? { kind: 'ok', row, changed: true } : NOT_FOUND;
}

/** Publica con la regla de publicar de ahora; ya publicado → sin cambios (mismo postId). */
export function publishCompletion(db: Db, userId: string, completionId: string): Promise<CompletionResult> {
  return withMyCompletion(db, userId, completionId, async (tx, row) => {
    if (row.postId !== null) return { kind: 'ok', row, changed: false };
    const facts = await tx.execute<{ task_alive: boolean; group_exists: boolean; group_alive: boolean; group_visible: boolean }>(sql`
      SELECT (t.id IS NOT NULL AND t.deleted_at IS NULL) AS task_alive,
             (g.id IS NOT NULL) AS group_exists,
             (g.id IS NOT NULL AND g.deleted_at IS NULL) AS group_alive,
             COALESCE(g.is_visible_to_friends, false) AS group_visible
      FROM (SELECT 1) one
      LEFT JOIN tasks t ON t.id = ${row.taskId} AND t.user_id = ${userId}
      LEFT JOIN task_groups g ON g.id = t.group_id AND g.user_id = ${userId}`);
    const f = (facts as unknown as Array<{ task_alive: boolean; group_exists: boolean; group_alive: boolean; group_visible: boolean }>)[0]!;
    const allowed = canPublish({ taskAlive: f.task_alive, group: f.group_exists ? { alive: f.group_alive, visible: f.group_visible } : null });
    if (!allowed) return { kind: 'group_not_visible' };
    return update(tx, userId, completionId, {
      publishedAt: sql`date_trunc('milliseconds', now())`,
      postId: sql`gen_random_uuid()`,
    });
  });
}

/**
 * Retira: sin publicación y sin foto (decisión de Manuel: retirar también quita la foto; la recolección
 * la borra del almacenamiento). El comentario se queda. No publicado → sin cambios.
 */
export function retireCompletion(db: Db, userId: string, completionId: string): Promise<CompletionResult> {
  return withMyCompletion(db, userId, completionId, async (tx, row) => {
    if (row.postId === null) return { kind: 'ok', row, changed: false };
    return update(tx, userId, completionId, { publishedAt: null, postId: null, photoKey: null });
  });
}

/** Comentario ya validado y recortado (`CompletionComment`); igual al actual → sin cambios. */
export function setCompletionComment(db: Db, userId: string, completionId: string, comment: string | null): Promise<CompletionResult> {
  return withMyCompletion(db, userId, completionId, async (tx, row) => {
    if (row.comment === comment) return { kind: 'ok', row, changed: false };
    return update(tx, userId, completionId, { comment });
  });
}

/** Quita la foto (la recolección la borra del almacenamiento). Sin foto → sin cambios. */
export function removeCompletionPhoto(db: Db, userId: string, completionId: string): Promise<CompletionResult> {
  return withMyCompletion(db, userId, completionId, async (tx, row) => {
    if (row.photoKey === null) return { kind: 'ok', row, changed: false };
    return update(tx, userId, completionId, { photoKey: null });
  });
}

/** Clave de la foto de mi completado vivo, o `null` (sin foto, de otra cuenta, desmarcado, inexistente). */
export async function myCompletionPhotoKey(db: Db, userId: string, completionId: string): Promise<string | null> {
  const [row] = await db.select({ photoKey: taskCompletions.photoKey }).from(taskCompletions).where(mine(userId, completionId));
  return row?.photoKey ?? null;
}

/** ¿Es un completado mío y vivo? (sin cerrojo; la subida lo vuelve a comprobar al enlazar). */
export async function isMyLiveCompletion(db: Db, userId: string, completionId: string): Promise<boolean> {
  const [row] = await db.select({ id: taskCompletions.id }).from(taskCompletions).where(mine(userId, completionId));
  return row !== undefined;
}
