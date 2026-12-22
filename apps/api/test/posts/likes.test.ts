// Me gusta y ocultar (spec 009, T010; contracts/api.md §4; research R8 y R10). Test-primero contra
// PostgreSQL real: me gusta idempotente y concurrente, conteo con la regla de `comentarios`, ocultar solo
// para quien oculta (la propia, 404), límite postLike y el 404 uniforme sin acceso.
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { createDb, type Database } from '../../src/db/client.js';
import { SlidingWindowLimiter } from '../../src/lib/rate-limit.js';
import { MemoryPhotoStorage } from '../../src/photos/memory-storage.js';
import { setLike } from '../../src/posts/likes.js';
import { NOT_FOUND_BODY } from '../../src/social/not-found.js';
import type { Account } from '../support/accounts.js';
import { buildTestApp, type TestApp } from '../support/app.js';
import { setupTestDb, testDatabaseUrl, truncateAll } from '../support/db.js';
import { bearer } from '../support/http.js';
import { makeFriends, socialAccount } from '../social/seed-friend.js';
import { block, get, insertPost, like, type SeededPost } from './post-support.js';
import { noAccessCases } from './no-access.js';

let db: Database;
let sql: Database['client'];
let t: TestApp;
let ana: Account;
let beto: Account;
let post: SeededPost;
let n = 0;

beforeAll(async () => {
  db = await setupTestDb();
  sql = db.client;
});
beforeEach(async () => {
  await truncateAll(sql);
  let now = 0;
  t = buildTestApp({ db, photoStorage: new MemoryPhotoStorage(), photoCollector: null, limiter: new SlidingWindowLimiter(() => (now += 600_000)) });
  ana = await socialAccount(t, `ana_${++n}`);
  beto = await socialAccount(t, `beto_${n}`);
  await makeFriends(sql, ana.userId, beto.userId);
  post = await insertPost(sql, beto.userId);
});
afterAll(async () => {
  await sql.end();
});

function send(method: string, path: string, who: Account = ana, app = t.app) {
  return app.request(`/api/v1${path}`, { method, headers: bearer(who.accessToken) });
}
async function likes(postId = post.postId) {
  const [r] = await sql<{ n: number }[]>`SELECT count(*)::int AS n FROM post_likes WHERE post_id = ${postId}`;
  return r!.n;
}

describe('me gusta', () => {
  it('PUT dos veces → 1; DELETE dos veces → 0; responde { liked, likeCount }', async () => {
    for (let i = 0; i < 2; i++) {
      const res = await send('PUT', `/posts/${post.postId}/like`);
      expect(res.status).toBe(200);
      expect(await res.json()).toEqual({ liked: true, likeCount: 1 });
    }
    expect(await likes()).toBe(1);
    for (let i = 0; i < 2; i++) {
      const res = await send('DELETE', `/posts/${post.postId}/like`);
      expect(res.status).toBe(200);
      expect(await res.json()).toEqual({ liked: false, likeCount: 0 });
    }
    expect(await likes()).toBe(0);
  });

  it('el dueño también puede; el conteo usa la regla de comentarios', async () => {
    expect(await (await send('PUT', `/posts/${post.postId}/like`, beto)).json()).toEqual({ liked: true, likeCount: 1 });
    const carla = await socialAccount(t, `carla_${n}`);
    await like(sql, post.postId, carla.userId);
    await block(sql, ana.userId, carla.userId);
    // Ana no cuenta a Carla (la bloqueó); Beto sí.
    expect(await (await send('PUT', `/posts/${post.postId}/like`)).json()).toEqual({ liked: true, likeCount: 2 });
    expect(await (await send('PUT', `/posts/${post.postId}/like`, beto)).json()).toEqual({ liked: true, likeCount: 3 });
  });

  it('20 PUT a la vez desde dos conexiones → 1', async () => {
    const url = testDatabaseUrl();
    const conns = [createDb(url, { max: 10, onnotice: () => {} }), createDb(url, { max: 10, onnotice: () => {} })];
    try {
      const results = await Promise.all(Array.from({ length: 20 }, (_, i) => setLike(conns[i % 2]!.db, ana.userId, post.postId, true)));
      for (const r of results) expect(r).toEqual({ state: { liked: true, likeCount: 1 } });
      expect(await likes()).toBe(1);
    } finally {
      await Promise.all(conns.map((d) => d.client.end()));
    }
  });

  it('límite postLike: el 61.º en un minuto → 429 antes de consultar nada', async () => {
    const limited = buildTestApp({ db, photoStorage: null, photoCollector: null });
    for (let i = 0; i < 60; i++) expect((await send(i % 2 ? 'DELETE' : 'PUT', `/posts/${post.postId}/like`, ana, limited.app)).status).toBe(200);
    const res = await send('PUT', `/posts/${post.postId}/like`, ana, limited.app);
    expect(res.status).toBe(429);
    expect(res.headers.get('retry-after')).toMatch(/^\d+$/);
  });
});

describe('ocultar', () => {
  it('204 idempotente; deja de verla solo quien oculta (timeline y detalle)', async () => {
    const carla = await socialAccount(t, `carla_${n}`);
    await makeFriends(sql, carla.userId, beto.userId);
    for (let i = 0; i < 2; i++) expect((await send('POST', `/posts/${post.postId}/hide`)).status).toBe(204);
    const [h] = await sql<{ n: number }[]>`SELECT count(*)::int AS n FROM hidden_posts WHERE post_id = ${post.postId}`;
    expect(h!.n).toBe(1);
    expect((await get(t, ana.accessToken, '/timeline')).json.items).toEqual([]);
    expect((await get(t, ana.accessToken, `/posts/${post.postId}`)).text).toBe(NOT_FOUND_BODY);
    expect((await get(t, carla.accessToken, '/timeline')).json.items).toHaveLength(1);
    // Ya oculta: dar me gusta, 404 uniforme (ya no tiene acceso); ocultar otra vez, 204 (idempotente).
    expect(await (await send('PUT', `/posts/${post.postId}/like`)).text()).toBe(NOT_FOUND_BODY);
  });

  it('la propia → 404 uniforme', async () => {
    const res = await send('POST', `/posts/${post.postId}/hide`, beto);
    expect(res.status).toBe(404);
    expect(await res.text()).toBe(NOT_FOUND_BODY);
    const [h] = await sql<{ n: number }[]>`SELECT count(*)::int AS n FROM hidden_posts`;
    expect(h!.n).toBe(0);
  });
});

describe('sin acceso → 404 uniforme y nada cambia', () => {
  for (const c of noAccessCases) {
    it(`${c.name}: me gusta, quitarlo y ocultar`, async () => {
      const postId = await c.setup({ sql, viewer: ana.userId, author: beto.userId, post });
      // Ocultar otra vez la que ya oculté es idempotente (204, en el test de ocultar).
      const leaves = [['PUT', 'like'], ['DELETE', 'like'], ...(c.name === 'oculta por mí' ? [] : [['POST', 'hide']])] as const;
      for (const [method, leaf] of leaves) {
        const res = await send(method, `/posts/${postId}/${leaf}`);
        expect(res.status, `${method} ${leaf}`).toBe(404);
        expect(await res.text()).toBe(NOT_FOUND_BODY);
      }
      const [r] = await sql<{ l: number; h: number }[]>`
        SELECT (SELECT count(*)::int FROM post_likes) AS l, (SELECT count(*)::int FROM hidden_posts WHERE user_id = ${ana.userId}) AS h`;
      expect(r!.l).toBe(0);
      expect(r!.h).toBe(c.name === 'oculta por mí' ? 1 : 0);
    });
  }

  it('quien llama con lo social apagado → 403', async () => {
    await sql`UPDATE users SET social_enabled = false WHERE id = ${ana.userId}`;
    for (const [method, leaf] of [['PUT', 'like'], ['DELETE', 'like'], ['POST', 'hide']] as const) {
      expect((await send(method, `/posts/${post.postId}/${leaf}`)).status).toBe(403);
    }
  });
});
