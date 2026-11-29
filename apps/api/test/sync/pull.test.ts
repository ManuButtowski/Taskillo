// Servicio pull (research R7, data-model.md "Comprobación de resincronización") contra
// PostgreSQL real. Test-primero (principio VII).
import { randomUUID } from 'node:crypto';
import { v7 as uuidv7 } from 'uuid';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { Database } from '../../src/db/client.js';
import { pullChanges, ResyncRequiredError, type PullAuth } from '../../src/sync/pull.js';
import { setupTestDb, truncateAll } from '../support/db.js';

const ARGON = '$argon2id$v=19$m=19456,t=2,p=1$c2FsdA$aGFzaA';
let main: Database;
let counter = 0;

beforeAll(async () => {
  main = await setupTestDb();
});
beforeEach(async () => {
  await truncateAll(main.client);
});
afterAll(async () => {
  await main.client.end();
});

async function insertUser() {
  const id = randomUUID();
  const username = `pull_user_${++counter}`;
  await main.client`INSERT INTO users (id, email, password_hash, username, display_name)
                    VALUES (${id}, ${`${username}@example.com`}, ${ARGON}, ${username}, 'Nombre')`;
  return id;
}

/** Dispositivo con una sesión viva; devuelve la familia del token (lo que lleva el JWT). */
async function insertDevice(userId: string) {
  const deviceId = randomUUID();
  const familyId = uuidv7();
  await main.client`INSERT INTO devices (id, user_id, platform, name) VALUES (${deviceId}, ${userId}, 'windows', 'PC')`;
  await main.client`INSERT INTO sessions (id, user_id, device_id, family_id, refresh_token_hash, expires_at)
    VALUES (${uuidv7()}, ${userId}, ${deviceId}, ${familyId}, ${randomUUID().replaceAll('-', '').repeat(2)},
            now() + interval '30 days')`;
  return { deviceId, familyId };
}

/** Crea un grupo (el disparador pone server_seq); si `deleted`, lo borra después. */
async function insertGroup(userId: string, opts: { deleted?: boolean; name?: string } = {}) {
  const id = uuidv7();
  await main.client`INSERT INTO task_groups (id, user_id, name) VALUES (${id}, ${userId}, ${opts.name ?? 'Grupo'})`;
  if (opts.deleted) await main.client`UPDATE task_groups SET deleted_at = now() WHERE id = ${id}`;
  const [row] = await main.client<{ server_seq: string }[]>`SELECT server_seq FROM task_groups WHERE id = ${id}`;
  return { id, seq: Number(row!.server_seq) };
}

async function lastSeqValue() {
  const [row] = await main.client<{ last_value: string }[]>`SELECT last_value FROM sync_seq`;
  return Number(row!.last_value);
}

async function setMark(userId: string, purgedSeq: number) {
  await main.client`INSERT INTO sync_purge_marks (user_id, purged_seq) VALUES (${userId}, ${purgedSeq})`;
}

async function device(deviceId: string) {
  const [row] = await main.client<{ last_sync_seq: string; last_seen_at: string | Date }[]>`
    SELECT last_sync_seq, last_seen_at FROM devices WHERE id = ${deviceId}`;
  return { lastSyncSeq: Number(row!.last_sync_seq), lastSeenAt: new Date(row!.last_seen_at) };
}

/** Usuario con un dispositivo: lo mínimo para llamar al servicio. */
async function account() {
  const userId = await insertUser();
  const dev = await insertDevice(userId);
  const auth: PullAuth = { userId, familyId: dev.familyId };
  return { userId, auth, deviceId: dev.deviceId };
}

const pull = (auth: PullAuth, since?: number, limit?: number) => pullChanges(main.db, auth, { since, limit });

describe('filas y orden', () => {
  it('devuelve las filas con serverSeq > since, incluidas las borradas, con la forma de la API', async () => {
    const { userId, auth } = await account();
    const a = await insertGroup(userId, { name: 'Antes' });
    const b = await insertGroup(userId, { name: 'Viva' });
    const c = await insertGroup(userId, { name: 'Borrada', deleted: true });

    const page = await pull(auth, a.seq);
    expect(page.taskGroups.map((g) => g.id)).toEqual([b.id, c.id]);
    expect(page.hasMore).toBe(false);
    expect(page.cursor).toBe(c.seq);

    const borrada = page.taskGroups[1]!;
    expect(borrada.deletedAt).not.toBeNull();
    expect(borrada).toMatchObject({ name: 'Borrada', colorHex: '#3B82F6', icon: null, sortOrder: 0, version: 2 });
    expect(borrada.serverSeq).toBe(c.seq);
    expect(typeof borrada.createdAt).toBe('string');
    expect(new Date(borrada.deletedAt!).toISOString()).toBe(borrada.deletedAt);
  });

  it('since por defecto es 0 y devuelve todo en orden de serverSeq, no de creación', async () => {
    const { userId, auth } = await account();
    const a = await insertGroup(userId);
    const b = await insertGroup(userId);
    // Editar `a` le da un server_seq nuevo: ahora va detrás de `b`.
    await main.client`UPDATE task_groups SET name = 'Editado' WHERE id = ${a.id}`;
    const page = await pullChanges(main.db, auth);
    expect(page.taskGroups.map((g) => g.id)).toEqual([b.id, a.id]);
    const seqs = page.taskGroups.map((g) => g.serverSeq);
    expect(seqs).toEqual([...seqs].sort((x, y) => x - y));
  });

  it('solo devuelve filas del usuario del token y las ajenas no mueven el cursor', async () => {
    const u = await account();
    const v = await account();
    const u1 = await insertGroup(u.userId);
    const v1 = await insertGroup(v.userId);
    const u2 = await insertGroup(u.userId);
    const v2 = await insertGroup(v.userId);

    const page = await pull(u.auth, 0);
    expect(page.taskGroups.map((g) => g.id)).toEqual([u1.id, u2.id]);
    expect(page.cursor).toBe(u2.seq);
    expect(JSON.stringify(page)).not.toContain(v1.id);
    expect(JSON.stringify(page)).not.toContain(v2.id);
  });
});

describe('paginación', () => {
  it('corta a limit con hasMore y el cursor de la última fila; sin pérdidas ni duplicados', async () => {
    const { userId, auth } = await account();
    const ids: string[] = [];
    for (let i = 0; i < 5; i++) ids.push((await insertGroup(userId)).id);

    const p1 = await pull(auth, 0, 2);
    expect(p1.taskGroups).toHaveLength(2);
    expect(p1.hasMore).toBe(true);
    expect(p1.cursor).toBe(p1.taskGroups[1]!.serverSeq);

    const p2 = await pull(auth, p1.cursor, 2);
    expect(p2.hasMore).toBe(true);
    const p3 = await pull(auth, p2.cursor, 2);
    expect(p3.taskGroups).toHaveLength(1);
    expect(p3.hasMore).toBe(false);

    expect([...p1.taskGroups, ...p2.taskGroups, ...p3.taskGroups].map((g) => g.id)).toEqual(ids);
  });

  it('si quedan justo limit filas, hasMore es false', async () => {
    const { userId, auth } = await account();
    for (let i = 0; i < 4; i++) await insertGroup(userId);
    const p1 = await pull(auth, 0, 2);
    const p2 = await pull(auth, p1.cursor, 2);
    expect(p2.taskGroups).toHaveLength(2);
    expect(p2.hasMore).toBe(false);
  });

  it('una página vacía devuelve since como cursor', async () => {
    const { userId, auth } = await account();
    const last = await insertGroup(userId);
    const page = await pull(auth, last.seq);
    expect(page).toEqual({ cursor: last.seq, hasMore: false, taskGroups: [], tasks: [], taskExceptions: [], taskCompletions: [] });
  });

  it('sin ninguna fila y since = 0, cursor 0', async () => {
    const { auth } = await account();
    expect(await pull(auth)).toEqual({ cursor: 0, hasMore: false, taskGroups: [], tasks: [], taskExceptions: [], taskCompletions: [] });
  });

  it('limit por defecto es 500', async () => {
    const { userId, auth } = await account();
    await main.client`INSERT INTO task_groups (id, user_id, name)
      SELECT gen_random_uuid(), ${userId}, 'Grupo' FROM generate_series(1, 501)`;
    const page = await pull(auth);
    expect(page.taskGroups).toHaveLength(500);
    expect(page.hasMore).toBe(true);
  });
});

describe('410 resync_required', () => {
  it('since > 0 y menor que la marca de purga del usuario', async () => {
    const { userId, auth } = await account();
    const a = await insertGroup(userId);
    const b = await insertGroup(userId);
    await setMark(userId, b.seq);

    const err = await pull(auth, a.seq).catch((e: unknown) => e);
    expect(err).toBeInstanceOf(ResyncRequiredError);
    expect((err as ResyncRequiredError).code).toBe('resync_required');
    await expect(pull(auth, b.seq - 1)).rejects.toBeInstanceOf(ResyncRequiredError);
    // Igual a la marca: el cliente ya vio todo lo purgado.
    await expect(pull(auth, b.seq)).resolves.toMatchObject({ cursor: b.seq });
  });

  it('since mayor que el último valor de sync_seq (base restaurada)', async () => {
    const { userId, auth } = await account();
    await insertGroup(userId);
    const last = await lastSeqValue();
    await expect(pull(auth, last + 1)).rejects.toBeInstanceOf(ResyncRequiredError);
    await expect(pull(auth, last)).resolves.toMatchObject({ cursor: last, taskGroups: [] });
  });

  it('since = 0 nunca da 410, aunque haya marca', async () => {
    const { userId, auth } = await account();
    const a = await insertGroup(userId);
    await setMark(userId, a.seq + 1000);
    await expect(pull(auth, 0)).resolves.toMatchObject({ cursor: a.seq });
  });

  it('la marca de otro usuario no afecta', async () => {
    const u = await account();
    const v = await account();
    const a = await insertGroup(u.userId);
    const b = await insertGroup(u.userId);
    await setMark(v.userId, b.seq);
    await expect(pull(u.auth, a.seq)).resolves.toMatchObject({ cursor: b.seq });
  });
});

describe('cursor del dispositivo (devices.last_sync_seq)', () => {
  it('lo actualiza el dispositivo de la sesión, y solo ese', async () => {
    const u = await account();
    const other = await insertDevice(u.userId);
    const v = await account();
    const g = await insertGroup(u.userId);
    await main.client`UPDATE devices SET last_seen_at = now() - interval '1 hour'`;
    const before = await device(other.deviceId);

    await pull(u.auth, 0);
    const mine = await device(u.deviceId);
    expect(mine.lastSyncSeq).toBe(g.seq);
    expect(Date.now() - mine.lastSeenAt.getTime()).toBeLessThan(60_000);

    expect(await device(other.deviceId)).toEqual(before);
    expect((await device(v.deviceId)).lastSyncSeq).toBe(0);
  });

  it('no escribe si el cursor no avanza y han pasado menos de 5 minutos', async () => {
    const u = await account();
    const g = await insertGroup(u.userId);
    await main.client`UPDATE devices SET last_sync_seq = ${g.seq}, last_seen_at = now() - interval '4 minutes'
                      WHERE id = ${u.deviceId}`;
    const before = await device(u.deviceId);
    await pull(u.auth, g.seq);
    expect(await device(u.deviceId)).toEqual(before);
  });

  it('sí actualiza last_seen_at si han pasado más de 5 minutos aunque el cursor no avance', async () => {
    const u = await account();
    const g = await insertGroup(u.userId);
    await main.client`UPDATE devices SET last_sync_seq = ${g.seq}, last_seen_at = now() - interval '6 minutes'
                      WHERE id = ${u.deviceId}`;
    const before = await device(u.deviceId);
    await pull(u.auth, g.seq);
    const after = await device(u.deviceId);
    expect(after.lastSyncSeq).toBe(g.seq);
    expect(after.lastSeenAt.getTime()).toBeGreaterThan(before.lastSeenAt.getTime());
  });

  it('una familia de otro usuario no actualiza ningún dispositivo', async () => {
    const u = await account();
    const v = await account();
    await insertGroup(u.userId);
    await pullChanges(main.db, { userId: u.userId, familyId: v.auth.familyId }, {});
    expect((await device(v.deviceId)).lastSyncSeq).toBe(0);
  });

  it('un 410 no toca el dispositivo', async () => {
    const u = await account();
    await insertGroup(u.userId); // así g.seq - 1 > 0
    const g = await insertGroup(u.userId);
    await setMark(u.userId, g.seq);
    await main.client`UPDATE devices SET last_seen_at = now() - interval '1 hour'`;
    const before = await device(u.deviceId);
    await expect(pull(u.auth, g.seq - 1)).rejects.toBeInstanceOf(ResyncRequiredError);
    expect(await device(u.deviceId)).toEqual(before);
  });
});
