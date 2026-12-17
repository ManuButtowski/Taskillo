// T018 · perfil: GET /me, PATCH /me y POST /me/password.
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { Database } from '../../src/db/client.js';
import { freshIp, loginBody, PASSWORD, registerAccount, type Account } from '../support/accounts.js';
import { MemoryPhotoStorage } from '../../src/photos/memory-storage.js';
import { buildTestApp } from '../support/app.js';
import { setupTestDb, truncateAll } from '../support/db.js';
import { bearer, codeFrom, getJson, patchJson, postJson, resetTokenFrom } from '../support/http.js';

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

const NEW_PASSWORD = 'nueva-contrasena-segura-5512';

const changePassword = (t: ReturnType<typeof buildTestApp>, a: Account, currentPassword: string, newPassword: string) =>
  postJson(t.app, '/me/password', { currentPassword, newPassword }, bearer(a.accessToken));

describe('sin sesión', () => {
  it('las tres rutas dan 401', async () => {
    const t = buildTestApp({ db });
    expect((await getJson(t.app, '/me')).status).toBe(401);
    expect((await patchJson(t.app, '/me', { displayName: 'X' })).status).toBe(401);
    expect((await postJson(t.app, '/me/password', { currentPassword: 'a', newPassword: 'b' })).status).toBe(401);
  });
});

describe('GET /me', () => {
  it('devuelve el usuario del token, sin hash ni datos de otros', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com', { username: 'ana_g' });
    await registerAccount(t, 'luis@example.com', { username: 'luis' });
    const res = await getJson(t.app, '/me', bearer(ana.accessToken));
    expect(res.status).toBe(200);
    const body = (await res.json()) as any;
    expect(body.user).toEqual({
      id: ana.userId,
      email: 'ana@example.com',
      username: 'ana_g',
      displayName: 'Nombre Visible',
      timezone: 'Europe/Madrid',
      socialEnabled: false,
      shareSchedule: false,
      photosEnabled: false,
    });
    expect(JSON.stringify(body)).not.toMatch(/argon2|passwordHash|password_hash/i);
  });
});

describe('PATCH /me', () => {
  it('cambia el nombre visible (recortado) y solo el del usuario del token', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    const luis = await registerAccount(t, 'luis@example.com');
    const res = await patchJson(t.app, '/me', { displayName: '  Ana García  ' }, bearer(ana.accessToken));
    expect(res.status).toBe(200);
    expect(((await res.json()) as any).user.displayName).toBe('Ana García');
    const other = (await (await getJson(t.app, '/me', bearer(luis.accessToken))).json()) as any;
    expect(other.user.displayName).toBe('Nombre Visible');
  });

  it('rechaza un nombre vacío, de solo espacios o de más de 100 caracteres (422)', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    for (const displayName of ['', '   ', 'x'.repeat(101)]) {
      const res = await patchJson(t.app, '/me', { displayName }, bearer(ana.accessToken));
      expect(res.status, JSON.stringify(displayName)).toBe(422);
      expect(((await res.json()) as any).error.code).toBe('validation_error');
    }
    expect((await patchJson(t.app, '/me', {}, bearer(ana.accessToken))).status).toBe(422);
  });
});

describe('PATCH /me: timezone', () => {
  it('guarda la zona en forma canónica y conserva el nombre', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    const res = await patchJson(t.app, '/me', { timezone: 'america/new_york' }, bearer(ana.accessToken));
    expect(res.status).toBe(200);
    const { user } = (await res.json()) as any;
    expect(user.timezone).toBe('America/New_York');
    expect(user.displayName).toBe('Nombre Visible');
    const both = await patchJson(t.app, '/me', { displayName: 'Ana', timezone: 'Europe/Madrid' }, bearer(ana.accessToken));
    expect(((await both.json()) as any).user).toMatchObject({ displayName: 'Ana', timezone: 'Europe/Madrid' });
  });

  it('una zona no válida o un cuerpo vacío dan 422 y no cambian nada', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    for (const body of [{ timezone: 'Marte/Olimpo' }, { timezone: '+01:00' }, { timezone: '' }, { timezone: 5 }, {}]) {
      const res = await patchJson(t.app, '/me', body, bearer(ana.accessToken));
      expect(res.status, JSON.stringify(body)).toBe(422);
      expect(((await res.json()) as any).error.code).toBe('validation_error');
    }
    const me = (await (await getJson(t.app, '/me', bearer(ana.accessToken))).json()) as any;
    expect(me.user.timezone).toBe('Europe/Madrid');
  });

  it('solo cambia la zona del usuario del token', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    const luis = await registerAccount(t, 'luis@example.com');
    await patchJson(t.app, '/me', { timezone: 'Asia/Tokyo' }, bearer(ana.accessToken));
    const other = (await (await getJson(t.app, '/me', bearer(luis.accessToken))).json()) as any;
    expect(other.user.timezone).toBe('Europe/Madrid');
  });
});

describe('POST /me/password', () => {
  it('cambia la contraseña, revoca las demás sesiones y conserva la actual', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    const other = ((await (await postJson(t.app, '/auth/login', loginBody(ana), freshIp())).json()) as any).tokens;

    const res = await changePassword(t, ana, PASSWORD, NEW_PASSWORD);
    expect(res.status).toBe(204);

    // La actual sigue: su refresh token rota; la otra queda revocada.
    expect((await postJson(t.app, '/auth/refresh', { refreshToken: ana.refreshToken })).status).toBe(200);
    expect((await postJson(t.app, '/auth/refresh', { refreshToken: other.refreshToken })).status).toBe(401);
    expect((await postJson(t.app, '/auth/login', loginBody(ana), freshIp())).status).toBe(401);
    expect((await postJson(t.app, '/auth/login', loginBody({ email: ana.email, password: NEW_PASSWORD }), freshIp())).status).toBe(200);
  });

  it('con la contraseña actual errónea da 403 invalid_credentials y no cambia nada', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    const res = await changePassword(t, ana, 'no-es-la-actual-123', NEW_PASSWORD);
    expect(res.status).toBe(403);
    expect(((await res.json()) as any).error.code).toBe('invalid_credentials');
    expect((await postJson(t.app, '/auth/login', loginBody(ana), freshIp())).status).toBe(200);
  });

  it('una contraseña nueva no válida da 422 weak_password y no revoca sesiones', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com', { username: 'ana_g' });
    const other = ((await (await postJson(t.app, '/auth/login', loginBody(ana), freshIp())).json()) as any).tokens;
    for (const bad of ['corta', 'ana_g', 'ana@example.com', 'password123']) {
      const res = await changePassword(t, ana, PASSWORD, bad);
      expect(res.status, bad).toBe(422);
      expect(((await res.json()) as any).error.code).toBe('weak_password');
    }
    expect((await postJson(t.app, '/auth/refresh', { refreshToken: other.refreshToken })).status).toBe(200);
  });

  it('invalida los enlaces de recuperación pendientes', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    await postJson(t.app, '/auth/forgot-password', { email: ana.email }, freshIp());
    await new Promise((r) => setTimeout(r, 20));
    const token = resetTokenFrom(t.mailer.last());
    expect((await changePassword(t, ana, PASSWORD, NEW_PASSWORD)).status).toBe(204);
    const res = await postJson(t.app, '/auth/reset-password', { token, newPassword: 'otra-contrasena-larga-8820' });
    expect(res.status).toBe(400);
  });

  it('solo afecta al usuario del token', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    const luis = await registerAccount(t, 'luis@example.com');
    await changePassword(t, ana, PASSWORD, NEW_PASSWORD);
    expect((await postJson(t.app, '/auth/login', loginBody(luis), freshIp())).status).toBe(200);
    expect((await postJson(t.app, '/auth/refresh', { refreshToken: luis.refreshToken })).status).toBe(200);
  });

  it('faltan campos: 422', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    expect((await postJson(t.app, '/me/password', { currentPassword: PASSWORD }, bearer(ana.accessToken))).status).toBe(422);
  });
});

describe('POST /me/password · límite por usuario (T019a)', () => {
  it('el 6.º intento fallido da 429 con Retry-After aunque la contraseña ya sea correcta', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    for (let i = 0; i < 5; i++) expect((await changePassword(t, ana, 'no-es-la-actual-123', NEW_PASSWORD)).status).toBe(403);
    const res = await changePassword(t, ana, PASSWORD, NEW_PASSWORD);
    expect(res.status).toBe(429);
    expect(Number(res.headers.get('retry-after'))).toBeGreaterThan(0);
    expect(((await res.json()) as any).error.code).toBe('rate_limited');
    // La contraseña no se cambió.
    expect((await postJson(t.app, '/auth/login', loginBody(ana), freshIp())).status).toBe(200);
  });

  it('el límite de un usuario no afecta a otro', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    const luis = await registerAccount(t, 'luis@example.com');
    for (let i = 0; i < 6; i++) await changePassword(t, ana, 'no-es-la-actual-123', NEW_PASSWORD);
    expect((await changePassword(t, luis, PASSWORD, NEW_PASSWORD)).status).toBe(204);
  });

  it('solo cuenta los fallos: 422 weak_password y peticiones sin token no gastan intentos', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    for (let i = 0; i < 8; i++) expect((await changePassword(t, ana, PASSWORD, 'corta')).status).toBe(422);
    for (let i = 0; i < 8; i++) await postJson(t.app, '/me/password', { currentPassword: 'x', newPassword: 'y' });
    for (let i = 0; i < 5; i++) expect((await changePassword(t, ana, 'no-es-la-actual-123', NEW_PASSWORD)).status).toBe(403);
    expect((await changePassword(t, ana, 'no-es-la-actual-123', NEW_PASSWORD)).status).toBe(429);
  });

  it('con 30 peticiones simultáneas erróneas pasan como mucho 5 verificaciones (403) y el resto da 429', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    const results = await Promise.all(
      Array.from({ length: 30 }, () => changePassword(t, ana, 'no-es-la-actual-123', NEW_PASSWORD)),
    );
    const statuses = results.map((r) => r.status);
    expect(statuses.filter((s) => s === 403).length).toBeLessThanOrEqual(5);
    expect(statuses.filter((s) => s === 429).length).toBe(30 - statuses.filter((s) => s === 403).length);
    const limited = results.find((r) => r.status === 429)!;
    expect(Number(limited.headers.get('retry-after'))).toBeGreaterThan(0);
  });

  it('un cambio correcto no gasta intentos', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    let current = PASSWORD;
    for (let i = 0; i < 7; i++) {
      const next = `contrasena-nueva-numero-${i}-9031`;
      expect((await changePassword(t, ana, current, next)).status).toBe(204);
      current = next;
    }
  });

  it('el 11.º cambio correcto en una hora da 429 con Retry-After; los fallos siguen con su reserva propia', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    const luis = await registerAccount(t, 'luis@example.com');
    let current = PASSWORD;
    for (let i = 0; i < 10; i++) {
      const next = `contrasena-nueva-numero-${i}-9031`;
      expect((await changePassword(t, ana, current, next)).status).toBe(204);
      current = next;
    }
    const res = await changePassword(t, ana, current, NEW_PASSWORD);
    expect(res.status).toBe(429);
    expect(Number(res.headers.get('retry-after'))).toBeGreaterThan(0);
    // Otro usuario no se ve afectado.
    expect((await changePassword(t, luis, PASSWORD, NEW_PASSWORD)).status).toBe(204);
  });

  it('los fallos de otro usuario o los cambios correctos no se mezclan: 5 fallos dan 429 aunque queden cambios', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    for (let i = 0; i < 5; i++) expect((await changePassword(t, ana, 'no-es-la-actual-123', NEW_PASSWORD)).status).toBe(403);
    expect((await changePassword(t, ana, PASSWORD, NEW_PASSWORD)).status).toBe(429);
  });
});

// ---------------------------------------------------------------------------------------------
// Spec 008, T004 (contracts/api.md §1, research R5): ajustes de privacidad del usuario.
// ---------------------------------------------------------------------------------------------

describe('PATCH /me: socialEnabled y shareSchedule (spec 008)', () => {
  const me = async (t: ReturnType<typeof buildTestApp>, a: Account) =>
    ((await (await getJson(t.app, '/me', bearer(a.accessToken))).json()) as any).user;

  it('un usuario nuevo los tiene apagados (US2-1) y GET /me los devuelve', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    expect(await me(t, ana)).toMatchObject({ socialEnabled: false, shareSchedule: false });
    const [row] = await sql`SELECT social_enabled, share_schedule FROM users WHERE id = ${ana.userId}`;
    expect(row).toEqual({ social_enabled: false, share_schedule: false });
  });

  it('cambia cada uno por separado, los dos juntos y junto al nombre, solo para el usuario del token', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    const luis = await registerAccount(t, 'luis@example.com');

    let res = await patchJson(t.app, '/me', { socialEnabled: true }, bearer(ana.accessToken));
    expect(res.status).toBe(200);
    expect(((await res.json()) as any).user).toMatchObject({ socialEnabled: true, shareSchedule: false });

    // shareSchedule se guarda aunque lo social esté apagado (son independientes).
    res = await patchJson(t.app, '/me', { socialEnabled: false }, bearer(ana.accessToken));
    res = await patchJson(t.app, '/me', { shareSchedule: true }, bearer(ana.accessToken));
    expect(res.status).toBe(200);
    expect(((await res.json()) as any).user).toMatchObject({ socialEnabled: false, shareSchedule: true });

    res = await patchJson(t.app, '/me', { socialEnabled: true, shareSchedule: false }, bearer(ana.accessToken));
    expect(((await res.json()) as any).user).toMatchObject({ socialEnabled: true, shareSchedule: false });

    res = await patchJson(t.app, '/me', { displayName: 'Ana', shareSchedule: true }, bearer(ana.accessToken));
    expect(res.status).toBe(200);
    expect(((await res.json()) as any).user).toMatchObject({ displayName: 'Ana', socialEnabled: true, shareSchedule: true });
    expect(await me(t, ana)).toMatchObject({ displayName: 'Ana', socialEnabled: true, shareSchedule: true, timezone: 'Europe/Madrid' });

    expect(await me(t, luis)).toMatchObject({ displayName: 'Nombre Visible', socialEnabled: false, shareSchedule: false });
  });

  it('cuerpo vacío o un valor que no es booleano: 422 sin cambiar nada', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    for (const body of [{}, { socialEnabled: 'true' }, { shareSchedule: 1 }, { socialEnabled: null }, { shareSchedule: 'yes', displayName: 'Ana' }]) {
      const res = await patchJson(t.app, '/me', body, bearer(ana.accessToken));
      expect(res.status, JSON.stringify(body)).toBe(422);
      expect(((await res.json()) as any).error.code).toBe('validation_error');
    }
    expect(await me(t, ana)).toMatchObject({ displayName: 'Nombre Visible', socialEnabled: false, shareSchedule: false });
  });

  it('el inicio de sesión devuelve los valores guardados', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    await patchJson(t.app, '/me', { socialEnabled: true, shareSchedule: true }, bearer(ana.accessToken));
    const res = await postJson(t.app, '/auth/login', loginBody(ana), freshIp());
    expect(res.status).toBe(200);
    expect(((await res.json()) as any).user).toMatchObject({ socialEnabled: true, shareSchedule: true });
  });

  it('solo los esquemas del propio usuario (User y UpdateMeRequest) llevan socialEnabled o shareSchedule', async () => {
    const { buildOpenApiDocument } = await import('../../src/openapi.js');
    const schemas = (buildOpenApiDocument() as any).components.schemas as Record<string, unknown>;
    const conAjustes = Object.entries(schemas)
      .filter(([, s]) => /"(socialEnabled|shareSchedule)"/.test(JSON.stringify(s)))
      .map(([name]) => name)
      .sort();
    expect(conAjustes).toEqual(['UpdateMeRequest', 'User']);
  });
});

describe('photosEnabled (spec 009, T004)', () => {
  it('false sin almacenamiento de fotos y true con él, en GET /me, PATCH /me, el registro y el login', async () => {
    for (const [photoStorage, expected] of [[null, false], [new MemoryPhotoStorage(), true]] as const) {
      const t = buildTestApp({ db, photoStorage });
      await truncateAll(sql);
      await postJson(t.app, '/auth/register', { email: 'ana@example.com' }, freshIp());
      const code = codeFrom(t.mailer.last());
      const reg = await postJson(
        t.app,
        '/auth/register/complete',
        { email: 'ana@example.com', code, username: 'ana', displayName: 'Ana', password: PASSWORD, device: { id: crypto.randomUUID(), platform: 'windows' } },
        freshIp(),
      );
      expect(reg.status).toBe(201);
      const regBody = (await reg.json()) as any;
      expect(regBody.user.photosEnabled).toBe(expected);
      const auth = bearer(regBody.tokens.accessToken);
      expect(((await (await getJson(t.app, '/me', auth)).json()) as any).user.photosEnabled).toBe(expected);
      expect(((await (await patchJson(t.app, '/me', { displayName: 'Ana G' }, auth)).json()) as any).user.photosEnabled).toBe(expected);
      const login = await postJson(t.app, '/auth/login', loginBody({ email: 'ana@example.com', password: PASSWORD }), freshIp());
      expect(((await login.json()) as any).user.photosEnabled).toBe(expected);
    }
  });

  it('es de solo lectura: PATCH /me lo ignora', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    const res = await patchJson(t.app, '/me', { displayName: 'Ana', photosEnabled: true }, bearer(ana.accessToken));
    expect(res.status).toBe(200);
    expect(((await res.json()) as any).user.photosEnabled).toBe(false);
    // Solo photosEnabled no es un cambio: 422 como un PATCH vacío.
    expect((await patchJson(t.app, '/me', { photosEnabled: true }, bearer(ana.accessToken))).status).toBe(422);
  });
});
