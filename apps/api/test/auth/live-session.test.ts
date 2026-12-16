// requireLiveSession (T006; research R11, contracts/api.md §0). Test-primero contra PostgreSQL real:
// un token de acceso aún válido (JWT sin caducar) cuya familia de sesión se ha revocado ("cerrar
// sesión en todos", reutilización del refresh) o borrado (cerrar sesión) recibe 401 en una ruta
// protegida; con la familia viva (también tras rotar el refresh) pasa.
import { Hono } from 'hono';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { requireAuth, type AuthVariables } from '../../src/auth/middleware.js';
import { requireLiveSession } from '../../src/auth/live-session.js';
import type { Database } from '../../src/db/client.js';
import { loginBody, freshIp, registerAccount } from '../support/accounts.js';
import { buildTestApp, TEST_JWT_SECRET } from '../support/app.js';
import { setupTestDb, truncateAll } from '../support/db.js';
import { bearer, postJson } from '../support/http.js';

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

/** App mínima con la ruta protegida como la montan las rutas sociales. */
function protectedApp() {
  const a = new Hono<{ Variables: AuthVariables }>();
  a.use('/p', requireAuth(TEST_JWT_SECRET), requireLiveSession(db.db));
  a.get('/p', (c) => c.json({ userId: c.get('userId') }));
  return a;
}

const call = (access: string) => protectedApp().request('/p', { headers: bearer(access) });

async function expect401(res: Response) {
  expect(res.status).toBe(401);
  expect(res.headers.get('www-authenticate')).toBe('Bearer');
  expect(await res.text()).toBe('{"error":{"code":"unauthorized","message":"Sesión no válida o caducada."}}');
}

describe('requireLiveSession', () => {
  it('con la familia viva pasa', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    const res = await call(ana.accessToken);
    expect(res.status).toBe(200);
    expect(await res.json()).toEqual({ userId: ana.userId });
  });

  it('cerrar sesión en todos: el token de acceso aún válido recibe 401', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    expect((await postJson(t.app, '/auth/logout-all', undefined, bearer(ana.accessToken))).status).toBe(204);
    await expect401(await call(ana.accessToken));
  });

  it('cerrar sesión en este dispositivo: 401; otro dispositivo de la cuenta sigue entrando', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    const login = await postJson(t.app, '/auth/login', loginBody(ana), freshIp());
    const other = ((await login.json()) as { tokens: { accessToken: string } }).tokens.accessToken;
    expect((await postJson(t.app, '/auth/logout', undefined, bearer(ana.accessToken))).status).toBe(204);
    await expect401(await call(ana.accessToken));
    expect((await call(other)).status).toBe(200);
  });

  it('tras rotar el refresh, el token de acceso anterior de la misma familia sigue valiendo', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    const res = await postJson(t.app, '/auth/refresh', { refreshToken: ana.refreshToken });
    expect(res.status).toBe(200);
    expect((await call(ana.accessToken)).status).toBe(200);
  });

  it('reutilizar un refresh ya rotado revoca la familia: 401', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    await postJson(t.app, '/auth/refresh', { refreshToken: ana.refreshToken });
    expect((await postJson(t.app, '/auth/refresh', { refreshToken: ana.refreshToken })).status).toBe(401);
    await expect401(await call(ana.accessToken));
  });

  it('sesión caducada en la base: 401', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    await sql`UPDATE sessions SET expires_at = now() - interval '1 second', created_at = now() - interval '31 days'
              WHERE user_id = ${ana.userId}`;
    await expect401(await call(ana.accessToken));
  });
});
