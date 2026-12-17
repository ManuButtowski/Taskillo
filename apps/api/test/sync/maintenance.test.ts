// Mantenimiento diario de la sincronización (research R8) contra PostgreSQL real.
import { randomUUID } from 'node:crypto';
import { afterAll, afterEach, beforeAll, beforeEach, describe, expect, it, vi } from 'vitest';
import type { Database } from '../../src/db/client.js';

import { createLogger, type Logger } from '../../src/lib/logger.js';
import {
  MAINTENANCE_FIRST_RUN_MS,
  MAINTENANCE_INTERVAL_MS,
  runSyncMaintenance,
  scheduleSyncMaintenance,
} from '../../src/sync/maintenance.js';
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

describe('T020: batchSize', () => {
  it.each([0, -1, 1.5, Number.NaN, Number.POSITIVE_INFINITY])('batchSize %s lanza un error de validación', async (batchSize) => {
    await expect(runSyncMaintenance(main.db, { batchSize })).rejects.toThrow(RangeError);
  });
});

describe('T020: varios usuarios en un lote', () => {
  it('purga lo de dos usuarios en el mismo lote y marca a cada uno con su máximo', async () => {
    const a = await insertUser();
    const b = await insertUser();
    const a1 = await insertGroup(a, 100);
    const a2 = await insertGroup(a, 100);
    const b1 = await insertGroup(b, 100);
    const vivoA = await insertGroup(a);
    // Un lote que abarca las tres filas de los dos usuarios.
    const res = await runSyncMaintenance(main.db, { batchSize: 10 });
    expect(res.purged.taskGroup).toBe(3);
    expect(await groupIds()).toEqual([vivoA.id]);
    expect(await mark(a)).toBe(Math.max(a1.seq, a2.seq));
    expect(await mark(b)).toBe(b1.seq);
  });
});

// Spec 007 (research R8): la cascada de la FK al purgar una tarea se llevaba sus completados, con
// sus copas, y podía borrar un desmarcado más reciente que la marca de purga. Ahora una tarea solo
// se purga cuando ya no le queda ningún completado.
describe('spec 007: la purga no borra copas', () => {
  /** Tarea borrada hace `daysAgo` días (por SQL, como haría el push hace tiempo). */
  async function deletedTask(userId: string, daysAgo: number) {
    const id = randomUUID();
    await main.client`INSERT INTO tasks (id, user_id, title) VALUES (${id}, ${userId}, 'Tarea')`;
    await main.client`UPDATE tasks SET deleted_at = now() - make_interval(days => ${daysAgo}) WHERE id = ${id}`;
    return id;
  }
  let occ = 0;
  /** Completado con copa; si `deletedDaysAgo` viene, desmarcado hace esos días (copa 0). */
  async function completion(userId: string, taskId: string, deletedDaysAgo?: number) {
    const id = randomUUID();
    const day = new Date(Date.UTC(2026, 0, 1) + ++occ * 86_400_000).toISOString().slice(0, 10);
    await main.client`
      INSERT INTO task_completions (id, task_id, user_id, occurrence_date, completed_at, cup_date, received_on, points_awarded)
      VALUES (${id}, ${taskId}, ${userId}, ${day}, now() - interval '200 days', ${day}, ${day}, ${deletedDaysAgo === undefined ? 1 : 0})`;
    if (deletedDaysAgo !== undefined) {
      await main.client`UPDATE task_completions SET deleted_at = now() - make_interval(days => ${deletedDaysAgo})
                        WHERE id = ${id}`;
    }
    const [row] = await main.client<{ server_seq: string }[]>`SELECT server_seq FROM task_completions WHERE id = ${id}`;
    return { id, seq: Number(row!.server_seq) };
  }
  const exists = async (table: 'tasks' | 'task_completions', id: string) =>
    (await main.client`SELECT 1 FROM ${main.client(table)} WHERE id = ${id}`).length === 1;

  it('una tarea borrada hace 100 días con un completado vivo no se purga y el completado conserva su copa', async () => {
    const u = await insertUser();
    const t = await deletedTask(u, 100);
    const c = await completion(u, t);
    for (let i = 0; i < 2; i++) {
      const res = await runSyncMaintenance(main.db);
      expect(res.purged.task).toBe(0);
      expect(res.purged.taskCompletion).toBe(0);
    }
    expect(await exists('tasks', t)).toBe(true);
    const [row] = await main.client<{ points_awarded: number; deleted_at: Date | null }[]>`
      SELECT points_awarded, deleted_at FROM task_completions WHERE id = ${c.id}`;
    expect(row).toEqual({ points_awarded: 1, deleted_at: null });
    expect(await mark(u)).toBeNull();
  });

  it('con solo desmarcados de hace 100 días: primero caen ellos (sube la marca) y la tarea después, nunca antes', async () => {
    const u = await insertUser();
    const t = await deletedTask(u, 100);
    const c1 = await completion(u, t, 100);
    const c2 = await completion(u, t, 95);
    const res = await runSyncMaintenance(main.db);
    expect(res.purged.taskCompletion).toBe(2);
    expect(await exists('task_completions', c1.id)).toBe(false);
    expect(await exists('task_completions', c2.id)).toBe(false);
    // La marca cubre los desmarcados purgados (el dispositivo atrasado recibirá 410).
    expect(await mark(u)).toBeGreaterThanOrEqual(Math.max(c1.seq, c2.seq));
    // La tarea cae en esta pasada o en la siguiente.
    if (await exists('tasks', t)) {
      expect(res.purged.task).toBe(0);
      const again = await runSyncMaintenance(main.db);
      expect(again.purged.task).toBe(1);
    }
    expect(await exists('tasks', t)).toBe(false);
  });

  it('un desmarcado reciente de una tarea borrada hace 100 días impide purgarla', async () => {
    const u = await insertUser();
    const t = await deletedTask(u, 100);
    await completion(u, t, 100);
    const recent = await completion(u, t, 10);
    for (let i = 0; i < 2; i++) await runSyncMaintenance(main.db);
    expect(await exists('tasks', t)).toBe(true);
    expect(await exists('task_completions', recent.id)).toBe(true);
  });

  it('una tarea borrada hace 100 días sin completados se purga como antes', async () => {
    const u = await insertUser();
    const t = await deletedTask(u, 100);
    const res = await runSyncMaintenance(main.db);
    expect(res.purged.task).toBe(1);
    expect(await exists('tasks', t)).toBe(false);
  });
});

describe('purga de sesiones rotadas (P6)', () => {
  /** Familia con una sesión rotada hace `rotatedHoursAgo` y, si se pide, la vigente. */
  async function insertFamily(userId: string, rotatedHoursAgo: number[], live = true) {
    const deviceId = randomUUID();
    const familyId = randomUUID();
    await main.client`INSERT INTO devices (id, user_id, platform) VALUES (${deviceId}, ${userId}, 'windows')`;
    const hash = () => randomUUID().replaceAll('-', '') + randomUUID().replaceAll('-', '');
    for (const h of rotatedHoursAgo) {
      await main.client`
        INSERT INTO sessions (id, user_id, device_id, family_id, refresh_token_hash, created_at, expires_at, rotated_at)
        VALUES (${randomUUID()}, ${userId}, ${deviceId}, ${familyId}, ${hash()},
                now() - make_interval(secs => ${(h + 1) * 3600}), now() + interval '20 days', now() - make_interval(secs => ${h * 3600}))`;
    }
    let liveId: string | null = null;
    if (live) {
      liveId = randomUUID();
      await main.client`
        INSERT INTO sessions (id, user_id, device_id, family_id, refresh_token_hash, expires_at)
        VALUES (${liveId}, ${userId}, ${deviceId}, ${familyId}, ${hash()}, now() + interval '20 days')`;
    }
    return { liveId };
  }
  const sessionCount = async () => Number((await main.client<{ n: string }[]>`SELECT count(*) AS n FROM sessions`)[0]!.n);

  it('borra las rotadas de más de 24 h, conserva la vigente y las rotadas recientes', async () => {
    const u = await insertUser();
    const fam = await insertFamily(u, [48, 30, 2]);
    const result = await runSyncMaintenance(main.db);
    expect(result.sessions).toBe(2);
    expect(await sessionCount()).toBe(2);
    const left = await main.client<{ id: string; rotated_at: Date | null }[]>`SELECT id, rotated_at FROM sessions`;
    expect(left.some((r) => r.id === fam.liveId && r.rotated_at === null)).toBe(true);
  });

  it('respeta batchSize: purga todas aunque haya más que el tamaño del lote', async () => {
    const u = await insertUser();
    await insertFamily(u, [100, 90, 80, 70, 60]);
    const result = await runSyncMaintenance(main.db, { batchSize: 2 });
    expect(result.sessions).toBe(5);
    expect(await sessionCount()).toBe(1);
  });

  it('un refresh legítimo repetido tras 14 min sigue funcionando (la vigente no se toca)', async () => {
    const u = await insertUser();
    await insertFamily(u, [0.25]);
    await runSyncMaintenance(main.db);
    expect(await sessionCount()).toBe(2);
  });
});

describe('spec 008: purga de invitaciones', () => {
  async function invite(userId: string, set: string) {
    const id = randomUUID();
    const hash = randomUUID().replace(/-/g, '').padEnd(64, '0');
    await main.client`INSERT INTO friend_invites (id, inviter_id, token_hash, created_at, expires_at)
                      VALUES (${id}, ${userId}, ${hash}, now() - interval '100 days', now() + interval '1 day')`;
    await main.client.unsafe(`UPDATE friend_invites SET ${set} WHERE id = '${id}'`);
    return id;
  }

  it('borra las caducadas, usadas o revocadas hace más de 30 días y conserva el resto', async () => {
    const u = await insertUser();
    const other = await insertUser();
    const keep = [
      await invite(u, `expires_at = now() + interval '6 days'`),
      await invite(u, `expires_at = now() - interval '29 days'`),
      await invite(u, `revoked_at = now() - interval '29 days'`),
      await invite(u, `used_at = now() - interval '29 days', used_by = '${other}'`),
    ];
    await invite(u, `expires_at = now() - interval '31 days'`);
    await invite(u, `revoked_at = now() - interval '31 days'`);
    await invite(u, `used_at = now() - interval '31 days', used_by = '${other}'`);
    const result = await runSyncMaintenance(main.db);
    expect(result.invites).toBe(3);
    const left = (await main.client<{ id: string }[]>`SELECT id FROM friend_invites`).map((r) => r.id).sort();
    expect(left).toEqual([...keep].sort());
  });
});

describe('T020: el log no lleva datos de filas', () => {
  it('solo registra recuentos', async () => {
    const lines: string[] = [];
    const logger = createLogger({ write: (l) => lines.push(l) });
    const u = await insertUser();
    const g = await insertGroup(u, 100);
    await runSyncMaintenance(main.db, { logger });
    const out = lines.join('\n');
    expect(out).toContain('sync_maintenance');
    expect(out).not.toContain(g.id);
    expect(out).not.toContain(u);
    expect(out).not.toContain('Grupo');
    expect(out).not.toContain('example.com');
    const fields = JSON.parse(lines[0]!);
    expect(fields.purged.taskGroup).toBe(1);
  });
});

describe('T020: scheduleSyncMaintenance con reloj falso', () => {
  afterEach(() => vi.useRealTimers());

  /** Base simulada: cada pasada llama a `execute` dos veces (sync_changes y dispositivos). */
  function fakeDb() {
    let calls = 0;
    // Llamadas directas a execute por pasada: sync_changes, dispositivos e invitaciones (spec 008).
    const EXECUTES_PER_PASS = 3;
    const db = {
      transaction: async (fn: (tx: unknown) => Promise<unknown>) =>
        fn({ execute: async () => [{ n: 0, m: 0 }] }),
      execute: async () => [{ n: 0 }],
    };
    const dbCounting = new Proxy(db, {
      get(target, prop) {
        if (prop === 'execute') {
          return async () => {
            calls++;
            return [{ n: 0 }];
          };
        }
        return target[prop as keyof typeof target];
      },
    });
    return { db: dbCounting as unknown as Database['db'], passes: () => Math.floor(calls / EXECUTES_PER_PASS) };
  }

  const silent: Logger = createLogger({ write: () => {} });

  it('primera pasada a los 5 min y luego cada 24 h; stop las cancela', async () => {
    vi.useFakeTimers();
    const f = fakeDb();
    const stop = scheduleSyncMaintenance(f.db, silent);

    await vi.advanceTimersByTimeAsync(MAINTENANCE_FIRST_RUN_MS - 1);
    expect(f.passes()).toBe(0);
    await vi.advanceTimersByTimeAsync(1);
    expect(f.passes()).toBe(1);

    await vi.advanceTimersByTimeAsync(MAINTENANCE_INTERVAL_MS - MAINTENANCE_FIRST_RUN_MS);
    expect(f.passes()).toBe(2);
    await vi.advanceTimersByTimeAsync(MAINTENANCE_INTERVAL_MS);
    expect(f.passes()).toBe(3);

    stop();
    await vi.advanceTimersByTimeAsync(MAINTENANCE_INTERVAL_MS * 2);
    expect(f.passes()).toBe(3);
  });
});
