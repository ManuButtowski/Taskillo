// Matriz de IDOR y enumeración (T010; research R2 y R13, SC-002). Guardia: para cada ruta de
// contracts/api.md §2 a §6 que recibe un destino (`username`, `userId`, `token`, `inviteId`,
// `groupId`), los casos de `privacidad.json` → `acceso` que le aplican se montan de verdad en la base
// y cada 404 se compara con el de un destino que NO existe, en la misma situación: mismo estado,
// mismas cabeceras (salvo Date), mismos BYTES y el mismo número de sentencias SQL. Más los ids de
// otras cuentas (grupo ajeno, invitación ajena, aceptar una solicitud que no es para mí). Las rutas
// idempotentes dan 204 en todos los casos. Ninguna respuesta que no sea `ok` lleva el nombre de
// usuario, el nombre visible ni el id del destino. Cada 404 espera además el suelo de tiempo (reloj
// falso): un 404 escrito a mano con el mismo cuerpo no pasaría.
//
// Toda ruta social nueva entra aquí: `social-routes.ts` y `route-guards.test.ts` lo exigen.
import { createHash, randomUUID } from 'node:crypto';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { createDb, type Database } from '../../src/db/client.js';
import { SlidingWindowLimiter } from '../../src/lib/rate-limit.js';
import { decideAccess, type AccessResult } from '../../src/social/access.js';
import { registerAccount, type Account } from '../support/accounts.js';
import { buildTestApp, type TestApp } from '../support/app.js';
import { setupTestDb, testDatabaseUrl } from '../support/db.js';
import { FakeClock } from '../support/fake-clock.js';
import { bearer, del, getJson, patchJson, postJson } from '../support/http.js';
import { accesoPost, accesoUsuario, type CasoAcceso, type CasoAccesoPost, type HechosAcceso } from './privacidad.js';
import { SOCIAL_ROUTES } from './social-routes.js';

/** `POST /friends/{userId}` → `POST /api/v1/friends/:userId` (clave de social-routes.ts). */
const keyOf = (name: string) => name.replace(/^(\w+) /, '$1 /api/v1').replace(/\{(\w+)\}/g, ':$1');
/** Rutas de la matriz que se prueban en su propio caso (ids de otras cuentas). */
const COVERED_ELSEWHERE = ['PATCH /api/v1/groups/:groupId/privacy'];

const NOT_FOUND = '{"error":{"code":"not_found","message":"No encontrado."}}';
const ARGON = '$argon2id$v=19$m=19456,t=2,p=1$c2FsdA$aGFzaA';
const sha256 = (s: string) => createHash('sha256').update(s).digest('hex');

let setup: Database;
let counted: Database;
let sql: Database['client'];
let statements = 0;
let t: TestApp;
let clock: FakeClock;
let viewer: Account;

beforeAll(async () => {
  setup = await setupTestDb();
  sql = setup.client;
  // La app usa una conexión con contador de sentencias (una sola, calentada: la primera consulta de
  // una conexión pide los tipos de PostgreSQL).
  counted = createDb(testDatabaseUrl(), { max: 1, onnotice: () => {}, debug: () => void statements++ });
  await counted.client`SELECT 1`;
  clock = new FakeClock();
  let now = 0;
  t = buildTestApp({
    db: counted,
    timing: { clock, floorMs: 50 },
    // Los límites no interfieren: cada intento cae en una ventana nueva.
    limiter: new SlidingWindowLimiter(() => (now += 600_000)),
  });
  viewer = await registerAccount(t, 'quien_mira@example.com', { username: 'quien_mira' });
});
afterAll(async () => {
  await counted?.client.end();
  await sql?.end();
});

interface Target {
  id: string;
  username: string;
  displayName: string;
  token: string;
}

let n = 0;
/** Destino creado por SQL con nombres únicos y reconocibles en el cuerpo. */
async function createTarget(social: boolean, share: boolean): Promise<Target> {
  const id = randomUUID();
  const username = `destino_${++n}_x`;
  const displayName = `Visible-Destino-${n}`;
  await sql`INSERT INTO users (id, email, password_hash, username, display_name, social_enabled, share_schedule)
            VALUES (${id}, ${`${username}@example.com`}, ${ARGON}, ${username}, ${displayName}, ${social}, ${share})`;
  return { id, username, displayName, token: await createInviteFor(id) };
}

async function createInviteFor(userId: string): Promise<string> {
  const token = randomUUID() + randomUUID();
  await sql`INSERT INTO friend_invites (id, inviter_id, token_hash, expires_at)
            VALUES (${randomUUID()}, ${userId}, ${sha256(token)}, now() + interval '7 days')`;
  return token;
}

/** Destino que no existe (nombre, id y token sin fila). */
function ghost(): Target {
  return { id: randomUUID(), username: `fantasma_${++n}_x`, displayName: 'nadie', token: randomUUID() + randomUUID() };
}

async function resetViewer(social: boolean) {
  await sql`DELETE FROM friendships`;
  await sql`DELETE FROM user_blocks`;
  await sql`DELETE FROM friend_invites WHERE inviter_id = ${viewer.userId}`;
  await sql`UPDATE users SET social_enabled = ${social}, share_schedule = FALSE WHERE id = ${viewer.userId}`;
}

async function applyFacts(h: HechosAcceso, target: Target) {
  const v = viewer.userId;
  const f = h.friendship;
  if (f !== 'none') {
    const mine = f === 'pending_out' || f === 'declined_out' || f === 'accepted';
    const status = f === 'accepted' ? 'accepted' : f.startsWith('pending') ? 'pending' : 'declined';
    await sql`INSERT INTO friendships (id, requester_id, addressee_id, status, accepted_at)
              VALUES (${randomUUID()}, ${mine ? v : target.id}, ${mine ? target.id : v}, ${status},
                      ${status === 'accepted' ? sql`now()` : null})`;
  }
  if (h.blockedByTarget) await sql`INSERT INTO user_blocks (blocker_id, blocked_id) VALUES (${target.id}, ${v})`;
  if (h.blockedByViewer) await sql`INSERT INTO user_blocks (blocker_id, blocked_id) VALUES (${v}, ${target.id})`;
}

interface Captured {
  status: number;
  headers: string;
  bytes: Uint8Array;
  text: string;
  statements: number;
  /** Esperas del suelo de tiempo (reloj falso: el procesamiento no avanza el reloj). */
  sleeps: number[];
}

async function capture(send: () => Response | Promise<Response>): Promise<Captured> {
  statements = 0;
  clock.sleeps = [];
  const res = await send();
  const bytes = new Uint8Array(await res.arrayBuffer());
  const count = statements;
  const headers = JSON.stringify([...res.headers.entries()].filter(([k]) => k.toLowerCase() !== 'date').sort());
  const sleeps = [...clock.sleeps];
  return { status: res.status, headers, bytes, text: new TextDecoder().decode(bytes), statements: count, sleeps };
}

const auth = () => bearer(viewer.accessToken);

/** Rutas con destino de contracts/api.md §3 a §5 (y §6 cuando exista). */
interface RouteSpec {
  name: string;
  access: CasoAcceso['ruta'];
  send: (target: Target) => Response | Promise<Response>;
  /** Estado HTTP esperado para cada decisión (ok puede depender de la relación). */
  status: (d: AccessResult, h: HechosAcceso) => number;
}

const ROUTES: RouteSpec[] = [
  {
    name: 'POST /social/lookup',
    access: 'lookup',
    send: (x) => postJson(t.app, '/social/lookup', { username: x.username }, auth()),
    status: (d) => ({ ok: 200, not_found: 404, social_disabled: 403, self: 422, blocked_by_you: 409 })[d],
  },
  {
    name: 'POST /friends/requests',
    access: 'request',
    send: (x) => postJson(t.app, '/friends/requests', { username: x.username }, auth()),
    status: (d, h) =>
      d === 'ok' && h.friendship === 'accepted'
        ? 409
        : { ok: 200, not_found: 404, social_disabled: 403, self: 422, blocked_by_you: 409 }[d],
  },
  {
    name: 'POST /friends/requests/{userId}/accept',
    access: 'accept',
    send: (x) => postJson(t.app, `/friends/requests/${x.id}/accept`, undefined, auth()),
    status: (d) => ({ ok: 200, not_found: 404, social_disabled: 403, self: 422, blocked_by_you: 409 })[d],
  },
  {
    name: 'POST /invites/preview',
    access: 'invite',
    send: (x) => postJson(t.app, '/invites/preview', { token: x.token }, auth()),
    status: (d) => ({ ok: 200, not_found: 404, social_disabled: 403, self: 422, blocked_by_you: 200 })[d],
  },
  {
    name: 'POST /invites/accept',
    access: 'invite',
    send: (x) => postJson(t.app, '/invites/accept', { token: x.token }, auth()),
    status: (d) => ({ ok: 200, not_found: 404, social_disabled: 403, self: 422, blocked_by_you: 409 })[d],
  },
  {
    name: 'GET /friends/{userId}/schedule',
    access: 'schedule',
    send: (x) => getJson(t.app, `/friends/${x.id}/schedule?date=2026-12-16`, auth()),
    status: (d) => ({ ok: 200, not_found: 404, social_disabled: 403, self: 422, blocked_by_you: 409 })[d],
  },
  {
    name: 'GET /friends/{userId}/cups',
    access: 'cups',
    send: (x) => getJson(t.app, `/friends/${x.id}/cups?period=month&date=2026-12-16`, auth()),
    status: (d) => ({ ok: 200, not_found: 404, social_disabled: 403, self: 422, blocked_by_you: 409 })[d],
  },
];

const IDEMPOTENT: { name: string; send: (x: Target) => Response | Promise<Response> }[] = [
  { name: 'POST /friends/requests/{userId}/decline', send: (x) => postJson(t.app, `/friends/requests/${x.id}/decline`, undefined, auth()) },
  { name: 'DELETE /friends/{userId}', send: (x) => del(t.app, `/friends/${x.id}`, auth()) },
  { name: 'POST /blocks', send: (x) => postJson(t.app, '/blocks', { userId: x.id }, auth()) },
  { name: 'DELETE /blocks/{userId}', send: (x) => del(t.app, `/blocks/${x.id}`, auth()) },
  { name: 'DELETE /invites/{inviteId}', send: (x) => del(t.app, `/invites/${x.id}`, auth()) },
];

/** Monta el destino de un caso; con `isSelf`, el destino es quien mira (con su propio enlace). */
async function targetFor(h: HechosAcceso): Promise<Target> {
  if (!h.targetExists) return ghost();
  if (h.isSelf) {
    await sql`UPDATE users SET share_schedule = ${h.targetShare} WHERE id = ${viewer.userId}`;
    return {
      id: viewer.userId,
      username: viewer.username,
      displayName: 'Nombre Visible',
      token: await createInviteFor(viewer.userId),
    };
  }
  return createTarget(h.targetSocial, h.targetShare);
}

function expectSame404(c: Captured, base: Captured, label: string) {
  expect(c.status, label).toBe(404);
  expect(c.text, label).toBe(NOT_FOUND);
  expect(c.bytes, label).toEqual(base.bytes);
  expect(c.headers, label).toBe(base.headers);
  expect(c.statements, `${label}: mismas sentencias SQL que un destino inexistente`).toBe(base.statements);
  // Pasa por socialNotFound: el mismo suelo de tiempo (50 ms) que un destino inexistente.
  expect(c.sleeps, `${label}: suelo de tiempo`).toEqual([50]);
  expect(base.sleeps, `${label}: suelo de tiempo (referencia)`).toEqual([50]);
}

function expectNoTargetData(c: Captured, target: Target, label: string) {
  for (const s of [target.username, target.displayName, target.id]) {
    expect(c.text.toLowerCase(), `${label}: el cuerpo lleva ${s}`).not.toContain(s.toLowerCase());
  }
}

describe('matriz de acceso: cada caso de privacidad.json en cada ruta con destino', () => {
  for (const route of ROUTES) {
    const casos = accesoUsuario.filter((c) => c.ruta === route.access);
    it(`${route.name}: ${casos.length} casos`, async () => {
      expect(casos.length).toBeGreaterThan(5);
      for (const caso of casos) {
        const h = caso.hechos;
        const label = `${route.name} · ${caso.nombre}`;
        await resetViewer(h.viewerSocial);
        // Referencia: el mismo estado de quien mira y un destino que no existe.
        const base = await capture(() => route.send(ghost()));
        const target = await targetFor(h);
        await applyFacts(h, target);
        const got = await capture(() => route.send(target));
        expect(got.status, label).toBe(route.status(caso.esperado, h));
        if (caso.esperado === 'not_found') expectSame404(got, base, label);
        if (caso.esperado !== 'ok' && !h.isSelf && !(route.access === 'invite' && caso.esperado === 'blocked_by_you')) {
          expectNoTargetData(got, target, label);
        }
      }
    });
  }

  it('el 404 espera el mismo suelo de tiempo por cualquier camino', async () => {
    await resetViewer(true);
    const off = await createTarget(false, false);
    for (const send of [
      () => postJson(t.app, '/social/lookup', { username: off.username }, auth()),
      () => postJson(t.app, '/social/lookup', { username: 'nadie_aqui_x' }, auth()),
    ]) {
      clock.sleeps = [];
      expect((await send()).status).toBe(404);
      expect(clock.sleeps).toEqual([50]);
    }
  });
});

describe('la matriz cubre el registro de rutas sociales (social-routes.ts)', () => {
  it('toda ruta "matrix" está en ROUTES (o en su caso propio) y toda "idempotent" en IDEMPOTENT', () => {
    const matrix = SOCIAL_ROUTES.filter((r) => r.cover.kind === 'matrix').map((r) => r.key);
    const covered = new Set([...ROUTES.map((r) => keyOf(r.name)), ...COVERED_ELSEWHERE]);
    expect(matrix.filter((k) => !covered.has(k))).toEqual([]);
    const idempotent = SOCIAL_ROUTES.filter((r) => r.cover.kind === 'idempotent').map((r) => r.key).sort();
    expect(IDEMPOTENT.map((r) => keyOf(r.name)).sort()).toEqual(idempotent);
  });
});

describe('ids de otras cuentas', () => {
  it('aceptar una solicitud que no es para mí: el mismo 404 que un id inexistente', async () => {
    await resetViewer(true);
    const x = await createTarget(true, true);
    const y = await createTarget(true, true);
    await sql`INSERT INTO friendships (id, requester_id, addressee_id, status) VALUES (${randomUUID()}, ${x.id}, ${y.id}, 'pending')`;
    const base = await capture(() => postJson(t.app, `/friends/requests/${randomUUID()}/accept`, undefined, auth()));
    const got = await capture(() => postJson(t.app, `/friends/requests/${x.id}/accept`, undefined, auth()));
    expectSame404(got, base, 'solicitud de x a y');
    expectNoTargetData(got, x, 'solicitud de x a y');
    expect((await sql`SELECT status FROM friendships`)[0]!.status).toBe('pending');
  });

  it('privacidad de un grupo ajeno: el mismo 404 (bytes, cabeceras y sentencias) que uno inexistente, sin tocarlo', async () => {
    await resetViewer(true);
    const other = await createTarget(true, true);
    const groupId = randomUUID();
    await sql`INSERT INTO task_groups (id, user_id, name) VALUES (${groupId}, ${other.id}, 'Grupo-Ajeno-SECRETO')`;
    const patch = (id: string) => patchJson(t.app, `/groups/${id}/privacy`, { isVisibleToFriends: true }, auth());
    const base = await capture(() => patch(randomUUID()));
    const got = await capture(() => patch(groupId));
    expectSame404(got, base, 'grupo ajeno');
    expect(got.text).not.toContain('SECRETO');
    expect(got.text).not.toContain(groupId);
    // Mal formado: mismo cuerpo y cabeceras (no llega a la base).
    const bad = await capture(() => patch('no-es-un-uuid'));
    expect(bad.bytes).toEqual(base.bytes);
    expect(bad.headers).toBe(base.headers);
    expect((await sql`SELECT is_visible_to_friends FROM task_groups WHERE id = ${groupId}`)[0]!.is_visible_to_friends).toBe(false);
  });

  it('revocar una invitación ajena: 204 como una inexistente y la ajena sigue valiendo', async () => {
    await resetViewer(true);
    const other = await createTarget(true, false);
    const [inv] = await sql<{ id: string }[]>`SELECT id FROM friend_invites WHERE inviter_id = ${other.id}`;
    const base = await capture(() => del(t.app, `/invites/${randomUUID()}`, auth()));
    const got = await capture(() => del(t.app, `/invites/${inv!.id}`, auth()));
    expect([base.status, got.status]).toEqual([204, 204]);
    expect(got.bytes).toEqual(base.bytes);
    expect(got.headers).toBe(base.headers);
    expect((await sql`SELECT revoked_at FROM friend_invites WHERE id = ${inv!.id}`)[0]!.revoked_at).toBeNull();
    expect((await postJson(t.app, '/invites/preview', { token: other.token }, auth())).status).toBe(200);
  });
});

describe('rutas idempotentes: 204 en todos los casos', () => {

  for (const route of IDEMPOTENT) {
    it(route.name, async () => {
      // Todas las combinaciones de hechos de la batería (sin repetir), más un id mal formado.
      const seen = new Set<string>();
      for (const caso of accesoUsuario) {
        const key = JSON.stringify(caso.hechos);
        if (seen.has(key)) continue;
        seen.add(key);
        await resetViewer(caso.hechos.viewerSocial);
        const target = await targetFor(caso.hechos);
        await applyFacts(caso.hechos, target);
        const got = await capture(() => route.send(target));
        expect(got.status, `${route.name} · ${caso.nombre}`).toBe(204);
        expect(got.bytes.length).toBe(0);
      }
      const bad = await capture(() => route.send({ ...ghost(), id: 'no-es-un-uuid' }));
      expect(bad.status).toBe(204);
    });
  }
});

// ---------------------------------------------------------------------------------------------
// Spec 009 (T011; research R6, SC-002): publicaciones y mi completado.
// ---------------------------------------------------------------------------------------------

type HechosPost = CasoAccesoPost['hechos'];

/** Rutas con `{postId}` de contracts/api.md §3 y §4, con el estado de cada decisión. */
interface PostRouteSpec {
  name: string;
  send: (postId: string) => Response | Promise<Response>;
  status: (h: HechosPost, d: AccessResult) => number;
}

const plain = (ok: number) => (_h: HechosPost, d: AccessResult) => ({ ok, not_found: 404, social_disabled: 403 })[d as 'ok'];

const POST_ROUTES: PostRouteSpec[] = [
  { name: 'GET /posts/{postId}', send: (p) => getJson(t.app, `/posts/${p}`, auth()), status: plain(200) },
  { name: 'PUT /posts/{postId}/like', send: (p) => t.app.request(`/api/v1/posts/${p}/like`, { method: 'PUT', headers: auth() }), status: plain(200) },
  { name: 'DELETE /posts/{postId}/like', send: (p) => del(t.app, `/posts/${p}/like`, auth()), status: plain(200) },
  { name: 'GET /posts/{postId}/comments', send: (p) => getJson(t.app, `/posts/${p}/comments`, auth()), status: plain(200) },
  {
    name: 'POST /posts/{postId}/comments',
    send: (p) => postJson(t.app, `/posts/${p}/comments`, { commentId: randomUUID(), body: 'Hola' }, auth()),
    status: plain(201),
  },
  { name: 'DELETE /posts/{postId}/comments/{commentId}', send: (p) => del(t.app, `/posts/${p}/comments/${randomUUID()}`, auth()), status: plain(204) },
  {
    name: 'POST /posts/{postId}/hide',
    send: (p) => postJson(t.app, `/posts/${p}/hide`, undefined, auth()),
    // Ocultar otra vez la que ya oculté es 204 (idempotente); la propia, 404.
    status: (h) => {
      const d = decideAccess('post', { ...h, post: { ...h.post, hiddenByViewer: false } });
      if (d === 'ok') return h.isSelf ? 404 : 204;
      return { not_found: 404, social_disabled: 403 }[d as 'not_found'];
    },
  },
];

interface MountedPost {
  postId: string;
  completionId: string | null;
  author: Target | null;
}

/** Monta una publicación con los hechos del caso. `live: false` = retirada (su post_id ya no existe). */
async function mountPost(h: HechosPost): Promise<MountedPost> {
  if (!h.post.exists) return { postId: randomUUID(), completionId: null, author: null };
  const author = h.isSelf
    ? { id: viewer.userId, username: viewer.username, displayName: 'Nombre Visible', token: '' }
    : await createTarget(h.targetSocial, h.targetShare);
  if (!h.isSelf) await applyFacts(h, author);
  const groupId = randomUUID();
  await sql`INSERT INTO task_groups (id, user_id, name, color_hex, is_visible_to_friends)
            VALUES (${groupId}, ${author.id}, 'Grupo-Destino-SECRETO', '#123456', ${h.post.groupVisible})`;
  const taskId = randomUUID();
  await sql`INSERT INTO tasks (id, user_id, group_id, title, deleted_at)
            VALUES (${taskId}, ${author.id}, ${groupId}, 'Tarea-Destino-SECRETO', ${h.post.taskAlive ? null : sql`now()`})`;
  const completionId = randomUUID();
  const postId = randomUUID();
  const day = new Date(Date.UTC(2021, 0, 1) + ++n * 86_400_000).toISOString().slice(0, 10);
  await sql`INSERT INTO task_completions (id, task_id, user_id, occurrence_date, completed_at, cup_date, received_on, published_at, post_id, comment)
            VALUES (${completionId}, ${taskId}, ${author.id}, ${day}, now(), ${day}, ${day}, date_trunc('milliseconds', now()), ${postId}, 'Comentario-SECRETO')`;
  if (!h.post.live) await sql`UPDATE task_completions SET published_at = NULL, post_id = NULL WHERE id = ${completionId}`;
  if (h.post.hiddenByViewer) await sql`INSERT INTO hidden_posts (user_id, post_id) VALUES (${viewer.userId}, ${postId})`;
  return { postId, completionId, author };
}

function expectNoPostData(c: Captured, m: MountedPost, label: string) {
  expect(c.text, label).not.toContain('SECRETO');
  if (m.completionId) expect(c.text, label).not.toContain(m.completionId);
  if (m.author && m.author.id !== viewer.userId) expectNoTargetData(c, m.author, label);
}

describe('matriz de publicaciones: cada caso post de privacidad.json en cada ruta con {postId}', () => {
  for (const route of POST_ROUTES) {
    it(`${route.name}: ${accesoPost.length} casos, el id del completado, una retirada y uno mal formado`, async () => {
      expect(accesoPost.length).toBeGreaterThan(20);
      for (const caso of accesoPost) {
        const h = caso.hechos;
        const label = `${route.name} · ${caso.nombre}`;
        await resetViewer(h.viewerSocial);
        await sql`DELETE FROM hidden_posts WHERE user_id = ${viewer.userId}`;
        const base = await capture(() => route.send(randomUUID()));
        const m = await mountPost(h);
        const got = await capture(() => route.send(m.postId));
        expect(got.status, label).toBe(route.status(h, caso.esperado));
        if (got.status === 404) expectSame404(got, base, label);
        if (caso.esperado !== 'ok') expectNoPostData(got, m, label);
      }
      // Ids que no son el de una publicación visible, con quien mira encendido y amistad aceptada.
      await resetViewer(true);
      const ok = accesoPost.find((c) => c.esperado === 'ok' && !c.hechos.isSelf)!.hechos;
      const base = await capture(() => route.send(randomUUID()));
      const visible = await mountPost(ok);
      const retired = await mountPost(ok);
      await sql`UPDATE task_completions SET published_at = NULL, post_id = NULL WHERE id = ${retired.completionId}`;
      for (const [what, id] of [
        ['id del completado', visible.completionId!],
        ['publicación retirada', retired.postId],
      ] as const) {
        const got = await capture(() => route.send(id));
        expectSame404(got, base, `${route.name} · ${what}`);
        expectNoPostData(got, visible, `${route.name} · ${what}`);
      }
      const bad = await capture(() => route.send('no-es-un-uuid'));
      expect(bad.status).toBe(404);
      expect(bad.bytes).toEqual(base.bytes);
      expect(bad.headers).toBe(base.headers);
    });
  }
});

/** Rutas de mi completado (contracts/api.md §2). */
const COMPLETION_ROUTES: { name: string; send: (id: string) => Response | Promise<Response> }[] = (
  [
    ['PUT', 'publication', undefined],
    ['DELETE', 'publication', undefined],
    ['PUT', 'comment', JSON.stringify({ comment: 'Hecho' })],
    ['PUT', 'photo', new Uint8Array([0x52, 0x49, 0x46, 0x46])],
    ['DELETE', 'photo', undefined],
    ['GET', 'photo', undefined],
  ] as const
).map(([method, leaf, body]) => ({
  name: `${method} /me/completions/{completionId}/${leaf}`,
  send: (id: string) =>
    t.app.request(`/api/v1/me/completions/${id}/${leaf}`, {
      method,
      headers: { ...auth(), ...(leaf === 'comment' ? { 'content-type': 'application/json' } : leaf === 'photo' && method === 'PUT' ? { 'content-type': 'image/webp' } : {}) },
      ...(body === undefined ? {} : { body }),
    }),
}));

describe('mi completado: ajeno, desmarcado, inexistente o mal formado → el mismo 404', () => {
  it('cada ruta de /me/completions', async () => {
    await resetViewer(true);
    const other = await createTarget(true, true);
    await sql`INSERT INTO friendships (id, requester_id, addressee_id, status, accepted_at)
              VALUES (${randomUUID()}, ${viewer.userId}, ${other.id}, 'accepted', now())`;
    const mk = async (owner: string, deleted: boolean) => {
      const groupId = randomUUID();
      await sql`INSERT INTO task_groups (id, user_id, name, is_visible_to_friends) VALUES (${groupId}, ${owner}, 'Grupo', true)`;
      const taskId = randomUUID();
      await sql`INSERT INTO tasks (id, user_id, group_id, title) VALUES (${taskId}, ${owner}, ${groupId}, 'Tarea-Ajena-SECRETO')`;
      const id = randomUUID();
      const day = new Date(Date.UTC(2022, 0, 1) + ++n * 86_400_000).toISOString().slice(0, 10);
      await sql`INSERT INTO task_completions (id, task_id, user_id, occurrence_date, completed_at, cup_date, received_on, deleted_at)
                VALUES (${id}, ${taskId}, ${owner}, ${day}, now(), ${day}, ${day}, ${deleted ? sql`now()` : null})`;
      return id;
    };
    const others = await mk(other.id, false);
    const mineUnchecked = await mk(viewer.userId, true);
    expect(SOCIAL_ROUTES.filter((r) => r.cover.kind === 'ownCompletion')).toHaveLength(COMPLETION_ROUTES.length);
    for (const route of COMPLETION_ROUTES) {
      const base = await capture(() => route.send(randomUUID()));
      for (const [what, id] of [
        ['completado de otra cuenta', others],
        ['mi completado desmarcado', mineUnchecked],
      ] as const) {
        const got = await capture(() => route.send(id));
        expectSame404(got, base, `${route.name} · ${what}`);
        expect(got.text).not.toContain('SECRETO');
      }
      const bad = await capture(() => route.send('no-es-un-uuid'));
      expect(bad.status, route.name).toBe(404);
      expect(bad.bytes).toEqual(base.bytes);
      expect(bad.headers).toBe(base.headers);
    }
    const [row] = await sql<{ published: boolean }[]>`SELECT published_at IS NOT NULL AS published FROM task_completions WHERE id = ${others}`;
    expect(row!.published).toBe(false);
  });
});

describe('la matriz de la spec 009 cubre el registro (social-routes.ts)', () => {
  it('toda ruta "postMatrix" está en POST_ROUTES y toda "ownCompletion" en COMPLETION_ROUTES', () => {
    const post = SOCIAL_ROUTES.filter((r) => r.cover.kind === 'postMatrix').map((r) => r.key).sort();
    expect(POST_ROUTES.map((r) => keyOf(r.name)).sort()).toEqual(post);
    const own = SOCIAL_ROUTES.filter((r) => r.cover.kind === 'ownCompletion').map((r) => r.key).sort();
    expect(COMPLETION_ROUTES.map((r) => keyOf(r.name)).sort()).toEqual(own);
  });
});
