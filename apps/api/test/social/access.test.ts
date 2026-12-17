// Acceso a otro usuario (T006; research R2, data-model.md "Acceso"). Test-primero (principio VII):
// `decideAccess` (pura) contra TODOS los casos de `privacidad.json` → `acceso`, y `resolveAccess`
// contra PostgreSQL real: cada hecho sale de la base y siempre en UNA sola sentencia, exista o no el
// destino (el número de consultas no puede delatar el caso, SC-002).
// Spec 009 (T008): los casos con `"ruta": "post"` contra `decideAccess('post')` y `resolveAccess` con destino
// `{ postId }` (una sola sentencia también con un id mal formado o con el id del completado).
import { createHash, randomUUID } from 'node:crypto';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { createDb, type Database } from '../../src/db/client.js';
import { decideAccess, resolveAccess, type AccessFacts, type FriendshipFact, type PostFacts } from '../../src/social/access.js';
import { setupTestDb, testDatabaseUrl, truncateAll } from '../support/db.js';
import { accesoPost, accesoUsuario } from './privacidad.js';

describe('decideAccess: casos compartidos de privacidad.json → acceso', () => {
  it('hay casos para las seis rutas', () => {
    const rutas = new Set(accesoUsuario.map((c) => c.ruta));
    expect([...rutas].sort()).toEqual(['accept', 'cups', 'invite', 'lookup', 'request', 'schedule']);
  });
  for (const caso of accesoUsuario) {
    it(`${caso.ruta}: ${caso.nombre} → ${caso.esperado}`, () => {
      expect(decideAccess(caso.ruta, caso.hechos)).toBe(caso.esperado);
    });
  }
});

const ARGON = '$argon2id$v=19$m=19456,t=2,p=1$c2FsdA$aGFzaA';

describe('resolveAccess contra la base', () => {
  let setup: Database;
  let counted: Database;
  let statements = 0;
  let sql: Database['client'];

  beforeAll(async () => {
    setup = await setupTestDb();
    sql = setup.client;
    // Segunda conexión con contador de sentencias (debug de postgres-js: una llamada por consulta).
    // max: 1 y una consulta de calentamiento: la primera conexión pide los tipos de PostgreSQL (una
    // sentencia más que no es de la petición).
    counted = createDb(testDatabaseUrl(), { max: 1, onnotice: () => {}, debug: () => void statements++ });
    await counted.client`SELECT 1`;
  });
  beforeEach(async () => {
    await truncateAll(sql);
  });
  afterAll(async () => {
    await counted?.client.end();
    await sql?.end();
  });

  let n = 0;
  async function user(fields: { social?: boolean; share?: boolean; name?: string } = {}) {
    const id = randomUUID();
    const username = fields.name ?? `acc_user_${++n}`;
    await sql`INSERT INTO users (id, email, password_hash, username, display_name, social_enabled, share_schedule)
              VALUES (${id}, ${`${username}@example.com`}, ${ARGON}, ${username}, ${'Visible ' + username},
                      ${fields.social ?? true}, ${fields.share ?? false})`;
    return { id, username };
  }
  async function friendship(requester: string, addressee: string, status: 'pending' | 'accepted' | 'declined') {
    await sql`INSERT INTO friendships (id, requester_id, addressee_id, status, accepted_at)
              VALUES (${randomUUID()}, ${requester}, ${addressee}, ${status},
                      ${status === 'accepted' ? sql`now()` : null})`;
  }
  async function block(blocker: string, blocked: string) {
    await sql`INSERT INTO user_blocks (blocker_id, blocked_id) VALUES (${blocker}, ${blocked})`;
  }

  /** Resuelve contando sentencias; exige exactamente una. */
  async function resolve(viewer: string, target: Parameters<typeof resolveAccess>[2]) {
    statements = 0;
    const r = await resolveAccess(counted.db, viewer, target);
    expect(statements, 'una sola sentencia SQL').toBe(1);
    return r;
  }

  const base: AccessFacts = {
    viewerSocial: true,
    targetExists: true,
    isSelf: false,
    targetSocial: true,
    targetShare: false,
    friendship: 'none',
    blockedByTarget: false,
    blockedByViewer: false,
  };
  const missing: AccessFacts = { ...base, targetExists: false, targetSocial: false };

  it('destino inexistente (por id, id mal formado y nombre): targetExists false, sin datos del destino', async () => {
    const v = await user();
    for (const target of [{ userId: randomUUID() }, { userId: 'no-es-un-uuid' }, { username: 'nadie_aqui' }]) {
      const r = await resolve(v.id, target);
      expect(r.facts).toEqual(missing);
      expect(r.target).toBeNull();
      expect(r.friendship).toBeNull();
    }
  });

  it('quien llama con lo social apagado', async () => {
    const v = await user({ social: false });
    const t = await user();
    expect((await resolve(v.id, { userId: t.id })).facts).toEqual({ ...base, viewerSocial: false });
    expect((await resolve(v.id, { userId: randomUUID() })).facts).toEqual({ ...missing, viewerSocial: false });
  });

  it('lo social y compartir del destino', async () => {
    const v = await user();
    const off = await user({ social: false, share: true });
    const sharing = await user({ share: true });
    expect((await resolve(v.id, { userId: off.id })).facts).toEqual({ ...base, targetSocial: false, targetShare: true });
    const r = await resolve(v.id, { userId: sharing.id });
    expect(r.facts).toEqual({ ...base, targetShare: true });
    expect(r.target).toEqual({
      id: sharing.id,
      username: sharing.username,
      displayName: `Visible ${sharing.username}`,
      socialEnabled: true,
      shareSchedule: true,
    });
  });

  it('cada estado de amistad en cada sentido', async () => {
    const v = await user();
    const cases: [string, 'pending' | 'accepted' | 'declined', boolean][] = [
      ['pending_out', 'pending', true],
      ['pending_in', 'pending', false],
      ['declined_out', 'declined', true],
      ['declined_in', 'declined', false],
      ['accepted', 'accepted', true],
      ['accepted', 'accepted', false],
    ];
    for (const [expected, status, mine] of cases) {
      const t = await user();
      await (mine ? friendship(v.id, t.id, status) : friendship(t.id, v.id, status));
      const r = await resolve(v.id, { userId: t.id });
      expect(r.facts.friendship, `${status} ${mine ? 'mía' : 'suya'}`).toBe(expected);
      expect(r.friendship?.status).toBe(status);
      expect(r.friendship?.requesterId).toBe(mine ? v.id : t.id);
    }
  });

  it('bloqueos en cada sentido y mutuo', async () => {
    const v = await user();
    const byTarget = await user();
    const byViewer = await user();
    const mutual = await user();
    await block(byTarget.id, v.id);
    await block(v.id, byViewer.id);
    await block(v.id, mutual.id);
    await block(mutual.id, v.id);
    expect((await resolve(v.id, { userId: byTarget.id })).facts).toEqual({ ...base, blockedByTarget: true });
    expect((await resolve(v.id, { userId: byViewer.id })).facts).toEqual({ ...base, blockedByViewer: true });
    expect((await resolve(v.id, { userId: mutual.id })).facts).toEqual({
      ...base,
      blockedByTarget: true,
      blockedByViewer: true,
    });
  });

  it('yo mismo por id y por nombre', async () => {
    const v = await user({ share: true });
    const self = { ...base, isSelf: true, targetShare: true };
    expect((await resolve(v.id, { userId: v.id })).facts).toEqual(self);
    expect((await resolve(v.id, { username: v.username })).facts).toEqual(self);
  });

  it('por nombre: sin distinguir mayúsculas (CITEXT), sin coincidencias parciales', async () => {
    const v = await user();
    const t = await user({ name: 'ana_garcia' });
    expect((await resolve(v.id, { username: 'ANA_Garcia' })).target?.id).toBe(t.id);
    expect((await resolve(v.id, { username: 'ana' })).facts).toEqual(missing);
    expect((await resolve(v.id, { username: 'ana%' })).facts).toEqual(missing);
  });

  it('por token de invitación: solo una activa da el invitador (y su id); usada, revocada, caducada o inexistente, como un inexistente', async () => {
    const v = await user();
    const t = await user();
    const hash = (s: string) => createHash('sha256').update(s).digest('hex');
    const invite = async (token: string, set = '') => {
      const id = randomUUID();
      await sql`INSERT INTO friend_invites (id, inviter_id, token_hash, created_at, expires_at)
                VALUES (${id}, ${t.id}, ${hash(token)}, now() - interval '10 days', now() + interval '1 day')`;
      if (set) await sql.unsafe(`UPDATE friend_invites SET ${set} WHERE id = '${id}'`);
      return id;
    };
    const active = await invite('activa');
    await invite('usada', `used_at = now(), used_by = '${v.id}'`);
    await invite('revocada', 'revoked_at = now()');
    await invite('caducada', "expires_at = now() - interval '1 second'");
    const ok = await resolve(v.id, { inviteTokenHash: hash('activa') });
    expect(ok.facts).toEqual(base);
    expect(ok.target?.id).toBe(t.id);
    expect(ok.inviteId).toBe(active);
    for (const token of ['usada', 'revocada', 'caducada', 'no-existe']) {
      const r = await resolve(v.id, { inviteTokenHash: hash(token) });
      expect(r.facts, token).toEqual(missing);
      expect(r.inviteId).toBeNull();
    }
    // Con destino por id, la invitación no interviene.
    expect((await resolve(v.id, { userId: t.id })).inviteId).toBeNull();
  });

  it('un bloqueo o una amistad con terceros no se mezclan con la pareja', async () => {
    const v = await user();
    const t = await user();
    const other = await user();
    await friendship(v.id, other.id, 'accepted');
    await block(other.id, v.id);
    await block(t.id, other.id);
    expect((await resolve(v.id, { userId: t.id })).facts).toEqual(base);
  });
});

describe('decideAccess: casos con "ruta": "post" de privacidad.json (spec 009, T008)', () => {
  it('hay casos de post, también los del autor con la tarea borrada y con la publicación oculta', () => {
    expect(accesoPost.length).toBeGreaterThan(20);
    const autor = accesoPost.filter((c) => c.hechos.isSelf && c.hechos.viewerSocial);
    expect(autor.some((c) => !c.hechos.post.taskAlive)).toBe(true);
    expect(autor.some((c) => c.hechos.post.hiddenByViewer)).toBe(true);
  });
  for (const caso of accesoPost) {
    it(`post: ${caso.nombre} → ${caso.esperado}`, () => {
      expect(decideAccess('post', caso.hechos)).toBe(caso.esperado);
    });
  }
  it('la ruta post sin hechos de publicación → not_found (nunca ok por omisión)', () => {
    const { post: _post, ...sinPost } = accesoPost.find((c) => c.esperado === 'ok' && !c.hechos.isSelf)!.hechos;
    expect(decideAccess('post', sinPost)).toBe('not_found');
  });
});

describe('resolveAccess con destino { postId } contra la base (spec 009, T008)', () => {
  let setup: Database;
  let counted: Database;
  let statements = 0;
  let sql: Database['client'];

  beforeAll(async () => {
    setup = await setupTestDb();
    sql = setup.client;
    counted = createDb(testDatabaseUrl(), { max: 1, onnotice: () => {}, debug: () => void statements++ });
    await counted.client`SELECT 1`;
  });
  beforeEach(async () => {
    await truncateAll(sql);
  });
  afterAll(async () => {
    await counted?.client.end();
    await sql?.end();
  });

  let n = 0;
  async function user(fields: { social?: boolean; share?: boolean } = {}) {
    const id = randomUUID();
    const username = `post_user_${++n}`;
    await sql`INSERT INTO users (id, email, password_hash, username, display_name, social_enabled, share_schedule)
              VALUES (${id}, ${`${username}@example.com`}, ${ARGON}, ${username}, ${'Visible ' + username},
                      ${fields.social ?? true}, ${fields.share ?? false})`;
    return id;
  }
  async function friends(a: string, b: string, status: 'pending' | 'accepted' | 'declined' = 'accepted') {
    await sql`INSERT INTO friendships (id, requester_id, addressee_id, status, accepted_at)
              VALUES (${randomUUID()}, ${a}, ${b}, ${status}, ${status === 'accepted' ? sql`now()` : null})`;
  }
  async function block(blocker: string, blocked: string) {
    await sql`INSERT INTO user_blocks (blocker_id, blocked_id) VALUES (${blocker}, ${blocked})`;
  }

  interface PostSetup {
    group?: { visible?: boolean; deleted?: boolean } | null;
    taskDeleted?: boolean;
  }
  /** Una publicación viva de `author` (por defecto, en un grupo vivo y visible). */
  async function post(author: string, s: PostSetup = {}) {
    let groupId: string | null = null;
    if (s.group !== null) {
      groupId = randomUUID();
      await sql`INSERT INTO task_groups (id, user_id, name, is_visible_to_friends)
                VALUES (${groupId}, ${author}, 'Deporte', ${s.group?.visible ?? true})`;
    }
    const taskId = randomUUID();
    await sql`INSERT INTO tasks (id, user_id, title, group_id) VALUES (${taskId}, ${author}, 'Correr', ${groupId})`;
    const completionId = randomUUID();
    const postId = randomUUID();
    const day = new Date(Date.UTC(2026, 0, 1) + ++n * 86_400_000).toISOString().slice(0, 10);
    await sql`INSERT INTO task_completions (id, task_id, user_id, occurrence_date, completed_at, cup_date, received_on, published_at, post_id)
              VALUES (${completionId}, ${taskId}, ${author}, ${day}, now(), ${day}, ${day}, now(), ${postId})`;
    // Borrados directos en la base (la API retira la publicación al borrar la tarea; aquí se prueban
    // los hechos tal cual).
    if (s.group?.deleted) await sql`UPDATE task_groups SET deleted_at = now() WHERE id = ${groupId}`;
    if (s.taskDeleted) await sql`UPDATE tasks SET deleted_at = now() WHERE id = ${taskId}`;
    return { postId, completionId, taskId, groupId };
  }

  async function resolve(viewer: string, target: Parameters<typeof resolveAccess>[2]) {
    statements = 0;
    const r = await resolveAccess(counted.db, viewer, target);
    expect(statements, 'una sola sentencia SQL').toBe(1);
    return r;
  }

  const live: PostFacts = { exists: true, live: true, taskAlive: true, groupVisible: true, hiddenByViewer: false };
  const noPost: PostFacts = { exists: false, live: false, taskAlive: false, groupVisible: false, hiddenByViewer: false };
  const friendFacts: AccessFacts = {
    viewerSocial: true,
    targetExists: true,
    isSelf: false,
    targetSocial: true,
    targetShare: false,
    friendship: 'accepted',
    blockedByTarget: false,
    blockedByViewer: false,
    post: live,
  };
  const missing: AccessFacts = {
    viewerSocial: true,
    targetExists: false,
    isSelf: false,
    targetSocial: false,
    targetShare: false,
    friendship: 'none',
    blockedByTarget: false,
    blockedByViewer: false,
    post: noPost,
  };

  it('publicación viva de un amigo: hechos completos y el autor como destino', async () => {
    const v = await user();
    const a = await user();
    await friends(a, v);
    const p = await post(a);
    const r = await resolve(v, { postId: p.postId });
    expect(r.facts).toEqual(friendFacts);
    expect(r.target?.id).toBe(a);
    expect(decideAccess('post', r.facts)).toBe('ok');
  });

  it('inexistente, mal formado, el id del completado, el de la tarea o el del autor en lugar del postId → como inexistente', async () => {
    const v = await user();
    const a = await user();
    await friends(a, v);
    const p = await post(a);
    for (const postId of [randomUUID(), 'no-es-un-uuid', '', p.completionId, p.taskId, a]) {
      const r = await resolve(v, { postId });
      expect(r.facts, postId).toEqual(missing);
      expect(r.target).toBeNull();
      expect(r.friendship).toBeNull();
    }
  });

  it('retirada y desmarcada: dejan de existir (el post_id se borra)', async () => {
    const v = await user();
    const a = await user();
    await friends(a, v);
    const retired = await post(a);
    await sql`UPDATE task_completions SET published_at = NULL, post_id = NULL WHERE id = ${retired.completionId}`;
    const unchecked = await post(a);
    await sql`UPDATE task_completions SET deleted_at = now() WHERE id = ${unchecked.completionId}`;
    for (const p of [retired, unchecked]) expect((await resolve(v, { postId: p.postId })).facts).toEqual(missing);
  });

  it('tarea borrada, grupo no visible, grupo borrado y tarea sin grupo', async () => {
    const v = await user();
    const a = await user();
    await friends(a, v);
    const cases: [PostSetup, Partial<PostFacts>][] = [
      [{ taskDeleted: true }, { taskAlive: false }],
      [{ group: { visible: false } }, { groupVisible: false }],
      [{ group: { deleted: true } }, { groupVisible: false }],
      [{ group: { visible: false, deleted: true } }, { groupVisible: false }],
      [{ group: null }, { groupVisible: false }],
    ];
    for (const [setup, expected] of cases) {
      const p = await post(a, setup);
      const r = await resolve(v, { postId: p.postId });
      expect(r.facts, JSON.stringify(setup)).toEqual({ ...friendFacts, post: { ...live, ...expected } });
      expect(decideAccess('post', r.facts)).toBe('not_found');
    }
  });

  it('oculta por quien mira (y solo para él)', async () => {
    const v = await user();
    const w = await user();
    const a = await user();
    await friends(a, v);
    await friends(w, a);
    const p = await post(a);
    await sql`INSERT INTO hidden_posts (user_id, post_id) VALUES (${v}, ${p.postId})`;
    expect((await resolve(v, { postId: p.postId })).facts).toEqual({ ...friendFacts, post: { ...live, hiddenByViewer: true } });
    expect((await resolve(w, { postId: p.postId })).facts).toEqual(friendFacts);
  });

  it('autor con lo social apagado, quien mira apagado, bloqueos en cada sentido', async () => {
    const v = await user();
    const off = await user({ social: false, share: true });
    await friends(off, v);
    const pOff = await post(off);
    expect((await resolve(v, { postId: pOff.postId })).facts).toEqual({ ...friendFacts, targetSocial: false, targetShare: true });

    const viewerOff = await user({ social: false });
    const a = await user();
    await friends(a, viewerOff);
    const p = await post(a);
    expect((await resolve(viewerOff, { postId: p.postId })).facts).toEqual({ ...friendFacts, viewerSocial: false });

    const byAuthor = await user();
    const byViewer = await user();
    await block(byAuthor, v);
    await block(v, byViewer);
    const p1 = await post(byAuthor);
    const p2 = await post(byViewer);
    expect((await resolve(v, { postId: p1.postId })).facts).toEqual({ ...friendFacts, friendship: 'none', blockedByTarget: true });
    expect((await resolve(v, { postId: p2.postId })).facts).toEqual({ ...friendFacts, friendship: 'none', blockedByViewer: true });
  });

  it('cada estado de amistad con el autor', async () => {
    const v = await user();
    const cases: [FriendshipFact, 'pending' | 'accepted' | 'declined' | null, boolean][] = [
      ['none', null, true],
      ['pending_out', 'pending', true],
      ['pending_in', 'pending', false],
      ['declined_out', 'declined', true],
      ['declined_in', 'declined', false],
      ['accepted', 'accepted', false],
    ];
    for (const [expected, status, mine] of cases) {
      const a = await user();
      if (status) await (mine ? friends(v, a, status) : friends(a, v, status));
      const p = await post(a);
      const r = await resolve(v, { postId: p.postId });
      expect(r.facts.friendship, expected).toBe(expected);
      expect(decideAccess('post', r.facts)).toBe(expected === 'accepted' ? 'ok' : 'not_found');
    }
  });

  it('yo autor: isSelf, mi propia publicación aunque su grupo ya no sea visible', async () => {
    const a = await user();
    const p = await post(a, { group: { visible: false } });
    const r = await resolve(a, { postId: p.postId });
    expect(r.facts).toEqual({ ...friendFacts, isSelf: true, friendship: 'none', post: { ...live, groupVisible: false } });
    expect(decideAccess('post', r.facts)).toBe('ok');
  });

  it('las rutas de la 008 no cambian: destino por usuario sin hechos de publicación', async () => {
    const v = await user();
    const a = await user();
    await friends(a, v);
    const r = await resolve(v, { userId: a });
    expect(r.facts.post).toBeUndefined();
    expect(decideAccess('cups', r.facts)).toBe('ok');
  });
});
