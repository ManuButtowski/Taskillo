// Cerrojo de sincronización por usuario (research R2, data-model.md "Migración 0002").
// Toda transacción que escribe filas sincronizables lo toma ANTES de leer o escribir ninguna
// fila: así las escrituras de un usuario se serializan y el orden de server_seq es el de
// confirmación. Es un cerrojo de transacción (pg_advisory_xact_lock): se suelta solo en el
// COMMIT o el ROLLBACK, y funciona con el pooler de Neon.
import { sql, type SQL } from 'drizzle-orm';

/** Lo mínimo que necesita el helper: una transacción de Drizzle. */
export interface SqlExecutor {
  execute(query: SQL): PromiseLike<unknown>;
}

/** Toma el cerrojo de sincronización del usuario hasta el final de la transacción en curso. */
export async function lockUserSync(tx: SqlExecutor, userId: string): Promise<void> {
  await tx.execute(sql`SELECT sync_lock_user(${userId}::uuid)`);
}
