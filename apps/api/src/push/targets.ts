// A quién se avisa tras un cambio (spec 006, research R11, data-model.md "Consulta de destinos").
// Principio II: siempre con el user_id del token; de otro usuario no sale nada.
import { and, eq, gt, isNotNull, isNull, ne, sql } from 'drizzle-orm';
import type { Database } from '../db/client.js';
import { devices, sessions } from '../db/schema.js';

type Db = Database['db'];

export interface PushTarget {
  deviceId: string;
  token: string;
}

/**
 * Dispositivos del usuario con token FCM y una sesión viva (no rotada, no revocada, sin caducar),
 * menos el de la familia emisora. Cerrar sesión borra el dispositivo; cerrar todas, cambiar o
 * recuperar la contraseña y la caducidad dejan la fila pero sin sesión viva.
 */
export async function selectPushTargets(db: Db, userId: string, emitterFamilyId: string): Promise<PushTarget[]> {
  const rows = await db
    .selectDistinct({ deviceId: devices.id, token: devices.fcmToken })
    .from(devices)
    .innerJoin(sessions, and(eq(sessions.deviceId, devices.id), eq(sessions.userId, devices.userId)))
    .where(
      and(
        eq(devices.userId, userId),
        isNotNull(devices.fcmToken),
        isNull(sessions.rotatedAt),
        isNull(sessions.revokedAt),
        gt(sessions.expiresAt, sql`now()`),
        ne(sessions.familyId, emitterFamilyId),
      ),
    );
  return rows.flatMap((r) => (r.token === null ? [] : [{ deviceId: r.deviceId, token: r.token }]));
}

/** FCM dice que el token ya no vale: se olvida, pero solo si el dispositivo no ha registrado otro. */
export async function clearInvalidToken(db: Db, userId: string, deviceId: string, token: string): Promise<void> {
  await db
    .update(devices)
    .set({ fcmToken: null })
    .where(and(eq(devices.id, deviceId), eq(devices.userId, userId), eq(devices.fcmToken, token)));
}

/** Lo que el notificador necesita de la base (los tests de agrupación lo sustituyen). */
export interface PushTargetStore {
  select(userId: string, emitterFamilyId: string): Promise<PushTarget[]>;
  clearInvalid(userId: string, deviceId: string, token: string): Promise<void>;
}

export function dbTargetStore(db: Db): PushTargetStore {
  return {
    select: (userId, emitterFamilyId) => selectPushTargets(db, userId, emitterFamilyId),
    clearInvalid: (userId, deviceId, token) => clearInvalidToken(db, userId, deviceId, token),
  };
}
