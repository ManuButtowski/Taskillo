// Comentarios de una publicación (spec 009, T010; contracts/api.md §4; research R8 y R10). Test-primero
// contra PostgreSQL real: alta idempotente por clientId (T026: el commentId es del servidor y no hay 409),
// guardia del oráculo de existencia (T026), validación del texto (recortado, de 1
// a 500 puntos de código, sin caracteres de control salvo el salto de línea, guardado tal cual), orden y
// cursor, canDelete, borrar (autor y dueño sí; un tercero, 204 sin efecto), TODOS los casos de
// privacidad.json → comentarios (la función pura y, los que se pueden montar, en la base: lista, conteos y
// cuerpo en bruto), límites y el 404 uniforme sin acceso.
import { randomUUID } from 'node:crypto';
import { v7 as uuidv7 } from 'uuid';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { Database } from '../../src/db/client.js';
import { SlidingWindowLimiter } from '../../src/lib/rate-limit.js';
import { MemoryPhotoStorage } from '../../src/photos/memory-storage.js';
import { isActorVisible } from '../../src/posts/comments.js';
import { NOT_FOUND_BODY } from '../../src/social/not-found.js';
import type { Account } from '../support/accounts.js';
import { buildTestApp, type TestApp } from '../support/app.js';
import { setupTestDb, truncateAll } from '../support/db.js';
import { bearer } from '../support/http.js';
import { privacidad } from '../social/privacidad.js';
import { makeFriends, socialAccount } from '../social/seed-friend.js';
import { block, commentOn, get, insertPost, type SeededPost, type TimelineItem } from './post-support.js';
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

interface CommentOut {
  commentId: string;
  author: { username: string; displayName: string; isMe: boolean };
  body: string;
  createdAt: string;
  canDelete: boolean;
}

function write(body: unknown, who: Account = ana, postId = post.postId, app = t.app) {
  return app.request(`/api/v1/posts/${postId}/comments`, {
    method: 'POST',
    headers: { ...bearer(who.accessToken), 'content-type': 'application/json' },
    body: JSON.stringify(body),
  });
}
function remove(commentId: string, who: Account = ana, postId = post.postId) {
  return t.app.request(`/api/v1/posts/${postId}/comments/${commentId}`, { method: 'DELETE', headers: bearer(who.accessToken) });
}
async function list(who: Account = ana, query = '', postId = post.postId) {
  return get(t, who.accessToken, `/posts/${postId}/comments${query}`);
}
async function count() {
  const [r] = await sql<{ n: number }[]>`SELECT count(*)::int AS n FROM post_comments`;
  return r!.n;
}

describe('escribir', () => {
  it('válido → 201 con el comentario; recortado; emoji, salto de línea y <b> guardados tal cual', async () => {
    const clientId = uuidv7();
    const body = '  ¡Bien! 💪\nMañana <b>voy</b>  ';
    const res = await write({ clientId, body });
    expect(res.status).toBe(201);
    const { comment } = (await res.json()) as { comment: CommentOut };
    // T026: el commentId es del servidor, distinto del clientId, y el clientId no sale en la respuesta.
    const id = comment.commentId;
    expect(id).not.toBe(clientId);
    expect(JSON.stringify(comment)).not.toContain(clientId);
    expect(comment).toEqual({
      commentId: expect.any(String),
      author: { username: ana.username, displayName: expect.any(String), isMe: true },
      body: '¡Bien! 💪\nMañana <b>voy</b>',
      createdAt: expect.any(String),
      canDelete: true,
    });
    const [row] = await sql<{ body: string }[]>`SELECT body FROM post_comments WHERE id = ${id}`;
    expect(row!.body).toBe('¡Bien! 💪\nMañana <b>voy</b>');
  });

  it('500 puntos de código con emojis valen; vacío, solo espacios, 501 o con caracteres de control → 422', async () => {
    const ok500 = '💪'.repeat(250) + 'a'.repeat(250);
    expect([...ok500]).toHaveLength(500);
    expect((await write({ clientId: uuidv7(), body: ok500 })).status).toBe(201);
    for (const body of ['', '   \n  ', '💪'.repeat(501), 'a'.repeat(501), 'hola\u0000', 'hola\rmundo', 'tab\taquí', 'bell\u0007', 'c1\u0085']) {
      const res = await write({ clientId: uuidv7(), body });
      expect(res.status, JSON.stringify(body)).toBe(422);
      const json = (await res.json()) as { error: { code: string; message: string } };
      expect(json.error).toEqual({ code: 'validation_error', message: 'El comentario debe tener entre 1 y 500 caracteres.' });
    }
    // T026: commentId en lugar de clientId (o además) → 422 (.strict()).
    for (const bad of [
      { body: 'x' },
      { clientId: 'nope', body: 'x' },
      { clientId: uuidv7(), body: 3 },
      { clientId: uuidv7(), body: 'x', extra: 1 },
      { commentId: uuidv7(), body: 'x' },
      { clientId: uuidv7(), commentId: uuidv7(), body: 'x' },
    ]) {
      expect((await write(bad)).status, JSON.stringify(bad)).toBe(422);
    }
    expect(await count()).toBe(1);
  });

  it('el mismo clientId de Ana otra vez → 200 con el original (aunque traiga otro texto), sin duplicar; tras borrarlo, 201 nuevo', async () => {
    const clientId = uuidv7();
    const first = await write({ clientId, body: 'Uno' });
    expect(first.status).toBe(201);
    const original = ((await first.json()) as { comment: CommentOut }).comment;
    const again = await write({ clientId, body: 'Otro texto' });
    expect(again.status).toBe(200);
    expect(((await again.json()) as { comment: CommentOut }).comment).toEqual(original);
    expect(await count()).toBe(1);
    expect((await remove(original.commentId)).status).toBe(204);
    expect(await count()).toBe(0);
    const reborn = await write({ clientId, body: 'Tres' });
    expect(reborn.status).toBe(201);
    const fresh = ((await reborn.json()) as { comment: CommentOut }).comment;
    expect(fresh.commentId).not.toBe(original.commentId);
    expect(fresh.body).toBe('Tres');
  });

  it('el mismo clientId de otra persona en la misma publicación → 201: dos comentarios con commentId distintos', async () => {
    const clientId = uuidv7();
    const a = await write({ clientId, body: 'De Ana' }, ana);
    const b = await write({ clientId, body: 'De Beto' }, beto);
    expect([a.status, b.status]).toEqual([201, 201]);
    const ids = [
      ((await a.json()) as { comment: CommentOut }).comment.commentId,
      ((await b.json()) as { comment: CommentOut }).comment.commentId,
    ];
    expect(new Set(ids).size).toBe(2);
    expect(await count()).toBe(2);
  });

  it('10 POST simultáneos con el mismo clientId → una fila, un 201 y nueve 200 con el mismo commentId', async () => {
    const clientId = uuidv7();
    const responses = await Promise.all(Array.from({ length: 10 }, (_, i) => write({ clientId, body: `intento ${i}` })));
    expect(responses.map((r) => r.status).sort()).toEqual([200, 200, 200, 200, 200, 200, 200, 200, 200, 201]);
    const ids = await Promise.all(responses.map(async (r) => ((await r.json()) as { comment: CommentOut }).comment.commentId));
    expect(new Set(ids).size).toBe(1);
    expect(await count()).toBe(1);
  });

  it('DELETE con el commentId del servidor borra; con el clientId en su lugar, 204 sin efecto', async () => {
    const clientId = uuidv7();
    const { comment } = (await (await write({ clientId, body: 'Uno' })).json()) as { comment: CommentOut };
    expect((await remove(clientId)).status).toBe(204);
    expect(await count()).toBe(1);
    expect((await remove(comment.commentId)).status).toBe(204);
    expect(await count()).toBe(0);
  });

  it('límite postComment: el 11.º en un minuto → 429 con el texto del contrato', async () => {
    const limited = buildTestApp({ db, photoStorage: null, photoCollector: null });
    for (let i = 0; i < 10; i++) expect((await write({ clientId: uuidv7(), body: `c${i}` }, ana, post.postId, limited.app)).status).toBe(201);
    const res = await write({ clientId: uuidv7(), body: 'once' }, ana, post.postId, limited.app);
    expect(res.status).toBe(429);
    expect(res.headers.get('retry-after')).toMatch(/^\d+$/);
    expect(((await res.json()) as { error: { message: string } }).error.message).toBe(
      'Has escrito muchos comentarios seguidos. Espera un momento.',
    );
  });

  it('límite postCommentDay: el 201.º en un día → 429 aunque cada minuto vaya despacio', async () => {
    let now = 0;
    // Reloj que avanza 7 segundos por consulta: nunca 10 en un minuto, pero 201 en menos de un día.
    const slow = buildTestApp({ db, photoStorage: null, photoCollector: null, limiter: new SlidingWindowLimiter(() => (now += 7_000)) });
    for (let i = 0; i < 200; i++) expect((await write({ clientId: uuidv7(), body: `c${i}` }, ana, post.postId, slow.app)).status).toBe(201);
    expect((await write({ clientId: uuidv7(), body: 'tope' }, ana, post.postId, slow.app)).status).toBe(429);
  });
});

/** Forma de una respuesta: estado, cabeceras (salvo Date) y claves del cuerpo con el tipo de cada valor. */
async function shapeOf(res: Response) {
  const typed = (v: unknown): unknown =>
    v !== null && typeof v === 'object' ? Object.fromEntries(Object.entries(v).sort().map(([k, x]) => [k, typed(x)])) : typeof v;
  const headers = [...res.headers.entries()].filter(([k]) => k.toLowerCase() !== 'date').sort();
  const json = (await res.json()) as { comment: CommentOut };
  return { shape: JSON.stringify({ status: res.status, headers, body: typed(json) }), comment: json.comment };
}

describe('guardia del oráculo de existencia (T026; QA bloque 3, hallazgo 1)', () => {
  // Ana comenta P1 (de Beto) y Carla también. Ana pierde el acceso a P1 de cada forma posible. Después, en
  // publicaciones de Eva que sí ve, manda un clientId igual al de su comentario en P1, igual al commentId de
  // ese comentario y al del de Carla: la respuesta tiene la misma forma que con un clientId cualquiera (201
  // y un comentario nuevo), antes y después de retirar, desmarcar o borrar la tarea de P1 y de borrar la
  // cuenta de Carla. Nunca 409.
  const losses = ['el autor me bloqueó', 'lo bloqueé yo', 'sin amistad', 'grupo no visible', 'autor con lo social apagado', 'oculta por mí'];
  const ends = ['retirar', 'desmarcar', 'borrar la tarea'] as const;
  for (const [i, loss] of losses.entries()) {
    const end = ends[i % ends.length]!;
    it(`${loss}; después, ${end} P1 y borrar la cuenta de Carla`, async () => {
      const eva = await socialAccount(t, `eva_${n}`);
      const carla = await socialAccount(t, `carla_${n}`);
      await makeFriends(sql, ana.userId, eva.userId);
      await makeFriends(sql, carla.userId, beto.userId);
      const clientId = uuidv7();
      const mine = await write({ clientId, body: 'De Ana en P1' });
      expect(mine.status).toBe(201);
      const mineId = ((await mine.json()) as { comment: CommentOut }).comment.commentId;
      const carlas = await commentOn(sql, post.postId, carla.userId, 'De Carla en P1');
      const lose = noAccessCases.find((c) => c.name === loss)!;
      expect(await lose.setup({ sql, viewer: ana.userId, author: beto.userId, post })).toBe(post.postId);
      expect((await get(t, ana.accessToken, `/posts/${post.postId}`)).status).toBe(404);

      const phase = async (label: string) => {
        // Cada fase en una publicación nueva de Eva: la referencia es un clientId cualquiera.
        const pe = await insertPost(sql, eva.userId);
        const ref = await shapeOf(await write({ clientId: uuidv7(), body: 'Referencia' }, ana, pe.postId));
        expect(ref.shape, label).toContain('"status":201');
        for (const [what, id] of [
          ['clientId de mi comentario en P1', clientId],
          ['commentId de mi comentario en P1', mineId],
          ['commentId del comentario de Carla en P1', carlas],
        ] as const) {
          const res = await write({ clientId: id, body: 'Hola Eva' }, ana, pe.postId);
          expect(res.status, `${label} · ${what}`).toBe(201);
          const got = await shapeOf(res);
          expect(got.shape, `${label} · ${what}`).toBe(ref.shape);
          expect(got.comment.body).toBe('Hola Eva');
          expect([mineId, carlas]).not.toContain(got.comment.commentId);
        }
      };
      await phase('sin acceso a P1');
      if (end === 'retirar') {
        await sql`UPDATE task_completions SET published_at = NULL, post_id = NULL WHERE id = ${post.completionId}`;
      } else if (end === 'desmarcar') {
        await sql`UPDATE task_completions SET deleted_at = now() WHERE id = ${post.completionId}`;
      } else {
        await sql`UPDATE tasks SET deleted_at = now() WHERE id = ${post.taskId}`;
        await sql`UPDATE task_completions SET published_at = NULL, post_id = NULL WHERE id = ${post.completionId}`;
      }
      await phase(`tras ${end} P1`);
      await sql`DELETE FROM users WHERE id = ${carla.userId}`;
      await phase('tras borrar la cuenta de Carla');
    });
  }
});

describe('leer', () => {
  it('orden cronológico (createdAt, commentId) y cursor de 50 en 50 sin repetidos ni huecos', async () => {
    const base = Date.parse('2026-12-17T08:00:00.000Z');
    const ids: string[] = [];
    for (let i = 0; i < 120; i++) {
      // Dos a dos en el mismo instante (con microsegundos), para el desempate por id.
      ids.push(await commentOn(sql, post.postId, i % 2 ? beto.userId : ana.userId, `c${i}`, new Date(base + Math.floor(i / 2) * 1000)));
    }
    await sql`UPDATE post_comments SET created_at = created_at + interval '123 microseconds'`;
    const expected = (await sql<{ id: string }[]>`SELECT id FROM post_comments ORDER BY created_at, id`).map((r) => r.id);
    const seen: string[] = [];
    let cursor: string | null = null;
    let pages = 0;
    do {
      const r = await list(ana, cursor ? `?cursor=${cursor}` : '');
      expect(r.status).toBe(200);
      const body = r.json as unknown as { items: CommentOut[]; nextCursor: string | null };
      expect(body.items.length).toBeLessThanOrEqual(50);
      seen.push(...body.items.map((c) => c.commentId));
      cursor = body.nextCursor;
      pages++;
    } while (cursor);
    expect(pages).toBe(3);
    expect(seen).toEqual(expected);
    expect((await list(ana, '?cursor=basura!')).status).toBe(422);
    expect((await list(ana, '?limit=51')).status).toBe(422);
    expect(((await list(ana, '?limit=5')).json.items as CommentOut[]).length).toBe(5);
  });

  it('canDelete: el autor del comentario y el dueño de la publicación; isMe solo en los míos; sin ids de personas', async () => {
    const carla = await socialAccount(t, `carla_${n}`);
    await makeFriends(sql, carla.userId, beto.userId);
    await commentOn(sql, post.postId, ana.userId, 'De Ana');
    await commentOn(sql, post.postId, carla.userId, 'De Carla');
    const byAna = (await list(ana)).json.items as CommentOut[];
    expect(byAna.map((c) => [c.body, c.canDelete, c.author.isMe])).toEqual([
      ['De Ana', true, true],
      ['De Carla', false, false],
    ]);
    const byBeto = (await list(beto)).json.items as CommentOut[];
    expect(byBeto.map((c) => c.canDelete)).toEqual([true, true]);
    const raw = (await list(beto)).text;
    for (const id of [ana.userId, carla.userId, beto.userId, post.completionId]) expect(raw).not.toContain(id);
  });
});

describe('borrar', () => {
  it('autor del comentario sí, dueño de la publicación sí, un tercero 204 sin efecto; inexistente o mal formado, 204', async () => {
    const carla = await socialAccount(t, `carla_${n}`);
    await makeFriends(sql, carla.userId, beto.userId);
    const mine = await commentOn(sql, post.postId, ana.userId, 'De Ana');
    const carlas = await commentOn(sql, post.postId, carla.userId, 'De Carla');
    expect((await remove(carlas, ana)).status).toBe(204);
    expect(await count()).toBe(2);
    expect((await remove(mine, ana)).status).toBe(204);
    expect(await count()).toBe(1);
    expect((await remove(carlas, beto)).status).toBe(204);
    expect(await count()).toBe(0);
    for (const id of [randomUUID(), 'nope']) expect((await remove(id, ana)).status).toBe(204);
  });

  it('un comentario de otra publicación no se borra por esta ruta', async () => {
    const other = await insertPost(sql, beto.userId);
    const c = await commentOn(sql, other.postId, ana.userId, 'Otra');
    expect((await remove(c, ana, post.postId)).status).toBe(204);
    expect(await count()).toBe(1);
  });
});

describe('privacidad.json → comentarios', () => {
  it('la función pura cumple todos los casos', () => {
    for (const c of privacidad.comentarios) {
      expect(isActorVisible(c.hechos), c.nombre).toBe(c.esperado === 'visible');
    }
  });

  for (const c of privacidad.comentarios) {
    // Un comentario mío con lo social apagado o con un bloqueo con el dueño no se puede montar: quien mira
    // no tendría acceso a la publicación (403 o 404). Lo cubre la función pura.
    const mountable = !c.hechos.esMio || (c.hechos.autorSocial && c.hechos.bloqueoConDuenio === 'ninguno');
    it.runIf(mountable)(`en la base: ${c.nombre} → ${c.esperado} (lista, conteos y cuerpo en bruto)`, async () => {
      const h = c.hechos;
      let author = ana;
      if (!h.esMio) {
        author = await socialAccount(t, `comenta_${n}`, h.autorSocial);
        if (h.bloqueoConQuienMira === 'el' || h.bloqueoConQuienMira === 'mutuo') await block(sql, author.userId, ana.userId);
        if (h.bloqueoConQuienMira === 'yo' || h.bloqueoConQuienMira === 'mutuo') await block(sql, ana.userId, author.userId);
        if (h.bloqueoConDuenio === 'el' || h.bloqueoConDuenio === 'mutuo') await block(sql, author.userId, beto.userId);
        if (h.bloqueoConDuenio === 'duenio' || h.bloqueoConDuenio === 'mutuo') await block(sql, beto.userId, author.userId);
      }
      const body = `CENTINELA-${randomUUID().slice(0, 8)}`;
      await commentOn(sql, post.postId, author.userId, body);
      await sql`INSERT INTO post_likes (post_id, user_id) VALUES (${post.postId}, ${author.userId})`;
      const r = await list(ana);
      expect(r.status).toBe(200);
      const visible = c.esperado === 'visible';
      expect((r.json.items as CommentOut[]).map((x) => x.body)).toEqual(visible ? [body] : []);
      if (!visible) {
        expect(r.text).not.toContain(body);
        expect(r.text).not.toContain(author.userId);
      }
      const [item] = (await get(t, ana.accessToken, '/timeline')).json.items as TimelineItem[];
      expect(item).toMatchObject({ commentCount: visible ? 1 : 0, likeCount: visible ? 1 : 0 });
      const liked = (await (await t.app.request(`/api/v1/posts/${post.postId}/like`, { method: 'DELETE', headers: bearer(ana.accessToken) })).json()) as {
        likeCount: number;
      };
      expect(liked.likeCount).toBe(visible && !h.esMio ? 1 : 0);
    });
  }
});

describe('sin acceso → 404 uniforme y nada cambia', () => {
  for (const c of noAccessCases) {
    it(`${c.name}: ver, escribir y borrar comentarios`, async () => {
      const existing = await commentOn(sql, post.postId, ana.userId, 'Previo');
      const postId = await c.setup({ sql, viewer: ana.userId, author: beto.userId, post });
      const before = await count();
      for (const res of [
        await t.app.request(`/api/v1/posts/${postId}/comments`, { headers: bearer(ana.accessToken) }),
        await write({ clientId: uuidv7(), body: 'Hola' }, ana, postId),
        await remove(existing, ana, postId),
      ]) {
        expect(res.status).toBe(404);
        expect(await res.text()).toBe(NOT_FOUND_BODY);
      }
      expect(await count()).toBe(before);
    });
  }

  it('quien llama con lo social apagado → 403 en las cuatro', async () => {
    await sql`UPDATE users SET social_enabled = false WHERE id = ${ana.userId}`;
    expect((await list(ana)).status).toBe(403);
    expect((await write({ clientId: uuidv7(), body: 'x' })).status).toBe(403);
    expect((await remove(randomUUID())).status).toBe(403);
  });
});
