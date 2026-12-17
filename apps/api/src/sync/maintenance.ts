// Mantenimiento diario de la sincronización (research R8, data-model.md "Mantenimiento diario").
// Purga los borrados de más de 90 días (con marca por usuario), caduca la idempotencia de
// `sync_changes` y elimina dispositivos sin token vivo (deuda 6 de la 001). Recorre el registro
// de entidades (con el `purgeGuard` de cada una, spec 007) y, desde la spec 008, borra las
// invitaciones caducadas, usadas o revocadas hace más de 30 días. Solo se registran recuentos.
import { getTableName, sql, type SQL } from 'drizzle-orm';
import type { Database } from '../db/client.js';
import type { Logger } from '../lib/logger.js';
import { SYNC_ENTITY_REGISTRY } from './entities.js';

export const DEFAULT_PURGE_BATCH_SIZE = 1000;

export interface MaintenanceOptions {
  /** Filas por lote y transacción (configurable para los tests). */
  batchSize?: number;
  logger?: Logger;
}

export interface MaintenanceResult {
  /** Filas borradas definitivamente, por entidad. */
  purged: Record<string, number>;
  syncChanges: number;
  devices: number;
  /** Sesiones rotadas de más de 24 h borradas. */
  sessions: number;
  /** Invitaciones caducadas, usadas o revocadas hace más de 30 días (spec 008). */
  invites: number;
}

/** Borra un lote de sesiones rotadas hace más de 24 h (la vigente de cada familia no está rotada). */
async function purgeRotatedSessionsBatch(db: Database['db'], batchSize: number): Promise<number> {
  return db.transaction(async (tx) => {
    const rows = await tx.execute(sql`
      WITH d AS (
        DELETE FROM sessions
        WHERE id IN (SELECT id FROM sessions
                     WHERE rotated_at IS NOT NULL AND rotated_at < now() - interval '24 hours'
                     ORDER BY rotated_at LIMIT ${batchSize})
        RETURNING 1)
      SELECT count(*)::int AS n FROM d`);
    return Number((rows as unknown as { n: number }[])[0]?.n ?? 0);
  });
}

/**
 * Purga un lote de la tabla de la entidad; devuelve cuántas filas ha borrado. `guard` es el
 * `purgeGuard` de la entidad, si lo tiene (spec 007: una tarea con completados no se purga).
 */
async function purgeBatch(db: Database['db'], table: string, batchSize: number, guard?: SQL): Promise<number> {
  return db.transaction(async (tx) => {
    const t = sql.identifier(table);
    const extra = guard ? sql` AND (${guard})` : sql``;
    const rows = await tx.execute(sql`
      WITH purged AS (
        DELETE FROM ${t}
        WHERE id IN (SELECT id FROM ${t}
                     WHERE deleted_at < now() - interval '90 days'${extra}
                     ORDER BY deleted_at LIMIT ${batchSize})
        RETURNING user_id, server_seq
      ), marks AS (
        INSERT INTO sync_purge_marks (user_id, purged_seq)
        SELECT user_id, max(server_seq) FROM purged GROUP BY user_id
        ON CONFLICT (user_id) DO UPDATE
          SET purged_seq = GREATEST(sync_purge_marks.purged_seq, EXCLUDED.purged_seq),
              purged_at  = now()
        RETURNING 1
      )
      SELECT (SELECT count(*) FROM purged)::int AS n, (SELECT count(*) FROM marks)::int AS m`);
    return Number((rows as unknown as { n: number }[])[0]?.n ?? 0);
  });
}

export async function runSyncMaintenance(
  db: Database['db'],
  options: MaintenanceOptions = {},
): Promise<MaintenanceResult> {
  const batchSize = options.batchSize ?? DEFAULT_PURGE_BATCH_SIZE;
  if (!Number.isInteger(batchSize) || batchSize <= 0) {
    throw new RangeError('batchSize debe ser un entero positivo');
  }
  const purged: Record<string, number> = {};

  for (const entity of SYNC_ENTITY_REGISTRY) {
    const table = getTableName(entity.table);
    let total = 0;
    for (;;) {
      const n = await purgeBatch(db, table, batchSize, entity.purgeGuard);
      total += n;
      if (n < batchSize) break;
    }
    purged[entity.name] = total;
  }

  let rotatedSessions = 0;
  for (;;) {
    const n = await purgeRotatedSessionsBatch(db, batchSize);
    rotatedSessions += n;
    if (n < batchSize) break;
  }

  const changes = await db.execute(sql`
    WITH d AS (DELETE FROM sync_changes WHERE received_at < now() - interval '90 days' RETURNING 1)
    SELECT count(*)::int AS n FROM d`);
  // Sus sesiones (todas muertas) caen en cascada con el dispositivo.
  const devs = await db.execute(sql`
    WITH d AS (
      DELETE FROM devices dv
      WHERE dv.created_at < now() - interval '1 day'
        AND NOT EXISTS (
          SELECT 1 FROM sessions s
          WHERE s.device_id = dv.id AND s.rotated_at IS NULL
            AND s.revoked_at IS NULL AND s.expires_at > now())
      RETURNING 1)
    SELECT count(*)::int AS n FROM d`);

  // Spec 008 (research R7): invitaciones caducadas, usadas o revocadas hace más de 30 días.
  const invites = await db.execute(sql`
    WITH d AS (
      DELETE FROM friend_invites
      WHERE expires_at < now() - interval '30 days'
         OR revoked_at < now() - interval '30 days'
         OR used_at < now() - interval '30 days'
      RETURNING 1)
    SELECT count(*)::int AS n FROM d`);

  const result: MaintenanceResult = {
    purged,
    syncChanges: Number((changes as unknown as { n: number }[])[0]?.n ?? 0),
    devices: Number((devs as unknown as { n: number }[])[0]?.n ?? 0),
    sessions: rotatedSessions,
    invites: Number((invites as unknown as { n: number }[])[0]?.n ?? 0),
  };
  options.logger?.info('sync_maintenance', { ...result });
  return result;
}

export const MAINTENANCE_FIRST_RUN_MS = 5 * 60 * 1000;
export const MAINTENANCE_INTERVAL_MS = 24 * 60 * 60 * 1000;

/** Primera pasada a los 5 min y luego cada 24 h. Los timers no impiden cerrar el proceso. */
export function scheduleSyncMaintenance(db: Database['db'], logger: Logger): () => void {
  const run = () => {
    runSyncMaintenance(db, { logger }).catch((err: unknown) => {
      // Solo el nombre del error: nada de filas ni de URLs de conexión.
      logger.error('sync_maintenance_failed', { error: err instanceof Error ? err.name : 'unknown' });
    });
  };
  const first = setTimeout(run, MAINTENANCE_FIRST_RUN_MS);
  const every = setInterval(run, MAINTENANCE_INTERVAL_MS);
  first.unref();
  every.unref();
  return () => {
    clearTimeout(first);
    clearInterval(every);
  };
}
