// Búsqueda y amistades (T007; contracts/api.md §3, research R1 y R2). Test-primero (principio VII)
// contra PostgreSQL real: cada fila de la máquina de estados de R1, la lista de amigos, la búsqueda
// exacta, el 403 con lo social apagado de quien llama, la concurrencia de dos solicitudes cruzadas
// (FR-004) y el límite socialLookup compartido por búsqueda y solicitud.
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

/** App con un limitador cuyo reloj avanza 10 min en cada intento (los límites no interfieren). */
function appWithoutLimits(): TestApp {
  let t = 0;
  return buildTestApp({ db, limiter: new SlidingWindowLimiter(() => (t += 600_000)) });
}

async function account(t: TestApp, name: string, social = true, share = false): Promise<Account> {
  const a = await registerAccount(t, `${name}@example.com`, { username: name });
  if (social || share) {
    const res = await patchJson(t.app, '/me', { socialEnabled: social, shareSchedule: share }, bearer(a.accessToken));
    expect(res.status).toBe(200);
  }
  return a;
}

const setSocial = (t: TestApp, a: Account, fields: { socialEnabled?: boolean; shareSchedule?: boolean }) =>
  patchJson(t.app, '/me', fields, bearer(a.accessToken));

const lookup = (t: TestApp, a: Account, username: unknown) =>
  postJson(t.app, '/social/lookup', { username }, bearer(a.accessToken));
const request = (t: TestApp, a: Account, username: unknown) =>
  postJson(t.app, '/friends/requests', { username }, bearer(a.accessToken));
const accept = (t: TestApp, a: Account, userId: string) =>
  postJson(t.app, `/friends/requests/${userId}/accept`, undefined, bearer(a.accessToken));
const decline = (t: TestApp, a: Account, userId: string) =>
  postJson(t.app, `/friends/requests/${userId}/decline`, undefined, bearer(a.accessToken));
const unfriend = (t: TestApp, a: Account, userId: string) => del(t.app, `/friends/${userId}`, bearer(a.accessToken));

interface FriendsBody {
  friends: { userId: string; username: string; displayName: string; sharesSchedule: boolean }[];
  incoming: { userId: string; username: string; displayName: string; sentAt: string }[];
  outgoing: { userId: string; username: string; sentAt: string }[];
}
async function friends(t: TestApp, a: Account): Promise<FriendsBody> {
  const res = await getJson(t.app, '/friends', bearer(a.accessToken));
  expect(res.status).toBe(200);
  return (await res.json()) as FriendsBody;
}
async function friendsRaw(t: TestApp, a: Account): Promise<string> {
  const res = await getJson(t.app, '/friends', bearer(a.accessToken));
  expect(res.status).toBe(200);
  return res.text();
}

async function rows() {
  return sql<{ requester_id: string; addressee_id: string; status: string; accepted: boolean }[]>`
    SELECT requester_id, addressee_id, status, accepted_at IS NOT NULL AS accepted FROM friendships ORDER BY created_at`;
}

async function expectNotFound(res: Response) {
  expect(res.status).toBe(404);
  expect(await res.text()).toBe(NOT_FOUND);
}

describe('POST /social/lookup', () => {
  it('nombre exacto: normaliza mayúsculas y espacios, sin coincidencias parciales; solo username, displayName y relation', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    await account(t, 'bea_lopez');
    const res = await lookup(t, ana, '  BEA_Lopez ');
    expect(res.status).toBe(200);
    expect(await res.text()).toBe('{"user":{"username":"bea_lopez","displayName":"Nombre Visible","relation":"none"}}');
    for (const partial of ['bea', 'bea_lope', 'bea_lopez_', 'bea%']) {
      const r = await lookup(t, ana, partial);
      if (r.status === 422) continue; // 'bea%' no tiene formato válido
      await expectNotFound(r);
    }
  });

  it('inexistente y con lo social apagado: el mismo 404', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    await account(t, 'carla', false);
    await expectNotFound(await lookup(t, ana, 'carla'));
    await expectNotFound(await lookup(t, ana, 'nadie_existe'));
  });

  it('yo mismo: 422 self; formato no válido: 422 validation_error', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const self = await lookup(t, ana, 'ANA');
    expect(self.status).toBe(422);
    expect(((await self.json()) as { error: { code: string } }).error.code).toBe('self');
    for (const bad of ['ab', 'a'.repeat(31), 'ana-b', '', 42, null]) {
      const r = await lookup(t, ana, bad);
      expect(r.status, JSON.stringify(bad)).toBe(422);
      expect(((await r.json()) as { error: { code: string } }).error.code).toBe('validation_error');
    }
  });

  it('relation: none, outgoing, incoming y friend', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const bea = await account(t, 'bea');
    const relation = async (who: Account, name: string) =>
      ((await (await lookup(t, who, name)).json()) as { user: { relation: string } }).user.relation;
    expect(await relation(ana, 'bea')).toBe('none');
    await request(t, ana, 'bea');
    expect(await relation(ana, 'bea')).toBe('outgoing');
    expect(await relation(bea, 'ana')).toBe('incoming');
    await accept(t, bea, ana.userId);
    expect(await relation(ana, 'bea')).toBe('friend');
    expect(await relation(bea, 'ana')).toBe('friend');
  });

  it('una solicitud rechazada se sigue viendo como outgoing (no revela el rechazo)', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const bea = await account(t, 'bea');
    await request(t, ana, 'bea');
    const before = await (await lookup(t, ana, 'bea')).text();
    expect((await decline(t, bea, ana.userId)).status).toBe(204);
    expect(await (await lookup(t, ana, 'bea')).text()).toBe(before);
  });
});

describe('máquina de estados de R1', () => {
  it('solicitar sin fila → pending; repetida → mismo JSON, sin filas nuevas', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const bea = await account(t, 'bea');
    const r1 = await request(t, ana, 'bea');
    expect(r1.status).toBe(200);
    const body1 = await r1.text();
    const parsed = JSON.parse(body1) as { result: string; outgoing: Record<string, unknown> };
    expect(parsed.result).toBe('sent');
    expect(Object.keys(parsed.outgoing).sort()).toEqual(['sentAt', 'userId', 'username']);
    expect(parsed.outgoing).toMatchObject({ userId: bea.userId, username: 'bea' });
    const r2 = await request(t, ana, 'BEA');
    expect(await r2.text()).toBe(body1);
    expect(await rows()).toEqual([{ requester_id: ana.userId, addressee_id: bea.userId, status: 'pending', accepted: false }]);
  });

  it('rechazada y vuelta a pedir por el emisor: sigue "sin respuesta" con el mismo JSON y la fila sigue declined', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const bea = await account(t, 'bea');
    const body1 = await (await request(t, ana, 'bea')).text();
    const listBefore = await friendsRaw(t, ana);
    expect((await decline(t, bea, ana.userId)).status).toBe(204);
    expect(await (await request(t, ana, 'bea')).text()).toBe(body1);
    expect(await friendsRaw(t, ana)).toBe(listBefore);
    expect((await rows())[0]!.status).toBe('declined');
    // Para quien rechazó ya no está en recibidas.
    expect((await friends(t, bea)).incoming).toEqual([]);
  });

  it('cruzadas: la segunda solicitud acepta la primera (result accepted con Friend)', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana', true, true);
    const bea = await account(t, 'bea');
    await request(t, ana, 'bea');
    const res = await request(t, bea, 'ana');
    expect(res.status).toBe(200);
    expect(await res.json()).toEqual({
      result: 'accepted',
      friend: { userId: ana.userId, username: 'ana', displayName: 'Nombre Visible', sharesSchedule: true },
    });
    expect(await rows()).toEqual([{ requester_id: ana.userId, addressee_id: bea.userId, status: 'accepted', accepted: true }]);
  });

  it('quien rechazó cambia de idea y solicita: pasa a accepted', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const bea = await account(t, 'bea');
    await request(t, ana, 'bea');
    await decline(t, bea, ana.userId);
    const res = await request(t, bea, 'ana');
    expect(((await res.json()) as { result: string }).result).toBe('accepted');
    expect((await rows())[0]!.status).toBe('accepted');
  });

  it('ya amigos: 409 already_friends', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const bea = await account(t, 'bea');
    await request(t, ana, 'bea');
    await accept(t, bea, ana.userId);
    for (const [who, name] of [[ana, 'bea'], [bea, 'ana']] as const) {
      const res = await request(t, who, name);
      expect(res.status).toBe(409);
      expect(((await res.json()) as { error: { code: string } }).error.code).toBe('already_friends');
    }
  });

  it('solicitar a un inexistente, a alguien con lo social apagado o a mí mismo', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    await account(t, 'carla', false);
    await expectNotFound(await request(t, ana, 'nadie_existe'));
    await expectNotFound(await request(t, ana, 'carla'));
    const self = await request(t, ana, 'ana');
    expect(self.status).toBe(422);
    expect(((await self.json()) as { error: { code: string } }).error.code).toBe('self');
    expect(await rows()).toEqual([]);
  });

  it('aceptar: solo una solicitud suya pendiente hacia mí; si no, el 404 uniforme', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const bea = await account(t, 'bea', true, true);
    const carla = await account(t, 'carla');
    await request(t, bea, 'ana');
    // Mi propia solicitud, sin relación, inexistente, id mal formado.
    await request(t, ana, 'carla');
    await expectNotFound(await accept(t, ana, carla.userId));
    await expectNotFound(await accept(t, carla, bea.userId));
    await expectNotFound(await accept(t, ana, '0190a3e5-0000-7000-8000-000000000000'));
    await expectNotFound(await accept(t, ana, 'no-es-un-uuid'));
    const res = await accept(t, ana, bea.userId);
    expect(res.status).toBe(200);
    expect(await res.json()).toEqual({
      friend: { userId: bea.userId, username: 'bea', displayName: 'Nombre Visible', sharesSchedule: true },
    });
    // Ya aceptada: aceptar otra vez es 404.
    await expectNotFound(await accept(t, ana, bea.userId));
  });

  it('aceptar una rechazada o con el emisor apagado: 404', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const bea = await account(t, 'bea');
    const carla = await account(t, 'carla');
    await request(t, bea, 'ana');
    await decline(t, ana, bea.userId);
    await expectNotFound(await accept(t, ana, bea.userId));
    await request(t, carla, 'ana');
    await setSocial(t, carla, { socialEnabled: false });
    await expectNotFound(await accept(t, ana, carla.userId));
    expect((await rows()).map((r) => r.status)).toEqual(['declined', 'pending']);
  });

  it('rechazar: 204 siempre (sin solicitud, inexistente, id mal formado); el emisor no ve ningún cambio', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const bea = await account(t, 'bea');
    await request(t, ana, 'bea');
    const anaBefore = await friendsRaw(t, ana);
    for (const id of [ana.userId, '0190a3e5-0000-7000-8000-000000000000', 'no-es-un-uuid']) {
      expect((await decline(t, bea, id)).status).toBe(204);
    }
    // Rechazar la mía desde mi lado no hace nada.
    expect((await decline(t, ana, bea.userId)).status).toBe(204);
    expect(await friendsRaw(t, ana)).toBe(anaBefore);
    expect((await rows())[0]!.status).toBe('declined');
  });

  it('eliminar: desaparece de las dos listas, sin aviso; 204 siempre', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const bea = await account(t, 'bea');
    await request(t, ana, 'bea');
    await accept(t, bea, ana.userId);
    expect((await friends(t, ana)).friends).toHaveLength(1);
    expect((await unfriend(t, bea, ana.userId)).status).toBe(204);
    expect(await friends(t, ana)).toEqual({ friends: [], incoming: [], outgoing: [] });
    expect(await friends(t, bea)).toEqual({ friends: [], incoming: [], outgoing: [] });
    expect(await rows()).toEqual([]);
    for (const id of [ana.userId, '0190a3e5-0000-7000-8000-000000000000', 'no-es-un-uuid']) {
      expect((await unfriend(t, bea, id)).status).toBe(204);
    }
  });

  it('eliminar cancela mi solicitud enviada (pendiente o rechazada) pero no borra la suya hacia mí', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const bea = await account(t, 'bea');
    const carla = await account(t, 'carla');
    await request(t, ana, 'bea');
    await request(t, ana, 'carla');
    await decline(t, carla, ana.userId);
    expect((await unfriend(t, ana, bea.userId)).status).toBe(204);
    expect((await unfriend(t, ana, carla.userId)).status).toBe(204);
    expect(await rows()).toEqual([]);
    await request(t, bea, 'ana');
    expect((await unfriend(t, ana, bea.userId)).status).toBe(204);
    expect((await rows())[0]!.status).toBe('pending');
  });
});

describe('GET /friends', () => {
  it('friends con sharesSchedule efectivo ordenados por username; incoming con displayName; outgoing solo username', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const zoe = await account(t, 'zoe', true, true);
    const bea = await account(t, 'bea', true, false);
    const dani = await account(t, 'dani');
    await account(t, 'eva');
    await request(t, ana, 'zoe');
    await accept(t, zoe, ana.userId);
    await request(t, bea, 'ana');
    await accept(t, ana, bea.userId);
    await request(t, dani, 'ana');
    await request(t, ana, 'eva');
    const body = await friends(t, ana);
    expect(body.friends).toEqual([
      { userId: bea.userId, username: 'bea', displayName: 'Nombre Visible', sharesSchedule: false },
      { userId: zoe.userId, username: 'zoe', displayName: 'Nombre Visible', sharesSchedule: true },
    ]);
    expect(body.incoming).toHaveLength(1);
    expect(Object.keys(body.incoming[0]!).sort()).toEqual(['displayName', 'sentAt', 'userId', 'username']);
    expect(body.incoming[0]).toMatchObject({ userId: dani.userId, username: 'dani', displayName: 'Nombre Visible' });
    expect(body.outgoing).toHaveLength(1);
    expect(Object.keys(body.outgoing[0]!).sort()).toEqual(['sentAt', 'userId', 'username']);
    expect(new Date(body.outgoing[0]!.sentAt).toISOString()).toBe(body.outgoing[0]!.sentAt);
  });

  it('compartir sin lo social no cuenta; amigo o emisor con lo social apagado no sale', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const bea = await account(t, 'bea', true, true);
    const carla = await account(t, 'carla');
    await request(t, ana, 'bea');
    await accept(t, bea, ana.userId);
    await request(t, carla, 'ana');
    expect((await friends(t, ana)).friends[0]!.sharesSchedule).toBe(true);
    await setSocial(t, bea, { socialEnabled: false });
    await setSocial(t, carla, { socialEnabled: false });
    expect(await friends(t, ana)).toEqual({ friends: [], incoming: [], outgoing: [] });
    // Al volver a encenderlo, la amistad se conserva.
    await setSocial(t, bea, { socialEnabled: true });
    expect((await friends(t, ana)).friends).toEqual([
      { userId: bea.userId, username: 'bea', displayName: 'Nombre Visible', sharesSchedule: true },
    ]);
  });

  it('pending y declined dan el mismo outgoing', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const bea = await account(t, 'bea');
    await request(t, ana, 'bea');
    const before = await friendsRaw(t, ana);
    await decline(t, bea, ana.userId);
    expect(await friendsRaw(t, ana)).toBe(before);
  });

  it('con lo social apagado responde igual (mi propia información)', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const bea = await account(t, 'bea');
    await request(t, ana, 'bea');
    await accept(t, bea, ana.userId);
    await setSocial(t, ana, { socialEnabled: false });
    expect((await friends(t, ana)).friends).toHaveLength(1);
  });
});

describe('quien llama con lo social apagado', () => {
  it('403 social_disabled en búsqueda, solicitud y aceptar (exista o no el otro); rechazar y eliminar siguen dando 204', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana', false);
    const bea = await account(t, 'bea');
    await expectNotFound(await request(t, bea, 'ana'));
    await setSocial(t, ana, { socialEnabled: true });
    await request(t, bea, 'ana');
    await setSocial(t, ana, { socialEnabled: false });
    for (const res of [
      await lookup(t, ana, 'bea'),
      await lookup(t, ana, 'nadie_existe'),
      await request(t, ana, 'bea'),
      await request(t, ana, 'nadie_existe'),
      await accept(t, ana, bea.userId),
    ]) {
      expect(res.status).toBe(403);
      expect(await res.json()).toEqual({
        error: { code: 'social_disabled', message: 'Activa lo social para usar esta función.' },
      });
    }
    expect((await decline(t, ana, bea.userId)).status).toBe(204);
    expect((await unfriend(t, ana, bea.userId)).status).toBe(204);
  });
});

describe('concurrencia (FR-004)', () => {
  it('20 rondas de dos solicitudes cruzadas simultáneas: siempre una sola fila accepted', async () => {
    const t = appWithoutLimits();
    const ana = await account(t, 'ana');
    const bea = await account(t, 'bea');
    for (let round = 0; round < 20; round++) {
      const [r1, r2] = await Promise.all([request(t, ana, 'bea'), request(t, bea, 'ana')]);
      expect([r1.status, r2.status]).toEqual([200, 200]);
      const results = [
        ((await r1.json()) as { result: string }).result,
        ((await r2.json()) as { result: string }).result,
      ].sort();
      expect(results, `ronda ${round}`).toEqual(['accepted', 'sent']);
      const all = await rows();
      expect(all, `ronda ${round}`).toHaveLength(1);
      expect(all[0]).toMatchObject({ status: 'accepted', accepted: true });
      await sql`DELETE FROM friendships`;
    }
  });
});

describe('límite socialLookup (R10)', () => {
  it('búsqueda y solicitud lo comparten: la undécima en un minuto da 429 exista o no el nombre', async () => {
    const t = buildTestApp({ db });
    const ana = await account(t, 'ana');
    await account(t, 'bea');
    for (let i = 0; i < 10; i++) {
      const res = i % 2 ? await lookup(t, ana, i % 4 === 1 ? 'bea' : 'nadie_existe') : await request(t, ana, 'nadie_existe');
      expect(res.status, `intento ${i}`).not.toBe(429);
    }
    const a = await lookup(t, ana, 'bea');
    const b = await lookup(t, ana, 'nadie_existe');
    const c = await request(t, ana, 'bea');
    for (const res of [a, b, c]) {
      expect(res.status).toBe(429);
      expect(res.headers.get('retry-after')).toMatch(/^\d+$/);
    }
    expect(await a.text()).toBe(await b.text());
  });
});
