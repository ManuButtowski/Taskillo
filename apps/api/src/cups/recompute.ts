// Reparto de copas de un día (spec 007, research R1). La regla vive en una sola función SQL de la
// migración 0006, `cups_recompute_day`: los `cap` primeros completados vivos del usuario en `day`
// por (completed_at, id) valen 1 y el resto 0. Solo escribe las filas cuyo valor cambia; cada una
// pasa por sync_touch() (nueva version y server_seq) y llega a los demás dispositivos por el pull.
//
// Se llama dentro de la transacción del push, con el cerrojo del usuario ya tomado: así dos
// dispositivos que completan a la vez nunca pasan del tope. Privacidad (principio II): `userId`
// sale siempre del token y la función solo toca filas de ese usuario.
import { sql } from 'drizzle-orm';
import type { SqlExecutor } from '../sync/lock.js';

/** Tope por defecto (`DAILY_CUP_CAP`). */
export const DEFAULT_DAILY_CUP_CAP = 20;

/** Recalcula las copas del día de copas `day` (`YYYY-MM-DD`) del usuario. */
export async function recomputeCupDay(tx: SqlExecutor, userId: string, day: string, cap: number): Promise<void> {
  await tx.execute(sql`SELECT cups_recompute_day(${userId}::uuid, ${day}::date, ${cap}::int)`);
}
