// Bloqueos (T008; contracts/api.md §4, research R1 y R2). Test-primero (principio VII) contra
// PostgreSQL real: bloquear borra la amistad; con una solicitud entrante pendiente el bloqueado sigue
// viendo la suya igual; para el bloqueado, el bloqueador no existe (el mismo 404 que un inexistente);
// el bloqueador recibe blocked_by_you; bloqueo mutuo; desbloquear no restaura nada; POST /blocks sin
// relación no crea nada y no sirve para leer nombres. Las rutas de cuadrante y desglose (bloque 3)
// tienen su caso en la matriz de T010 y en sus propios tests.
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { Database } from '../../src/db/client.js';
import { SlidingWindowLimiter } from '../../src/lib/rate-limit.js';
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
const GHOST = '0190a3e5-0000-7000-8000-000000000000';

function appWithoutLimits(): TestApp {
  let t = 0;
  return buildTestApp({ db, limiter: new SlidingWindowLimiter(() => (t += 600_000)) });
}

async function account(t: TestApp, name: string, social = true, share = false): Promise<Account> {
  const a = await registerAccount(t, `${name}@example.com`, { username: name });
  const res = await patchJson(t.app, '/me', { socialEnabled: social, shareSchedule: share }, bearer(a.accessToken));
  expect(res.status).toBe(200);
  return a;
}

const lookup = (t: TestApp, a: Account, username: string) =>
  postJson(t.app, '/social/lookup', { username }, bearer(a.accessToken));
const request = (t: TestApp, a: Account, username: string) =>
  postJson(t.app, '/friends/requests', { username }, bearer(a.accessToken));
const accept = (t: TestApp, a: Account, userId: string) =>
  postJson(t.app, `/friends/requests/${userId}/accept`, undefined, bearer(a.accessToken));
const block = (t: TestApp, a: Account, userId: unknown) => postJson(t.app, '/blocks', { userId }, bearer(a.accessToken));
const unblock = (t: TestApp, a: Account, userId: string) => del(t.app, `/blocks/${userId}`, bearer(a.accessToken));
const friendsRaw = async (t: TestApp, a: Account) => (await getJson(t.app, '/friends', bearer(a.accessToken))).text();
const friends = async (t: TestApp, a: Account) =>
  (await (await getJson(t.app, '/friends', bearer(a.accessToken))).json()) as {
    friends: unknown[];
    incoming: unknown[];
    outgoing: unknown[];
  };
async function blocks(t: TestApp, a: Account) {
  const res = await getJson(t.app, '/blocks', bearer(a.accessToken));
  expect(res.status).toBe(200);
  return res.text();
}
const blockRows = () => sql`SELECT blocker_id, blocked_id FROM user_blocks ORDER BY created_at`;
const friendshipRows = () => sql`SELECT requester_id, addressee_id, status FROM friendships`;

async function befriend(t: TestApp, a: Account, b: Account) {
  await request(t, a, b.username);
  expect((await accept(t, b, a.userId)).status).toBe(200);
}

async function expectNotFound(res: Response) {
  expect(res.status).toBe(404);
  expect(await res.text()).toBe(NOT_FOUND);
}

/** Para el bloqueado, el bloqueador responde como un usuario inexistente (mismo estado y bytes). */
async function expectInvisible(t: TestApp, viewer: Account, target: Account) {
  await expectNotFound(await lookup(t, viewer, target.username));
  await expectNotFound(await request(t, viewer, target.username));
  await expectNotFound(await accept(t, viewer, target.userId));
  await expectNotFound(await lookup(t, viewer, 'nadie_existe'));
  await expectNotFound(await accept(t, viewer, GHOST));
}

describe('POST /blocks', () => {
  it('bloquear a un amigo borra la amistad: los dos dejan de verse', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const bea = await account(t, 'bea', true, true);
    await befriend(t, ana, bea);
    expect((await block(t, ana, bea.userId)).status).toBe(204);
    expect(await friendshipRows()).toEqual([]);
    expect(await friends(t, ana)).toEqual({ friends: [], incoming: [], outgoing: [] });
    expect(await friends(t, bea)).toEqual({ friends: [], incoming: [], outgoing: [] });
    await expectInvisible(t, bea, ana);
    expect(await blocks(t, ana)).toBe(`{"blocked":[{"userId":"${bea.userId}","username":"bea"}]}`);
  });

  it('con una solicitud entrante pendiente: el bloqueado sigue viendo su enviada igual y el bloqueador ya no la ve', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const bea = await account(t, 'bea');
    await request(t, bea, 'ana');
    const beaBefore = await friendsRaw(t, bea);
    expect((await block(t, ana, bea.userId)).status).toBe(204);
    expect(await friendsRaw(t, bea)).toBe(beaBefore);
    expect((await friends(t, ana)).incoming).toEqual([]);
    expect(await friendshipRows()).toEqual([{ requester_id: bea.userId, addressee_id: ana.userId, status: 'declined' }]);
    await expectInvisible(t, bea, ana);
    // Aceptar la solicitud del bloqueado tampoco vale para el bloqueador.
    await expectNotFound(await accept(t, ana, bea.userId));
  });

  it('con mi solicitud saliente: desaparece para los dos', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const bea = await account(t, 'bea');
    await request(t, ana, 'bea');
    expect((await block(t, ana, bea.userId)).status).toBe(204);
    expect(await friendshipRows()).toEqual([]);
    expect(await friends(t, ana)).toEqual({ friends: [], incoming: [], outgoing: [] });
    expect(await friends(t, bea)).toEqual({ friends: [], incoming: [], outgoing: [] });
  });

  it('el bloqueador recibe 409 blocked_by_you al solicitar y relation blocked_by_you al buscar', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const bea = await account(t, 'bea');
    await befriend(t, ana, bea);
    await block(t, ana, bea.userId);
    const res = await request(t, ana, 'bea');
    expect(res.status).toBe(409);
    expect(((await res.json()) as { error: { code: string } }).error.code).toBe('blocked_by_you');
    expect(await (await lookup(t, ana, 'bea')).json()).toEqual({
      user: { username: 'bea', displayName: 'Nombre Visible', relation: 'blocked_by_you' },
    });
    expect(await friendshipRows()).toEqual([]);
  });

  it('bloqueo mutuo: nadie ve a nadie y desbloquear uno no basta', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const bea = await account(t, 'bea');
    await request(t, bea, 'ana');
    await block(t, ana, bea.userId);
    // Bea todavía tiene su solicitud (declined): bloquear la borra y crea su bloqueo.
    expect((await block(t, bea, ana.userId)).status).toBe(204);
    expect((await blockRows()).length).toBe(2);
    expect(await friendshipRows()).toEqual([]);
    await expectInvisible(t, ana, bea);
    await expectInvisible(t, bea, ana);
    expect((await unblock(t, ana, bea.userId)).status).toBe(204);
    await expectInvisible(t, ana, bea);
  });

  it('desbloquear no restaura la amistad ni la solicitud', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const bea = await account(t, 'bea');
    const carla = await account(t, 'carla');
    await befriend(t, ana, bea);
    await request(t, carla, 'ana');
    await block(t, ana, bea.userId);
    await block(t, ana, carla.userId);
    expect((await unblock(t, ana, bea.userId)).status).toBe(204);
    expect((await unblock(t, ana, carla.userId)).status).toBe(204);
    expect(await blockRows()).toEqual([]);
    expect((await friends(t, ana)).friends).toEqual([]);
    expect((await friends(t, ana)).incoming).toEqual([]);
    // Vuelven a ser visibles el uno para el otro (sin relación).
    expect(((await (await lookup(t, bea, 'ana')).json()) as { user: { relation: string } }).user.relation).toBe('none');
  });

  it('id sin relación, inexistente, mal formado o yo mismo: 204 sin crear fila y GET /blocks no lo lista', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const stranger = await account(t, 'desconocida');
    const off = await account(t, 'apagada', false);
    for (const id of [stranger.userId, off.userId, GHOST, 'no-es-un-uuid', ana.userId]) {
      expect((await block(t, ana, id)).status, id).toBe(204);
    }
    expect(await blockRows()).toEqual([]);
    expect(await blocks(t, ana)).toBe('{"blocked":[]}');
    // El desconocido sigue viendo a ana con normalidad.
    expect((await lookup(t, stranger, 'ana')).status).toBe(200);
  });

  it('cuerpo no válido: 422', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    for (const body of [{}, { userId: 42 }, { userId: null }]) {
      const res = await postJson(t.app, '/blocks', body, bearer(ana.accessToken));
      expect(res.status, JSON.stringify(body)).toBe(422);
    }
  });

  it('bloquear dos veces no duplica ni falla; desbloquear sin bloqueo: 204', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const bea = await account(t, 'bea');
    await request(t, bea, 'ana');
    expect((await block(t, ana, bea.userId)).status).toBe(204);
    expect((await block(t, ana, bea.userId)).status).toBe(204);
    expect((await blockRows()).length).toBe(1);
    for (const id of [GHOST, 'no-es-un-uuid', bea.userId, bea.userId]) {
      expect((await unblock(t, ana, id)).status).toBe(204);
    }
    expect(await blockRows()).toEqual([]);
  });

  it('con lo social apagado de quien llama, bloquear, desbloquear y listar siguen funcionando', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const bea = await account(t, 'bea');
    await befriend(t, ana, bea);
    await patchJson(t.app, '/me', { socialEnabled: false }, bearer(ana.accessToken));
    expect((await block(t, ana, bea.userId)).status).toBe(204);
    expect(await blocks(t, ana)).toBe(`{"blocked":[{"userId":"${bea.userId}","username":"bea"}]}`);
    expect((await unblock(t, ana, bea.userId)).status).toBe(204);
  });
});

describe('GET /blocks', () => {
  it('solo userId y username, ordenados por username, solo los míos', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const zoe = await account(t, 'zoe');
    const bea = await account(t, 'bea');
    const luis = await account(t, 'luis');
    await befriend(t, ana, zoe);
    await befriend(t, ana, bea);
    await befriend(t, luis, bea);
    await block(t, ana, zoe.userId);
    await block(t, ana, bea.userId);
    await block(t, luis, bea.userId);
    expect(JSON.parse(await blocks(t, ana))).toEqual({
      blocked: [
        { userId: bea.userId, username: 'bea' },
        { userId: zoe.userId, username: 'zoe' },
      ],
    });
    expect(JSON.parse(await blocks(t, bea))).toEqual({ blocked: [] });
  });
});
