// PUT y DELETE /me/push-token (spec 006, contracts/api.md §2-3, research R12). Test-primero
// (principio VII): sesión viva obligatoria, token único entre cuentas y nada del token fuera.
import { v7 as uuidv7 } from 'uuid';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { Database } from '../../src/db/client.js';
import { freshIp, loginBody, registerAccount, type Account } from '../support/accounts.js';
import { buildTestApp } from '../support/app.js';
import { setupTestDb, truncateAll } from '../support/db.js';
import { FakeClock } from '../support/fake-clock.js';
import { bearer, del, getJson, postJson, resetTokenFrom } from '../support/http.js';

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

const TOKEN = 'dGVzdA:APA91bH-fcm_token-de-prueba';
const OTHER = 'otro-token:de_prueba-2';

function build() {
  return buildTestApp({ db, timing: { clock: new FakeClock(), floorMs: 50 } });
}
type T = ReturnType<typeof build>;
type Who = Pick<Account, 'accessToken'>;

const register = (t: T, email: string, platform = 'android') => registerAccount(t, email, { platform });

const put = (t: T, who: Who | null, body: unknown) =>
  t.app.request('/api/v1/me/push-token', {
    method: 'PUT',
    headers: { 'content-type': 'application/json', ...(who ? bearer(who.accessToken) : {}) },
    body: JSON.stringify(body),
  });
const remove = (t: T, who: Who | null) => del(t.app, '/me/push-token', who ? bearer(who.accessToken) : {});

const code = async (res: Response) => ((await res.json()) as { error: { code: string } }).error.code;

async function tokenOf(deviceId: string): Promise<string | null | undefined> {
  const [row] = await sql<{ fcm_token: string | null }[]>`SELECT fcm_token FROM devices WHERE id = ${deviceId}`;
  return row?.fcm_token;
}

const allDevices = async () => [...(await sql`SELECT * FROM devices ORDER BY id`)];

/** Otro dispositivo Android con sesión en la misma cuenta. */
async function loginAgain(t: T, account: Account, platform = 'android') {
  const id = uuidv7();
  const res = await postJson(t.app, '/auth/login', loginBody(account, { id, platform }), freshIp());
  const { tokens } = (await res.json()) as { tokens: { accessToken: string; refreshToken: string } };
  return { deviceId: id, ...tokens };
}

describe('PUT /me/push-token', () => {
  it('204 sin cuerpo: guarda el token en el dispositivo de la sesión, y repetirlo da 204', async () => {
    const t = build();
    const ana = await register(t, 'ana@example.com');
    const tablet = await loginAgain(t, ana);
    const res = await put(t, ana, { token: TOKEN });
    expect(res.status).toBe(204);
    expect(await res.text()).toBe('');
    expect(await tokenOf(ana.deviceId)).toBe(TOKEN);
    expect(await tokenOf(tablet.deviceId)).toBeNull();
    expect((await put(t, ana, { token: TOKEN })).status).toBe(204);
    expect(await tokenOf(ana.deviceId)).toBe(TOKEN);
    expect((await put(t, ana, { token: OTHER })).status).toBe(204);
    expect(await tokenOf(ana.deviceId)).toBe(OTHER);
  });

  it('vale con la familia ya rotada: la sesión sigue viva', async () => {
    const t = build();
    const ana = await register(t, 'ana@example.com');
    expect((await postJson(t.app, '/auth/refresh', { refreshToken: ana.refreshToken })).status).toBe(200);
    expect((await put(t, ana, { token: TOKEN })).status).toBe(204);
    expect(await tokenOf(ana.deviceId)).toBe(TOKEN);
  });

  it('dispositivo que no es Android → 409 unsupported_platform', async () => {
    const t = build();
    const ana = await register(t, 'ana@example.com', 'windows');
    const res = await put(t, ana, { token: TOKEN });
    expect(res.status).toBe(409);
    expect(await code(res)).toBe('unsupported_platform');
    expect(await tokenOf(ana.deviceId)).toBeNull();
  });

  it.each([
    ['sin token', {}],
    ['vacío', { token: '' }],
    ['con espacio', { token: 'a b' }],
    ['con punto', { token: 'a.b' }],
    ['de 4097 caracteres', { token: 'a'.repeat(4097) }],
    ['no es texto', { token: 5 }],
    ['con un campo de más', { token: TOKEN, deviceId: uuidv7() }],
  ])('422 validation_error: %s', async (_name, body) => {
    const t = build();
    const ana = await register(t, 'ana@example.com');
    const res = await put(t, ana, body);
    expect(res.status).toBe(422);
    expect(await code(res)).toBe('validation_error');
    expect(await tokenOf(ana.deviceId)).toBeNull();
  });

  it('admite 4096 caracteres', async () => {
    const t = build();
    const ana = await register(t, 'ana@example.com');
    expect((await put(t, ana, { token: 'a'.repeat(4096) })).status).toBe(204);
  });

  it('dos móviles de la misma cuenta conservan cada uno su token', async () => {
    const t = build();
    const ana = await register(t, 'ana@example.com');
    const tablet = await loginAgain(t, ana);
    expect((await put(t, ana, { token: TOKEN })).status).toBe(204);
    expect((await put(t, tablet, { token: OTHER })).status).toBe(204);
    expect(await tokenOf(ana.deviceId)).toBe(TOKEN);
    expect(await tokenOf(tablet.deviceId)).toBe(OTHER);
  });

  it('el token que tenía otro dispositivo, aunque sea de otra cuenta, se le quita y no cambia nada más', async () => {
    const t = build();
    const ana = await register(t, 'ana@example.com');
    const ben = await register(t, 'ben@example.com');
    const tablet = await loginAgain(t, ben);
    expect((await put(t, ben, { token: TOKEN })).status).toBe(204);
    expect((await put(t, tablet, { token: OTHER })).status).toBe(204);
    const before = await allDevices();

    const res = await put(t, ana, { token: TOKEN });
    expect(res.status).toBe(204);
    expect(await res.text()).toBe('');
    const expected = before.map((d) => {
      if (d.id === ana.deviceId) return { ...d, fcm_token: TOKEN };
      if (d.id === ben.deviceId) return { ...d, fcm_token: null };
      return d;
    });
    expect(await allDevices()).toEqual(expected);
  });

  it('registros simultáneos del mismo token: todos 204 y lo tiene un solo dispositivo', async () => {
    const t = build();
    const accounts: Account[] = [];
    for (let i = 0; i < 6; i++) accounts.push(await register(t, `user${i}@example.com`));
    for (let round = 0; round < 3; round++) {
      const res = await Promise.all(accounts.map((a) => put(t, a, { token: `${TOKEN}${round}` })));
      expect(res.map((r) => r.status)).toEqual(accounts.map(() => 204));
      expect(await sql`SELECT 1 FROM devices WHERE fcm_token = ${`${TOKEN}${round}`}`).toHaveLength(1);
    }
  });

  it('dos dispositivos que se intercambian los tokens a la vez: los dos 204, sin interbloqueo', async () => {
    const t = build();
    const ana = await register(t, 'ana@example.com');
    const ben = await register(t, 'ben@example.com');
    expect((await put(t, ana, { token: TOKEN })).status).toBe(204);
    expect((await put(t, ben, { token: OTHER })).status).toBe(204);
    for (let round = 0; round < 8; round++) {
      const [forAna, forBen] = round % 2 === 0 ? [OTHER, TOKEN] : [TOKEN, OTHER];
      const res = await Promise.all([put(t, ana, { token: forAna }), put(t, ben, { token: forBen })]);
      expect(res.map((r) => r.status)).toEqual([204, 204]);
      expect(await tokenOf(ana.deviceId)).toBe(forAna);
      expect(await tokenOf(ben.deviceId)).toBe(forBen);
    }
  });
});

describe('DELETE /me/push-token', () => {
  it('204: deja el token a NULL solo en el dispositivo actual, y es idempotente', async () => {
    const t = build();
    const ana = await register(t, 'ana@example.com');
    const tablet = await loginAgain(t, ana);
    await put(t, ana, { token: TOKEN });
    await put(t, tablet, { token: OTHER });
    // Antes de borrar, cada dispositivo de la cuenta tiene el suyo.
    expect(await tokenOf(ana.deviceId)).toBe(TOKEN);
    expect(await tokenOf(tablet.deviceId)).toBe(OTHER);
    for (let i = 0; i < 2; i++) {
      const res = await remove(t, ana);
      expect(res.status).toBe(204);
      expect(await res.text()).toBe('');
    }
    expect(await tokenOf(ana.deviceId)).toBeNull();
    expect(await tokenOf(tablet.deviceId)).toBe(OTHER);
  });

  it('204 también en un dispositivo que no es Android', async () => {
    const t = build();
    const ana = await register(t, 'ana@example.com', 'windows');
    expect((await remove(t, ana)).status).toBe(204);
  });
});

describe('sin sesión viva → 401', () => {
  /** Las dos rutas responden 401 como el resto de rutas Bearer y no escriben el token. */
  async function expectUnauthorized(t: T, who: Who | null) {
    for (const res of [await put(t, who, { token: TOKEN }), await remove(t, who)]) {
      expect(res.status).toBe(401);
      expect(res.headers.get('www-authenticate')).toBe('Bearer');
      expect(await code(res)).toBe('unauthorized');
    }
    expect(await sql`SELECT 1 FROM devices WHERE fcm_token IS NOT NULL`).toHaveLength(0);
  }

  it('sin Bearer o con un token de acceso no válido', async () => {
    const t = build();
    await expectUnauthorized(t, null);
    await expectUnauthorized(t, { accessToken: 'basura' });
  });

  it('tras POST /auth/logout', async () => {
    const t = build();
    const ana = await register(t, 'ana@example.com');
    expect((await postJson(t.app, '/auth/logout', undefined, bearer(ana.accessToken))).status).toBe(204);
    await expectUnauthorized(t, ana);
  });

  it('tras POST /auth/logout-all', async () => {
    const t = build();
    const ana = await register(t, 'ana@example.com');
    expect((await postJson(t.app, '/auth/logout-all', undefined, bearer(ana.accessToken))).status).toBe(204);
    await expectUnauthorized(t, ana);
  });

  it('tras recuperar la contraseña', async () => {
    const t = build();
    const ana = await register(t, 'ana@example.com');
    await postJson(t.app, '/auth/forgot-password', { email: ana.email }, freshIp());
    await new Promise((r) => setTimeout(r, 20)); // el correo sale en segundo plano
    const reset = await postJson(t.app, '/auth/reset-password', {
      token: resetTokenFrom(t.mailer.last()),
      newPassword: 'nueva-contrasena-segura-5512',
    });
    expect(reset.status).toBe(200);
    await expectUnauthorized(t, ana);
  });

  it('con la sesión caducada en la base', async () => {
    const t = build();
    const ana = await register(t, 'ana@example.com');
    await sql`UPDATE sessions SET created_at = now() - interval '40 days', expires_at = now() - interval '1 day'`;
    await expectUnauthorized(t, ana);
  });

  it('con la familia revocada por reutilización de un refresh token', async () => {
    const t = build();
    const ana = await register(t, 'ana@example.com');
    await postJson(t.app, '/auth/refresh', { refreshToken: ana.refreshToken });
    expect((await postJson(t.app, '/auth/refresh', { refreshToken: ana.refreshToken })).status).toBe(401);
    await expectUnauthorized(t, ana);
  });
});

describe('el token no sale de la base', () => {
  it('GET /me/sessions no lo lleva y los logs tampoco', async () => {
    const t = build();
    const ana = await register(t, 'ana@example.com');
    await put(t, ana, { token: TOKEN });
    await put(t, ana, { token: TOKEN, extra: true });
    const res = await getJson(t.app, '/me/sessions', bearer(ana.accessToken));
    expect(res.status).toBe(200);
    const body = await res.text();
    expect(body).not.toContain(TOKEN);
    expect(body).not.toMatch(/fcm/i);
    expect(t.logs.length).toBeGreaterThan(0);
    expect(t.logs.join('\n')).not.toContain(TOKEN);
  });
});

describe('límite de frecuencia (LIMITS.pushToken)', () => {
  it('la 11.ª petición de un usuario en un minuto da 429; PUT y DELETE comparten cuenta', async () => {
    const t = build();
    const ana = await register(t, 'ana@example.com');
    const ben = await register(t, 'ben@example.com');
    for (let i = 0; i < 5; i++) {
      expect((await put(t, ana, { token: TOKEN })).status).toBe(204);
      expect((await remove(t, ana)).status).toBe(204);
    }
    for (const res of [await put(t, ana, { token: TOKEN }), await remove(t, ana)]) {
      expect(res.status).toBe(429);
      expect(Number(res.headers.get('retry-after'))).toBeGreaterThan(0);
      expect(await code(res)).toBe('rate_limited');
    }
    expect((await put(t, ben, { token: OTHER })).status).toBe(204);
  });
});
