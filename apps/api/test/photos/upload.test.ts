// Subir la foto de mi completado (spec 009, T006; contracts/api.md §2; research R3 y R5; SC-006).
// Test-primero con el almacenamiento en memoria (nunca R2 real): la foto se valida y se sanea ANTES de
// guardar nada; cuota de 20 en 24 h por usuario contada en photo_uploads (T025) bajo un cerrojo; un fallo del
// almacenamiento deja el registro marcado `upload_failed` y responde 503.
import { v7 as uuidv7 } from 'uuid';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { createDb, type Database } from '../../src/db/client.js';
import { PHOTO_MAX_BYTES } from '../../src/db/schema.js';
import { createLogger } from '../../src/lib/logger.js';
import { SlidingWindowLimiter } from '../../src/lib/rate-limit.js';
import { PhotoCollector } from '../../src/photos/gc.js';
import { MemoryPhotoStorage } from '../../src/photos/memory-storage.js';
import { uploadPhoto } from '../../src/photos/upload.js';
import { validateAndSanitizeWebp } from '../../src/photos/webp.js';
import { NOT_FOUND_BODY } from '../../src/social/not-found.js';
import { registerAccount, type Account } from '../support/accounts.js';
import { buildTestApp, type TestApp } from '../support/app.js';
import { setupTestDb, testDatabaseUrl, truncateAll } from '../support/db.js';
import { bearer } from '../support/http.js';
import { complete, dbCompletion, del, photoObjects, push, seedGroup, seedTask, type CompletionRow } from '../posts/completion-support.js';
import { fotos, leerFoto } from './fotos.js';

let db: Database;
let sql: Database['client'];
let t: TestApp;
let ana: Account;
let storage: MemoryPhotoStorage;
let n = 0;

beforeAll(async () => {
  db = await setupTestDb();
  sql = db.client;
});
beforeEach(async () => {
  await truncateAll(sql);
  storage = new MemoryPhotoStorage();
  // Limitador cuyo reloj avanza 10 minutos en cada consulta: los límites por minuto no estorban aquí
  // (el de photoUpload tiene su propio test, con el limitador de siempre).
  let now = 0;
  // Sin pasadas inmediatas de la recolección: aquí se mira la subida; la recolección tiene gc.test.ts.
  t = buildTestApp({ db, photoStorage: storage, photoCollector: null, limiter: new SlidingWindowLimiter(() => (now += 600_000)) });
  ana = await registerAccount(t, `ana${++n}@example.com`);
});
afterAll(async () => {
  await sql.end();
});

const valid = fotos.casos.filter((c) => c.esperado === 'valida');
const invalid = fotos.casos.filter((c) => c.esperado === 'invalid_photo');
const EXIF = leerFoto(valid.find((c) => c.fichero === 'con-exif-gps.webp')!);
const SIMPLE = leerFoto(valid.find((c) => c.fichero === 'simple-vp8.webp')!);

/** WebP válido de `total` bytes (VP8 de 1 × 1 con datos de relleno dentro del trozo). */
function bigWebp(total: number): Buffer {
  const vp8 = Buffer.concat([SIMPLE.subarray(20), Buffer.alloc(total - SIMPLE.length)]);
  const b = Buffer.concat([SIMPLE.subarray(0, 20), vp8]);
  b.writeUInt32LE(b.length - 8, 4);
  b.writeUInt32LE(vp8.length, 16);
  return b;
}

function upload(id: string, body: Uint8Array | ReadableStream<Uint8Array>, headers: Record<string, string> = { 'content-type': 'image/webp' }, who: Account = ana, app = t.app) {
  return app.request(`/api/v1/me/completions/${id}/photo`, {
    method: 'PUT',
    headers: { ...bearer(who.accessToken), ...headers },
    body,
    // Un cuerpo en flujo necesita duplex en Node.
    duplex: 'half',
  } as RequestInit);
}

async function myCompletion(k = 1): Promise<CompletionRow> {
  const task = await seedTask(t, ana, await seedGroup(t, sql, ana));
  return complete(t, ana, task, k, { comment: 'Hecho', publish: true });
}

async function snapshot() {
  return { keys: storage.keys().sort(), objects: await photoObjects(sql), completions: await sql`SELECT * FROM task_completions ORDER BY id` };
}

async function errorCode(res: Response): Promise<string> {
  return ((await res.json()) as { error: { code: string } }).error.code;
}

/** `count` subidas de `ownerId` en photo_uploads (la cuota, T025), hechas hace `hoursAgo` horas. */
async function seedQuota(ownerId: string, count: number, hoursAgo = 1) {
  for (let i = 0; i < count; i++) {
    await sql`INSERT INTO photo_uploads (user_id, created_at)
              VALUES (${ownerId}, now() - make_interval(hours => ${hoursAgo}) + make_interval(secs => ${i}))`;
  }
}

describe('subir', () => {
  it('foto válida → 200 con hasPhoto; se guarda SANEADA con image/webp y su registro enlazado', async () => {
    const c = await myCompletion();
    const res = await upload(c.id, EXIF);
    const text = await res.text();
    expect(res.status, text).toBe(200);
    const row = (JSON.parse(text) as { taskCompletion: CompletionRow }).taskCompletion;
    expect(row).toMatchObject({ hasPhoto: true, postId: c.postId, comment: 'Hecho' });
    expect(row.version).toBe(c.version + 1);
    expect(text).not.toMatch(/p\/[A-Za-z0-9_-]{22}\.webp/);

    const [key] = storage.keys();
    const stored = storage.get(key!)!;
    const sanitized = validateAndSanitizeWebp(EXIF);
    if (!sanitized.ok) throw new Error('caso inválido');
    expect(Buffer.from(stored.bytes).equals(Buffer.from(sanitized.bytes))).toBe(true);
    expect(stored.contentType).toBe('image/webp');
    expect(stored.cacheControl).toBe('private, no-store');
    for (const s of ['SECRETO', 'EXIF', 'XMP ']) expect(Buffer.from(stored.bytes).toString('latin1')).not.toContain(s);
    expect(await photoObjects(sql)).toEqual([{ key, owner_id: ana.userId, byte_size: stored.bytes.length, linked: true, upload_failed: false }]);
    expect((await dbCompletion(sql, c.id))!.photo_key).toBe(key);
  });

  it('cada fichero válido de fotos.json se acepta; también uno de 300 000 bytes (el tope global de 64 KB no se aplica)', async () => {
    let k = 0;
    for (const caso of valid) {
      const c = await myCompletion(++k);
      expect((await upload(c.id, leerFoto(caso))).status, caso.fichero).toBe(200);
    }
    const c = await myCompletion(++k);
    const big = bigWebp(PHOTO_MAX_BYTES);
    expect(big.length).toBe(PHOTO_MAX_BYTES);
    expect((await upload(c.id, big)).status).toBe(200);
  });

  it('sustituir: la nueva queda enlazada y la anterior sin referencia', async () => {
    const c = await myCompletion();
    expect((await upload(c.id, SIMPLE)).status).toBe(200);
    const first = (await dbCompletion(sql, c.id))!.photo_key!;
    expect((await upload(c.id, EXIF)).status).toBe(200);
    const second = (await dbCompletion(sql, c.id))!.photo_key!;
    expect(second).not.toBe(first);
    const [ref] = await sql<{ n: number }[]>`SELECT count(*)::int AS n FROM task_completions WHERE photo_key = ${first}`;
    expect(ref!.n).toBe(0);
  });

  it('una foto en un completado sin publicar también vale (foto privada)', async () => {
    const task = await seedTask(t, ana, null);
    const c = await complete(t, ana, task, 1);
    const res = await upload(c.id, SIMPLE);
    expect(res.status).toBe(200);
    expect(((await res.json()) as any).taskCompletion).toMatchObject({ hasPhoto: true, publishedAt: null });
  });
});

describe('guardia SC-006: ninguna foto inválida llega a guardarse', () => {
  it('cada fichero inválido de fotos.json → 422 invalid_photo y nada cambia', async () => {
    const c = await myCompletion();
    const before = await snapshot();
    for (const caso of invalid) {
      const res = await upload(c.id, leerFoto(caso));
      expect(res.status, caso.fichero).toBe(422);
      expect(await errorCode(res)).toBe('invalid_photo');
    }
    expect(await snapshot()).toEqual(before);
    expect(storage.calls.put).toBe(0);
  });

  it('300 001 bytes, 2 MB troceado sin Content-Length y Content-Type mentiroso → rechazo y nada cambia', async () => {
    const c = await myCompletion();
    const before = await snapshot();
    const over = Buffer.concat([bigWebp(PHOTO_MAX_BYTES), Buffer.alloc(1)]);
    const res413 = await upload(c.id, over);
    expect(res413.status).toBe(413);
    expect(await errorCode(res413)).toBe('payload_too_large');

    const chunk = Buffer.alloc(64 * 1024, 0x41);
    let sent = 0;
    const stream = new ReadableStream<Uint8Array>({
      pull(ctrl) {
        if (sent >= 2 * 1024 * 1024) return ctrl.close();
        sent += chunk.length;
        ctrl.enqueue(new Uint8Array(chunk));
      },
    });
    const chunked = await upload(c.id, stream, { 'content-type': 'image/webp', 'transfer-encoding': 'chunked' });
    expect(chunked.status).toBe(413);

    // Content-Type de WebP con un PNG, un JPEG o texto dentro; y un WebP con un tipo que miente.
    for (const fichero of ['png-disfrazado.webp', 'jpeg-disfrazado.webp']) {
      const res = await upload(c.id, leerFoto(invalid.find((x) => x.fichero === fichero)!));
      expect(res.status).toBe(422);
    }
    expect((await upload(c.id, Buffer.from('hola, no soy una foto'))).status).toBe(422);
    expect((await upload(c.id, Buffer.alloc(0))).status).toBe(422);
    expect(await snapshot()).toEqual(before);
    expect(storage.calls.put).toBe(0);
    // El tipo declarado no decide: un WebP válido enviado como image/png se valida por sus bytes.
    expect((await upload(c.id, SIMPLE, { 'content-type': 'image/png' })).status).toBe(200);
  });
});

describe('cuota: 20 fotos por usuario en 24 horas', () => {
  it('la 21.ª → 429 photo_quota con Retry-After hasta que sale la más antigua; las fallidas cuentan y las de otros no', async () => {
    const c = await myCompletion();
    const bea = await registerAccount(t, `bea${n}@example.com`);
    await seedQuota(ana.userId, 14, 23);
    await seedQuota(bea.userId, 20, 1);
    await seedQuota(ana.userId, 3, 25); // fuera de la ventana
    // Cinco subidas que fallan en el almacenamiento: también cuentan (T025).
    storage.failPuts = true;
    for (let i = 0; i < 5; i++) expect((await upload(c.id, SIMPLE)).status).toBe(503);
    storage.failPuts = false;
    expect((await upload(c.id, SIMPLE)).status).toBe(200); // la 20.ª
    const before = await snapshot();
    const res = await upload(c.id, EXIF);
    expect(res.status).toBe(429);
    expect(await errorCode(res)).toBe('photo_quota');
    // La más antigua de la ventana se hizo hace 23 h: sale en ~1 h.
    const retry = Number(res.headers.get('retry-after'));
    expect(retry).toBeGreaterThan(3500);
    expect(retry).toBeLessThanOrEqual(3600);
    expect(await snapshot()).toEqual(before);
    // Adelantar el reloj de la base: se mueve la ventana hacia atrás.
    await sql`UPDATE photo_uploads SET created_at = created_at - interval '2 hours' WHERE user_id = ${ana.userId}`;
    expect((await upload(c.id, EXIF)).status).toBe(200);
  });

  it('20 subidas simultáneas desde dos conexiones con 15 ya hechas → exactamente 5 aceptadas', async () => {
    await seedQuota(ana.userId, 15, 1);
    const ids: string[] = [];
    const task = await seedTask(t, ana, await seedGroup(t, sql, ana));
    for (let k = 1; k <= 20; k++) ids.push((await complete(t, ana, task, k)).id);
    const url = testDatabaseUrl();
    const conns = [createDb(url, { max: 10, onnotice: () => {} }), createDb(url, { max: 10, onnotice: () => {} })];
    const logger = createLogger({ write: () => {} });
    try {
      const results = await Promise.all(
        ids.map((id, i) => uploadPhoto({ db: conns[i % 2]!.db, storage, logger }, ana.userId, id, SIMPLE)),
      );
      const kinds = results.map((r) => r.kind);
      expect(kinds.filter((k) => k === 'ok')).toHaveLength(5);
      expect(kinds.filter((k) => k === 'quota')).toHaveLength(15);
      expect(storage.keys()).toHaveLength(5);
      expect(await photoObjects(sql)).toHaveLength(5);
      const [count] = await sql<{ n: number }[]>`SELECT count(*)::int AS n FROM photo_uploads WHERE user_id = ${ana.userId}`;
      expect(count!.n).toBe(20);
    } finally {
      await Promise.all(conns.map((d) => d.client.end()));
    }
  });
});

describe('errores del almacenamiento y fotos desactivadas', () => {
  it('el almacenamiento falla al subir → 503 photos_unavailable, registro upload_failed y el completado sin cambios', async () => {
    const c = await myCompletion();
    const before = await dbCompletion(sql, c.id);
    storage.failPuts = true;
    const res = await upload(c.id, SIMPLE);
    expect(res.status).toBe(503);
    expect(await errorCode(res)).toBe('photos_unavailable');
    expect(await dbCompletion(sql, c.id)).toEqual(before);
    const objs = await photoObjects(sql);
    expect(objs).toHaveLength(1);
    expect(objs[0]).toMatchObject({ upload_failed: true, linked: false, owner_id: ana.userId });
    const [uploads] = await sql<{ n: number }[]>`SELECT count(*)::int AS n FROM photo_uploads WHERE user_id = ${ana.userId}`;
    expect(uploads!.n).toBe(1);
  });

  it('fotos desactivadas → 503 photos_unavailable sin tocar nada', async () => {
    const c = await myCompletion();
    const off = buildTestApp({ db, photoStorage: null, photoCollector: null });
    const res = await upload(c.id, SIMPLE, undefined, ana, off.app);
    expect(res.status).toBe(503);
    expect(await errorCode(res)).toBe('photos_unavailable');
    expect(await photoObjects(sql)).toEqual([]);
  });
});

describe('404 uniforme y límites', () => {
  it('completado de otra cuenta, desmarcado, inexistente o id mal formado → 404 sin guardar nada', async () => {
    const bea = await registerAccount(t, `bea${n}@example.com`);
    const beaTask = await seedTask(t, bea, null);
    const beas = await complete(t, bea, beaTask, 1);
    const c = await myCompletion();
    await push(t, ana, [del('taskCompletion', c.id, c.version)]);
    for (const id of [beas.id, c.id, uuidv7(), 'nope']) {
      const res = await upload(id, SIMPLE);
      expect(res.status).toBe(404);
      expect(await res.text()).toBe(NOT_FOUND_BODY);
    }
    expect(storage.keys()).toEqual([]);
    expect(await photoObjects(sql)).toEqual([]);
  });

  it('photoUpload: más de 10 subidas por minuto → 429 rate_limited', async () => {
    const c = await myCompletion();
    const limited = buildTestApp({ db, photoStorage: storage, photoCollector: null });
    for (let i = 0; i < 10; i++) expect((await upload(c.id, Buffer.from('x'), undefined, ana, limited.app)).status).toBe(422);
    const res = await upload(c.id, SIMPLE, undefined, ana, limited.app);
    expect(res.status).toBe(429);
    expect(await errorCode(res)).toBe('rate_limited');
  });
});

describe('guardia del tope de la subida (photoBody): el cuerpo nunca se lee entero', () => {
  /** Flujo de `total` bytes en trozos de 16 KB que cuenta lo que el servidor llega a pedir. */
  function countingStream(total: number) {
    const chunk = new Uint8Array(16 * 1024).fill(0x41);
    const state = { pulled: 0 };
    const stream = new ReadableStream<Uint8Array>(
      {
        pull(ctrl) {
          if (state.pulled >= total) return ctrl.close();
          state.pulled += chunk.length;
          ctrl.enqueue(chunk);
        },
      },
      { highWaterMark: 0 },
    );
    return { stream, state };
  }

  it('50 MB troceados sin Content-Length → 413 tras leer menos de 400 KB', async () => {
    const c = await myCompletion();
    const { stream, state } = countingStream(50 * 1024 * 1024);
    const res = await upload(c.id, stream, { 'content-type': 'image/webp', 'transfer-encoding': 'chunked' });
    expect(res.status).toBe(413);
    expect(await errorCode(res)).toBe('payload_too_large');
    expect(state.pulled).toBeLessThan(400 * 1024);
    expect(storage.calls.put).toBe(0);
  });

  it('Content-Length: 50000000 → 413 sin leer el cuerpo, aunque lo que llegue sea una foto válida', async () => {
    const c = await myCompletion();
    const before = await snapshot();
    const res = await upload(c.id, SIMPLE, { 'content-type': 'image/webp', 'content-length': '50000000' });
    expect(res.status).toBe(413);
    expect(await errorCode(res)).toBe('payload_too_large');
    expect(await snapshot()).toEqual(before);
    expect(storage.calls.put).toBe(0);
  });
});

describe('subida que acaba en 404 después del PUT', () => {
  it('el completado se desmarca durante el PUT → 404 y la recolección inmediata borra el objeto ya subido', async () => {
    const c = await myCompletion();
    const racing = new MemoryPhotoStorage();
    const put = racing.put.bind(racing);
    racing.put = async (key, bytes) => {
      await put(key, bytes);
      // Entre el PUT y el enlace, otro dispositivo desmarca el completado.
      await sql`UPDATE task_completions SET deleted_at = now() WHERE id = ${c.id}`;
    };
    const collector = new PhotoCollector(db.db, racing, createLogger({ write: () => {} }));
    let now = 0;
    const app = buildTestApp({ db, photoStorage: racing, photoCollector: collector, limiter: new SlidingWindowLimiter(() => (now += 600_000)) });
    const runsBefore = collector.runs;
    const res = await upload(c.id, SIMPLE, undefined, ana, app.app);
    expect(res.status).toBe(404);
    expect(await res.text()).toBe(NOT_FOUND_BODY);
    await collector.idle();
    expect(collector.runs).toBeGreaterThan(runsBefore);
    expect(racing.keys()).toEqual([]);
    expect(await photoObjects(sql)).toEqual([]);
  });
});
