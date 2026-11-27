// Cerrojo de sincronización por usuario (research R2) con dos conexiones reales: dentro de un
// usuario, las escrituras se serializan y el orden de server_seq es el de confirmación.
import { randomUUID } from 'node:crypto';
import type { TransactionSql } from 'postgres';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { createDb, type Database } from '../../src/db/client.js';
import { lockUserSync } from '../../src/sync/lock.js';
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
