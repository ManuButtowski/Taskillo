// Recolección de fotos (spec 009, research R5; SC-007; data-model.md "Recolección"). Por construcción: un
// objeto es basura cuando NINGÚN completado lo referencia y además fue enlazado alguna vez, falló su
// subida o tiene más de 1 hora (subida a medias). Da igual por qué quedó sin referencia (retirar,
// desmarcar, sustituir, quitar, borrar la tarea, la purga de 90 días o borrar la cuenta en cascada): no
// hay que acordarse de borrar la foto en cada camino.
//
// Por lotes de 100 con `FOR UPDATE SKIP LOCKED` (dos pasadas a la vez no se pisan): primero se borra del
// almacenamiento (idempotente) y después el registro, que la FK RESTRICT protege si alguien lo enlazó. Si
// el almacenamiento falla, el registro se queda y lo reintenta la pasada siguiente. El log lleva
// recuentos, nunca claves. Cada pasada termina purgando las filas de photo_uploads (la cuota, T025) de
// más de 24 h; el criterio de basura de photo_objects no depende de ellas.
//
// `PhotoCollector`: una pasada inmediata (sin esperar a la respuesta) tras cada cambio que puede dejar
// fotos sin referencia, agrupando las peticiones seguidas, y un barrido cada 10 minutos dentro del proceso
// de la API (como la purga diaria de sync/maintenance.ts: sin cron ni servicio aparte).
import { sql } from 'drizzle-orm';
import type { Database } from '../db/client.js';
import type { Logger } from '../lib/logger.js';
import type { PhotoStorage } from './storage.js';

export const PHOTO_GC_BATCH_SIZE = 100;
export const PHOTO_GC_INTERVAL_MS = 10 * 60 * 1000;

export interface PhotoGcResult {
  deleted: number;
  failed: number;
}

type Db = Database['db'];

/** Un lote: borra lo que puede y devuelve cuántos encontró, borró y fallaron. */
async function collectBatch(db: Db, storage: PhotoStorage, batchSize: number): Promise<PhotoGcResult & { found: number }> {
  return db.transaction(async (tx) => {
    const rows = (await tx.execute(sql`
      SELECT o.key FROM photo_objects o
      WHERE NOT EXISTS (SELECT 1 FROM task_completions c WHERE c.photo_key = o.key)
        AND (o.linked_at IS NOT NULL OR o.upload_failed OR o.created_at < now() - interval '1 hour')
      ORDER BY o.created_at
      LIMIT ${batchSize}
      FOR UPDATE OF o SKIP LOCKED`)) as unknown as Array<{ key: string }>;
    let deleted = 0;
    let failed = 0;
    for (const { key } of rows) {
      try {
        await storage.delete(key);
      } catch {
        failed++;
        continue;
      }
      await tx.execute(sql`
        DELETE FROM photo_objects o WHERE o.key = ${key}
          AND NOT EXISTS (SELECT 1 FROM task_completions c WHERE c.photo_key = o.key)`);
      deleted++;
    }
    return { found: rows.length, deleted, failed };
  });
}

/** Una pasada completa: lotes hasta que no queda basura que se pueda borrar. */
export async function collectPhotos(
  db: Db,
  storage: PhotoStorage,
  logger?: Logger,
  options: { batchSize?: number } = {},
): Promise<PhotoGcResult> {
  const batchSize = options.batchSize ?? PHOTO_GC_BATCH_SIZE;
  const total: PhotoGcResult = { deleted: 0, failed: 0 };
  for (;;) {
    const r = await collectBatch(db, storage, batchSize);
    total.deleted += r.deleted;
    total.failed += r.failed;
    // Un lote incompleto era el último; uno sin ningún borrado no avanza (el almacenamiento falla).
    if (r.found < batchSize || r.deleted === 0) break;
  }
  // Purga de la cuota (T025): una subida de más de 24 h ya no cuenta, así que sobra y no necesita cerrojo.
  await db.execute(sql`DELETE FROM photo_uploads WHERE created_at < now() - interval '24 hours'`);
  if (total.deleted > 0 || total.failed > 0) logger?.info('photo_gc', { ...total });
  return total;
}

/**
 * Pasadas de la recolección dentro del proceso. `trigger()` lanza una sin esperar; si ya hay una en
 * marcha, deja otra pendiente (varias peticiones seguidas → como mucho una más). Un fallo se registra
 * (solo el nombre del error) y no rompe nada.
 */
export class PhotoCollector {
  private running: Promise<void> | null = null;
  private pending = false;
  /** Pasadas hechas (para los tests). */
  runs = 0;

  constructor(
    private readonly db: Db,
    private readonly storage: PhotoStorage,
    private readonly logger: Logger,
  ) {}

  trigger(): void {
    if (this.running) {
      this.pending = true;
      return;
    }
    this.running = this.loop().finally(() => {
      this.running = null;
    });
  }

  private async loop(): Promise<void> {
    do {
      this.pending = false;
      this.runs++;
      try {
        await collectPhotos(this.db, this.storage, this.logger);
      } catch (err) {
        this.logger.error('photo_gc_failed', { error: err instanceof Error ? err.name : 'unknown' });
      }
    } while (this.pending);
  }

  /** Espera a que no haya ninguna pasada en marcha (tests y cierre ordenado). */
  async idle(): Promise<void> {
    while (this.running) await this.running;
  }

  /** Barrido cada 10 minutos; el temporizador no impide cerrar el proceso. Devuelve cómo pararlo. */
  schedule(intervalMs = PHOTO_GC_INTERVAL_MS): () => void {
    const every = setInterval(() => this.trigger(), intervalMs);
    every.unref();
    return () => clearInterval(every);
  }
}
