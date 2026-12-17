// Subir la foto de mi completado (spec 009, research R3 y R5; SC-006). En este orden:
//
// 1. Mi completado vivo (si no, `not_found`) y el almacenamiento configurado (si no, `unavailable`).
// 2. Validación estructural y saneado del WebP (`webp.ts`), ANTES de guardar nada: lo inválido no deja
//    rastro ni en el almacenamiento ni en photo_objects.
// 3. Cuota de 20 en 24 h y alta, en una transacción con el cerrojo de fotos del usuario
//    (`pg_advisory_xact_lock(2009, hashtext(user_id))`): dos subidas a la vez no pasan la cuota. La cuota
//    se cuenta en photo_uploads (T025, migración 0009), NO en photo_objects: la recolección borra las filas
//    de photo_objects y con ellas se podía subir y quitar sin límite. Se dan de alta las dos filas a la vez.
// 4. PUT al almacenamiento. Si falla, el registro de photo_objects queda `upload_failed` (la recolección
//    lo borra) y se responde `unavailable`; la fila de photo_uploads se queda: el PUT se intentó y
//    cuenta para la cuota.
// 5. Enlace en una transacción con el cerrojo de sincronización: el completado sigue siendo mío y vivo →
//    `photo_key` y `linked_at`. La foto anterior (al sustituir) queda sin referencia y la recolección la
//    borra. Si el completado desapareció entretanto, el objeto se marca `upload_failed` y se responde
//    `not_found` con `orphaned`: la ruta lanza la recolección inmediata, que lo borra ya.
import { and, eq, isNull, sql } from 'drizzle-orm';
import type { Database } from '../db/client.js';
import { photoObjects, photoUploads, taskCompletions } from '../db/schema.js';
import type { Logger } from '../lib/logger.js';
import { isMyLiveCompletion, type CompletionDbRow } from '../posts/publication.js';
import { lockUserSync } from '../sync/lock.js';
import { newPhotoKey } from './keys.js';
import type { PhotoStorage } from './storage.js';
import { validateAndSanitizeWebp } from './webp.js';

/** Fotos por usuario en 24 horas (FR-009, supuesto de la spec). */
export const PHOTO_DAILY_QUOTA = 20;
/** Número de clase del cerrojo de fotos (el segundo es hashtext(user_id)). */
const PHOTO_LOCK_CLASS = 2009;

export interface UploadDeps {
  db: Database['db'];
  storage: PhotoStorage | null;
  logger: Logger;
}

export type UploadResult =
  | { kind: 'ok'; row: CompletionDbRow }
  /** `orphaned`: el objeto ya se subió pero el completado desapareció antes de enlazarlo. */
  | { kind: 'not_found'; orphaned?: true }
  | { kind: 'invalid' }
  | { kind: 'too_large' }
  | { kind: 'quota'; retryAfterSeconds: number }
  | { kind: 'unavailable' };

export async function uploadPhoto(deps: UploadDeps, userId: string, completionId: string, body: Uint8Array): Promise<UploadResult> {
  const { db, storage, logger } = deps;
  if (!(await isMyLiveCompletion(db, userId, completionId))) return { kind: 'not_found' };
  if (!storage) return { kind: 'unavailable' };

  const checked = validateAndSanitizeWebp(body);
  if (!checked.ok) return { kind: checked.reason === 'too_large' ? 'too_large' : 'invalid' };
  const bytes = checked.bytes;
  const key = newPhotoKey();

  const reserved = await db.transaction(async (tx) => {
    await tx.execute(sql`SELECT pg_advisory_xact_lock(${PHOTO_LOCK_CLASS}, hashtext(${userId}))`);
    const [q] = (await tx.execute(sql`
      SELECT count(*)::int AS n,
             ceil(extract(epoch FROM (min(created_at) + interval '24 hours' - now())))::int AS retry
      FROM photo_uploads
      WHERE user_id = ${userId} AND created_at > now() - interval '24 hours'`)) as unknown as Array<{
      n: number;
      retry: number | null;
    }>;
    if (q!.n >= PHOTO_DAILY_QUOTA) return { ok: false as const, retryAfterSeconds: Math.max(1, q!.retry ?? 1) };
    await tx.insert(photoUploads).values({ userId });
    await tx.insert(photoObjects).values({ key, ownerId: userId, byteSize: bytes.length });
    return { ok: true as const };
  });
  if (!reserved.ok) return { kind: 'quota', retryAfterSeconds: reserved.retryAfterSeconds };

  try {
    await storage.put(key, bytes);
  } catch {
    // PhotoStorageError ya dejó su línea (sin URL ni firma); aquí solo se marca el registro.
    await db.update(photoObjects).set({ uploadFailed: true }).where(eq(photoObjects.key, key));
    logger.warn('photo_upload_failed', {});
    return { kind: 'unavailable' };
  }

  const linked = await db.transaction(async (tx) => {
    await lockUserSync(tx, userId);
    const [row] = await tx
      .update(taskCompletions)
      .set({ photoKey: key })
      .where(and(eq(taskCompletions.id, completionId), eq(taskCompletions.userId, userId), isNull(taskCompletions.deletedAt)))
      .returning();
    if (!row) {
      // El completado desapareció entre la comprobación y el enlace: el objeto no se enlazará nunca. Se
      // marca como fallido para que la recolección inmediata lo borre ya (sin esperar 1 hora).
      await tx.update(photoObjects).set({ uploadFailed: true }).where(eq(photoObjects.key, key));
      return null;
    }
    // Defensa (data-model.md): solo se enlaza una clave recién subida por esta petición.
    await tx
      .update(photoObjects)
      .set({ linkedAt: sql`now()` })
      .where(and(eq(photoObjects.key, key), sql`${photoObjects.createdAt} > now() - interval '10 minutes'`));
    return row;
  });
  return linked ? { kind: 'ok', row: linked } : { kind: 'not_found', orphaned: true };
}
