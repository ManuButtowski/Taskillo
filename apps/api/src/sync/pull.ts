// Servicio pull (research R7, data-model.md "Comprobación de resincronización en el pull").
//
// Una transacción REPEATABLE READ READ ONLY: una sola instantánea para la marca de purga y para
// todas las tablas del registro. No toma el cerrojo del usuario: como sus escrituras se
// serializan con él (research R2), cualquier instantánea contiene un prefijo del orden de
// confirmación, así que el cursor nunca salta una fila que aún no había confirmado. Y como la
// purga borra y sube la marca en la misma transacción, la instantánea ve o las filas o la marca.
//
// Genérico sobre el registro de entidades: la 003 no tiene que tocar este fichero.
// Privacidad (principio II): toda lectura filtra por el `user_id` del token.
import { and, asc, eq, gt, sql } from 'drizzle-orm';
import type { AnyPgColumn } from 'drizzle-orm/pg-core';
import type { Database } from '../db/client.js';
import { SYNC_ENTITY_REGISTRY, type SyncEntityDef } from './entities.js';
import type { PullResponseValue } from './schemas.js';

export const DEFAULT_PULL_LIMIT = 500;
export const MAX_PULL_LIMIT = 1000;
/** El cursor del dispositivo se reescribe si avanza o, como mucho, cada 5 minutos. */
const DEVICE_TOUCH_INTERVAL = sql`interval '5 minutes'`;

/** El cursor ya no sirve (purga posterior o base restaurada). La API responde 410. */
export class ResyncRequiredError extends Error {
  readonly code = 'resync_required';
  constructor() {
    super('El cursor ya no es válido: hay que descargar todo desde 0');
    this.name = 'ResyncRequiredError';
  }
}

export interface PullAuth {
  userId: string;
  /** Familia del token de acceso: identifica el dispositivo de la sesión. */
  familyId: string;
}

export interface PullOptions {
  /** Cursor del cliente (≥ 0; por defecto 0). */
  since?: number;
  /** Filas por página (1..1000; por defecto 500). */
  limit?: number;
}

type Db = Database['db'];
type Tx = Parameters<Parameters<Db['transaction']>[0]>[0];

interface SyncColumns {
  userId: AnyPgColumn;
  serverSeq: AnyPgColumn;
}

interface PageRow {
  def: SyncEntityDef;
  row: Record<string, unknown> & { serverSeq: number };
}

/** 410 si `since` es anterior a la marca de purga del usuario o posterior a todo lo emitido. */
async function assertCursorValid(tx: Tx, userId: string, since: number): Promise<void> {
  // Una sola sentencia y la primera de la transacción: fija la instantánea.
  const rows = await tx.execute(sql`
    SELECT (SELECT purged_seq FROM sync_purge_marks WHERE user_id = ${userId}) AS purged_seq,
           (SELECT CASE WHEN is_called THEN last_value ELSE last_value - 1 END FROM sync_seq) AS last_seq`);
  const [state] = rows as unknown as { purged_seq: string | null; last_seq: string }[];
  const purgedSeq = state?.purged_seq === null || state?.purged_seq === undefined ? 0 : Number(state.purged_seq);
  const lastSeq = Number(state?.last_seq ?? 0);
  if (since < purgedSeq || since > lastSeq) throw new ResyncRequiredError();
}

async function readPage(tx: Tx, userId: string, since: number, limit: number): Promise<PageRow[]> {
  const all: PageRow[] = [];
  for (const def of SYNC_ENTITY_REGISTRY) {
    const t = def.table as unknown as SyncColumns;
    // limit + 1 por entidad basta: las primeras limit + 1 de la mezcla están entre ellas.
    const rows = await tx
      .select()
      .from(def.table)
      .where(and(eq(t.userId, userId), gt(t.serverSeq, since)))
      .orderBy(asc(t.serverSeq))
      .limit(limit + 1);
    for (const row of rows) all.push({ def, row: row as PageRow['row'] });
  }
  return all.sort((a, b) => a.row.serverSeq - b.row.serverSeq);
}

/** Guarda el cursor del dispositivo de la sesión (buscado por la familia del token). */
async function touchDevice(db: Db, auth: PullAuth, cursor: number): Promise<void> {
  await db.execute(sql`
    UPDATE devices d SET last_sync_seq = ${cursor}, last_seen_at = now()
    FROM sessions s
    WHERE s.family_id = ${auth.familyId} AND s.user_id = ${auth.userId}
      AND d.id = s.device_id AND d.user_id = ${auth.userId}
      AND (d.last_sync_seq < ${cursor} OR d.last_seen_at < now() - ${DEVICE_TOUCH_INTERVAL})`);
}

/**
 * Página de cambios de `auth.userId` con `serverSeq > since`, de todas las entidades, en orden de
 * `serverSeq` y cortada a `limit`. Las borradas viajan completas. Lanza `ResyncRequiredError`
 * (410) si `since > 0` y el cursor ya no sirve. Los valores de `since` y `limit` los valida la
 * ruta; aquí un valor fuera de rango es un error de programación (`RangeError`).
 */
export async function pullChanges(db: Db, auth: PullAuth, options: PullOptions = {}): Promise<PullResponseValue> {
  const since = options.since ?? 0;
  const limit = options.limit ?? DEFAULT_PULL_LIMIT;
  if (!Number.isSafeInteger(since) || since < 0) throw new RangeError('since fuera de rango');
  if (!Number.isInteger(limit) || limit < 1 || limit > MAX_PULL_LIMIT) throw new RangeError('limit fuera de rango');

  const page = await db.transaction(
    async (tx) => {
      if (since > 0) await assertCursorValid(tx, auth.userId, since);
      return readPage(tx, auth.userId, since, limit);
    },
    { isolationLevel: 'repeatable read', accessMode: 'read only' },
  );

  const rows = page.slice(0, limit);
  const response: Record<string, unknown> = {
    cursor: rows.length > 0 ? rows[rows.length - 1]!.row.serverSeq : since,
    hasMore: page.length > limit,
  };
  for (const def of SYNC_ENTITY_REGISTRY) response[def.pullKey] = [];
  for (const { def, row } of rows) (response[def.pullKey] as unknown[]).push(def.toRow(row));

  // Fuera de la transacción de lectura: no afecta a la respuesta.
  await touchDevice(db, auth, response.cursor as number);
  return response as unknown as PullResponseValue;
}
