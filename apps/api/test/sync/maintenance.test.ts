// Mantenimiento diario de la sincronización (research R8) contra PostgreSQL real.
import { randomUUID } from 'node:crypto';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { Database } from '../../src/db/client.js';
import { runSyncMaintenance } from '../../src/sync/maintenance.js';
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
  const username = `mnt_user_${++counter}`;
  await main.client`INSERT INTO users (id, email, password_hash, username, display_name)
                    VALUES (${id}, ${`${username}@example.com`}, ${ARGON}, ${username}, 'Nombre')`;
  return id;
}

/** Crea un grupo; si `deletedDaysAgo` viene, lo borra con `deleted_at` retrasado. Devuelve id y server_seq. */
async function insertGroup(userId: string, deletedDaysAgo?: number) {
  const id = randomUUID();
  await main.client`INSERT INTO task_groups (id, user_id, name) VALUES (${id}, ${userId}, 'Grupo')`;
  if (deletedDaysAgo !== undefined) {
    await main.client`UPDATE task_groups SET deleted_at = now() - make_interval(days => ${deletedDaysAgo})
                      WHERE id = ${id}`;
  }
  const [row] = await main.client<{ server_seq: string }[]>`SELECT server_seq FROM task_groups WHERE id = ${id}`;
  return { id, seq: Number(row!.server_seq) };
}

const groupIds = async () =>
  (await main.client<{ id: string }[]>`SELECT id FROM task_groups`).map((r) => r.id);
const mark = async (userId: string) => {
  const rows = await main.client<{ purged_seq: string }[]>`
    SELECT purged_seq FROM sync_purge_marks WHERE user_id = ${userId}`;
  return rows[0] ? Number(rows[0].purged_seq) : null;
};

describe('purga de borrados', () => {
  it('purga solo lo borrado hace más de 90 días', async () => {
    const u = await insertUser();
    const viejo = await insertGroup(u, 91);
    const reciente = await insertGroup(u, 89);
    const vivo = await insertGroup(u);
    const res = await runSyncMaintenance(main.db);
    expect(res.purged.taskGroup).toBe(1);
    const ids = await groupIds();
    expect(ids).not.toContain(viejo.id);
    expect(ids).toContain(reciente.id);
    expect(ids).toContain(vivo.id);
  });

  it('procesa varios lotes', async () => {
    const u = await insertUser();
    for (let i = 0; i < 5; i++) await insertGroup(u, 100);
    const vivo = await insertGroup(u);
    const res = await runSyncMaintenance(main.db, { batchSize: 2 });
    expect(res.purged.taskGroup).toBe(5);
    expect(await groupIds()).toEqual([vivo.id]);
  });

  it('la marca del usuario es el máximo server_seq purgado y nunca baja', async () => {
    const u = await insertUser();
    const a = await insertGroup(u, 100);
    const b = await insertGroup(u, 100);
    const max = Math.max(a.seq, b.seq);
    await runSyncMaintenance(main.db);
    expect(await mark(u)).toBe(max);
    // Una purga posterior con un server_seq mayor la sube; con uno menor no la baja.
    const c = await insertGroup(u, 100);
    await runSyncMaintenance(main.db);
    expect(await mark(u)).toBe(c.seq);
    await main.client`UPDATE sync_purge_marks SET purged_seq = ${c.seq + 1000} WHERE user_id = ${u}`;
    await insertGroup(u, 100);
    await runSyncMaintenance(main.db);
    expect(await mark(u)).toBe(c.seq + 1000);
  });

  it('otro usuario sin borrados no cambia y no tiene marca', async () => {
    const u1 = await insertUser();
    const u2 = await insertUser();
    await insertGroup(u1, 100);
    const g2 = await insertGroup(u2);
    await runSyncMaintenance(main.db);
    expect(await mark(u2)).toBeNull();
    expect(await groupIds()).toEqual([g2.id]);
    expect(await mark(u1)).not.toBeNull();
  });
});

describe('sync_changes caducados', () => {
  it('borra los de más de 90 días y conserva los recientes', async () => {
    const u = await insertUser();
    const rowId = randomUUID();
    const viejo = randomUUID();
    const nuevo = randomUUID();
    await main.client`INSERT INTO sync_changes (change_id, user_id, entity, row_id, received_at)
      VALUES (${viejo}, ${u}, 'taskGroup', ${rowId}, now() - interval '91 days'),
             (${nuevo}, ${u}, 'taskGroup', ${rowId}, now() - interval '89 days')`;
    const res = await runSyncMaintenance(main.db);
    expect(res.syncChanges).toBe(1);
    const left = await main.client<{ change_id: string }[]>`SELECT change_id FROM sync_changes`;
    expect(left.map((r) => r.change_id)).toEqual([nuevo]);
  });
});

describe('dispositivos huérfanos', () => {
  async function insertDevice(userId: string, createdDaysAgo: number, session?: 'alive' | 'revoked' | 'rotated' | 'expired') {
    const id = randomUUID();
    await main.client`INSERT INTO devices (id, user_id, platform, name, created_at)
      VALUES (${id}, ${userId}, 'windows', 'PC', now() - make_interval(days => ${createdDaysAgo}))`;
    if (session) {
      await main.client`INSERT INTO sessions (id, user_id, device_id, family_id, refresh_token_hash, expires_at, created_at, rotated_at, revoked_at)
        VALUES (${randomUUID()}, ${userId}, ${id}, ${randomUUID()}, ${randomUUID().replaceAll('-', '').repeat(2)},
          now() + ${session === 'expired' ? '-1 day' : '30 days'}::interval, now() - interval '10 days',
          ${session === 'rotated' ? main.client`now()` : null},
          ${session === 'revoked' ? main.client`now()` : null})`;
    }
    return id;
  }
  const deviceIds = async () => (await main.client<{ id: string }[]>`SELECT id FROM devices`).map((r) => r.id);

  it('borra el huérfano de más de un día con sus sesiones y conserva el resto', async () => {
    const u = await insertUser();
    const sinToken = await insertDevice(u, 2);
    const revocado = await insertDevice(u, 5, 'revoked');
    const rotado = await insertDevice(u, 5, 'rotated');
    const caducado = await insertDevice(u, 5, 'expired');
    const vivo = await insertDevice(u, 5, 'alive');
    const reciente = await insertDevice(u, 0);
    const res = await runSyncMaintenance(main.db);
    expect(res.devices).toBe(4);
    const left = await deviceIds();
    expect(left.sort()).toEqual([vivo, reciente].sort());
    expect(left).not.toContain(sinToken);
    expect(left).not.toContain(revocado);
    expect(left).not.toContain(rotado);
    expect(left).not.toContain(caducado);
    const sessions = await main.client`SELECT 1 FROM sessions WHERE device_id <> ${vivo}`;
    expect(sessions).toHaveLength(0);
  });
});
