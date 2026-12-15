// Servicio push (research R5 y R6, contracts/api.md "POST /sync/push").
//
// Una sola transacción por petición: primero el cerrojo del usuario (antes de leer nada) y
// después cada cambio, en orden, dentro de su propio SAVEPOINT. Un cambio que falla deshace solo
// su SAVEPOINT y da `rejected`; el resto del lote se aplica. Genérico sobre el registro de
// entidades: la 003 solo añade la llamada a sus ganchos (normalize, validate con id, onDeleted) y la
// 007, afterWrite (reparto de copas del día del completado, con el tope del contexto).
//
// Privacidad (principio II): el `user_id` sale siempre del token; toda lectura filtra por él y
// un id ajeno se detecta con `INSERT ... ON CONFLICT (id) DO NOTHING RETURNING` vacío, sin leer
// la fila de la otra cuenta. Ninguna respuesta lleva datos de una fila que no sea del usuario.
import { and, eq, sql } from 'drizzle-orm';
import type { AnyPgColumn } from 'drizzle-orm/pg-core';
import type { Database } from '../db/client.js';
import { syncChanges } from '../db/schema.js';
import { DEFAULT_DAILY_CUP_CAP } from '../cups/recompute.js';
import { getSyncEntity, type PushContext, type SyncEntityDef } from './entities.js';
import { lockUserSync } from './lock.js';
import { DEFAULT_PUSH_TIMEOUTS, type PushTimeouts } from './push-gate.js';
import type { PushResultValue, PushStatusName, SyncOpName } from './schemas.js';

/**
 * Cambio tal como llega al servicio. El campo de la entidad (`taskGroup`...) viaja sin validar:
 * el servicio lo valida con el `inputSchema` del registro para que una fila inválida dé
 * `rejected` en su resultado y no tumbe el lote.
 */
export interface PushChangeInput {
  changeId: string;
  entity: string;
  op: SyncOpName;
  id: string;
  baseVersion: number | null;
  [entityField: string]: unknown;
}

type Db = Database['db'];
type Tx = Parameters<Parameters<Db['transaction']>[0]>[0];

/** Columnas comunes a toda tabla sincronizable (data-model.md, "Cómo añadir una tabla"). */
interface SyncColumns {
  id: AnyPgColumn;
  userId: AnyPgColumn;
}

type DbRow = Record<string, unknown> & { deletedAt: Date | null; version: number };

interface Outcome {
  status: PushStatusName;
  /** Fila final del usuario (`null` = no existe en el servidor; `undefined` = no se incluye). */
  row?: DbRow | null;
  error?: { code: string; message: string };
}

const VALIDATION = 'validation_error';
const ID_CONFLICT = 'id_conflict';

const rejected = (code: string, message: string, row?: DbRow | null): Outcome => ({
  status: 'rejected',
  row,
  error: { code, message },
});

/** Errores de datos (clase 22) y de integridad (clase 23): la BD rechaza la fila. */
function isDataRejection(err: unknown): boolean {
  for (let e: unknown = err; e; e = (e as { cause?: unknown }).cause) {
    const code = (e as { code?: unknown }).code;
    if (typeof code === 'string' && /^2[23]/.test(code)) return true;
  }
  return false;
}

async function ownRow(tx: Tx, def: SyncEntityDef, userId: string, id: string): Promise<DbRow | null> {
  const t = def.table as unknown as SyncColumns;
  const rows = await tx
    .select()
    .from(def.table)
    .where(and(eq(t.id, id), eq(t.userId, userId)));
  return (rows[0] as DbRow | undefined) ?? null;
}

async function applyUpsert(
  tx: Tx,
  def: SyncEntityDef,
  userId: string,
  change: PushChangeInput,
  current: DbRow | null,
): Promise<Outcome> {
  const parsed = def.inputSchema.safeParse(change[def.pushField]);
  if (!parsed.success) return rejected(VALIDATION, 'datos de la fila no válidos', current);
  // Orden de los ganchos (research R2): parse → normalize → validate → sameContent → escribir.
  const input = def.normalize ? await def.normalize(tx, userId, change.id, parsed.data) : parsed.data;
  if (def.validate) {
    const problem = await def.validate(tx, userId, change.id, input);
    if (problem) return rejected(problem.code, problem.message, current);
  }
  const t = def.table as unknown as SyncColumns;

  if (current) {
    if (current.deletedAt !== null && def.policy === 'tombstone') return { status: 'gone', row: current };
    if (current.deletedAt === null && def.sameContent(current, input)) return { status: 'unchanged', row: current };
    const set: Record<string, unknown> = { ...def.toValues(input) };
    if (current.deletedAt !== null) set.deletedAt = null; // política `revive` (003)
    const [row] = await tx
      .update(def.table)
      .set(set)
      .where(and(eq(t.id, change.id), eq(t.userId, userId)))
      .returning();
    const status = change.baseVersion === current.version && current.deletedAt === null ? 'applied' : 'conflict';
    return { status, row: row as DbRow };
  }

  // No hay fila del usuario: si el cliente ya la conocía (baseVersion), se purgó.
  if (change.baseVersion !== null) return { status: 'gone', row: null };
  const inserted = await tx
    .insert(def.table)
    .values({ ...def.toValues(input), id: change.id, userId })
    .onConflictDoNothing({ target: t.id })
    .returning();
  if (inserted.length === 0) return rejected(ID_CONFLICT, 'el id pertenece a otra cuenta', null);
  return { status: 'applied', row: inserted[0] as DbRow };
}

async function applyDelete(
  tx: Tx,
  def: SyncEntityDef,
  userId: string,
  change: PushChangeInput,
  current: DbRow | null,
): Promise<Outcome> {
  if (!current || current.deletedAt !== null) return { status: 'unchanged', row: current };
  const t = def.table as unknown as SyncColumns;
  // deleted_at con el reloj del servidor: la purga de 90 días no depende del cliente.
  const [row] = await tx
    .update(def.table)
    .set({ deletedAt: sql`now()` })
    .where(and(eq(t.id, change.id), eq(t.userId, userId)))
    .returning();
  // Cascadas lógicas de la entidad en el mismo SAVEPOINT; el resultado solo lleva la fila principal.
  if (def.onDeleted) await def.onDeleted(tx, userId, change.id);
  return { status: 'applied', row: row as DbRow };
}

/** Contexto por defecto: el tope de `DAILY_CUP_CAP` por defecto (los tests y openapi.ts). */
export const DEFAULT_PUSH_CONTEXT: PushContext = { dailyCupCap: DEFAULT_DAILY_CUP_CAP };

/** Aplica un cambio dentro de su SAVEPOINT. Lo que no sea `rejected` queda en `sync_changes`. */
async function applyChange(tx: Tx, userId: string, change: PushChangeInput, ctx: PushContext): Promise<Outcome> {
  const def = getSyncEntity(change.entity);

  // Idempotencia (R6): el changeId ya visto solo es `duplicate` si es del mismo usuario,
  // la misma entidad y la misma fila. Si no, se rechaza sin decir nada más.
  const [seen] = await tx
    .select({ userId: syncChanges.userId, entity: syncChanges.entity, rowId: syncChanges.rowId })
    .from(syncChanges)
    .where(eq(syncChanges.changeId, change.changeId));
  if (seen) {
    if (!def || seen.userId !== userId || seen.entity !== def.name || seen.rowId !== change.id) {
      return rejected(ID_CONFLICT, 'changeId ya usado en otro cambio', def ? null : undefined);
    }
    return { status: 'duplicate', row: await ownRow(tx, def, userId, change.id) };
  }
  if (!def) return rejected(VALIDATION, 'entidad desconocida');

  const current = await ownRow(tx, def, userId, change.id);
  try {
    const outcome = await tx.transaction(async (sp) => {
      const result =
        change.op === 'upsert'
          ? await applyUpsert(sp, def, userId, change, current)
          : await applyDelete(sp, def, userId, change, current);
      // Solo `applied` y `conflict` escriben la fila: `unchanged`, `duplicate`, `gone` y
      // `rejected` no llaman a afterWrite (spec 007: no recalculan las copas del día). La fila del
      // resultado se relee, porque afterWrite puede haberla cambiado (su copa).
      if ((result.status === 'applied' || result.status === 'conflict') && def.afterWrite) {
        await def.afterWrite(sp, userId, change.id, ctx);
        result.row = await ownRow(sp, def, userId, change.id);
      }
      if (result.status !== 'rejected') {
        await sp.insert(syncChanges).values({ changeId: change.changeId, userId, entity: def.name, rowId: change.id });
      }
      return result;
    });
    return outcome;
  } catch (err) {
    if (!isDataRejection(err)) throw err;
    // El SAVEPOINT ya se ha deshecho: la fila sigue como estaba.
    return rejected(VALIDATION, 'la base de datos rechazó la fila', current);
  }
}

function toResult(change: PushChangeInput, outcome: Outcome): PushResultValue {
  const result: PushResultValue & Record<string, unknown> = { changeId: change.changeId, status: outcome.status };
  const def = getSyncEntity(change.entity);
  if (def && outcome.row !== undefined) result[def.pushField] = outcome.row ? def.toRow(outcome.row) : null;
  if (outcome.error) result.error = outcome.error;
  return result;
}

/**
 * Aplica los cambios de `userId` (del token) en orden y devuelve un resultado por cambio, en el
 * mismo orden. Solo lanza ante fallos que no son del contenido (conexión, etc.): entonces no
 * se confirma nada y el cliente reintenta.
 */
export async function pushChanges(
  db: Db,
  userId: string,
  changes: readonly PushChangeInput[],
  timeouts: PushTimeouts = DEFAULT_PUSH_TIMEOUTS,
  ctx: PushContext = DEFAULT_PUSH_CONTEXT,
): Promise<PushResultValue[]> {
  return db.transaction(async (tx) => {
    // Límites de espera solo de esta transacción: si otra conexión retiene el cerrojo o una consulta
    // se eterniza, el push falla limpio (55P03 / 57014) y devuelve la conexión al pool.
    await tx.execute(sql`SELECT set_config('lock_timeout', ${String(timeouts.lockTimeoutMs)}, true),
      set_config('statement_timeout', ${String(timeouts.statementTimeoutMs)}, true)`);
    await lockUserSync(tx, userId);
    const results: PushResultValue[] = [];
    for (const change of changes) results.push(toResult(change, await applyChange(tx, userId, change, ctx)));
    return results;
  });
}
