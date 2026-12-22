// Recolección de fotos (spec 009, T007; research R5; SC-007). Test-primero con el almacenamiento en
// memoria (nunca R2 real). Un objeto se borra del almacenamiento y de photo_objects cuando ningún
// completado lo referencia y además fue enlazado, falló su subida o tiene más de 1 hora: da igual por qué
// quedó sin referencia (retirar, desmarcar, sustituir, quitar, borrar la tarea, la purga de 90 días o
// borrar la cuenta). Una pasada inmediata tras cada cambio y un barrido periódico.
import { randomBytes } from 'node:crypto';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { createDb, type Database } from '../../src/db/client.js';
import { createLogger } from '../../src/lib/logger.js';
import { SlidingWindowLimiter } from '../../src/lib/rate-limit.js';
import { collectPhotos, PhotoCollector } from '../../src/photos/gc.js';
import { MemoryPhotoStorage } from '../../src/photos/memory-storage.js';
import { runSyncMaintenance } from '../../src/sync/maintenance.js';
import { registerAccount, type Account } from '../support/accounts.js';
import { buildTestApp, type TestApp } from '../support/app.js';
import { setupTestDb, testDatabaseUrl, truncateAll } from '../support/db.js';
import { bearer, del as httpDel } from '../support/http.js';
import { complete, del, photoObjects, push, seedGroup, seedTask, type CompletionRow } from '../posts/completion-support.js';
import { fotos, leerFoto } from './fotos.js';

const SIMPLE = leerFoto(fotos.casos.find((c) => c.fichero === 'simple-vp8.webp')!);

let db: Database;
let sql: Database['client'];
let storage: MemoryPhotoStorage;
let n = 0;

beforeAll(async () => {
  db = await setupTestDb();
  sql = db.client;
});
beforeEach(async () => {
  await truncateAll(sql);
  storage = new MemoryPhotoStorage();
});
afterAll(async () => {
  await sql.end();
});

const quiet = () => createLogger({ write: () => {} });

/** App con el almacenamiento en memoria; `immediate: false` = sin pasada inmediata (solo el barrido). */
function app(immediate: boolean, logs: string[] = []) {
  let now = 0;
  const logger = createLogger({ write: (l: string) => void logs.push(l) });
  const collector = immediate ? new PhotoCollector(db.db, storage, logger) : null;
  const t = buildTestApp({ db, photoStorage: storage, photoCollector: collector, limiter: new SlidingWindowLimiter(() => (now += 600_000)) });
  return { t, collector };
}

async function upload(t: TestApp, who: Account, id: string) {
  const res = await t.app.request(`/api/v1/me/completions/${id}/photo`, {
    method: 'PUT',
    headers: { ...bearer(who.accessToken), 'content-type': 'image/webp' },
    body: SIMPLE,
  });
  expect(res.status, await res.clone().text()).toBe(200);
  return (await sql<{ photo_key: string }[]>`SELECT photo_key FROM task_completions WHERE id = ${id}`)[0]!.photo_key;
}

const put = (t: TestApp, who: Account, path: string) =>
  t.app.request(`/api/v1${path}`, { method: 'PUT', headers: bearer(who.accessToken) });

async function keysOf(ownerId: string): Promise<string[]> {
  // Orden en JS, no ORDER BY: la colación de la base no ordena '-', '_' y mayúsculas como sort().
  return (await sql<{ key: string }[]>`SELECT key FROM photo_objects WHERE owner_id = ${ownerId}`).map((r) => r.key).sort();
}

/** Una cuenta con un completado publicado con foto por cada camino que deja la foto sin referencia. */
async function scenario(t: TestApp) {
  const ana = await registerAccount(t, `ana${++n}@example.com`);
  const group = await seedGroup(t, sql, ana);
  const task = await seedTask(t, ana, group);
  const doomed = await seedTask(t, ana, group);
  const c: CompletionRow[] = [];
  for (let k = 1; k <= 6; k++) c.push(await complete(t, ana, task, k, { publish: true }));
  const onDoomed = await complete(t, ana, doomed, 1, { publish: true });
  const keep = await complete(t, ana, task, 7, { publish: true });
  const keys: Record<string, string> = {};
  for (const [name, row] of [
    ['retirar', c[0]],
    ['desmarcar', c[1]],
    ['sustituir', c[2]],
    ['quitar', c[3]],
    ['purga', c[4]],
    ['borrarTarea', onDoomed],
    ['sigue', keep],
  ] as const) {
    keys[name] = await upload(t, ana, row!.id);
  }
  return { ana, task, doomed, c, onDoomed, keep, keys };
}

describe('una pasada recoge las fotos sin referencia, sea cual sea el camino', () => {
  it('retirar, desmarcar por push, sustituir, quitar, borrar la tarea y la purga de 90 días; la enlazada se queda', async () => {
    const { t } = app(false);
    const s = await scenario(t);
    const { ana, c, keys } = s;
    expect((await httpDel(t.app, `/me/completions/${c[0]!.id}/publication`, bearer(ana.accessToken))).status).toBe(200);
    const [v1] = await sql<{ version: number }[]>`SELECT version FROM task_completions WHERE id = ${c[1]!.id}`;
    expect((await push(t, ana, [del('taskCompletion', c[1]!.id, v1!.version)]))[0]!.status).toBe('applied');
    const replacement = await upload(t, ana, c[2]!.id);
    expect((await httpDel(t.app, `/me/completions/${c[3]!.id}/photo`, bearer(ana.accessToken))).status).toBe(200);
    const [v4] = await sql<{ version: number }[]>`SELECT version FROM task_completions WHERE id = ${c[4]!.id}`;
    expect((await push(t, ana, [del('taskCompletion', c[4]!.id, v4!.version)]))[0]!.status).toBe('applied');
    await sql`UPDATE task_completions SET deleted_at = now() - interval '91 days' WHERE id = ${c[4]!.id}`;
    await runSyncMaintenance(db.db);
    expect((await push(t, ana, [del('task', s.doomed)]))[0]!.status).toBe('applied');

    // Sin pasada inmediata, todo sigue en el almacenamiento.
    for (const k of Object.values(keys)) expect(storage.has(k)).toBe(true);
    const result = await collectPhotos(db.db, storage, quiet());
    expect(result).toEqual({ deleted: 6, failed: 0 });
    for (const name of ['retirar', 'desmarcar', 'sustituir', 'quitar', 'purga', 'borrarTarea']) {
      expect(storage.has(keys[name]!), name).toBe(false);
    }
    expect(storage.keys().sort()).toEqual([keys.sigue!, replacement].sort());
    expect(await keysOf(ana.userId)).toEqual([keys.sigue!, replacement].sort());
    // Otra pasada no hace nada.
    expect(await collectPhotos(db.db, storage, quiet())).toEqual({ deleted: 0, failed: 0 });
  });

  it('DELETE FROM users: ninguna foto de la cuenta queda (publicadas y privadas); las de otra cuenta, sí', async () => {
    const { t } = app(false);
    const s = await scenario(t);
    const priv = await complete(t, s.ana, await seedTask(t, s.ana, null), 1);
    const privKey = await upload(t, s.ana, priv.id);
    const bea = await registerAccount(t, `bea${n}@example.com`);
    const beaTask = await seedTask(t, bea, null);
    const beaKey = await upload(t, bea, (await complete(t, bea, beaTask, 1)).id);
    await sql`DELETE FROM users WHERE id = ${s.ana.userId}`;
    await collectPhotos(db.db, storage, quiet());
    for (const k of [...Object.values(s.keys), privKey]) expect(storage.has(k)).toBe(false);
    expect(storage.keys()).toEqual([beaKey]);
    expect((await photoObjects(sql)).map((o) => o.key)).toEqual([beaKey]);
  });
});

describe('qué no se borra', () => {
  it('una foto enlazada nunca; una subida a medias se respeta 1 hora y después se borra; una fallida se borra ya', async () => {
    const { t } = app(false);
    const ana = await registerAccount(t, `ana${++n}@example.com`);
    const c = await complete(t, ana, await seedTask(t, ana, null), 1);
    const linked = await upload(t, ana, c.id);
    // El registro enlazado y referenciado: ni con fecha antigua.
    await sql`UPDATE photo_objects SET created_at = now() - interval '30 days' WHERE key = ${linked}`;
    const half = `p/${randomBytes(16).toString('base64url')}.webp`;
    await sql`INSERT INTO photo_objects (key, owner_id, byte_size) VALUES (${half}, ${ana.userId}, 10)`;
    await storage.put(half, new Uint8Array([1]));
    const failed = `p/${randomBytes(16).toString('base64url')}.webp`;
    await sql`INSERT INTO photo_objects (key, owner_id, byte_size, upload_failed) VALUES (${failed}, ${ana.userId}, 10, true)`;

    expect(await collectPhotos(db.db, storage, quiet())).toEqual({ deleted: 1, failed: 0 });
    expect(storage.has(linked)).toBe(true);
    expect(storage.has(half)).toBe(true);
    expect(await keysOf(ana.userId)).toEqual([half, linked].sort());

    await sql`UPDATE photo_objects SET created_at = now() - interval '59 minutes' WHERE key = ${half}`;
    expect(await collectPhotos(db.db, storage, quiet())).toEqual({ deleted: 0, failed: 0 });
    await sql`UPDATE photo_objects SET created_at = now() - interval '61 minutes' WHERE key = ${half}`;
    expect(await collectPhotos(db.db, storage, quiet())).toEqual({ deleted: 1, failed: 0 });
    expect(storage.keys()).toEqual([linked]);
    expect(await keysOf(ana.userId)).toEqual([linked]);
  });

  it('si el almacenamiento falla al borrar, el registro queda y la siguiente pasada lo borra', async () => {
    const { t } = app(false);
    const ana = await registerAccount(t, `ana${++n}@example.com`);
    const c = await complete(t, ana, await seedTask(t, ana, null), 1);
    const key = await upload(t, ana, c.id);
    expect((await httpDel(t.app, `/me/completions/${c.id}/photo`, bearer(ana.accessToken))).status).toBe(200);
    storage.failDeletes = true;
    expect(await collectPhotos(db.db, storage, quiet())).toEqual({ deleted: 0, failed: 1 });
    expect(await keysOf(ana.userId)).toEqual([key]);
    storage.failDeletes = false;
    expect(await collectPhotos(db.db, storage, quiet())).toEqual({ deleted: 1, failed: 0 });
    expect(storage.keys()).toEqual([]);
    expect(await keysOf(ana.userId)).toEqual([]);
  });
});

describe('lotes y concurrencia', () => {
  it('más de un lote: 250 huérfanas en lotes de 100, todas borradas en una pasada', async () => {
    for (let i = 0; i < 250; i++) {
      const key = `p/${randomBytes(16).toString('base64url')}.webp`;
      await sql`INSERT INTO photo_objects (key, owner_id, byte_size, linked_at) VALUES (${key}, NULL, 10, now())`;
      await storage.put(key, new Uint8Array([1]));
    }
    expect(await collectPhotos(db.db, storage, quiet(), { batchSize: 100 })).toEqual({ deleted: 250, failed: 0 });
    expect(storage.keys()).toEqual([]);
  });

  it('dos pasadas a la vez (dos conexiones) no borran dos veces ni fallan (SKIP LOCKED)', async () => {
    for (let i = 0; i < 120; i++) {
      const key = `p/${randomBytes(16).toString('base64url')}.webp`;
      await sql`INSERT INTO photo_objects (key, owner_id, byte_size, linked_at) VALUES (${key}, NULL, 10, now())`;
      await storage.put(key, new Uint8Array([1]));
    }
    const putCalls = storage.calls.delete;
    const url = testDatabaseUrl();
    const conns = [createDb(url, { max: 2, onnotice: () => {} }), createDb(url, { max: 2, onnotice: () => {} })];
    try {
      const results = await Promise.all(conns.map((c) => collectPhotos(c.db, storage, quiet(), { batchSize: 10 })));
      expect(results.reduce((s, r) => s + r.deleted, 0)).toBe(120);
      expect(results.every((r) => r.failed === 0)).toBe(true);
      expect(storage.calls.delete - putCalls).toBe(120);
      expect(storage.keys()).toEqual([]);
      expect(await photoObjects(sql)).toEqual([]);
    } finally {
      await Promise.all(conns.map((c) => c.client.end()));
    }
  });
});

describe('pasada inmediata (no espera al barrido)', () => {
  it('tras retirar, quitar, sustituir y desmarcar por push, el objeto deja de servirse sin barrido', async () => {
    const logs: string[] = [];
    const { t, collector } = app(true, logs);
    const ana = await registerAccount(t, `ana${++n}@example.com`);
    const task = await seedTask(t, ana, await seedGroup(t, sql, ana));
    const rows: CompletionRow[] = [];
    for (let k = 1; k <= 4; k++) rows.push(await complete(t, ana, task, k, { publish: true }));
    const keys: string[] = [];
    for (const r of rows) keys.push(await upload(t, ana, r.id));
    const urls = keys.map((k) => storage.presignGet(k, 300).url);

    const steps: Array<() => unknown> = [
      () => httpDel(t.app, `/me/completions/${rows[0]!.id}/publication`, bearer(ana.accessToken)),
      () => httpDel(t.app, `/me/completions/${rows[1]!.id}/photo`, bearer(ana.accessToken)),
      () => upload(t, ana, rows[2]!.id),
      async () => {
        const [v] = await sql<{ version: number }[]>`SELECT version FROM task_completions WHERE id = ${rows[3]!.id}`;
        return push(t, ana, [del('taskCompletion', rows[3]!.id, v!.version)]);
      },
    ];
    for (const [i, step] of steps.entries()) {
      await step();
      await collector!.idle();
      expect(storage.serve(urls[i]!), `paso ${i}`).toEqual({ status: 404 });
      expect(await keysOf(ana.userId)).not.toContain(keys[i]);
    }
    // El log de la recolección lleva recuentos, nunca claves.
    expect(logs.some((l) => l.includes('photo_gc'))).toBe(true);
    expect(logs.join('\n')).not.toMatch(/p\/[A-Za-z0-9_-]{22}\.webp/);
  });

  it('publicar o cambiar el comentario no lanza pasadas; varias peticiones seguidas se agrupan', async () => {
    const { t, collector } = app(true);
    const ana = await registerAccount(t, `ana${++n}@example.com`);
    const task = await seedTask(t, ana, await seedGroup(t, sql, ana));
    const c = await complete(t, ana, task, 1);
    await collector!.idle();
    const runsBefore = collector!.runs;
    expect((await put(t, ana, `/me/completions/${c.id}/publication`)).status).toBe(200);
    await collector!.idle();
    expect(collector!.runs).toBe(runsBefore);
    collector!.trigger();
    collector!.trigger();
    collector!.trigger();
    await collector!.idle();
    expect(collector!.runs - runsBefore).toBeLessThanOrEqual(2);
  });
});
