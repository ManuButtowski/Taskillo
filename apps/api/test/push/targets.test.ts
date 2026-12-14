// Destinos de los avisos (spec 006, research R11, data-model.md "Consulta de destinos"). Test-primero
// (principio VII, privacidad): solo dispositivos del mismo usuario con una sesión viva, nunca el
// emisor, y un token inválido se borra solo si sigue siendo ese.
import { v7 as uuidv7 } from 'uuid';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import {
  createSession,
  deleteDeviceByFamily,
  revokeAllSessions,
  rotateRefreshToken,
  type IssuedSession,
} from '../../src/auth/sessions.js';
import type { Database } from '../../src/db/client.js';
import type { DevicePlatform } from '../../src/db/schema.js';
import { clearInvalidToken, selectPushTargets } from '../../src/push/targets.js';
import { setupTestDb, truncateAll } from '../support/db.js';

let db: Database;
let sql: Database['client'];

beforeAll(async () => {
  db = await setupTestDb();
  sql = db.client;
});
beforeEach(async () => {
  await truncateAll(sql);
});
afterAll(async () => {
  await sql.end();
});

let n = 0;
async function user(): Promise<string> {
  const id = uuidv7();
  n++;
  await sql`
    INSERT INTO users (id, email, password_hash, username, display_name)
    VALUES (${id}, ${`u${n}@example.com`}, '$argon2id$falso', ${`u_${n}`}, 'Nombre')`;
  return id;
}

/** Dispositivo con su primera sesión (la familia nueva), como en el login. */
async function device(
  userId: string,
  options: { token?: string | null; platform?: DevicePlatform } = {},
): Promise<IssuedSession> {
  const s = await createSession(db.db, {
    userId,
    deviceId: uuidv7(),
    platform: options.platform ?? 'android',
    name: 'Móvil',
  });
  const token = options.token === undefined ? `tok-${s.deviceId}` : options.token;
  if (token !== null) await sql`UPDATE devices SET fcm_token = ${token} WHERE id = ${s.deviceId}`;
  return s;
}

const ids = (targets: { deviceId: string }[]) => targets.map((t) => t.deviceId).sort();
const FOREIGN_FAMILY = uuidv7();

describe('selectPushTargets', () => {
  it('devuelve los dispositivos del usuario con token y sesión viva, con su token', async () => {
    const ana = await user();
    const a1 = await device(ana);
    const a2 = await device(ana);
    const targets = await selectPushTargets(db.db, ana, FOREIGN_FAMILY);
    expect(ids(targets)).toEqual([a1.deviceId, a2.deviceId].sort());
    expect(targets.find((t) => t.deviceId === a1.deviceId)?.token).toBe(`tok-${a1.deviceId}`);
  });

  it('nunca devuelve dispositivos de otro usuario', async () => {
    const ana = await user();
    const ben = await user();
    const a1 = await device(ana);
    await device(ben);
    await device(ben);
    expect(ids(await selectPushTargets(db.db, ana, FOREIGN_FAMILY))).toEqual([a1.deviceId]);
    // Aunque se pase la familia de otro usuario como emisora, sigue mandando el userId.
    const b = await device(ben);
    expect(ids(await selectPushTargets(db.db, ana, b.familyId))).toEqual([a1.deviceId]);
  });

  it('excluye el dispositivo emisor (su familia)', async () => {
    const ana = await user();
    const emitter = await device(ana);
    const other = await device(ana);
    expect(ids(await selectPushTargets(db.db, ana, emitter.familyId))).toEqual([other.deviceId]);
  });

  it('excluye el emisor también después de rotar su token (misma familia)', async () => {
    const ana = await user();
    const emitter = await device(ana);
    const other = await device(ana);
    const rotated = await rotateRefreshToken(db.db, emitter.refreshToken);
    expect(rotated.ok).toBe(true);
    expect(ids(await selectPushTargets(db.db, ana, emitter.familyId))).toEqual([other.deviceId]);
  });

  it('excluye los dispositivos sin token', async () => {
    const ana = await user();
    await device(ana, { token: null });
    await device(ana, { token: null, platform: 'windows' });
    const withToken = await device(ana);
    expect(ids(await selectPushTargets(db.db, ana, FOREIGN_FAMILY))).toEqual([withToken.deviceId]);
  });

  it('tras cerrar sesión (dispositivo borrado) no sale', async () => {
    const ana = await user();
    const gone = await device(ana);
    const kept = await device(ana);
    expect(await deleteDeviceByFamily(db.db, ana, gone.familyId)).toBe(true);
    expect(ids(await selectPushTargets(db.db, ana, FOREIGN_FAMILY))).toEqual([kept.deviceId]);
  });

  it('tras cerrar todas las sesiones no sale ninguno (aunque conserven la fila y el token)', async () => {
    const ana = await user();
    await device(ana);
    await device(ana);
    await revokeAllSessions(db.db, ana);
    expect(await selectPushTargets(db.db, ana, FOREIGN_FAMILY)).toEqual([]);
    const [row] = await sql<{ n: number }[]>`SELECT count(*)::int AS n FROM devices WHERE fcm_token IS NOT NULL`;
    expect(row!.n).toBe(2);
  });

  it('tras cambiar la contraseña solo queda la sesión que la cambió, que es la emisora', async () => {
    const ana = await user();
    const current = await device(ana);
    await device(ana);
    await revokeAllSessions(db.db, ana, { exceptFamilyId: current.familyId });
    expect(await selectPushTargets(db.db, ana, current.familyId)).toEqual([]);
    // Desde otro emisor (p. ej. el PC) el móvil que cambió la contraseña sí sale.
    expect(ids(await selectPushTargets(db.db, ana, FOREIGN_FAMILY))).toEqual([current.deviceId]);
  });

  it('tras recuperar la contraseña (todas revocadas, también las rotadas) no sale ninguno', async () => {
    const ana = await user();
    const a = await device(ana);
    await rotateRefreshToken(db.db, a.refreshToken);
    await device(ana);
    await revokeAllSessions(db.db, ana);
    expect(await selectPushTargets(db.db, ana, FOREIGN_FAMILY)).toEqual([]);
  });

  it('excluye la sesión caducada', async () => {
    const ana = await user();
    const expired = await device(ana);
    const alive = await device(ana);
    await sql`
      UPDATE sessions SET created_at = now() - interval '31 days', expires_at = now() - interval '1 second'
      WHERE family_id = ${expired.familyId}`;
    expect(ids(await selectPushTargets(db.db, ana, FOREIGN_FAMILY))).toEqual([alive.deviceId]);
  });

  it('excluye una familia que solo tiene filas rotadas', async () => {
    const ana = await user();
    const stale = await device(ana);
    const alive = await device(ana);
    await sql`UPDATE sessions SET rotated_at = now() WHERE family_id = ${stale.familyId}`;
    expect(ids(await selectPushTargets(db.db, ana, FOREIGN_FAMILY))).toEqual([alive.deviceId]);
  });

  it('un dispositivo con varias filas de sesión sale una sola vez', async () => {
    const ana = await user();
    let s = await device(ana);
    for (let i = 0; i < 3; i++) {
      const r = await rotateRefreshToken(db.db, s.refreshToken);
      if (!r.ok) throw new Error('rotación fallida');
      s = r.session;
    }
    const [rows] = await sql<{ n: number }[]>`SELECT count(*)::int AS n FROM sessions WHERE device_id = ${s.deviceId}`;
    expect(rows!.n).toBe(4);
    expect(ids(await selectPushTargets(db.db, ana, FOREIGN_FAMILY))).toEqual([s.deviceId]);
  });
});

describe('clearInvalidToken', () => {
  const tokenOf = async (deviceId: string) =>
    (await sql<{ fcm_token: string | null }[]>`SELECT fcm_token FROM devices WHERE id = ${deviceId}`)[0]?.fcm_token;

  it('borra el token si sigue siendo ese', async () => {
    const ana = await user();
    const a = await device(ana, { token: 'viejo' });
    const b = await device(ana, { token: 'otro' });
    await clearInvalidToken(db.db, ana, a.deviceId, 'viejo');
    expect(await tokenOf(a.deviceId)).toBeNull();
    expect(await tokenOf(b.deviceId)).toBe('otro');
  });

  it('no toca el token si el dispositivo ya registró otro', async () => {
    const ana = await user();
    const a = await device(ana, { token: 'nuevo' });
    await clearInvalidToken(db.db, ana, a.deviceId, 'viejo');
    expect(await tokenOf(a.deviceId)).toBe('nuevo');
  });

  it('no toca dispositivos de otro usuario', async () => {
    const ana = await user();
    const ben = await user();
    const b = await device(ben, { token: 'de-ben' });
    await clearInvalidToken(db.db, ana, b.deviceId, 'de-ben');
    expect(await tokenOf(b.deviceId)).toBe('de-ben');
  });
});
