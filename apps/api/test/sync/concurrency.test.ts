// Cerrojo de sincronización por usuario (research R2) con dos conexiones reales: dentro de un
// usuario, las escrituras se serializan y el orden de server_seq es el de confirmación. Al final,
// el pull concurrente con escrituras y con la purga (T005).
import { randomUUID } from 'node:crypto';
import { sql } from 'drizzle-orm';
import type { TransactionSql } from 'postgres';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { createDb, type Database } from '../../src/db/client.js';
import { lockUserSync } from '../../src/sync/lock.js';
import { runSyncMaintenance } from '../../src/sync/maintenance.js';
import { completionId } from '../../src/sync/ids.js';
import { pullChanges, ResyncRequiredError } from '../../src/sync/pull.js';
import { pushChanges, type PushChangeInput } from '../../src/sync/push.js';
import { setupTestDb, testDatabaseUrl, truncateAll } from '../support/db.js';

const ARGON = '$argon2id$v=19$m=19456,t=2,p=1$c2FsdA$aGFzaA';
const quiet = { onnotice: () => {} };

let main: Database;
let connA: Database;
let connB: Database;

let userCounter = 0;
async function insertUser() {
  const id = randomUUID();
  const username = `lock_user_${++userCounter}`;
  await main.client`INSERT INTO users (id, email, password_hash, username, display_name)
                    VALUES (${id}, ${`${username}@example.com`}, ${ARGON}, ${username}, ${'Nombre'})`;
  return id;
}

async function backendPid(conn: Database): Promise<number> {
  const [row] = await conn.client<{ pid: number }[]>`SELECT pg_backend_pid() AS pid`;
  return row!.pid;
}

/** Espera a que la conexión `pid` quede bloqueada en un cerrojo de aviso (sin dormir a ciegas). */
async function waitUntilBlockedOnAdvisory(pid: number, timeoutMs = 5000): Promise<void> {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    const [row] = await main.client<{ wait_event: string | null }[]>`
      SELECT wait_event FROM pg_stat_activity WHERE pid = ${pid}`;
    if (row?.wait_event === 'advisory') return;
    await new Promise((r) => setTimeout(r, 20));
  }
  throw new Error(`la conexión ${pid} no llegó a bloquearse en el cerrojo`);
}

function deferred() {
  let resolve!: () => void;
  const promise = new Promise<void>((r) => (resolve = r));
  return { promise, resolve };
}

function withTimeout<T>(p: Promise<T>, ms: number, what: string): Promise<T> {
  return Promise.race([
    p,
    new Promise<T>((_, reject) => setTimeout(() => reject(new Error(`${what}: no terminó en ${ms} ms`)), ms)),
  ]);
}

async function insertGroup(conn: Database['client'] | TransactionSql, userId: string): Promise<bigint> {
  const [row] = await conn<{ server_seq: string }[]>`
    INSERT INTO task_groups (id, user_id, name) VALUES (${randomUUID()}, ${userId}, 'Grupo')
    RETURNING server_seq`;
  return BigInt(row!.server_seq);
}

beforeAll(async () => {
  main = await setupTestDb();
  // Conexiones independientes, una por "dispositivo".
  connA = createDb(testDatabaseUrl(), { max: 1, ...quiet });
  connB = createDb(testDatabaseUrl(), { max: 1, ...quiet });
});

beforeEach(async () => {
  await truncateAll(main.client);
});

afterAll(async () => {
  await connA?.client.end();
  await connB?.client.end();
  await main?.client.end();
});

describe('cerrojo por usuario', () => {
  it('una escritura sin confirmar de U bloquea otra de U hasta el COMMIT, que obtiene un server_seq mayor', async () => {
    const u = await insertUser();
    const pidB = await backendPid(connB);
    const release = deferred();
    const written = deferred();
    let seqA = 0n;

    const txA = connA.client.begin(async (tx) => {
      seqA = await insertGroup(tx, u); // el disparador toma el cerrojo de U
      written.resolve();
      await release.promise;
    });
    await written.promise;

    let bDone = false;
    const writeB = insertGroup(connB.client, u).then((seq) => {
      bDone = true;
      return seq;
    });
    await waitUntilBlockedOnAdvisory(pidB);
    expect(bDone).toBe(false);

    release.resolve();
    await txA;
    const seqB = await withTimeout(writeB, 5000, 'escritura de B');
    expect(seqB).toBeGreaterThan(seqA);
  });

  it('no bloquea las escrituras de otro usuario V', async () => {
    const u = await insertUser();
    const v = await insertUser();
    const release = deferred();
    const written = deferred();

    const txA = connA.client.begin(async (tx) => {
      await insertGroup(tx, u);
      written.resolve();
      await release.promise;
    });
    await written.promise;
    try {
      const seqV = await withTimeout(insertGroup(connB.client, v), 2000, 'escritura de V');
      expect(seqV).toBeGreaterThan(0n);
    } finally {
      release.resolve();
      await txA;
    }
  });

  it('lockUserSync toma el cerrojo antes de escribir nada y bloquea a otro escritor de U', async () => {
    const u = await insertUser();
    const pidB = await backendPid(connB);
    const release = deferred();
    const locked = deferred();

    const txA = connA.db.transaction(async (tx) => {
      await lockUserSync(tx, u);
      locked.resolve();
      await release.promise;
    });
    await locked.promise;

    let bDone = false;
    const writeB = insertGroup(connB.client, u).then((seq) => {
      bDone = true;
      return seq;
    });
    await waitUntilBlockedOnAdvisory(pidB);
    expect(bDone).toBe(false);

    release.resolve();
    await txA;
    await withTimeout(writeB, 5000, 'escritura de B');
  });

  it('el cerrojo es de transacción: se suelta al hacer ROLLBACK', async () => {
    const u = await insertUser();
    const pidB = await backendPid(connB);
    const release = deferred();
    const written = deferred();

    const txA = connA.client
      .begin(async (tx) => {
        await insertGroup(tx, u);
        written.resolve();
        await release.promise;
        throw new Error('rollback');
      })
      .catch(() => undefined);
    await written.promise;

    const writeB = insertGroup(connB.client, u);
    await waitUntilBlockedOnAdvisory(pidB);
    release.resolve();
    await txA;
    await withTimeout(writeB, 5000, 'escritura de B');
    const rows = await main.client`SELECT 1 FROM task_groups WHERE user_id = ${u}`;
    expect(rows).toHaveLength(1); // solo la de B
  });
});

// Pull concurrente (T005, research R2 y R7): el pull no toma el cerrojo; su instantánea
// REPEATABLE READ contiene siempre un prefijo del orden de confirmación del usuario.
describe('pull concurrente con escrituras', () => {
  it('no ve una escritura sin confirmar y su cursor queda por debajo; luego no se pierde ninguna fila', async () => {
    const u = await insertUser();
    const auth = { userId: u, familyId: randomUUID() };
    const s1 = await insertGroup(main.client, u);
    const release = deferred();
    const written = deferred();
    let s2 = 0n;

    const txA = connA.client.begin(async (tx) => {
      s2 = await insertGroup(tx, u); // sin confirmar y con el cerrojo de U tomado
      written.resolve();
      await release.promise;
    });
    await written.promise;

    try {
      // El pull no espera al cerrojo del escritor.
      const page = await withTimeout(pullChanges(connB.db, auth, { since: 0 }), 2000, 'pull durante la escritura');
      expect(page.taskGroups.map((g) => BigInt(g.serverSeq))).toEqual([s1]);
      expect(BigInt(page.cursor)).toBe(s1);
      expect(BigInt(page.cursor)).toBeLessThan(s2);

      release.resolve();
      await txA;
      const s3 = await insertGroup(main.client, u);

      const next = await pullChanges(connB.db, auth, { since: page.cursor });
      expect(next.taskGroups.map((g) => BigInt(g.serverSeq))).toEqual([s2, s3]);
      expect(BigInt(next.cursor)).toBe(s3);
    } finally {
      release.resolve();
      await txA;
    }
  });
});

describe('pull concurrente con la purga (runSyncMaintenance)', () => {
  /** Espera a que `pid` quede bloqueada esperando un cerrojo de tabla. */
  async function waitUntilBlockedOnRelation(pid: number, timeoutMs = 5000): Promise<void> {
    const deadline = Date.now() + timeoutMs;
    while (Date.now() < deadline) {
      const [row] = await main.client<{ wait_event: string | null }[]>`
        SELECT wait_event FROM pg_stat_activity WHERE pid = ${pid}`;
      if (row?.wait_event === 'relation') return;
      await new Promise((r) => setTimeout(r, 20));
    }
    throw new Error(`la conexión ${pid} no llegó a bloquearse en la tabla`);
  }

  async function insertDeletedLongAgo(userId: string): Promise<bigint> {
    const seq = await insertGroup(main.client, userId);
    await main.client`UPDATE task_groups SET deleted_at = now() - interval '91 days' WHERE server_seq = ${seq.toString()}`;
    const [row] = await main.client<{ server_seq: string }[]>`
      SELECT server_seq FROM task_groups WHERE user_id = ${userId} AND deleted_at IS NOT NULL`;
    return BigInt(row!.server_seq);
  }

  it('una purga que confirma a mitad del pull no le quita filas ni hace que se salte la marca', async () => {
    const u = await insertUser();
    const auth = { userId: u, familyId: randomUUID() };
    const s1 = await insertGroup(main.client, u);
    const sr = await insertDeletedLongAgo(u); // la purgará la pasada de mantenimiento
    const s3 = await insertGroup(main.client, u);
    const pidB = await backendPid(connB);

    // A bloquea task_groups: el pull de B toma su instantánea (lee la marca) y espera a la tabla.
    const release = deferred();
    const locked = deferred();
    const txA = connA.db.transaction(async (tx) => {
      await tx.execute(sql`LOCK TABLE task_groups IN ACCESS EXCLUSIVE MODE`);
      locked.resolve();
      await release.promise;
      // La purga se confirma con el COMMIT de A, justo antes de que B lea task_groups.
      await runSyncMaintenance(tx as unknown as Database['db']);
    });
    await locked.promise;

    const pullB = pullChanges(connB.db, auth, { since: Number(s1) });
    pullB.catch(() => undefined); // se comprueba abajo; evita un rechazo sin manejar mientras se espera
    try {
      // Si el pull termina sin llegar a esperar a la tabla, el escenario no se ha dado: fallo.
      await Promise.race([
        waitUntilBlockedOnRelation(pidB),
        pullB.then(() => Promise.reject(new Error('el pull terminó sin esperar a task_groups'))),
      ]);
    } finally {
      release.resolve();
      await txA;
    }
    const page = await withTimeout(pullB, 5000, 'pull durante la purga');

    // La purga se ha confirmado...
    const purged = await main.client`SELECT 1 FROM task_groups WHERE server_seq = ${sr.toString()}`;
    expect(purged).toHaveLength(0);
    const [mark] = await main.client<{ purged_seq: string }[]>`
      SELECT purged_seq FROM sync_purge_marks WHERE user_id = ${u}`;
    expect(BigInt(mark!.purged_seq)).toBe(sr);

    // ...pero el pull ve el estado anterior completo: la borrada viaja y el cursor la cubre.
    expect(page.taskGroups.map((g) => BigInt(g.serverSeq))).toEqual([sr, s3]);
    expect(page.taskGroups[0]!.deletedAt).not.toBeNull();
    expect(BigInt(page.cursor)).toBe(s3);

    // Desde ese cursor (>= marca) se sigue normalmente; desde el anterior (< marca), 410.
    await expect(pullChanges(connB.db, auth, { since: page.cursor })).resolves.toMatchObject({ taskGroups: [] });
    await expect(pullChanges(connB.db, auth, { since: Number(s1) })).rejects.toBeInstanceOf(ResyncRequiredError);
  });
});

describe('spec 007: dos push simultáneos del mismo día no pasan del tope (guardia)', () => {
  it('15 + 15 completados del mismo día desde dos conexiones → exactamente 20 copas', async () => {
    const u = await insertUser();
    const taskId = randomUUID();
    const [t] = await pushChanges(main.db, u, [
      {
        changeId: randomUUID(),
        entity: 'task',
        op: 'upsert',
        id: taskId,
        baseVersion: null,
        task: {
          groupId: null, title: 'Diaria', notes: null, scheduledDate: null, startTime: null, durationMinutes: null,
          alarmOffsetMinutes: null, alarmTime: null, recurrenceType: 'DAILY', recurrenceDays: null,
          recurrenceStartDate: '2020-01-01', recurrenceEndDate: null,
        },
      },
    ]);
    expect(t!.status).toBe('applied');
    const day = (n: number) => new Date(Date.UTC(2026, 0, 1) + n * 86_400_000).toISOString().slice(0, 10);
    const batch = (from: number): PushChangeInput[] =>
      Array.from({ length: 15 }, (_, i) => {
        const n = from + i;
        return {
          changeId: randomUUID(),
          entity: 'taskCompletion',
          op: 'upsert',
          id: completionId(taskId, day(n)),
          baseVersion: null,
          taskCompletion: { taskId, occurrenceDate: day(n), completedAt: new Date(Date.UTC(2026, 11, 1, 9, n)).toISOString() },
        };
      });
    const [ra, rb] = await Promise.all([pushChanges(connA.db, u, batch(0)), pushChanges(connB.db, u, batch(15))]);
    expect([...ra!, ...rb!].every((r) => r.status === 'applied')).toBe(true);
    const [row] = await main.client<{ live: number; cups: number }[]>`
      SELECT count(*)::int AS live, sum(points_awarded)::int AS cups FROM task_completions
      WHERE user_id = ${u} AND cup_date = '2026-12-01' AND deleted_at IS NULL`;
    expect(row).toEqual({ live: 30, cups: 20 });
    // Y son las 20 primeras por hora.
    const firsts = await main.client<{ n: number }[]>`
      SELECT count(*)::int AS n FROM task_completions
      WHERE user_id = ${u} AND points_awarded = 1 AND completed_at < '2026-12-01T09:20:00Z'`;
    expect(firsts[0]!.n).toBe(20);
  });
});
