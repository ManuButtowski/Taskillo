// Rutas de mi completado: publicar, retirar, comentario, quitar la foto y URL de la foto (spec 009, T006;
// contracts/api.md §2; research R2 y R5). Test-primero contra PostgreSQL real y la API montada, con el
// almacenamiento en memoria (nunca R2 real). Cada ruta toma el cerrojo de sincronización, pasa por
// sync_touch (nueva version y server_seq), avisa a los otros dispositivos y devuelve la fila; un
// completado de otra cuenta, desmarcado, inexistente o con id mal formado da el 404 uniforme.
import { randomUUID } from 'node:crypto';
import { v7 as uuidv7 } from 'uuid';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { Database } from '../../src/db/client.js';
import { createLogger } from '../../src/lib/logger.js';
import { SlidingWindowLimiter } from '../../src/lib/rate-limit.js';
import { PhotoCollector } from '../../src/photos/gc.js';
import { MemoryPhotoStorage } from '../../src/photos/memory-storage.js';
import type { PushNotifier } from '../../src/push/notifier.js';
import { NOT_FOUND_BODY } from '../../src/social/not-found.js';
import { freshIp, loginBody, registerAccount, type Account } from '../support/accounts.js';
import { buildTestApp, type TestApp } from '../support/app.js';
import { setupTestDb, truncateAll } from '../support/db.js';
import { bearer, del as httpDel, getJson, postJson } from '../support/http.js';
import { complete, dbCompletion, del, photoObjects, pull, push, seedGroup, seedTask, type CompletionRow } from './completion-support.js';
import { textos } from './textos.js';

const ARGON = '$argon2id$v=19$m=19456,t=2,p=1$c2FsdA$aGFzaA';

class RecordingNotifier implements PushNotifier {
  calls: [string, string][] = [];
  async notify(userId: string, familyId: string): Promise<void> {
    this.calls.push([userId, familyId]);
  }
}

let db: Database;
let sql: Database['client'];
let t: TestApp;
let ana: Account;
let notifier: RecordingNotifier;
let clockMs: number;
let storage: MemoryPhotoStorage;
let collector: PhotoCollector;
let n = 0;

beforeAll(async () => {
  db = await setupTestDb();
  sql = db.client;
});
beforeEach(async () => {
  await truncateAll(sql);
  notifier = new RecordingNotifier();
  clockMs = Date.UTC(2026, 11, 17, 10);
  storage = new MemoryPhotoStorage({ now: () => clockMs });
  collector = new PhotoCollector(db.db, storage, createLogger({ write: () => {} }));
  t = buildTestApp({ db, syncNotifier: notifier, photoStorage: storage, photoCollector: collector });
  ana = await registerAccount(t, `ana${++n}@example.com`);
});
afterAll(async () => {
  await sql.end();
});

function put(path: string, body: unknown, who: Account = ana) {
  return t.app.request(`/api/v1${path}`, {
    method: 'PUT',
    headers: { ...bearer(who.accessToken), ...(body === undefined ? {} : { 'content-type': 'application/json' }) },
    ...(body === undefined ? {} : { body: JSON.stringify(body) }),
  });
}
const base = (id: string) => `/me/completions/${id}`;

async function rowOf(res: Response, status = 200): Promise<CompletionRow> {
  const text = await res.text();
  expect(res.status, text).toBe(status);
  return (JSON.parse(text) as { taskCompletion: CompletionRow }).taskCompletion;
}

async function expectNotFound(res: Response) {
  expect(res.status).toBe(404);
  expect(await res.text()).toBe(NOT_FOUND_BODY);
}

async function insertPhoto(ownerId: string, key = `p/${randomUUID().replace(/-/g, '').slice(0, 22)}.webp`) {
  await sql`INSERT INTO photo_objects (key, owner_id, byte_size, linked_at) VALUES (${key}, ${ownerId}, 10, now())`;
  return key;
}

async function publishedWithPhoto(): Promise<{ row: CompletionRow; key: string }> {
  const task = await seedTask(t, ana, await seedGroup(t, sql, ana));
  const row = await complete(t, ana, task, 1, { comment: 'Hecho', publish: true });
  const key = await insertPhoto(ana.userId);
  await storage.put(key, new Uint8Array([1, 2, 3]));
  await sql`UPDATE task_completions SET photo_key = ${key} WHERE id = ${row.id}`;
  return { row: (await pull(t, ana)).taskCompletions.find((r) => r.id === row.id)!, key };
}

describe('PUT …/publication', () => {
  it('grupo visible: 200 con un postId nuevo y la hora del servidor; otra vez → el mismo, sin cambios', async () => {
    const task = await seedTask(t, ana, await seedGroup(t, sql, ana));
    const c = await complete(t, ana, task, 1, { comment: 'Privado' });
    const before = await dbCompletion(sql, c.id);
    notifier.calls.length = 0;
    const row = await rowOf(await put(`${base(c.id)}/publication`, undefined));
    expect(row.postId).toMatch(/^[0-9a-f-]{36}$/);
    expect(row.publishedAt).toMatch(/\.\d{3}Z$/);
    expect(row.comment).toBe('Privado');
    expect(row.version).toBe(before!.version + 1);
    expect(row.serverSeq).toBeGreaterThan(Number(before!.server_seq));
    expect(notifier.calls).toHaveLength(1);

    const again = await rowOf(await put(`${base(c.id)}/publication`, undefined));
    expect(again).toEqual(row);
    expect(notifier.calls).toHaveLength(1);
  });

  it('retirar y volver a publicar da otro postId', async () => {
    const task = await seedTask(t, ana, await seedGroup(t, sql, ana));
    const c = await complete(t, ana, task, 1, { publish: true });
    await rowOf(await httpDel(t.app, `${base(c.id)}/publication`, bearer(ana.accessToken)));
    const again = await rowOf(await put(`${base(c.id)}/publication`, undefined));
    expect(again.postId).not.toBe(c.postId);
  });

  it('grupo no visible, sin grupo, grupo borrado o tarea borrada → 409 group_not_visible sin cambios', async () => {
    const hidden = await seedTask(t, ana, await seedGroup(t, sql, ana, false));
    const none = await seedTask(t, ana, null);
    const gone = await seedGroup(t, sql, ana);
    const goneTask = await seedTask(t, ana, gone);
    const deletedTask = await seedTask(t, ana, await seedGroup(t, sql, ana));
    const cs = [
      await complete(t, ana, hidden, 1),
      await complete(t, ana, none, 1),
      await complete(t, ana, goneTask, 1),
      await complete(t, ana, deletedTask, 1),
    ];
    await sql`UPDATE task_groups SET deleted_at = now() WHERE id = ${gone}`;
    expect((await push(t, ana, [del('task', deletedTask)]))[0]!.status).toBe('applied');
    notifier.calls.length = 0;
    for (const c of cs) {
      const before = await dbCompletion(sql, c.id);
      const res = await put(`${base(c.id)}/publication`, undefined);
      expect(res.status).toBe(409);
      expect(((await res.json()) as any).error.code).toBe('group_not_visible');
      expect(await dbCompletion(sql, c.id)).toEqual(before);
    }
    expect(notifier.calls).toHaveLength(0);
  });
});

describe('DELETE …/publication', () => {
  it('retira: publicación a null, borra me gusta, comentarios y ocultaciones, y quita la foto', async () => {
    const { row, key } = await publishedWithPhoto();
    expect(row.hasPhoto).toBe(true);
    const other = randomUUID();
    await sql`INSERT INTO users (id, email, password_hash, username, display_name) VALUES (${other}, 'o@example.com', ${ARGON}, 'otro', 'Otro')`;
    await sql`INSERT INTO post_likes (post_id, user_id) VALUES (${row.postId}, ${other})`;
    await sql`INSERT INTO post_comments (client_id, post_id, user_id, body) VALUES (${uuidv7()}, ${row.postId}, ${other}, 'Bien')`;
    await sql`INSERT INTO hidden_posts (user_id, post_id) VALUES (${other}, ${row.postId})`;
    notifier.calls.length = 0;

    const out = await rowOf(await httpDel(t.app, `${base(row.id)}/publication`, bearer(ana.accessToken)));
    expect(out).toMatchObject({ publishedAt: null, postId: null, hasPhoto: false, comment: 'Hecho', deletedAt: null });
    expect(out.version).toBe(row.version + 1);
    const [counts] = await sql<{ n: number }[]>`
      SELECT (SELECT count(*) FROM post_likes) + (SELECT count(*) FROM post_comments) + (SELECT count(*) FROM hidden_posts) AS n`;
    expect(Number(counts!.n)).toBe(0);
    // La foto queda sin referencia y la pasada inmediata de la recolección la borra (T007).
    expect((await dbCompletion(sql, row.id))!.photo_key).toBeNull();
    await collector.idle();
    expect(storage.has(key)).toBe(false);
    expect((await photoObjects(sql)).map((o) => o.key)).not.toContain(key);
    expect(notifier.calls).toHaveLength(1);
  });

  it('no publicado → 200 sin cambios (la foto privada se queda)', async () => {
    const task = await seedTask(t, ana, await seedGroup(t, sql, ana));
    const c = await complete(t, ana, task, 1);
    const key = await insertPhoto(ana.userId);
    await sql`UPDATE task_completions SET photo_key = ${key} WHERE id = ${c.id}`;
    const before = await dbCompletion(sql, c.id);
    notifier.calls.length = 0;
    const out = await rowOf(await httpDel(t.app, `${base(c.id)}/publication`, bearer(ana.accessToken)));
    expect(out).toMatchObject({ publishedAt: null, hasPhoto: true });
    expect(await dbCompletion(sql, c.id)).toEqual(before);
    expect(notifier.calls).toHaveLength(0);
  });
});

describe('PUT …/comment', () => {
  it('válido (recortado), null y sin cambios; 201 caracteres o control → 422 sin cambios', async () => {
    const task = await seedTask(t, ana, await seedGroup(t, sql, ana));
    const c = await complete(t, ana, task, 1, { publish: true });
    const set = await rowOf(await put(`${base(c.id)}/comment`, { comment: '  Con lluvia\n😀  ' }));
    expect(set.comment).toBe('Con lluvia\n😀');
    expect(set.postId).toBe(c.postId);
    expect(set.version).toBe(c.version + 1);
    const same = await rowOf(await put(`${base(c.id)}/comment`, { comment: 'Con lluvia\n😀' }));
    expect(same.version).toBe(set.version);
    expect((await rowOf(await put(`${base(c.id)}/comment`, { comment: null }))).comment).toBeNull();
    expect((await rowOf(await put(`${base(c.id)}/comment`, { comment: '   ' }))).comment).toBeNull();
    const before = await dbCompletion(sql, c.id);
    for (const body of [{ comment: 'a'.repeat(201) }, { comment: 'a\tb' }, { comment: 5 }, {}, { comment: 'x', otro: 1 }]) {
      const res = await put(`${base(c.id)}/comment`, body);
      expect(res.status, JSON.stringify(body)).toBe(422);
      expect(((await res.json()) as any).error.code).toBe('validation_error');
    }
    expect(await dbCompletion(sql, c.id)).toEqual(before);
    expect((await rowOf(await put(`${base(c.id)}/comment`, { comment: 'a'.repeat(200) }))).comment).toHaveLength(200);
  });
});

describe('PUT …/comment con cada caso de textos.json (T028)', () => {
  it('el texto normalizado, null o 422 sin cambios', async () => {
    // Más de 30 PUT: un limitador cuyo reloj avanza (el límite completionSocial lo prueba su propio test).
    let now = 0;
    t = buildTestApp({ db, syncNotifier: notifier, photoStorage: storage, photoCollector: collector, limiter: new SlidingWindowLimiter(() => (now += 600_000)) });
    const task = await seedTask(t, ana, await seedGroup(t, sql, ana));
    const c = await complete(t, ana, task, 1, { comment: 'Previo' });
    for (const caso of textos) {
      await put(`${base(c.id)}/comment`, { comment: 'Previo' });
      const before = await dbCompletion(sql, c.id);
      const res = await put(`${base(c.id)}/comment`, { comment: caso.entrada });
      if (caso.completado === 'invalido') {
        expect(res.status, caso.nombre).toBe(422);
        expect(((await res.json()) as { error: { code: string } }).error.code).toBe('validation_error');
        expect(await dbCompletion(sql, c.id), caso.nombre).toEqual(before);
      } else {
        expect((await rowOf(res)).comment, caso.nombre).toBe(caso.completado);
      }
    }
  });
});

describe('DELETE …/photo y GET …/photo', () => {
  it('GET da una URL que sirve la foto y caduca a los 300 s; DELETE la quita; sin foto → 404', async () => {
    const { row, key } = await publishedWithPhoto();
    const res = await getJson(t.app, `${base(row.id)}/photo`, bearer(ana.accessToken));
    expect(res.status).toBe(200);
    const body = (await res.json()) as { url: string; expiresAt: string };
    expect(Object.keys(body).sort()).toEqual(['expiresAt', 'url']);
    expect(new Date(body.expiresAt).getTime()).toBe(clockMs + 300_000);
    expect(storage.serve(body.url)).toMatchObject({ status: 200, body: new Uint8Array([1, 2, 3]) });
    clockMs += 300_000;
    expect(storage.serve(body.url)).toEqual({ status: 403 });

    const out = await rowOf(await httpDel(t.app, `${base(row.id)}/photo`, bearer(ana.accessToken)));
    expect(out).toMatchObject({ hasPhoto: false, postId: row.postId, comment: 'Hecho' });
    expect(out.version).toBe(row.version + 1);
    await collector.idle();
    expect(storage.has(key)).toBe(false);
    expect((await photoObjects(sql)).map((o) => o.key)).not.toContain(key);
    await expectNotFound(await getJson(t.app, `${base(row.id)}/photo`, bearer(ana.accessToken)));
    // Sin foto: DELETE → 200 sin cambios.
    const again = await rowOf(await httpDel(t.app, `${base(row.id)}/photo`, bearer(ana.accessToken)));
    expect(again.version).toBe(out.version);
  });

  it('con las fotos desactivadas, GET …/photo → 404 uniforme', async () => {
    const { row } = await publishedWithPhoto();
    const off = buildTestApp({ db, photoStorage: null, photoCollector: null });
    await expectNotFound(await getJson(off.app, `${base(row.id)}/photo`, bearer(ana.accessToken)));
  });

  it('el completado de otra cuenta CON foto enlazada → 404 uniforme, sin firmar nada (QA de cierre, medio 1)', async () => {
    // Guardia de la comprobación de dueño de `myCompletionPhotoKey`: sin foto, un completado ajeno ya daba 404
    // por no tener clave; aquí la tiene y está en el almacenamiento.
    const { row: anas } = await publishedWithPhoto();
    const bea = await registerAccount(t, `bea${n}@example.com`);
    const beaTask = await seedTask(t, bea, await seedGroup(t, sql, bea));
    const beas = await complete(t, bea, beaTask, 1, { publish: true });
    const key = await insertPhoto(bea.userId);
    await storage.put(key, new Uint8Array([9, 9, 9]));
    await sql`UPDATE task_completions SET photo_key = ${key} WHERE id = ${beas.id}`;

    const ajena = await getJson(t.app, `${base(beas.id)}/photo`, bearer(ana.accessToken));
    const inexistente = await getJson(t.app, `${base(uuidv7())}/photo`, bearer(ana.accessToken));
    expect(ajena.status).toBe(404);
    expect(inexistente.status).toBe(404);
    const cuerpo = await ajena.text();
    expect(cuerpo).toBe(NOT_FOUND_BODY);
    expect(cuerpo).toBe(await inexistente.text());
    expect(cuerpo).not.toContain(key);
    // La propia sigue sirviendo, y la dueña ve la suya.
    expect((await getJson(t.app, `${base(anas.id)}/photo`, bearer(ana.accessToken))).status).toBe(200);
    expect((await getJson(t.app, `${base(beas.id)}/photo`, bearer(bea.accessToken))).status).toBe(200);
  });
});

describe('sincronización: otro dispositivo lo recibe en el pull', () => {
  it('cada ruta sube version y server_seq, y el pull del otro dispositivo trae la fila', async () => {
    const task = await seedTask(t, ana, await seedGroup(t, sql, ana));
    const c = await complete(t, ana, task, 1);
    const login = await postJson(t.app, '/auth/login', loginBody(ana), freshIp());
    const other = { ...ana, accessToken: ((await login.json()) as any).tokens.accessToken };
    let cursor = (await pull(t, other)).cursor;
    notifier.calls.length = 0;
    const steps: Array<() => Response | Promise<Response>> = [
      () => put(`${base(c.id)}/publication`, undefined),
      () => put(`${base(c.id)}/comment`, { comment: 'Nuevo' }),
      () => httpDel(t.app, `${base(c.id)}/publication`, bearer(ana.accessToken)),
    ];
    let lastSeq = 0;
    for (const step of steps) {
      const row = await rowOf(await step());
      expect(row.serverSeq).toBeGreaterThan(lastSeq);
      lastSeq = row.serverSeq;
      const page = await pull(t, other, cursor);
      expect(page.taskCompletions.map((r) => r.id)).toEqual([c.id]);
      expect(page.taskCompletions[0]).toEqual(row);
      cursor = page.cursor;
    }
    const family = (await sql<{ family_id: string }[]>`SELECT family_id FROM sessions WHERE device_id = ${ana.deviceId}`)[0]!.family_id;
    expect(notifier.calls).toEqual(steps.map(() => [ana.userId, family]));
  });
});

describe('404 uniforme', () => {
  it('completado de otra cuenta, desmarcado, inexistente o id mal formado: el mismo 404 en todas las rutas, sin tocar nada', async () => {
    const bea = await registerAccount(t, `bea${n}@example.com`);
    const beaTask = await seedTask(t, bea, await seedGroup(t, sql, bea));
    const beas = await complete(t, bea, beaTask, 1, { publish: true });
    const task = await seedTask(t, ana, await seedGroup(t, sql, ana));
    const unchecked = await complete(t, ana, task, 2, { publish: true });
    await push(t, ana, [del('taskCompletion', unchecked.id, unchecked.version)]);
    const before = await sql`SELECT * FROM task_completions ORDER BY id`;
    notifier.calls.length = 0;
    for (const id of [beas.id, unchecked.id, uuidv7(), 'no-es-un-uuid', beas.postId!]) {
      await expectNotFound(await put(`${base(id)}/publication`, undefined));
      await expectNotFound(await httpDel(t.app, `${base(id)}/publication`, bearer(ana.accessToken)));
      await expectNotFound(await put(`${base(id)}/comment`, { comment: 'x' }));
      await expectNotFound(await httpDel(t.app, `${base(id)}/photo`, bearer(ana.accessToken)));
      await expectNotFound(await getJson(t.app, `${base(id)}/photo`, bearer(ana.accessToken)));
    }
    expect(await sql`SELECT * FROM task_completions ORDER BY id`).toEqual(before);
    expect(notifier.calls).toHaveLength(0);
  });

  it('sin sesión → 401', async () => {
    const res = await t.app.request(`/api/v1${base(uuidv7())}/publication`, { method: 'PUT' });
    expect(res.status).toBe(401);
  });
});

describe('límite completionSocial (30 por minuto)', () => {
  it('la 31.ª petición del minuto da 429 con Retry-After, exista o no el completado', async () => {
    for (let i = 0; i < 30; i++) {
      expect((await put(`${base(uuidv7())}/publication`, undefined)).status).toBe(404);
    }
    const res = await getJson(t.app, `${base(uuidv7())}/photo`, bearer(ana.accessToken));
    expect(res.status).toBe(429);
    expect(res.headers.get('retry-after')).toMatch(/^\d+$/);
  });
});
