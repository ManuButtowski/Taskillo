// Cuota de fotos contada en photo_uploads (spec 009, T025; data-model.md "Servidor: migración
// 0009_photo_uploads"; research R5 "Cuotas"; decisiones.md 2026-12-17). Test-primero con el
// almacenamiento en memoria (nunca R2 real). El fallo que corrige: la cuota se contaba en photo_objects y
// la recolección borra esas filas, así que subir, quitar y recolectar en bucle no llegaba nunca a 20.
// Ahora cada subida que llega a intentarse contra el almacenamiento deja una fila en photo_uploads (que la
// recolección no toca salvo para purgar lo de más de 24 h): ninguna secuencia de subir, quitar, sustituir
// o fallar permite más de 20 subidas al almacenamiento por usuario en 24 h.
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { createDb, type Database } from '../../src/db/client.js';
import { PHOTO_MAX_BYTES } from '../../src/db/schema.js';
import { createLogger } from '../../src/lib/logger.js';
import { SlidingWindowLimiter } from '../../src/lib/rate-limit.js';
import { collectPhotos, PhotoCollector } from '../../src/photos/gc.js';
import { MemoryPhotoStorage } from '../../src/photos/memory-storage.js';
import { removeCompletionPhoto } from '../../src/posts/publication.js';
import { uploadPhoto } from '../../src/photos/upload.js';
import { registerAccount, type Account } from '../support/accounts.js';
import { buildTestApp, type TestApp } from '../support/app.js';
import { setupTestDb, testDatabaseUrl, truncateAll } from '../support/db.js';
import { bearer, del as httpDel } from '../support/http.js';
import { complete, del, photoObjects, push, seedGroup, seedTask, type CompletionRow } from '../posts/completion-support.js';
import { fotos, leerFoto } from './fotos.js';

let db: Database;
let sql: Database['client'];
let t: TestApp;
let ana: Account;
let storage: MemoryPhotoStorage;
let collector: PhotoCollector;
let n = 0;

const quiet = () => createLogger({ write: () => {} });

beforeAll(async () => {
  db = await setupTestDb();
  sql = db.client;
});
beforeEach(async () => {
  await truncateAll(sql);
  storage = new MemoryPhotoStorage();
  collector = new PhotoCollector(db.db, storage, quiet());
  // Limitador cuyo reloj avanza 10 minutos en cada consulta: el de photoUpload (10/min) no estorba aquí;
  // la cuota de 24 h es lo que se mira.
  let now = 0;
  t = buildTestApp({ db, photoStorage: storage, photoCollector: collector, limiter: new SlidingWindowLimiter(() => (now += 600_000)) });
  ana = await registerAccount(t, `ana${++n}@example.com`);
});
afterAll(async () => {
  await sql.end();
});

const valid = fotos.casos.filter((c) => c.esperado === 'valida');
const invalid = fotos.casos.filter((c) => c.esperado === 'invalid_photo');
const SIMPLE = leerFoto(valid.find((c) => c.fichero === 'simple-vp8.webp')!);

function upload(id: string, body: Uint8Array, who: Account = ana, app = t.app) {
  return app.request(`/api/v1/me/completions/${id}/photo`, {
    method: 'PUT',
    headers: { ...bearer(who.accessToken), 'content-type': 'image/webp' },
    body,
  });
}

function removePhoto(id: string, who: Account = ana) {
  return httpDel(t.app, `/me/completions/${id}/photo`, bearer(who.accessToken));
}

async function myCompletion(k = 1, who: Account = ana): Promise<CompletionRow> {
  const task = await seedTask(t, who, await seedGroup(t, sql, who));
  return complete(t, who, task, k, { comment: 'Hecho', publish: true });
}

async function errorCode(res: Response): Promise<string> {
  return ((await res.json()) as { error: { code: string } }).error.code;
}

async function uploadsOf(userId: string): Promise<number> {
  const [row] = await sql<{ n: number }[]>`SELECT count(*)::int AS n FROM photo_uploads WHERE user_id = ${userId}`;
  return row!.n;
}

/** El estado 429 de la cuota: código photo_quota y Retry-After entero y positivo. */
async function expectQuota(res: Response) {
  expect(res.status).toBe(429);
  expect(await errorCode(res)).toBe('photo_quota');
  const retry = Number(res.headers.get('retry-after'));
  expect(Number.isInteger(retry)).toBe(true);
  expect(retry).toBeGreaterThan(0);
  return retry;
}

/** WebP válido de `total` bytes (VP8 de 1 × 1 con datos de relleno dentro del trozo). */
function bigWebp(total: number): Buffer {
  const vp8 = Buffer.concat([SIMPLE.subarray(20), Buffer.alloc(total - SIMPLE.length)]);
  const b = Buffer.concat([SIMPLE.subarray(0, 20), vp8]);
  b.writeUInt32LE(b.length - 8, 4);
  b.writeUInt32LE(vp8.length, 16);
  return b;
}

/** Subir, quitar y recolectar `times` veces sobre el mismo completado; devuelve los estados de la subida. */
async function uploadRemoveCollectLoop(c: CompletionRow, times: number): Promise<number[]> {
  const statuses: number[] = [];
  for (let i = 0; i < times; i++) {
    const res = await upload(c.id, SIMPLE);
    statuses.push(res.status);
    if (res.status === 429) await expectQuota(res);
    expect((await removePhoto(c.id)).status).toBe(200);
    await collector.idle();
  }
  return statuses;
}

describe('guardia: subir, quitar y recolectar en bucle no se salta la cuota', () => {
  it('25 veces sobre el mismo completado → 200 las 20 primeras y 429 photo_quota con Retry-After de la 21.ª en adelante', async () => {
    const c = await myCompletion();
    const statuses = await uploadRemoveCollectLoop(c, 25);
    expect(statuses).toEqual([...Array<number>(20).fill(200), ...Array<number>(5).fill(429)]);
    expect(storage.calls.put).toBe(20);
    expect(await uploadsOf(ana.userId)).toBe(20);
  });

  it('SC-007 sigue: tras el bucle no queda nada de la cuenta ni en el almacenamiento ni en photo_objects', async () => {
    const c = await myCompletion();
    await uploadRemoveCollectLoop(c, 25);
    await collectPhotos(db.db, storage);
    expect(storage.keys()).toEqual([]);
    expect(await photoObjects(sql)).toEqual([]);
    expect(storage.calls.delete).toBe(20);
  });

  it('sustituir: 20 subidas sobre el mismo completado sin quitar, recolectando entre medias → la 21.ª 429', async () => {
    const c = await myCompletion();
    for (let i = 0; i < 20; i++) {
      expect((await upload(c.id, SIMPLE)).status, `subida ${i + 1}`).toBe(200);
      await collector.idle();
      await collectPhotos(db.db, storage);
    }
    // Solo la última sigue enlazada; las 19 anteriores ya se recolectaron.
    expect(storage.keys()).toHaveLength(1);
    expect(await photoObjects(sql)).toHaveLength(1);
    await expectQuota(await upload(c.id, SIMPLE));
    expect(storage.calls.put).toBe(20);
  });

  it('las fallidas cuentan: 20 subidas con el almacenamiento caído (503) → la 21.ª, ya sano, 429', async () => {
    const c = await myCompletion();
    storage.failPuts = true;
    for (let i = 0; i < 20; i++) {
      const res = await upload(c.id, SIMPLE);
      expect(res.status, `subida ${i + 1}`).toBe(503);
      expect(await errorCode(res)).toBe('photos_unavailable');
      await collector.idle();
    }
    storage.failPuts = false;
    // La recolección ya borró los registros fallidos de photo_objects; la cuota no los olvida.
    expect(await photoObjects(sql)).toEqual([]);
    await expectQuota(await upload(c.id, SIMPLE));
    expect(storage.keys()).toEqual([]);
    expect(await uploadsOf(ana.userId)).toBe(20);
  });

  it('lo rechazado antes de reservar no cuenta: inválidas, 300 001 bytes, completado ajeno y fotos desactivadas', async () => {
    const c = await myCompletion();
    const bea = await registerAccount(t, `bea${n}@example.com`);
    const beas = await myCompletion(1, bea);
    for (let round = 0; round < 3; round++) {
      for (const caso of invalid) expect((await upload(c.id, leerFoto(caso))).status, caso.fichero).toBe(422);
      expect((await upload(c.id, Buffer.concat([bigWebp(PHOTO_MAX_BYTES), Buffer.alloc(1)]))).status).toBe(413);
      expect((await upload(beas.id, SIMPLE)).status).toBe(404);
    }
    let now = 0;
    const off = buildTestApp({ db, photoStorage: null, photoCollector: null, limiter: new SlidingWindowLimiter(() => (now += 600_000)) });
    for (let i = 0; i < 25; i++) expect((await upload(c.id, SIMPLE, ana, off.app)).status).toBe(503);
    expect(await uploadsOf(ana.userId)).toBe(0);
    expect(await uploadsOf(bea.userId)).toBe(0);
    expect(storage.calls.put).toBe(0);
    // Las 20 siguientes, válidas, siguen pasando.
    const statuses = await uploadRemoveCollectLoop(c, 21);
    expect(statuses.filter((s) => s === 200)).toHaveLength(20);
    expect(statuses[20]).toBe(429);
  });

  it('Retry-After = segundos hasta que la fila más antigua cumple 24 h; pasadas, la siguiente vuelve a dar 200', async () => {
    const c = await myCompletion();
    await uploadRemoveCollectLoop(c, 20);
    // La más antigua, hace 23 h y media; las demás, más recientes.
    await sql`UPDATE photo_uploads SET created_at = created_at - interval '23 hours 30 minutes' WHERE user_id = ${ana.userId}`;
    const [oldest] = await sql<{ secs: number }[]>`
      SELECT extract(epoch FROM (min(created_at) + interval '24 hours' - now()))::float AS secs
      FROM photo_uploads WHERE user_id = ${ana.userId}`;
    const retry = await expectQuota(await upload(c.id, SIMPLE));
    expect(retry).toBeGreaterThanOrEqual(Math.floor(oldest!.secs));
    expect(retry).toBeLessThanOrEqual(Math.ceil(oldest!.secs) + 1);
    expect(retry).toBeGreaterThan(1700);
    expect(retry).toBeLessThanOrEqual(1800);
    // Adelantar 24 h todas las filas: salen de la ventana.
    await sql`UPDATE photo_uploads SET created_at = created_at - interval '24 hours' WHERE user_id = ${ana.userId}`;
    expect((await upload(c.id, SIMPLE)).status).toBe(200);
  });

  it('las de otra cuenta no cuentan', async () => {
    const bea = await registerAccount(t, `bea${n}@example.com`);
    const beas = await myCompletion(1, bea);
    for (let i = 0; i < 20; i++) expect((await upload(beas.id, SIMPLE, bea)).status).toBe(200);
    const c = await myCompletion();
    expect((await upload(c.id, SIMPLE)).status).toBe(200);
    await expectQuota(await upload(beas.id, SIMPLE, bea));
  });
});

describe('concurrencia', () => {
  it('con 15 subidas hechas y quitadas (ya recolectadas), 20 a la vez desde dos conexiones → exactamente 5 aceptadas', async () => {
    const first = await myCompletion();
    await uploadRemoveCollectLoop(first, 15);
    await collectPhotos(db.db, storage);
    expect(await photoObjects(sql)).toEqual([]);

    const ids: string[] = [];
    const task = await seedTask(t, ana, await seedGroup(t, sql, ana));
    for (let k = 1; k <= 20; k++) ids.push((await complete(t, ana, task, k + 100)).id);
    const url = testDatabaseUrl();
    const conns = [createDb(url, { max: 10, onnotice: () => {} }), createDb(url, { max: 10, onnotice: () => {} })];
    const logger = quiet();
    try {
      const results = await Promise.all(ids.map((id, i) => uploadPhoto({ db: conns[i % 2]!.db, storage, logger }, ana.userId, id, SIMPLE)));
      const kinds = results.map((r) => r.kind);
      expect(kinds.filter((k) => k === 'ok')).toHaveLength(5);
      expect(kinds.filter((k) => k === 'quota')).toHaveLength(15);
      const [inWindow] = await sql<{ n: number }[]>`
        SELECT count(*)::int AS n FROM photo_uploads WHERE user_id = ${ana.userId} AND created_at > now() - interval '24 hours'`;
      expect(inWindow!.n).toBe(20);
      expect(storage.calls.put).toBe(20);
    } finally {
      await Promise.all(conns.map((d) => d.client.end()));
    }
  });
});

describe('purga y borrado de la cuenta', () => {
  it('una pasada de la recolección borra las filas de photo_uploads de más de 24 h y conserva las demás', async () => {
    const bea = await registerAccount(t, `bea${n}@example.com`);
    for (const [who, hours] of [
      [ana.userId, 25],
      [ana.userId, 24.1],
      [ana.userId, 23.9],
      [ana.userId, 1],
      [bea.userId, 30],
      [bea.userId, 2],
    ] as const) {
      await sql`INSERT INTO photo_uploads (user_id, created_at) VALUES (${who}, now() - make_interval(secs => ${hours * 3600}))`;
    }
    // Sin basura en photo_objects: la purga corre igual al final de la pasada.
    expect(await collectPhotos(db.db, storage)).toEqual({ deleted: 0, failed: 0 });
    const rows = await sql<{ user_id: string; hours: number }[]>`
      SELECT user_id, round(extract(epoch FROM (now() - created_at)) / 3600, 1)::float AS hours
      FROM photo_uploads ORDER BY created_at`;
    expect(rows).toEqual([
      { user_id: ana.userId, hours: 23.9 },
      { user_id: bea.userId, hours: 2 },
      { user_id: ana.userId, hours: 1 },
    ]);
  });

  it('DELETE FROM users borra sus filas de photo_uploads y no las de otros', async () => {
    const bea = await registerAccount(t, `bea${n}@example.com`);
    const c = await myCompletion();
    const beas = await myCompletion(1, bea);
    for (let i = 0; i < 3; i++) {
      expect((await upload(c.id, SIMPLE)).status).toBe(200);
      expect((await upload(beas.id, SIMPLE, bea)).status).toBe(200);
    }
    await collector.idle();
    await sql`DELETE FROM users WHERE id = ${ana.userId}`;
    expect(await uploadsOf(ana.userId)).toBe(0);
    expect(await uploadsOf(bea.userId)).toBe(3);
  });

  it('quitar con la función de dominio y desmarcar tampoco devuelven cuota', async () => {
    const c = await myCompletion();
    for (let i = 0; i < 10; i++) {
      expect((await upload(c.id, SIMPLE)).status).toBe(200);
      expect((await removeCompletionPhoto(db.db, ana.userId, c.id)).kind).toBe('ok');
      await collectPhotos(db.db, storage);
    }
    const task = await seedTask(t, ana, null);
    for (let k = 1; k <= 10; k++) {
      const d = await complete(t, ana, task, k + 200);
      expect((await upload(d.id, SIMPLE)).status).toBe(200);
      await push(t, ana, [del('taskCompletion', d.id, d.version + 1)]);
      // El push lanza su pasada inmediata; una pasada a la vez salta lo que la otra tiene bloqueado.
      await collector.idle();
      await collectPhotos(db.db, storage);
    }
    await collector.idle();
    expect(await photoObjects(sql)).toEqual([]);
    await expectQuota(await upload(c.id, SIMPLE));
  });
});
