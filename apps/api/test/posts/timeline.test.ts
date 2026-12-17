// Timeline y detalle de una publicación (spec 009, T009; contracts/api.md §3; research R7 y R8; FR-010 a
// FR-012). Test-primero contra PostgreSQL real y el almacenamiento en memoria (nunca R2 real): quién sale,
// en qué orden, la paginación por clave con cambios entre página y página, el cursor mal formado, la foto,
// los conteos con la regla de `comentarios`, el día de copas, lo social apagado y que cada cambio rige en
// la siguiente consulta.
import { v7 as uuidv7 } from 'uuid';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { Database } from '../../src/db/client.js';
import { SlidingWindowLimiter } from '../../src/lib/rate-limit.js';
import { MemoryPhotoStorage } from '../../src/photos/memory-storage.js';
import { encodeCursor } from '../../src/posts/timeline.js';
import { NOT_FOUND_BODY } from '../../src/social/not-found.js';
import type { Account } from '../support/accounts.js';
import { buildTestApp, type TestApp } from '../support/app.js';
import { setupTestDb, truncateAll } from '../support/db.js';
import { bearer, patchJson } from '../support/http.js';
import { insertGroup, insertTask, insertUser, makeFriends, socialAccount } from '../social/seed-friend.js';
import { complete, del, push, seedTask, up } from './completion-support.js';
import { allPages, block, commentOn, get, insertPhoto, insertPost, like, type SeededPost, type TimelineItem } from './post-support.js';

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

/** Un amigo aceptado de Ana (por SQL), con lo social encendido salvo que se diga. */
async function friend(name: string, opts: { social?: boolean } = {}) {
  const id = await insertUser(sql, `${name}_${n}`, { social: opts.social ?? true, displayName: `Nombre ${name}` });
  await makeFriends(sql, id, ana.userId);
  return id;
}

async function timeline(who: Account = ana, query = '') {
  return get(t, who.accessToken, `/timeline${query}`);
}
const ids = (items: TimelineItem[]) => items.map((i) => i.postId);

describe('quién sale', () => {
  it('solo publicaciones vivas de amigos aceptados, con tarea viva y grupo vivo y visible, no ocultas; las mías no', async () => {
    const beto = await friend('beto');
    const visible = await insertPost(sql, beto, { title: 'Correr 5 km', comment: 'Con lluvia' });

    const hiddenGroup = await insertPost(sql, beto, { group: { visible: false } });
    const noGroup = await insertPost(sql, beto, { group: null });
    const deletedGroup = await insertPost(sql, beto);
    await sql`UPDATE task_groups SET deleted_at = now() WHERE id = ${deletedGroup.groupId}`;
    const deletedTask = await insertPost(sql, beto);
    await sql`UPDATE tasks SET deleted_at = now() WHERE id = ${deletedTask.taskId}`;
    const unpublished = await insertPost(sql, beto);
    await sql`UPDATE task_completions SET published_at = NULL, post_id = NULL WHERE id = ${unpublished.completionId}`;
    const hiddenByMe = await insertPost(sql, beto);
    await sql`INSERT INTO hidden_posts (user_id, post_id) VALUES (${ana.userId}, ${hiddenByMe.postId})`;
    await insertPost(sql, ana.userId); // mía

    const stranger = await insertUser(sql, `extrano_${n}`);
    await insertPost(sql, stranger);
    const pending = await insertUser(sql, `pendiente_${n}`);
    await sql`INSERT INTO friendships (id, requester_id, addressee_id, status) VALUES (gen_random_uuid(), ${pending}, ${ana.userId}, 'pending')`;
    await insertPost(sql, pending);
    const declined = await insertUser(sql, `rechazado_${n}`);
    await sql`INSERT INTO friendships (id, requester_id, addressee_id, status) VALUES (gen_random_uuid(), ${ana.userId}, ${declined}, 'declined')`;
    await insertPost(sql, declined);
    const off = await friend('apagado', { social: false });
    await insertPost(sql, off);
    const blockedMe = await friend('bloqueador');
    await block(sql, blockedMe, ana.userId);
    await insertPost(sql, blockedMe);
    const blockedByMe = await friend('bloqueado');
    await block(sql, ana.userId, blockedByMe);
    await insertPost(sql, blockedByMe);

    const r = await timeline();
    expect(r.status).toBe(200);
    const body = r.json as unknown as { items: TimelineItem[]; nextCursor: string | null };
    expect(ids(body.items)).toEqual([visible.postId]);
    expect(body.nextCursor).toBeNull();
    const [item] = body.items;
    expect(item).toEqual({
      postId: visible.postId,
      author: { userId: beto, username: `beto_${n}`, displayName: 'Nombre beto' },
      taskTitle: 'Correr 5 km',
      groupName: 'Deporte',
      colorHex: '#22C55E',
      completedAt: expect.any(String),
      completedOn: expect.stringMatching(/^\d{4}-\d{2}-\d{2}$/),
      publishedAt: expect.any(String),
      comment: 'Con lluvia',
      photo: null,
      likeCount: 0,
      likedByMe: false,
      commentCount: 0,
      isMine: false,
    });
    for (const s of [hiddenGroup, noGroup, deletedGroup, deletedTask, hiddenByMe]) expect(ids(body.items)).not.toContain(s.postId);
  });

  it('completedOn es el día de copas del autor (cup_date), no el del instante en UTC', async () => {
    const beto = await friend('beto');
    await insertPost(sql, beto, { publishedAt: new Date('2026-12-16T23:30:00.000Z'), cupDate: '2026-12-17' });
    const [item] = (await timeline()).json.items as TimelineItem[];
    expect(item!.completedOn).toBe('2026-12-17');
    expect(item!.completedAt).toBe('2026-12-16T23:30:00.000Z');
  });

  it('quien mira con lo social apagado → 403 social_disabled', async () => {
    const beto = await friend('beto');
    await insertPost(sql, beto);
    await patchJson(t.app, '/me', { socialEnabled: false }, bearer(ana.accessToken));
    const r = await timeline();
    expect(r.status).toBe(403);
    expect((r.json as { error: { code: string } }).error.code).toBe('social_disabled');
  });
});

describe('orden y paginación', () => {
  it('publishedAt DESC y, a igual instante, postId DESC', async () => {
    const beto = await friend('beto');
    const same = new Date('2026-12-17T08:00:00.000Z');
    const a = await insertPost(sql, beto, { publishedAt: same });
    const b = await insertPost(sql, beto, { publishedAt: same });
    const older = await insertPost(sql, beto, { publishedAt: new Date('2026-12-17T07:00:00.000Z') });
    const newer = await insertPost(sql, beto, { publishedAt: new Date('2026-12-17T09:00:00.000Z') });
    const tie = [a.postId, b.postId].sort().reverse();
    expect(ids((await timeline()).json.items as TimelineItem[])).toEqual([newer.postId, ...tie, older.postId]);
    // Página de 1 en 1: el empate se respeta a través del cursor.
    expect(ids(await allPages(t, ana.accessToken, 1))).toEqual([newer.postId, ...tie, older.postId]);
  });

  it('45 publicaciones con publicaciones nuevas, retiradas y republicadas entre páginas: ni repetidas ni perdidas', async () => {
    const authors = [await friend('beto'), await friend('carla'), await friend('dani')];
    const posts: SeededPost[] = [];
    const base = Date.parse('2026-12-01T10:00:00.000Z');
    for (let i = 0; i < 45; i++) {
      // Algunas en el mismo milisegundo, para ejercitar el desempate.
      posts.push(await insertPost(sql, authors[i % 3]!, { publishedAt: new Date(base + Math.floor(i / 2) * 60_000) }));
    }
    const retired: string[] = [];
    const seen = await allPages(t, ana.accessToken, 10, async (page) => {
      // Una nueva (queda por encima: no se ve en esta pasada y no desplaza nada).
      await insertPost(sql, authors[page % 3]!);
      // Retirar una de las que aún no han salido y otra de las ya vistas (las más nuevas son las del final).
      for (const gone of [posts[44 - page * 10 - 2]!, posts[44 - page * 10 + 3]!]) {
        await sql`UPDATE task_completions SET published_at = NULL, post_id = NULL WHERE id = ${gone.completionId}`;
        retired.push(gone.postId);
      }
      // Republicar (otro post_id, ahora) una de las que aún no han salido: sube arriba del todo.
      const repub = posts[44 - page * 10 - 4]!;
      await sql`UPDATE task_completions SET published_at = date_trunc('milliseconds', now()), post_id = gen_random_uuid()
                WHERE id = ${repub.completionId}`;
      retired.push(repub.postId);
    });
    const seenIds = ids(seen);
    expect(new Set(seenIds).size).toBe(seenIds.length);
    const stillPublishedOriginal = posts.map((p) => p.postId).filter((id) => !retired.includes(id));
    for (const id of stillPublishedOriginal) expect(seenIds, id).toContain(id);
    // Orden estricto en toda la pasada.
    const keys = seen.map((i) => `${i.publishedAt}|${i.postId}`);
    expect([...keys].sort().reverse()).toEqual(keys);
  });

  it('limit 1..50 (20 por defecto); cursor mal formado → 422', async () => {
    const beto = await friend('beto');
    for (let i = 0; i < 25; i++) await insertPost(sql, beto, { ageMs: i * 1000 });
    const first = (await timeline()).json as unknown as { items: TimelineItem[]; nextCursor: string | null };
    expect(first.items).toHaveLength(20);
    expect(first.nextCursor).toEqual(expect.any(String));
    expect(((await timeline(ana, '?limit=50')).json.items as TimelineItem[]).length).toBe(25);
    for (const q of ['?limit=0', '?limit=51', '?limit=abc']) expect((await timeline(ana, q)).status, q).toBe(422);
    const bad = [
      'no-es-base64!',
      Buffer.from('hola').toString('base64url'),
      Buffer.from('{"t":1}').toString('base64url'),
      Buffer.from('{"t":-1,"p":"0193a1b2-0000-7000-8000-000000000000"}').toString('base64url'),
      Buffer.from('{"t":1.5,"p":"0193a1b2-0000-7000-8000-000000000000"}').toString('base64url'),
      Buffer.from('{"t":1,"p":"no-uuid"}').toString('base64url'),
      Buffer.from('{"t":1,"p":"0193a1b2-0000-7000-8000-000000000000","x":1}').toString('base64url'),
      Buffer.from('[1,2]').toString('base64url'),
      'A'.repeat(300),
    ];
    for (const c of bad) {
      const r = await timeline(ana, `?cursor=${c}`);
      expect(r.status, c).toBe(422);
      expect((r.json as { error: { code: string } }).error.code).toBe('validation_error');
    }
    // Un cursor bien formado de una publicación que ya no existe sigue valiendo (paginación por clave).
    const ok = await timeline(ana, `?cursor=${encodeCursor({ t: Date.now() + 60_000, postId: '0193a1b2-0000-7000-8000-000000000000' })}`);
    expect(ok.status).toBe(200);
  });
});

describe('foto y conteos', () => {
  it('photo con una URL que sirve la foto; null sin foto y con las fotos desactivadas', async () => {
    const beto = await friend('beto');
    const key = await insertPhoto(sql, storage, beto);
    const withPhoto = await insertPost(sql, beto, { photoKey: key, ageMs: 0 });
    await insertPost(sql, beto, { ageMs: 1000 });
    const items = (await timeline()).json.items as TimelineItem[];
    expect(items[0]!.postId).toBe(withPhoto.postId);
    expect(items[0]!.photo).toEqual({ url: expect.any(String), expiresAt: expect.any(String) });
    expect(storage.serve(items[0]!.photo!.url).status).toBe(200);
    expect(items[1]!.photo).toBeNull();
    const off = buildTestApp({ db, photoStorage: null, photoCollector: null });
    const r = await get(off, ana.accessToken, '/timeline');
    expect((r.json.items as TimelineItem[]).map((i) => i.photo)).toEqual([null, null]);
    expect(r.text).not.toContain(key);
  });

  it('likeCount, likedByMe y commentCount con la regla de comentarios (lo social y los bloqueos de quien lo hizo)', async () => {
    const beto = await friend('beto');
    const p = await insertPost(sql, beto);
    const carla = await insertUser(sql, `carla_${n}`);
    const offUser = await insertUser(sql, `apagada_${n}`, { social: false });
    const blockedByMe = await insertUser(sql, `bloqueada_${n}`);
    await block(sql, ana.userId, blockedByMe);
    const blocksAuthor = await insertUser(sql, `enemiga_${n}`);
    await block(sql, beto, blocksAuthor);
    for (const u of [carla, offUser, blockedByMe, blocksAuthor, beto]) {
      await like(sql, p.postId, u);
      await commentOn(sql, p.postId, u);
    }
    let [item] = (await timeline()).json.items as TimelineItem[];
    expect(item).toMatchObject({ likeCount: 2, likedByMe: false, commentCount: 2 });
    await like(sql, p.postId, ana.userId);
    await commentOn(sql, p.postId, ana.userId);
    [item] = (await timeline()).json.items as TimelineItem[];
    expect(item).toMatchObject({ likeCount: 3, likedByMe: true, commentCount: 3 });
  });
});

describe('los cambios rigen en la siguiente consulta (FR-012)', () => {
  const cases: [string, (beto: string, p: Awaited<ReturnType<typeof insertPost>>) => Promise<unknown>][] = [
    ['ocultar el grupo', (_b, p) => sql`UPDATE task_groups SET is_visible_to_friends = false WHERE id = ${p.groupId}`],
    ['borrar el grupo', (_b, p) => sql`UPDATE task_groups SET deleted_at = now() WHERE id = ${p.groupId}`],
    ['apagar lo social del autor', (b) => sql`UPDATE users SET social_enabled = false WHERE id = ${b}`],
    ['eliminar la amistad', (b) => sql`DELETE FROM friendships WHERE requester_id = ${b} OR addressee_id = ${b}`],
    ['el autor me bloquea', (b) => block(sql, b, ana.userId)],
    ['bloqueo al autor', (b) => block(sql, ana.userId, b)],
    ['retirar', (_b, p) => sql`UPDATE task_completions SET published_at = NULL, post_id = NULL WHERE id = ${p.completionId}`],
    ['desmarcar', (_b, p) => sql`UPDATE task_completions SET deleted_at = now() WHERE id = ${p.completionId}`],
    ['borrar la tarea', (_b, p) => sql`UPDATE tasks SET deleted_at = now() WHERE id = ${p.taskId}`],
  ];
  for (const [name, change] of cases) {
    it(`${name}: sale del timeline y el detalle da 404 uniforme`, async () => {
      const beto = await friend('beto');
      const p = await insertPost(sql, beto);
      expect(ids((await timeline()).json.items as TimelineItem[])).toEqual([p.postId]);
      expect((await get(t, ana.accessToken, `/posts/${p.postId}`)).status).toBe(200);
      await change(beto, p);
      expect((await timeline()).json.items).toEqual([]);
      const detail = await get(t, ana.accessToken, `/posts/${p.postId}`);
      expect(detail.status).toBe(404);
      expect(detail.text).toBe(NOT_FOUND_BODY);
    });
  }
});

describe('GET /posts/{postId}', () => {
  it('la de un amigo: el mismo elemento que en el timeline, con la URL recién firmada', async () => {
    const beto = await friend('beto');
    const key = await insertPhoto(sql, storage, beto);
    const p = await insertPost(sql, beto, { photoKey: key, comment: 'Hola' });
    const [fromTimeline] = (await timeline()).json.items as TimelineItem[];
    const r = await get(t, ana.accessToken, `/posts/${p.postId}`);
    expect(r.status).toBe(200);
    const post = (r.json as { post: TimelineItem }).post;
    expect({ ...post, photo: null }).toEqual({ ...fromTimeline!, photo: null });
    expect(storage.serve(post.photo!.url).status).toBe(200);
  });

  it('la mía: isMine, aunque su grupo ya no sea visible o la tarea ya no tenga grupo', async () => {
    const mine = await insertPost(sql, ana.userId, { group: { visible: false, name: 'Privado' } });
    let r = await get(t, ana.accessToken, `/posts/${mine.postId}`);
    expect(r.status).toBe(200);
    expect((r.json as { post: TimelineItem }).post).toMatchObject({ isMine: true, groupName: 'Privado' });
    const group = await insertGroup(sql, ana.userId, 'Casa', { visible: true });
    const task = await insertTask(sql, ana.userId, group, 'Leer');
    const noGroup = await insertPost(sql, ana.userId, { taskId: task, groupId: group });
    await sql`UPDATE tasks SET group_id = NULL WHERE id = ${task}`;
    r = await get(t, ana.accessToken, `/posts/${noGroup.postId}`);
    expect(r.status).toBe(200);
    expect((r.json as { post: TimelineItem }).post).toMatchObject({ isMine: true, groupName: null, colorHex: null });
  });

  // T029 (QA bloque 3, leve 7). Borrar el grupo por push deja sus tareas vivas sin grupo (onDeleted de
  // sync/entities.ts), así que el detalle ya sale con null; el grupo borrado con la tarea aún apuntándole
  // solo se monta por SQL (como el caso "grupo borrado" de no-access.ts) y es lo que el informe vio.
  it('la mía con el grupo borrado por push: groupName y colorHex null, sin restos del grupo; para los demás, 404 (T029)', async () => {
    const groupId = uuidv7();
    const name = 'Grupo-Borrado-SECRETO';
    const color = '#ABC123';
    const [g] = await push(t, ana, [up('taskGroup', groupId, { name, colorHex: color, icon: null, sortOrder: 0 })]);
    expect(g!.status).toBe('applied');
    await sql`UPDATE task_groups SET is_visible_to_friends = TRUE WHERE id = ${groupId}`;
    const task = await seedTask(t, ana, groupId);
    const row = await complete(t, ana, task, 1, { comment: 'Hecho', publish: true });
    expect(row.postId).not.toBeNull();
    const beto = await socialAccount(t, `beto_grupo_${n}`);
    await makeFriends(sql, ana.userId, beto.userId);
    const [gone] = await push(t, ana, [del('taskGroup', groupId, 1)]);
    expect(gone!.status).toBe('applied');
    const [state] = await sql<{ deleted: boolean; live: boolean }[]>`
      SELECT (SELECT deleted_at IS NOT NULL FROM task_groups WHERE id = ${groupId}) AS deleted,
             (SELECT post_id IS NOT NULL FROM task_completions WHERE id = ${row.id}) AS live`;
    expect(state).toEqual({ deleted: true, live: true });
    const r = await get(t, ana.accessToken, `/posts/${row.postId}`);
    expect(r.status).toBe(200);
    expect((r.json as { post: TimelineItem }).post).toMatchObject({ isMine: true, groupName: null, colorHex: null });
    expect(r.text).not.toContain(name);
    expect(r.text.toLowerCase()).not.toContain(color.toLowerCase());
    expect(r.text).toContain('"groupName":null');
    expect(r.text).toContain('"colorHex":null');
    const other = await t.app.request(`/api/v1/posts/${row.postId}`, { headers: bearer(beto.accessToken) });
    expect(other.status).toBe(404);
    expect(await other.text()).toBe(NOT_FOUND_BODY);
  });

  it('la mía con el grupo borrado y la tarea aún apuntándole (SQL): groupName y colorHex null, sin restos; para los demás, 404 (T029)', async () => {
    const name = 'Grupo-Muerto-SECRETO';
    const color = '#ABC124';
    const group = await insertGroup(sql, ana.userId, name, { color, visible: true });
    const mine = await insertPost(sql, ana.userId, { groupId: group });
    const beto = await socialAccount(t, `beto_muerto_${n}`);
    await makeFriends(sql, ana.userId, beto.userId);
    await sql`UPDATE task_groups SET deleted_at = now() WHERE id = ${group}`;
    const r = await get(t, ana.accessToken, `/posts/${mine.postId}`);
    expect(r.status).toBe(200);
    expect((r.json as { post: TimelineItem }).post).toMatchObject({ isMine: true, groupName: null, colorHex: null });
    expect(r.text).not.toContain(name);
    expect(r.text.toLowerCase()).not.toContain(color.toLowerCase());
    const other = await t.app.request(`/api/v1/posts/${mine.postId}`, { headers: bearer(beto.accessToken) });
    expect(other.status).toBe(404);
    expect(await other.text()).toBe(NOT_FOUND_BODY);
  });

  it('inexistente, mal formado o el id del completado → 404 uniforme; social apagado → 403', async () => {
    const beto = await friend('beto');
    const p = await insertPost(sql, beto);
    for (const id of ['0193a1b2-0000-7000-8000-000000000000', 'nope', p.completionId, p.taskId]) {
      const r = await get(t, ana.accessToken, `/posts/${id}`);
      expect(r.status, id).toBe(404);
      expect(r.text).toBe(NOT_FOUND_BODY);
    }
    await patchJson(t.app, '/me', { socialEnabled: false }, bearer(ana.accessToken));
    expect((await get(t, ana.accessToken, `/posts/${p.postId}`)).status).toBe(403);
  });
});
