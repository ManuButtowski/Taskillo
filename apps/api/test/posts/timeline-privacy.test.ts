// Privacidad del timeline y del detalle (spec 009, T009; research R7 y R12; FR-010, SC-001). Con datos
// centinela en cada caso que no se puede ver (grupo no visible, borrado o sin grupo, tarea borrada,
// retirada, desmarcada, oculta, bloqueos, lo social apagado, sin amistad o pendiente), el oráculo
// (`post-oracle.ts`, que calcula la visibilidad con su propio SQL) recorre el cuerpo EN BRUTO de cada
// página y de cada detalle. Y el oráculo se prueba a sí mismo: encuentra cada clase de fuga sembrada.
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { Database } from '../../src/db/client.js';
import { SlidingWindowLimiter } from '../../src/lib/rate-limit.js';
import { MemoryPhotoStorage } from '../../src/photos/memory-storage.js';
import type { Account } from '../support/accounts.js';
import { buildTestApp, type TestApp } from '../support/app.js';
import { setupTestDb, truncateAll } from '../support/db.js';
import { insertUser, makeFriends, socialAccount } from '../social/seed-friend.js';
import { postOracleFindings } from './post-oracle.js';
import { block, commentOn, get, insertPhoto, insertPost, like, type SeededPost } from './post-support.js';

let db: Database;
let sql: Database['client'];
let t: TestApp;
let storage: MemoryPhotoStorage;
let ana: Account;
let n = 0;

beforeAll(async () => {
  db = await setupTestDb();
  sql = db.client;
});
beforeEach(async () => {
  await truncateAll(sql);
  storage = new MemoryPhotoStorage();
  let now = 0;
  t = buildTestApp({ db, photoStorage: storage, photoCollector: null, limiter: new SlidingWindowLimiter(() => (now += 600_000)) });
  ana = await socialAccount(t, `ana_${++n}`);
});
afterAll(async () => {
  await sql.end();
});

let color = 0x100000;
/** Una publicación con centinelas propias del caso (título, comentario, grupo, color, notas y foto). */
async function sentinelPost(author: string, tag: string, group: { visible?: boolean } | null = {}): Promise<SeededPost> {
  const photo = await insertPhoto(sql, storage, author);
  const p = await insertPost(sql, author, {
    title: `${tag}-TITULO-SECRETO`,
    comment: `${tag}-COMENTARIO-SECRETO`,
    photoKey: photo,
    group: group === null ? null : { name: `${tag}-GRUPO-SECRETO`, color: `#${(color++).toString(16).toUpperCase()}`, visible: group.visible ?? true },
  });
  await sql`UPDATE tasks SET notes = ${`${tag}-NOTA-SECRETO`} WHERE id = ${p.taskId}`;
  await commentOn(sql, p.postId, author, `${tag}-RESPUESTA-SECRETO`);
  return p;
}

/** Un escenario con una publicación visible y una de cada caso que no se puede ver. */
async function scenario() {
  const friend = async (name: string, social = true) => {
    const id = await insertUser(sql, `${name}_${n}`, { social, timezone: 'Pacific/Chatham' });
    await makeFriends(sql, id, ana.userId);
    return id;
  };
  const beto = await friend('beto');
  const visible = [await sentinelPost(beto, 'VISIBLE-1'), await sentinelPost(beto, 'VISIBLE-2')];
  await like(sql, visible[0]!.postId, beto);
  await sentinelPost(beto, 'GRUPO-OCULTO', { visible: false });
  await sentinelPost(beto, 'SIN-GRUPO', null);
  const deletedGroup = await sentinelPost(beto, 'GRUPO-BORRADO');
  await sql`UPDATE task_groups SET deleted_at = now() WHERE id = ${deletedGroup.groupId}`;
  const deletedTask = await sentinelPost(beto, 'TAREA-BORRADA');
  await sql`UPDATE tasks SET deleted_at = now() WHERE id = ${deletedTask.taskId}`;
  const retired = await sentinelPost(beto, 'RETIRADA');
  await sql`UPDATE task_completions SET published_at = NULL, post_id = NULL WHERE id = ${retired.completionId}`;
  const hidden = await sentinelPost(beto, 'OCULTA');
  await sql`INSERT INTO hidden_posts (user_id, post_id) VALUES (${ana.userId}, ${hidden.postId})`;
  await sentinelPost(await friend('apagado', false), 'AUTOR-APAGADO');
  const blocker = await friend('bloqueador');
  await block(sql, blocker, ana.userId);
  await sentinelPost(blocker, 'ME-BLOQUEA');
  const blocked = await friend('bloqueado');
  await block(sql, ana.userId, blocked);
  await sentinelPost(blocked, 'LO-BLOQUEO');
  await sentinelPost(await insertUser(sql, `extrano_${n}`), 'SIN-AMISTAD');
  const pending = await insertUser(sql, `pendiente_${n}`);
  await sql`INSERT INTO friendships (id, requester_id, addressee_id, status) VALUES (gen_random_uuid(), ${pending}, ${ana.userId}, 'pending')`;
  await sentinelPost(pending, 'PENDIENTE');
  const mine = await sentinelPost(ana.userId, 'MIA');
  return { beto, visible, mine };
}

describe('oráculo sobre el cuerpo en bruto', () => {
  it('cada página del timeline y cada detalle: nada fuera del filtro, ninguna clave suelta, ningún id interno', async () => {
    const s = await scenario();
    for (const limit of [1, 20]) {
      let cursor: string | null = null;
      let pages = 0;
      do {
        const r = await get(t, ana.accessToken, `/timeline?limit=${limit}${cursor ? `&cursor=${cursor}` : ''}`);
        expect(r.status).toBe(200);
        expect(await postOracleFindings(sql, ana.userId, r.text)).toEqual([]);
        cursor = (r.json as { nextCursor: string | null }).nextCursor;
        pages++;
      } while (cursor);
      expect(pages).toBe(limit === 1 ? 2 : 1);
    }
    const all = await get(t, ana.accessToken, '/timeline');
    // Las visibles sí salen (el oráculo no pasa por no ver nada).
    expect(all.text).toContain('VISIBLE-1-TITULO-SECRETO');
    expect(all.text).toContain('VISIBLE-2-COMENTARIO-SECRETO');
    for (const p of s.visible) {
      const r = await get(t, ana.accessToken, `/posts/${p.postId}`);
      expect(r.status).toBe(200);
      expect(await postOracleFindings(sql, ana.userId, r.text)).toEqual([]);
    }
    const mine = await get(t, ana.accessToken, `/posts/${s.mine.postId}`);
    expect(mine.status).toBe(200);
    expect(await postOracleFindings(sql, ana.userId, mine.text, { ownVisible: true })).toEqual([]);
  });
});

describe('el oráculo se prueba a sí mismo', () => {
  it('encuentra cada clase de fuga sembrada en un cuerpo que, sin ella, está limpio', async () => {
    const s = await scenario();
    const clean = await get(t, ana.accessToken, '/timeline');
    expect(await postOracleFindings(sql, ana.userId, clean.text)).toEqual([]);
    const body = clean.json as { items: Record<string, unknown>[] };
    const [hiddenRow] = await sql<{ id: string; task_id: string; photo_key: string; color_hex: string }[]>`
      SELECT c.id, c.task_id, c.photo_key, g.color_hex FROM task_completions c JOIN tasks t ON t.id = c.task_id
      JOIN task_groups g ON g.id = t.group_id WHERE g.name = 'GRUPO-OCULTO-GRUPO-SECRETO'`;
    const [visibleKey] = await sql<{ photo_key: string }[]>`SELECT photo_key FROM task_completions WHERE post_id = ${s.visible[0]!.postId}`;
    const [email] = await sql<{ email: string }[]>`SELECT email::text AS email FROM users WHERE id = ${s.beto}`;
    const leaks: [string, (item: Record<string, unknown>) => void][] = [
      ['título de una oculta', (i) => (i.taskTitle = 'GRUPO-OCULTO-TITULO-SECRETO')],
      ['comentario de una retirada (en mayúsculas cambiadas)', (i) => (i.comment = 'retirada-comentario-secreto')],
      ['nombre de un grupo borrado', (i) => (i.groupName = 'GRUPO-BORRADO-GRUPO-SECRETO')],
      ['color de un grupo no visible', (i) => (i.colorHex = hiddenRow!.color_hex)],
      ['notas de una visible', (i) => (i.extra = 'VISIBLE-1-NOTA-SECRETO')],
      ['cuerpo de un comentario', (i) => (i.extra = 'VISIBLE-1-RESPUESTA-SECRETO')],
      ['clave de una visible fuera de la URL', (i) => (i.key = visibleKey!.photo_key)],
      ['clave de una oculta', (i) => (i.photo = { url: `https://x/${hiddenRow!.photo_key}`, expiresAt: 'x' })],
      ['id del completado', (i) => (i.id = hiddenRow!.id)],
      ['id de la tarea sin guiones', (i) => (i.t = hiddenRow!.task_id.replace(/-/g, ''))],
      ['correo del autor', (i) => (i.mail = email!.email)],
      ['zona del autor', (i) => (i.tz = 'Pacific/Chatham')],
      ['título recortado', (i) => (i.taskTitle = 'SIN-GRUPO-TITULO-SEC')],
    ];
    for (const [name, leak] of leaks) {
      const copy = structuredClone(body);
      leak(copy.items[0]!);
      expect((await postOracleFindings(sql, ana.userId, JSON.stringify(copy))).length, name).toBeGreaterThan(0);
    }
  });
});
