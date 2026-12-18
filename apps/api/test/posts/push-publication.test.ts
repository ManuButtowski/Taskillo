// Parte social del completado en la sincronización (spec 009, T003; contracts/api.md §1, research R2;
// privacidad.json → publicar). Test-primero (principio VII) contra PostgreSQL real y la API montada:
// `comment` y `publish` solo se aplican al dar de alta o revivir; publicar exige una tarea viva con un
// grupo vivo y visible; un dispositivo atrasado no vuelve a publicar ni cambia el comentario (guardia);
// el cliente no fija publishedAt, postId, photoKey ni hasPhoto (guardia); desmarcar y borrar la tarea
// retiran; y la fila del pull y de los resultados lleva la parte social, nunca la clave de la foto.
import { randomBytes, randomUUID } from 'node:crypto';
import { v7 as uuidv7 } from 'uuid';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { Database } from '../../src/db/client.js';
import { createLogger } from '../../src/lib/logger.js';
import { PhotoCollector } from '../../src/photos/gc.js';
import { MemoryPhotoStorage } from '../../src/photos/memory-storage.js';
import { canPublish } from '../../src/posts/publish-rule.js';
import { completionId } from '../../src/sync/ids.js';
import { registerAccount, type Account } from '../support/accounts.js';
import { buildTestApp, type TestApp } from '../support/app.js';
import { setupTestDb, truncateAll } from '../support/db.js';
import { bearer, getJson, postJson } from '../support/http.js';
import { privacidad } from '../social/privacidad.js';
import { textos } from './textos.js';
import { fotos, leerFoto } from '../photos/fotos.js';

const ARGON = '$argon2id$v=19$m=19456,t=2,p=1$c2FsdA$aGFzaA';
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;

let db: Database;
let sql: Database['client'];
let t: TestApp;
let ana: Account;
let counter = 0;

beforeAll(async () => {
  db = await setupTestDb();
  sql = db.client;
});
beforeEach(async () => {
  await truncateAll(sql);
  t = buildTestApp({ db });
  ana = await registerAccount(t, `ana${++counter}@example.com`);
});
afterAll(async () => {
  await sql.end();
});

interface CompletionRow {
  id: string;
  comment: string | null;
  publishedAt: string | null;
  postId: string | null;
  hasPhoto: boolean;
  pointsAwarded: number;
  deletedAt: string | null;
  version: number;
  serverSeq: number;
}
interface Result {
  status: string;
  taskCompletion?: CompletionRow | null;
  error?: { code: string };
}

const up = (entity: string, id: string, payload: unknown, baseVersion: number | null = null) => ({
  changeId: uuidv7(),
  entity,
  op: 'upsert',
  id,
  baseVersion,
  [entity]: payload,
});
const del = (entity: string, id: string, baseVersion: number | null = 1) => ({
  changeId: uuidv7(),
  entity,
  op: 'delete',
  id,
  baseVersion,
});

/** Push por HTTP; devuelve los resultados y el cuerpo en bruto. */
async function push(changes: unknown[], who: Account = ana): Promise<{ results: Result[]; raw: string }> {
  const res = await postJson(t.app, '/sync/push', { changes }, bearer(who.accessToken));
  const raw = await res.text();
  expect(res.status, raw).toBe(200);
  return { results: (JSON.parse(raw) as { results: Result[] }).results, raw };
}
async function pushOne(change: unknown): Promise<Result> {
  return (await push([change])).results[0]!;
}

async function pull(since = 0): Promise<{ rows: CompletionRow[]; raw: string }> {
  const res = await getJson(t.app, `/sync/pull?since=${since}`, bearer(ana.accessToken));
  const raw = await res.text();
  expect(res.status, raw).toBe(200);
  return { rows: (JSON.parse(raw) as { taskCompletions: CompletionRow[] }).taskCompletions, raw };
}

const DAILY = {
  title: 'Correr',
  notes: null,
  scheduledDate: null,
  startTime: null,
  durationMinutes: null,
  alarmOffsetMinutes: null,
  alarmTime: null,
  recurrenceType: 'DAILY',
  recurrenceDays: null,
  recurrenceStartDate: '2020-01-01',
  recurrenceEndDate: null,
};

/** Grupo de Ana; `visible` lo pone a mano (el push nunca lo cambia, spec 008). */
async function seedGroup(opts: { visible: boolean; deleted?: boolean }): Promise<string> {
  const id = uuidv7();
  expect((await pushOne(up('taskGroup', id, { name: 'Deporte', colorHex: '#22C55E', icon: null, sortOrder: 0 }))).status).toBe(
    'applied',
  );
  await sql`UPDATE task_groups SET is_visible_to_friends = ${opts.visible} WHERE id = ${id}`;
  // Borrado por SQL: la tarea sigue apuntando al grupo (por push, onDeleted la dejaría sin grupo).
  if (opts.deleted) await sql`UPDATE task_groups SET deleted_at = now() WHERE id = ${id}`;
  return id;
}

async function seedTask(groupId: string | null): Promise<string> {
  const id = uuidv7();
  expect((await pushOne(up('task', id, { ...DAILY, groupId }))).status).toBe('applied');
  return id;
}

/** Tarea de un grupo vivo y visible: se puede publicar. */
async function publishableTask(): Promise<string> {
  return seedTask(await seedGroup({ visible: true }));
}

const occ = (n: number) => new Date(Date.UTC(2026, 0, 1) + n * 86_400_000).toISOString().slice(0, 10);
const cid = (taskId: string, n: number) => completionId(taskId, occ(n));
const at = (n: number) => `${occ(n)}T08:15:30.123Z`;

function complete(taskId: string, n: number, extra: Record<string, unknown> = {}) {
  return up('taskCompletion', cid(taskId, n), { taskId, occurrenceDate: occ(n), completedAt: at(n), ...extra });
}

async function dbRow(id: string) {
  const [row] = await sql<
    {
      comment: string | null;
      published_at: Date | null;
      post_id: string | null;
      photo_key: string | null;
      points_awarded: number;
      version: number;
      server_seq: string;
      deleted: boolean;
    }[]
  >`SELECT comment, published_at, post_id, photo_key, points_awarded, version, server_seq, deleted_at IS NOT NULL AS deleted
    FROM task_completions WHERE id = ${id}`;
  return row;
}

async function insertPhoto(ownerId: string): Promise<string> {
  const key = `p/${randomBytes(16).toString('base64url')}.webp`;
  await sql`INSERT INTO photo_objects (key, owner_id, byte_size, linked_at) VALUES (${key}, ${ownerId}, 1234, now())`;
  return key;
}

async function otherUser(): Promise<string> {
  const id = randomUUID();
  const username = `otro_${++counter}`;
  await sql`INSERT INTO users (id, email, password_hash, username, display_name, social_enabled)
            VALUES (${id}, ${`${username}@example.com`}, ${ARGON}, ${username}, 'Otro', true)`;
  return id;
}

async function socialOf(postId: string) {
  const [row] = await sql<{ likes: number; comments: number; hidden: number }[]>`
    SELECT (SELECT count(*)::int FROM post_likes WHERE post_id = ${postId}) AS likes,
           (SELECT count(*)::int FROM post_comments WHERE post_id = ${postId}) AS comments,
           (SELECT count(*)::int FROM hidden_posts WHERE post_id = ${postId}) AS hidden`;
  return row!;
}

describe('canPublish: casos compartidos de privacidad.json → publicar', () => {
  for (const caso of privacidad.publicar) {
    it(`${caso.nombre} → ${caso.esperado}`, () => {
      const group = caso.grupo === null ? null : { alive: caso.grupo.vivo, visible: caso.grupo.visible };
      expect(canPublish({ taskAlive: caso.tarea.viva, group })).toBe(caso.esperado);
    });
  }
});

describe('alta con comentario y publish', () => {
  it('grupo vivo y visible: publicado con un postId aleatorio, publishedAt en ms y el comentario recortado', async () => {
    const task = await publishableTask();
    const r = await pushOne(complete(task, 1, { comment: '  ¡Por fin!\ncon lluvia  ', publish: true }));
    expect(r.status).toBe('applied');
    const row = r.taskCompletion!;
    expect(row.comment).toBe('¡Por fin!\ncon lluvia');
    expect(row.postId).toMatch(UUID);
    expect(row.postId).not.toBe(row.id);
    expect(row.publishedAt).toMatch(/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/);
    expect(row.hasPhoto).toBe(false);
    const stored = await dbRow(row.id);
    expect(stored!.post_id).toBe(row.postId);
    expect(new Date(stored!.published_at!).toISOString()).toBe(row.publishedAt);
    const [trunc] = await sql<{ truncated: boolean }[]>`
      SELECT published_at = date_trunc('milliseconds', published_at) AS truncated FROM task_completions WHERE id = ${row.id}`;
    expect(trunc!.truncated).toBe(true);
  });

  it('cada publicación lleva un postId distinto', async () => {
    const task = await publishableTask();
    const ids = new Set<string>();
    for (let n = 1; n <= 5; n++) ids.add((await pushOne(complete(task, n, { publish: true }))).taskCompletion!.postId!);
    expect(ids.size).toBe(5);
  });

  it('sin publish (o publish: false) se guarda el comentario sin publicar', async () => {
    const task = await publishableTask();
    for (const extra of [{ comment: 'Solo para mí' }, { comment: 'Solo para mí', publish: false }]) {
      const n = Object.keys(extra).length;
      const row = (await pushOne(complete(task, n, extra))).taskCompletion!;
      expect(row).toMatchObject({ comment: 'Solo para mí', publishedAt: null, postId: null, hasPhoto: false });
    }
  });

  it('el payload de siempre (sin comment ni publish) completa como antes', async () => {
    const task = await publishableTask();
    const r = await pushOne(complete(task, 1));
    expect(r.status).toBe('applied');
    expect(r.taskCompletion).toMatchObject({ comment: null, publishedAt: null, postId: null, hasPhoto: false });
  });

  it('privacidad.json → publicar: cada caso, montado de verdad, publica o se guarda sin publicar', async () => {
    let n = 0;
    for (const caso of privacidad.publicar) {
      // Lo social de quien publica, como dice el caso (ausente = encendido; T035).
      await sql`UPDATE users SET social_enabled = ${caso.autorSocial ?? true} WHERE id = ${ana.userId}`;
      const groupId = caso.grupo === null ? null : await seedGroup({ visible: caso.grupo.visible, deleted: !caso.grupo.vivo });
      const task = await seedTask(groupId);
      if (!caso.tarea.viva) expect((await pushOne(del('task', task))).status).toBe('applied');
      const r = await pushOne(complete(task, ++n, { comment: 'Hecho', publish: true }));
      const id = cid(task, n);
      const stored = await dbRow(id);
      if (!caso.tarea.viva) {
        // La tarea borrada rechaza el completado entero: no hay nada que publicar.
        expect(r.status, caso.nombre).toBe('rejected');
        expect(r.error?.code, caso.nombre).toBe('task_gone');
        expect(stored, caso.nombre).toBeUndefined();
        continue;
      }
      expect(r.status, caso.nombre).toBe('applied');
      expect(r.taskCompletion!.publishedAt !== null, caso.nombre).toBe(caso.esperado);
      expect(stored!.post_id !== null, caso.nombre).toBe(caso.esperado);
      expect(r.taskCompletion!.comment, caso.nombre).toBe('Hecho');
    }
  });

  it('se puede publicar con lo social apagado (nadie lo ve hasta encenderlo)', async () => {
    const [me] = await sql<{ social_enabled: boolean }[]>`SELECT social_enabled FROM users WHERE id = ${ana.userId}`;
    expect(me!.social_enabled).toBe(false);
    const task = await publishableTask();
    expect((await pushOne(complete(task, 1, { publish: true }))).taskCompletion!.postId).toMatch(UUID);
  });
});

describe('comentario: validación', () => {
  it('vacío o solo espacios → null', async () => {
    const task = await publishableTask();
    for (const [n, comment] of [[1, ''], [2, '   '], [3, ' \n '], [4, null]] as const) {
      const r = await pushOne(complete(task, n, { comment }));
      expect(r.status).toBe('applied');
      expect(r.taskCompletion!.comment).toBeNull();
    }
  });

  it('hasta 200 caracteres (puntos de código, con emojis) se admite; 201 → rejected sin escribir nada', async () => {
    const task = await publishableTask();
    expect((await pushOne(complete(task, 1, { comment: 'a'.repeat(200) }))).taskCompletion!.comment).toHaveLength(200);
    expect((await pushOne(complete(task, 2, { comment: '😀'.repeat(200) }))).taskCompletion!.comment).toBe('😀'.repeat(200));
    for (const [n, comment] of [[3, 'a'.repeat(201)], [4, '😀'.repeat(201)]] as const) {
      const r = await pushOne(complete(task, n, { comment, publish: true }));
      expect(r.status).toBe('rejected');
      expect(r.error?.code).toBe('validation_error');
      expect(await dbRow(cid(task, n))).toBeUndefined();
    }
  });

  it('caracteres de control (salvo el salto de línea) o un tipo que no es texto → rejected', async () => {
    const task = await publishableTask();
    let n = 0;
    for (const comment of ['uno\tdos', 'uno\rdos', 'nulo\u0000', 'campana\u0007', 'del\u007f', 42, { a: 1 }]) {
      const r = await pushOne(complete(task, ++n, { comment }));
      expect(r.status, JSON.stringify(comment)).toBe('rejected');
      expect(r.error?.code).toBe('validation_error');
    }
    for (const publish of ['true', 1, null]) {
      const r = await pushOne(complete(task, ++n, { publish }));
      expect(r.status, JSON.stringify(publish)).toBe('rejected');
    }
    // Un comentario con HTML se guarda tal cual: es texto plano.
    expect((await pushOne(complete(task, ++n, { comment: '<b>hola</b>' }))).taskCompletion!.comment).toBe('<b>hola</b>');
  });

  it('cada caso de textos.json (T028): el texto normalizado, null o rejected sin alta', async () => {
    const task = await publishableTask();
    let n = 100;
    for (const caso of textos) {
      const r = await pushOne(complete(task, ++n, { comment: caso.entrada }));
      if (caso.completado === 'invalido') {
        expect(r.status, caso.nombre).toBe('rejected');
        expect(r.error?.code, caso.nombre).toBe('validation_error');
        expect(await dbRow(cid(task, n)), caso.nombre).toBeUndefined();
      } else {
        expect(r.taskCompletion?.comment, caso.nombre).toBe(caso.completado);
      }
    }
  });
});

describe('guardia: un dispositivo atrasado no cambia la parte social de un completado vivo', () => {
  it('publicado: un push con publish: false, sin comment o con otro comentario → unchanged y nada cambia', async () => {
    const task = await publishableTask();
    const first = (await pushOne(complete(task, 1, { comment: 'Original', publish: true }))).taskCompletion!;
    const before = await dbRow(first.id);
    for (const extra of [{ publish: false }, {}, { comment: 'Otro' }, { comment: null }, { comment: 'Otro', publish: true }]) {
      const r = await pushOne(complete(task, 1, extra));
      expect(r.status, JSON.stringify(extra)).toBe('unchanged');
      expect(r.taskCompletion).toMatchObject({ comment: 'Original', postId: first.postId, publishedAt: first.publishedAt });
    }
    expect(await dbRow(first.id)).toEqual(before);
  });

  it('sin publicar: un push con publish: true sobre el completado vivo no lo publica', async () => {
    const task = await publishableTask();
    await pushOne(complete(task, 1, { comment: 'Privado' }));
    const r = await pushOne(complete(task, 1, { comment: 'Privado', publish: true }));
    expect(r.status).toBe('unchanged');
    expect(r.taskCompletion).toMatchObject({ publishedAt: null, postId: null });
  });

  it('retirado: un push del mismo completado con publish: true sigue sin publicar', async () => {
    const task = await publishableTask();
    const first = (await pushOne(complete(task, 1, { comment: 'Hecho', publish: true }))).taskCompletion!;
    // Retirar (la ruta DELETE …/publication llega en la T006): lo que hace, por SQL.
    await sql`UPDATE task_completions SET published_at = NULL, post_id = NULL WHERE id = ${first.id}`;
    const before = await dbRow(first.id);
    const r = await pushOne(complete(task, 1, { comment: 'Hecho', publish: true }));
    expect(r.status).toBe('unchanged');
    expect(r.taskCompletion).toMatchObject({ publishedAt: null, postId: null });
    expect(await dbRow(first.id)).toEqual(before);
  });
});

describe('guardia: el cliente no fija publishedAt, postId, photoKey ni hasPhoto', () => {
  it('en un alta se ignoran: sin publish no se publica y la foto no se enlaza', async () => {
    const task = await publishableTask();
    const key = await insertPhoto(ana.userId);
    const forged = {
      publishedAt: '2026-01-01T00:00:00.000Z',
      postId: randomUUID(),
      photoKey: key,
      photo_key: key,
      hasPhoto: true,
      published_at: '2026-01-01T00:00:00.000Z',
      post_id: randomUUID(),
    };
    const r = await pushOne(complete(task, 1, forged));
    expect(r.status).toBe('applied');
    expect(r.taskCompletion).toMatchObject({ publishedAt: null, postId: null, hasPhoto: false });
    const stored = await dbRow(cid(task, 1));
    expect(stored).toMatchObject({ published_at: null, post_id: null, photo_key: null });
  });

  it('con publish: true el postId y la hora son del servidor, no los de la entrada', async () => {
    const task = await publishableTask();
    const forgedId = randomUUID();
    const r = await pushOne(complete(task, 1, { publish: true, postId: forgedId, publishedAt: '2020-01-01T00:00:00.000Z' }));
    expect(r.taskCompletion!.postId).toMatch(UUID);
    expect(r.taskCompletion!.postId).not.toBe(forgedId);
    expect(r.taskCompletion!.publishedAt! > '2026-01-01').toBe(true);
  });
});

describe('desmarcar y revivir', () => {
  it('desmarcar por push vacía la parte social, borra me gusta, comentarios y ocultaciones, y el resultado lo refleja', async () => {
    const task = await publishableTask();
    const first = (await pushOne(complete(task, 1, { comment: 'Hecho', publish: true }))).taskCompletion!;
    const key = await insertPhoto(ana.userId);
    await sql`UPDATE task_completions SET photo_key = ${key} WHERE id = ${first.id}`;
    const other = await otherUser();
    await sql`INSERT INTO post_likes (post_id, user_id) VALUES (${first.postId}, ${other})`;
    await sql`INSERT INTO post_comments (client_id, post_id, user_id, body) VALUES (${uuidv7()}, ${first.postId}, ${other}, 'Bien')`;
    await sql`INSERT INTO hidden_posts (user_id, post_id) VALUES (${other}, ${first.postId})`;
    const version = (await dbRow(first.id))!.version;

    const r = await pushOne(del('taskCompletion', first.id, version));
    expect(r.status).toBe('applied');
    expect(r.taskCompletion).toMatchObject({ comment: null, publishedAt: null, postId: null, hasPhoto: false });
    expect(r.taskCompletion!.deletedAt).not.toBeNull();
    expect(await socialOf(first.postId!)).toEqual({ likes: 0, comments: 0, hidden: 0 });
    expect(await dbRow(first.id)).toMatchObject({ comment: null, published_at: null, post_id: null, photo_key: null });
  });

  it('revivir un desmarcado con publish publica con OTRO postId; revivirlo sin publish no publica', async () => {
    const task = await publishableTask();
    const first = (await pushOne(complete(task, 1, { comment: 'Uno', publish: true }))).taskCompletion!;
    await pushOne(del('taskCompletion', first.id, first.version));
    const revived = await pushOne(complete(task, 1, { comment: 'Dos', publish: true }));
    expect(revived.status).toBe('conflict'); // revivir (baseVersion null sobre una fila existente)
    expect(revived.taskCompletion).toMatchObject({ comment: 'Dos', deletedAt: null });
    expect(revived.taskCompletion!.postId).toMatch(UUID);
    expect(revived.taskCompletion!.postId).not.toBe(first.postId);

    const second = (await pushOne(complete(task, 2, { publish: true }))).taskCompletion!;
    await pushOne(del('taskCompletion', second.id, second.version));
    const plain = await pushOne(complete(task, 2));
    expect(plain.taskCompletion).toMatchObject({ comment: null, publishedAt: null, postId: null, deletedAt: null });
  });

  it('revivir con publish con el grupo ya no visible: se revive sin publicar', async () => {
    const group = await seedGroup({ visible: true });
    const task = await seedTask(group);
    const first = (await pushOne(complete(task, 1, { publish: true }))).taskCompletion!;
    await pushOne(del('taskCompletion', first.id, first.version));
    await sql`UPDATE task_groups SET is_visible_to_friends = false WHERE id = ${group}`;
    const r = await pushOne(complete(task, 1, { comment: 'Otra vez', publish: true }));
    expect(r.taskCompletion).toMatchObject({ comment: 'Otra vez', publishedAt: null, postId: null, deletedAt: null });
  });
});

// Spec 009, T030 (QA del bloque 4, hallazgo 1; decisiones.md 2026-12-18): la app ya no fusiona un
// borrado pendiente con un alta posterior de la misma fila; los dos llegan en el mismo push, en orden.
// La API los aplica uno tras otro en la misma transacción (cada cambio relee la fila): el delete retira la
// publicación (disparador) y el upsert revive con un postId nuevo. Sin cambios en la API: este test lo fija.
describe('[delete, upsert] del mismo completado en un solo push (T030)', () => {
  const SIMPLE = leerFoto(fotos.casos.find((c) => c.fichero === 'simple-vp8.webp')!);

  interface Escenario {
    statuses: string[];
    oldPostId: string;
    row: CompletionRow;
    social: { likes: number; comments: number; hidden: number };
    photoKey: string | null;
    oldKeyStored: boolean;
    receivedFresh: boolean;
    dayCups: number;
    points: number;
    changes: unknown[];
  }

  /** Completado publicado con foto, me gusta, comentario y ocultación; luego desmarcar y volver a completar. */
  async function escenario(modo: 'uno' | 'dos', publish: boolean): Promise<Escenario> {
    await truncateAll(sql);
    const storage = new MemoryPhotoStorage();
    const collector = new PhotoCollector(db.db, storage, createLogger({ write: () => {} }));
    t = buildTestApp({ db, photoStorage: storage, photoCollector: collector });
    ana = await registerAccount(t, `ana${++counter}@example.com`);
    const task = await publishableTask();
    // Otros completados del mismo día, para que las copas del día signifiquen algo.
    for (const n of [2, 3]) await pushOne(complete(task, n));
    const first = (await pushOne(complete(task, 1, { comment: 'Hecho', publish: true }))).taskCompletion!;
    const res = await t.app.request(`/api/v1/me/completions/${first.id}/photo`, {
      method: 'PUT',
      headers: { ...bearer(ana.accessToken), 'content-type': 'image/webp' },
      body: SIMPLE,
    });
    expect(res.status, await res.clone().text()).toBe(200);
    await collector.idle();
    const oldKey = (await dbRow(first.id))!.photo_key!;
    const other = await otherUser();
    await sql`INSERT INTO post_likes (post_id, user_id) VALUES (${first.postId}, ${other})`;
    await sql`INSERT INTO post_comments (client_id, post_id, user_id, body) VALUES (${uuidv7()}, ${first.postId}, ${other}, 'Bien')`;
    await sql`INSERT INTO hidden_posts (user_id, post_id) VALUES (${other}, ${first.postId})`;
    // Un received_on antiguo: tras revivir debe ser el de hoy.
    await sql`UPDATE task_completions SET received_on = received_on - 3 WHERE id = ${first.id}`;
    const version = (await dbRow(first.id))!.version;

    const changes = [
      del('taskCompletion', first.id, version),
      complete(task, 1, { comment: 'Otro', ...(publish ? { publish: true } : {}) }),
    ];
    const statuses: string[] = [];
    let row: CompletionRow;
    if (modo === 'uno') {
      const { results } = await push(changes);
      statuses.push(...results.map((x) => x.status));
      row = results[1]!.taskCompletion!;
    } else {
      for (const c of changes) statuses.push((await pushOne(c)).status);
      row = (await pull()).rows.find((x) => x.id === first.id)!;
    }
    await collector.idle();

    const [rec] = await sql<{ fresh: boolean }[]>`
      SELECT c.received_on = (SELECT received_on FROM task_completions WHERE id = ${cid(task, 2)}) AS fresh
      FROM task_completions c WHERE c.id = ${first.id}`;
    const [cups] = await sql<{ total: number }[]>`
      SELECT coalesce(sum(points_awarded), 0)::int AS total FROM task_completions
      WHERE user_id = ${ana.userId} AND deleted_at IS NULL`;
    return {
      statuses,
      oldPostId: first.postId!,
      row,
      social: await socialOf(first.postId!),
      photoKey: (await dbRow(first.id))!.photo_key,
      oldKeyStored: storage.has(oldKey),
      receivedFresh: rec!.fresh,
      dayCups: cups!.total,
      points: (await dbRow(first.id))!.points_awarded,
      changes,
    };
  }

  it('con publish: delete aplicado y revivir publicado con otro postId; lo anterior desaparece', async () => {
    const e = await escenario('uno', true);
    expect(e.statuses).toEqual(['applied', 'conflict']);
    expect(e.row).toMatchObject({ comment: 'Otro', deletedAt: null, hasPhoto: false });
    expect(e.row.postId).toMatch(UUID);
    expect(e.row.postId).not.toBe(e.oldPostId);
    expect(e.social).toEqual({ likes: 0, comments: 0, hidden: 0 });
    expect(e.photoKey).toBeNull();
    expect(e.oldKeyStored, 'el objeto anterior se recoge en la pasada inmediata').toBe(false);
    expect(e.receivedFresh, 'received_on de hoy').toBe(true);

    // Las copas, como hacerlo en dos push separados.
    const dos = await escenario('dos', true);
    expect(dos.statuses).toEqual(['applied', 'conflict']);
    expect({ cups: e.dayCups, points: e.points }).toEqual({ cups: dos.dayCups, points: dos.points });
  });

  it('sin publish: revive sin publicar y con el comentario nuevo', async () => {
    const e = await escenario('uno', false);
    expect(e.statuses).toEqual(['applied', 'conflict']);
    expect(e.row).toMatchObject({ comment: 'Otro', publishedAt: null, postId: null, deletedAt: null });
    expect(e.social).toEqual({ likes: 0, comments: 0, hidden: 0 });
  });

  it('idempotencia: repetir el mismo push (mismos changeId) → duplicate en los dos y nada cambia', async () => {
    const e = await escenario('uno', true);
    const antes = await dbRow(e.row.id);
    const { results } = await push(e.changes);
    expect(results.map((x) => x.status)).toEqual(['duplicate', 'duplicate']);
    const despues = await dbRow(e.row.id);
    expect({ version: despues!.version, postId: despues!.post_id }).toEqual({ version: antes!.version, postId: antes!.post_id });
    expect(despues!.post_id).toBe(e.row.postId);
  });
});

describe('borrar la tarea retira sus publicaciones y quita sus fotos', () => {
  it('comentario y copa se conservan; los cambios llegan por el pull; otra tarea no se toca', async () => {
    const task = await publishableTask();
    const keep = await publishableTask();
    const published = (await pushOne(complete(task, 1, { comment: 'Publicada', publish: true }))).taskCompletion!;
    const withPhoto = (await pushOne(complete(task, 2, { comment: 'Con foto' }))).taskCompletion!;
    const plain = (await pushOne(complete(task, 3))).taskCompletion!;
    const other = (await pushOne(complete(keep, 1, { comment: 'Sigue', publish: true }))).taskCompletion!;
    const key = await insertPhoto(ana.userId);
    const key2 = await insertPhoto(ana.userId);
    await sql`UPDATE task_completions SET photo_key = ${key} WHERE id = ${published.id}`;
    await sql`UPDATE task_completions SET photo_key = ${key2} WHERE id = ${withPhoto.id}`;
    const liker = await otherUser();
    await sql`INSERT INTO post_likes (post_id, user_id) VALUES (${published.postId}, ${liker}), (${other.postId}, ${liker})`;
    const before = {
      published: (await dbRow(published.id))!,
      plain: (await dbRow(plain.id))!,
      other: (await dbRow(other.id))!,
    };
    const { rows: initial } = await pull();
    const cursor = Math.max(...initial.map((r) => r.serverSeq));

    expect((await pushOne(del('task', task))).status).toBe('applied');

    const after = (await dbRow(published.id))!;
    expect(after).toMatchObject({ comment: 'Publicada', published_at: null, post_id: null, photo_key: null, deleted: false });
    expect(after.points_awarded).toBe(before.published.points_awarded);
    expect(after.version).toBe(before.published.version + 1);
    expect(await dbRow(withPhoto.id)).toMatchObject({ comment: 'Con foto', photo_key: null });
    expect(await socialOf(published.postId!)).toEqual({ likes: 0, comments: 0, hidden: 0 });
    // Un completado sin nada social de la misma tarea, y los de otra tarea, no cambian.
    expect(await dbRow(plain.id)).toEqual(before.plain);
    expect(await dbRow(other.id)).toEqual(before.other);
    expect(await socialOf(other.postId!)).toEqual({ likes: 1, comments: 0, hidden: 0 });

    const { rows } = await pull(cursor);
    const byId = new Map(rows.map((r) => [r.id, r]));
    expect(byId.get(published.id)).toMatchObject({ comment: 'Publicada', publishedAt: null, postId: null, hasPhoto: false });
    expect(byId.get(withPhoto.id)).toMatchObject({ comment: 'Con foto', hasPhoto: false });
    expect(byId.has(plain.id)).toBe(false);
    expect(byId.has(other.id)).toBe(false);
  });
});

describe('TaskCompletionRow en el pull y en los resultados', () => {
  it('lleva comment, publishedAt, postId y hasPhoto, y nunca la clave de la foto', async () => {
    const task = await publishableTask();
    const row = (await pushOne(complete(task, 1, { comment: 'Hecho', publish: true }))).taskCompletion!;
    const key = await insertPhoto(ana.userId);
    await sql`UPDATE task_completions SET photo_key = ${key} WHERE id = ${row.id}`;

    const { rows, raw } = await pull();
    const pulled = rows.find((r) => r.id === row.id)!;
    expect(pulled).toMatchObject({ comment: 'Hecho', postId: row.postId, publishedAt: row.publishedAt, hasPhoto: true });
    expect(Object.keys(pulled).sort()).toEqual(
      [
        'id',
        'taskId',
        'occurrenceDate',
        'completedAt',
        'pointsAwarded',
        'cupDate',
        'comment',
        'publishedAt',
        'postId',
        'hasPhoto',
        'createdAt',
        'updatedAt',
        'deletedAt',
        'version',
        'serverSeq',
      ].sort(),
    );
    expect(raw).not.toContain(key);
    expect(raw).not.toContain(key.slice(2, 24));
    expect(raw).not.toMatch(/photo_?key/i);

    // También en el resultado de un push (unchanged lleva la fila actual).
    const { results, raw: pushRaw } = await push([complete(task, 1)]);
    expect(results[0]!.taskCompletion).toMatchObject({ hasPhoto: true });
    expect(pushRaw).not.toContain(key.slice(2, 24));
    expect(pushRaw).not.toMatch(/photo_?key/i);
  });
});
