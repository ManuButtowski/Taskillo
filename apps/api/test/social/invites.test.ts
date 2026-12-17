// Invitaciones por enlace (T009; contracts/api.md §5, research R7). Test-primero (principio VII)
// contra PostgreSQL real: el token solo sale al crearla (en el fragmento de la URL) y solo se guarda
// su hash; uso único, 7 días, revocable, 5 activas; vista previa y aceptación con el token en el
// cuerpo; todo lo que no vale da el 404 uniforme; la página /invitacion no lleva datos del invitador;
// assetlinks.json según ANDROID_APP_LINK_SHA256; el log nunca contiene el token.
import { createHash } from 'node:crypto';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { Database } from '../../src/db/client.js';
import { SlidingWindowLimiter } from '../../src/lib/rate-limit.js';
import { PAGE_HEADERS } from '../../src/routes/reset-pages.js';
import { registerAccount, type Account } from '../support/accounts.js';
import { buildTestApp, type TestApp } from '../support/app.js';
import { setupTestDb, truncateAll } from '../support/db.js';
import { bearer, del, getJson, patchJson, postJson } from '../support/http.js';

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

const NOT_FOUND = '{"error":{"code":"not_found","message":"No encontrado."}}';
const BASE = 'https://api.taskillo.test';
const sha256 = (s: string) => createHash('sha256').update(s).digest('hex');

function appWithoutLimits(overrides: Parameters<typeof buildTestApp>[0] = {}): TestApp {
  let t = 0;
  return buildTestApp({ db, publicBaseUrl: BASE, limiter: new SlidingWindowLimiter(() => (t += 600_000)), ...overrides });
}

async function account(t: TestApp, name: string, social = true, share = false): Promise<Account> {
  const a = await registerAccount(t, `${name}@example.com`, { username: name });
  const res = await patchJson(t.app, '/me', { socialEnabled: social, shareSchedule: share }, bearer(a.accessToken));
  expect(res.status).toBe(200);
  return a;
}

interface Invite {
  id: string;
  url: string;
  token: string;
  expiresAt: string;
}
async function createInvite(t: TestApp, a: Account): Promise<Invite> {
  const res = await postJson(t.app, '/invites', undefined, bearer(a.accessToken));
  expect(res.status).toBe(201);
  return ((await res.json()) as { invite: Invite }).invite;
}
const preview = (t: TestApp, a: Account, token: unknown) =>
  postJson(t.app, '/invites/preview', { token }, bearer(a.accessToken));
const acceptInvite = (t: TestApp, a: Account, token: unknown) =>
  postJson(t.app, '/invites/accept', { token }, bearer(a.accessToken));
const friendshipRows = () => sql`SELECT requester_id, addressee_id, status FROM friendships`;
const inviteRow = async (id: string) =>
  (await sql`SELECT token_hash, used_at IS NOT NULL AS used, used_by, revoked_at IS NOT NULL AS revoked,
                    expires_at - created_at AS ttl FROM friend_invites WHERE id = ${id}`)[0];

async function expectNotFound(res: Response) {
  expect(res.status).toBe(404);
  expect(await res.text()).toBe(NOT_FOUND);
}

describe('POST /invites', () => {
  it('devuelve la URL con el token en el fragmento y solo guarda su hash; caduca a los 7 días', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const inv = await createInvite(t, ana);
    expect(inv.token).toMatch(/^[A-Za-z0-9_-]{43}$/);
    expect(inv.url).toBe(`${BASE}/invitacion#${inv.token}`);
    const row = await inviteRow(inv.id);
    expect(row!.token_hash).toBe(sha256(inv.token));
    expect(row!.ttl).toBe('7 days');
    // El token no aparece en ninguna columna de la base.
    const dump = JSON.stringify(await sql`SELECT * FROM friend_invites`);
    expect(dump).not.toContain(inv.token);
    expect(new Date(inv.expiresAt).toISOString()).toBe(inv.expiresAt);
    // Ni en el log de la petición.
    expect(t.logs.join('\n')).not.toContain(inv.token);
  });

  it('sexta activa → 409 too_many_invites; revocar una deja crear otra', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const invites = [];
    for (let i = 0; i < 5; i++) invites.push(await createInvite(t, ana));
    const res = await postJson(t.app, '/invites', undefined, bearer(ana.accessToken));
    expect(res.status).toBe(409);
    expect(await res.json()).toEqual({
      error: { code: 'too_many_invites', message: 'Ya tienes 5 invitaciones activas. Revoca alguna para crear otra.' },
    });
    expect((await del(t.app, `/invites/${invites[0]!.id}`, bearer(ana.accessToken))).status).toBe(204);
    await createInvite(t, ana);
  });

  it('cinco creaciones simultáneas más una sexta no pasan de 5 activas', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const results = await Promise.all(
      Array.from({ length: 8 }, () => postJson(t.app, '/invites', undefined, bearer(ana.accessToken))),
    );
    expect(results.filter((r) => r.status === 201)).toHaveLength(5);
    expect(results.filter((r) => r.status === 409)).toHaveLength(3);
  });

  it('con lo social apagado: 403', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana', false);
    const res = await postJson(t.app, '/invites', undefined, bearer(ana.accessToken));
    expect(res.status).toBe(403);
    expect(((await res.json()) as { error: { code: string } }).error.code).toBe('social_disabled');
  });
});

describe('GET y DELETE /invites', () => {
  it('lista solo las activas, sin token; revocar la propia deja de valer; una ajena: 204 sin efecto', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const bea = await account(t, 'bea');
    const a1 = await createInvite(t, ana);
    const a2 = await createInvite(t, ana);
    const b1 = await createInvite(t, bea);
    const list = await getJson(t.app, '/invites', bearer(ana.accessToken));
    expect(list.status).toBe(200);
    const text = await list.text();
    expect(text).not.toContain(a1.token);
    const body = JSON.parse(text) as { invites: Record<string, string>[] };
    expect(body.invites.map((i) => i.id).sort()).toEqual([a1.id, a2.id].sort());
    expect(Object.keys(body.invites[0]!).sort()).toEqual(['createdAt', 'expiresAt', 'id']);

    expect((await del(t.app, `/invites/${a1.id}`, bearer(ana.accessToken))).status).toBe(204);
    expect((await del(t.app, `/invites/${b1.id}`, bearer(ana.accessToken))).status).toBe(204);
    expect((await del(t.app, '/invites/no-es-un-uuid', bearer(ana.accessToken))).status).toBe(204);
    expect((await inviteRow(b1.id))!.revoked).toBe(false);
    await expectNotFound(await preview(t, bea, a1.token));
    expect((await preview(t, ana, b1.token)).status).toBe(200);
    const after = (await (await getJson(t.app, '/invites', bearer(ana.accessToken))).json()) as { invites: { id: string }[] };
    expect(after.invites.map((i) => i.id)).toEqual([a2.id]);
  });

  it('con lo social apagado se pueden listar y revocar', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const inv = await createInvite(t, ana);
    await patchJson(t.app, '/me', { socialEnabled: false }, bearer(ana.accessToken));
    expect((await getJson(t.app, '/invites', bearer(ana.accessToken))).status).toBe(200);
    expect((await del(t.app, `/invites/${inv.id}`, bearer(ana.accessToken))).status).toBe(204);
    expect((await inviteRow(inv.id))!.revoked).toBe(true);
  });
});

describe('POST /invites/preview y /invites/accept', () => {
  it('vista previa: nombre del invitador y relación, sin más datos', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const bea = await account(t, 'bea');
    const inv = await createInvite(t, ana);
    const res = await preview(t, bea, inv.token);
    expect(res.status).toBe(200);
    expect(await res.text()).toBe('{"inviter":{"username":"ana","displayName":"Nombre Visible"},"relation":"none"}');
    // La vista previa no gasta el enlace.
    expect((await inviteRow(inv.id))!.used).toBe(false);
  });

  it('aceptar crea la amistad accepted y gasta el enlace; el segundo uso da el 404 uniforme', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana', true, true);
    const bea = await account(t, 'bea');
    const carla = await account(t, 'carla');
    const inv = await createInvite(t, ana);
    const res = await acceptInvite(t, bea, inv.token);
    expect(res.status).toBe(200);
    expect(await res.json()).toEqual({
      friend: { userId: ana.userId, username: 'ana', displayName: 'Nombre Visible', sharesSchedule: true },
    });
    expect(await friendshipRows()).toEqual([{ requester_id: ana.userId, addressee_id: bea.userId, status: 'accepted' }]);
    expect(await inviteRow(inv.id)).toMatchObject({ used: true, used_by: bea.userId });
    await expectNotFound(await acceptInvite(t, carla, inv.token));
    await expectNotFound(await preview(t, carla, inv.token));
    const list = (await (await getJson(t.app, '/invites', bearer(ana.accessToken))).json()) as { invites: unknown[] };
    expect(list.invites).toEqual([]);
  });

  it('dos aceptaciones simultáneas del mismo enlace: solo una amistad', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const bea = await account(t, 'bea');
    const carla = await account(t, 'carla');
    const inv = await createInvite(t, ana);
    const [r1, r2] = await Promise.all([acceptInvite(t, bea, inv.token), acceptInvite(t, carla, inv.token)]);
    expect([r1.status, r2.status].sort()).toEqual([200, 404]);
    expect(await friendshipRows()).toHaveLength(1);
  });

  it('caducado, revocado, inexistente, mal formado, invitador apagado o que me bloqueó: el mismo 404', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const bea = await account(t, 'bea');
    const dani = await account(t, 'dani');
    const expired = await createInvite(t, ana);
    await sql`UPDATE friend_invites SET created_at = now() - interval '8 days', expires_at = now() - interval '1 second'
              WHERE id = ${expired.id}`;
    const revoked = await createInvite(t, ana);
    await del(t.app, `/invites/${revoked.id}`, bearer(ana.accessToken));
    const fromOff = await createInvite(t, dani);
    await patchJson(t.app, '/me', { socialEnabled: false }, bearer(dani.accessToken));
    // Ana bloquea a Bea (con una solicitud de Bea de por medio) y su enlace deja de existir para Bea.
    await postJson(t.app, '/friends/requests', { username: 'ana' }, bearer(bea.accessToken));
    const blocking = await createInvite(t, ana);
    await postJson(t.app, '/blocks', { userId: bea.userId }, bearer(ana.accessToken));

    const tokens = [expired.token, revoked.token, fromOff.token, blocking.token, 'A'.repeat(43), 'corto', ''];
    for (const token of tokens) {
      await expectNotFound(await preview(t, bea, token));
      await expectNotFound(await acceptInvite(t, bea, token));
    }
    expect((await friendshipRows()).filter((r) => r.status === 'accepted')).toEqual([]);
  });

  it('mi propio enlace: 422 self; ya amigos: 200 sin gastarlo', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const bea = await account(t, 'bea');
    const inv = await createInvite(t, ana);
    for (const res of [await preview(t, ana, inv.token), await acceptInvite(t, ana, inv.token)]) {
      expect(res.status).toBe(422);
      expect(((await res.json()) as { error: { code: string } }).error.code).toBe('self');
    }
    await postJson(t.app, '/friends/requests', { username: 'bea' }, bearer(ana.accessToken));
    await postJson(t.app, '/friends/requests/' + ana.userId + '/accept', undefined, bearer(bea.accessToken));
    expect(((await (await preview(t, bea, inv.token)).json()) as { relation: string }).relation).toBe('friend');
    const res = await acceptInvite(t, bea, inv.token);
    expect(res.status).toBe(200);
    expect((await inviteRow(inv.id))!.used).toBe(false);
  });

  it('había una solicitud entre los dos (en cada sentido, también rechazada): se convierte en amistad', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const bea = await account(t, 'bea');
    const carla = await account(t, 'carla');
    await postJson(t.app, '/friends/requests', { username: 'ana' }, bearer(bea.accessToken));
    await postJson(t.app, '/friends/requests', { username: 'carla' }, bearer(ana.accessToken));
    await postJson(t.app, `/friends/requests/${ana.userId}/decline`, undefined, bearer(carla.accessToken));
    const i1 = await createInvite(t, ana);
    const i2 = await createInvite(t, ana);
    expect(((await (await preview(t, bea, i1.token)).json()) as { relation: string }).relation).toBe('outgoing');
    expect((await acceptInvite(t, bea, i1.token)).status).toBe(200);
    expect((await acceptInvite(t, carla, i2.token)).status).toBe(200);
    const rows = await friendshipRows();
    expect(rows).toHaveLength(2);
    expect(rows.every((r) => r.status === 'accepted')).toBe(true);
  });

  it('el enlace de alguien a quien bloqueé: vista previa con blocked_by_you y aceptar 409', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const bea = await account(t, 'bea');
    await postJson(t.app, '/friends/requests', { username: 'ana' }, bearer(bea.accessToken));
    const inv = await createInvite(t, bea);
    await postJson(t.app, '/blocks', { userId: bea.userId }, bearer(ana.accessToken));
    const p = await preview(t, ana, inv.token);
    expect(p.status).toBe(200);
    expect(((await p.json()) as { relation: string }).relation).toBe('blocked_by_you');
    const res = await acceptInvite(t, ana, inv.token);
    expect(res.status).toBe(409);
    expect(((await res.json()) as { error: { code: string } }).error.code).toBe('blocked_by_you');
    expect((await friendshipRows()).filter((r) => r.status === 'accepted')).toEqual([]);
  });

  it('quien lo abre con lo social apagado: 403; cuerpo sin token: 422', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const bea = await account(t, 'bea', false);
    const inv = await createInvite(t, ana);
    for (const res of [await preview(t, bea, inv.token), await acceptInvite(t, bea, inv.token)]) {
      expect(res.status).toBe(403);
    }
    for (const body of [{}, { token: 42 }]) {
      expect((await postJson(t.app, '/invites/preview', body, bearer(ana.accessToken))).status).toBe(422);
    }
  });

  it('el log de las peticiones no contiene el token', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const bea = await account(t, 'bea');
    const inv = await createInvite(t, ana);
    await preview(t, bea, inv.token);
    await acceptInvite(t, bea, inv.token);
    await acceptInvite(t, bea, inv.token);
    const out = t.logs.join('\n');
    expect(out).toContain('/invites/accept');
    expect(out).not.toContain(inv.token);
    expect(out).not.toContain(sha256(inv.token));
  });

  it('vista previa y aceptación comparten el límite socialLookup con la búsqueda', async () => {
    const t = buildTestApp({ db, publicBaseUrl: BASE });
    const ana = await account(t, 'ana');
    const bea = await account(t, 'bea');
    const inv = await createInvite(t, ana);
    for (let i = 0; i < 9; i++) await postJson(t.app, '/social/lookup', { username: 'nadie_existe' }, bearer(bea.accessToken));
    expect((await preview(t, bea, inv.token)).status).toBe(200);
    expect((await acceptInvite(t, bea, inv.token)).status).toBe(429);
  });
});

describe('páginas sin Bearer', () => {
  it('GET /invitacion: HTML estático sin datos del invitador y con las cabeceras de reset-pages', async () => {
    const t = appWithoutLimits();
    await account(t, 'ana');
    const res = await t.app.request('/invitacion');
    expect(res.status).toBe(200);
    expect(res.headers.get('content-type')).toMatch(/^text\/html/);
    for (const [k, v] of Object.entries(PAGE_HEADERS)) expect(res.headers.get(k), k).toBe(v);
    const html = await res.text();
    expect(html).toContain('Añadir amigo');
    expect(html).not.toMatch(/<script/i);
    expect(html).not.toContain('Nombre Visible');
    // Mientras T028 (App Links) siga abierta, la página no promete que el enlace abra la app.
    expect(html).not.toMatch(/abre directamente|se abre en la app/i);
    expect(html).toContain('pega este enlace');
    // Con parámetros, la página es la misma (no refleja nada).
    expect(await (await t.app.request('/invitacion?x=%3Cb%3Eana%3C%2Fb%3E')).text()).toBe(html);
  });

  it('assetlinks.json: 404 sin ANDROID_APP_LINK_SHA256; con ella, la declaración del paquete', async () => {
    expect((await appWithoutLimits().app.request('/.well-known/assetlinks.json')).status).toBe(404);
    const fp = Array.from({ length: 32 }, (_, i) => i.toString(16).padStart(2, '0').toUpperCase()).join(':');
    const t = appWithoutLimits({ androidAppLinkSha256: [fp] });
    const res = await t.app.request('/.well-known/assetlinks.json');
    expect(res.status).toBe(200);
    expect(res.headers.get('content-type')).toMatch(/^application\/json/);
    expect(await res.json()).toEqual([
      {
        relation: ['delegate_permission/common.handle_all_urls'],
        target: { namespace: 'android_app', package_name: 'dev.devkomp.taskillo', sha256_cert_fingerprints: [fp] },
      },
    ]);
  });
});
