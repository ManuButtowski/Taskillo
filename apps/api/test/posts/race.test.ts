// Carreras con la retirada y aislamiento de las lecturas (T027; QA bloque 3, hallazgos 2 y 4; research R7
// "Lectura coherente" y R8; decisiones.md 2026-12-18). Test-primero contra PostgreSQL real:
// 1. Bucle de carreras por HTTP: me gusta, comentar, ocultar (otro amigo), detalle, lista de comentarios y
//    retirar a la vez. Cada estado en {200, 201, 204, 404}, nunca 500; cada 404 es el uniforme; y al final
//    no queda nada colgado del post_id retirado.
// 2. Determinista: la publicación se retira (desde otra conexión) justo después de la sentencia de acceso;
//    setLike, addComment y hidePost devuelven { denied: 'not_found' } y no un error.
// 3. Guardia de aislamiento: readTimeline, readPost y listComments piden REPEATABLE READ READ ONLY.
import { v7 as uuidv7 } from 'uuid';
import { afterAll, beforeAll, beforeEach, describe, expect, it, vi } from 'vitest';
import type { Database } from '../../src/db/client.js';
import { SlidingWindowLimiter } from '../../src/lib/rate-limit.js';
import { addComment, listComments } from '../../src/posts/comments.js';
import { hidePost, setLike } from '../../src/posts/likes.js';
import { isPostGone } from '../../src/posts/post-gone.js';
import { readPost, readTimeline } from '../../src/posts/timeline.js';
import { NOT_FOUND_BODY } from '../../src/social/not-found.js';
import type { Account } from '../support/accounts.js';
import { buildTestApp, type TestApp } from '../support/app.js';
import { setupTestDb, truncateAll } from '../support/db.js';
import { bearer } from '../support/http.js';
import { makeFriends, socialAccount } from '../social/seed-friend.js';
import { insertPost } from './post-support.js';

let db: Database;
let sql: Database['client'];
let t: TestApp;
let ana: Account;
let beto: Account;
let carla: Account;
let n = 0;

beforeAll(async () => {
  db = await setupTestDb();
  sql = db.client;
});
beforeEach(async () => {
  await truncateAll(sql);
  let now = 0;
  t = buildTestApp({ db, photoStorage: null, photoCollector: null, limiter: new SlidingWindowLimiter(() => (now += 600_000)) });
  ana = await socialAccount(t, `ana_${++n}`);
  beto = await socialAccount(t, `beto_${n}`);
  carla = await socialAccount(t, `carla_${n}`);
  await makeFriends(sql, ana.userId, beto.userId);
  await makeFriends(sql, carla.userId, beto.userId);
});
afterAll(async () => {
  await sql.end();
});

const json = (who: Account, method: string, body?: unknown): RequestInit => ({
  method,
  headers: { ...bearer(who.accessToken), ...(body === undefined ? {} : { 'content-type': 'application/json' }) },
  ...(body === undefined ? {} : { body: JSON.stringify(body) }),
});

async function leftovers(postId: string) {
  const [r] = await sql<{ likes: number; comments: number; hidden: number }[]>`
    SELECT (SELECT count(*)::int FROM post_likes WHERE post_id = ${postId}) AS likes,
           (SELECT count(*)::int FROM post_comments WHERE post_id = ${postId}) AS comments,
           (SELECT count(*)::int FROM hidden_posts WHERE post_id = ${postId}) AS hidden`;
  return r!;
}

describe('carreras con la retirada (HTTP)', () => {
  it('40 veces: me gusta, comentar, ocultar, detalle, comentarios y retirar a la vez → nunca 500', async () => {
    const statuses = new Map<number, number>();
    for (let i = 0; i < 40; i++) {
      const post = await insertPost(sql, beto.userId);
      const api = (path: string, init: RequestInit) => t.app.request(`/api/v1${path}`, init);
      const responses = await Promise.all([
        api(`/posts/${post.postId}/like`, json(ana, 'PUT')),
        api(`/posts/${post.postId}/comments`, json(ana, 'POST', { clientId: uuidv7(), body: `Hola ${i}` })),
        api(`/posts/${post.postId}/hide`, json(carla, 'POST')),
        api(`/posts/${post.postId}`, json(ana, 'GET')),
        api(`/posts/${post.postId}/comments`, json(carla, 'GET')),
        api(`/me/completions/${post.completionId}/publication`, json(beto, 'DELETE')),
      ]);
      for (const [j, res] of responses.entries()) {
        const text = await res.text();
        statuses.set(res.status, (statuses.get(res.status) ?? 0) + 1);
        expect([200, 201, 204, 404], `vuelta ${i}, petición ${j}: ${res.status} ${text}`).toContain(res.status);
        if (res.status === 404) expect(text, `vuelta ${i}, petición ${j}`).toBe(NOT_FOUND_BODY);
      }
      expect(responses[5]!.status, `vuelta ${i}: la retirada`).toBe(200);
      expect(await leftovers(post.postId), `vuelta ${i}`).toEqual({ likes: 0, comments: 0, hidden: 0 });
    }
    expect(statuses.get(500)).toBeUndefined();
  });
});

/**
 * `db` cuyo ejecutor, tras la primera sentencia de la transacción (la de `resolveAccess`), retira la
 * publicación desde otra conexión: el acceso dijo que sí y la escritura llega con la publicación retirada.
 */
function retiringAfterAccess(completionId: string, { dropOptions = false } = {}): Database['db'] {
  return new Proxy(db.db, {
    get(target, prop, receiver) {
      if (prop !== 'transaction') return Reflect.get(target, prop, receiver);
      return (fn: (tx: unknown) => Promise<unknown>, options?: unknown) =>
        target.transaction(async (tx) => {
          let statements = 0;
          const spied = new Proxy(tx, {
            get(txTarget, txProp, txReceiver) {
              const value = Reflect.get(txTarget, txProp, txReceiver) as unknown;
              if (txProp !== 'execute' || typeof value !== 'function') return value;
              return async (...args: unknown[]) => {
                const result = await (value as (...a: unknown[]) => Promise<unknown>).apply(txTarget, args);
                if (++statements === 1) {
                  await sql`UPDATE task_completions SET published_at = NULL, post_id = NULL WHERE id = ${completionId}`;
                }
                return result;
              };
            },
          });
          return fn(spied);
        }, (dropOptions ? undefined : options) as never);
    },
  });
}

describe('retirada entre el acceso y la escritura (determinista)', () => {
  it('setLike → { denied: not_found }', async () => {
    const post = await insertPost(sql, beto.userId);
    expect(await setLike(retiringAfterAccess(post.completionId), ana.userId, post.postId, true)).toEqual({ denied: 'not_found' });
    expect(await leftovers(post.postId)).toEqual({ likes: 0, comments: 0, hidden: 0 });
  });

  it('addComment → { denied: not_found }', async () => {
    const post = await insertPost(sql, beto.userId);
    expect(await addComment(retiringAfterAccess(post.completionId), ana.userId, post.postId, uuidv7(), 'Hola')).toEqual({
      denied: 'not_found',
    });
    expect(await leftovers(post.postId)).toEqual({ likes: 0, comments: 0, hidden: 0 });
  });

  it('hidePost → { denied: not_found }', async () => {
    const post = await insertPost(sql, beto.userId);
    expect(await hidePost(retiringAfterAccess(post.completionId), carla.userId, post.postId)).toEqual({ denied: 'not_found' });
    expect(await leftovers(post.postId)).toEqual({ likes: 0, comments: 0, hidden: 0 });
  });

  it('readPost sin fila (lectura sin REPEATABLE READ y retirada en medio) → { denied: not_found }, no un error', async () => {
    const post = await insertPost(sql, beto.userId);
    const out = await readPost(retiringAfterAccess(post.completionId, { dropOptions: true }), null, ana.userId, post.postId);
    expect(out).toEqual({ denied: 'not_found' });
  });

  it('cualquier otro error sigue subiendo (no se traduce a 404)', async () => {
    const post = await insertPost(sql, beto.userId);
    const broken = new Proxy(db.db, {
      get(target, prop, receiver) {
        if (prop !== 'transaction') return Reflect.get(target, prop, receiver);
        return () => Promise.reject(Object.assign(new Error('otra FK'), { code: '23503', constraint_name: 'post_likes_user_fkey' }));
      },
    });
    await expect(setLike(broken, ana.userId, post.postId, true)).rejects.toThrow('otra FK');
    await expect(hidePost(broken, carla.userId, post.postId)).rejects.toThrow('otra FK');
    await expect(addComment(broken, ana.userId, post.postId, uuidv7(), 'Hola')).rejects.toThrow('otra FK');
  });
});

describe('isPostGone: solo las FK de la publicación (QA de la segunda revisión del bloque 3, leve 1)', () => {
  it('de todas las FK de post_likes, post_comments y hidden_posts (leídas de la base), solo las tres *_post_fkey', async () => {
    const rows = await sql<{ conname: string }[]>`
      SELECT conname FROM pg_constraint
      WHERE contype = 'f' AND conrelid IN ('post_likes'::regclass, 'post_comments'::regclass, 'hidden_posts'::regclass)
      ORDER BY conname`;
    const names = rows.map((r) => r.conname);
    expect(names.length).toBeGreaterThanOrEqual(6);
    const translated = names.filter((name) => {
      const err = { code: '23503', constraint_name: name };
      const direct = isPostGone(err);
      // También envuelta en una causa (como la envuelve drizzle).
      expect(isPostGone(new Error('consulta', { cause: err })), name).toBe(direct);
      return direct;
    });
    expect(translated).toEqual(['hidden_posts_post_fkey', 'post_comments_post_fkey', 'post_likes_post_fkey']);
    // Otro código con el mismo nombre de restricción no cuenta.
    expect(isPostGone({ code: '23505', constraint_name: 'post_likes_post_fkey' })).toBe(false);
  });
});

describe('guardia de aislamiento de las lecturas (research R7)', () => {
  it('readTimeline, readPost y listComments piden REPEATABLE READ READ ONLY', async () => {
    const post = await insertPost(sql, beto.userId);
    const spy = vi.spyOn(db.db, 'transaction');
    try {
      const expected = { isolationLevel: 'repeatable read', accessMode: 'read only' };
      for (const [name, read] of [
        ['readTimeline', () => readTimeline(db.db, null, ana.userId, null, 20)],
        ['readPost', () => readPost(db.db, null, ana.userId, post.postId)],
        ['listComments', () => listComments(db.db, ana.userId, post.postId, null, 50)],
      ] as const) {
        spy.mockClear();
        await read();
        expect(spy, name).toHaveBeenCalledTimes(1);
        expect(spy.mock.calls[0]![1], name).toEqual(expected);
      }
    } finally {
      spy.mockRestore();
    }
  });
});
