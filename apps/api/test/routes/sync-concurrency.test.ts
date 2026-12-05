// Un solo POST /sync/push en vuelo por usuario, y límites de espera en la transacción (T007).
// El "push en vuelo" se fabrica reteniendo el cerrojo de sincronización del usuario desde otra conexión.
import { v7 as uuidv7 } from 'uuid';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { Database } from '../../src/db/client.js';
import { registerAccount, type Account } from '../support/accounts.js';
import { buildTestApp, type TestApp } from '../support/app.js';
import { setupTestDb, truncateAll } from '../support/db.js';
import { bearer, postJson } from '../support/http.js';

let db: Database;
let sql: Database['client'];

beforeAll(async () => {
  db = await setupTestDb();
  sql = db.client;
});
beforeEach(async () => {
  await truncateAll(sql);
});
afterAll(async () => {
  await sql.end();
});

const GYM = { name: 'Gimnasio', colorHex: '#22c55e', icon: 'fitness_center', sortOrder: 0 };
const change = () => ({
  changeId: uuidv7(),
  entity: 'taskGroup',
  op: 'upsert',
  id: uuidv7(),
  baseVersion: null,
  taskGroup: GYM,
});
const push = (t: TestApp, a: Account) => postJson(t.app, '/sync/push', { changes: [change()] }, bearer(a.accessToken));

/** Retiene el cerrojo de sincronización del usuario hasta llamar a `release`. */
async function holdLock(userId: string) {
  let release!: () => void;
  const gate = new Promise<void>((r) => (release = r));
  let acquired!: () => void;
  const ready = new Promise<void>((r) => (acquired = r));
  const done = sql.begin(async (tx) => {
    await tx`SELECT sync_lock_user(${userId}::uuid)`;
    acquired();
    await gate;
  });
  await ready;
  return { release: () => release(), done };
}

async function waitingForLock(): Promise<void> {
  for (let i = 0; i < 100; i++) {
    const [row] = await sql<{ n: number }[]>`
      SELECT count(*)::int AS n FROM pg_locks WHERE locktype = 'advisory' AND NOT granted`;
    if (row!.n > 0) return;
    await new Promise((r) => setTimeout(r, 20));
  }
  throw new Error('el push no llegó a esperar el cerrojo');
}

async function accounts(t: TestApp) {
  return [await registerAccount(t, 'ana@example.com'), await registerAccount(t, 'ben@example.com')] as const;
}

describe('push concurrente por usuario', () => {
  it('con un push en vuelo, el segundo de la misma cuenta da 429 con Retry-After y el primero termina bien', async () => {
    const t = buildTestApp({ db });
    const [ana] = await accounts(t);
    const held = await holdLock(ana.userId);
    const first = push(t, ana);
    await waitingForLock();

    const second = await push(t, ana);
    expect(second.status).toBe(429);
    expect(Number(second.headers.get('retry-after'))).toBeGreaterThanOrEqual(1);
    expect(((await second.json()) as any).error.code).toBe('rate_limited');

    held.release();
    await held.done;
    const res = await first;
    expect(res.status).toBe(200);
    expect(((await res.json()) as any).results[0].status).toBe('applied');
  });

  it('las cuentas distintas van en paralelo', async () => {
    const t = buildTestApp({ db });
    const [ana, ben] = await accounts(t);
    const held = await holdLock(ana.userId);
    const anaPush = push(t, ana);
    await waitingForLock();

    const benRes = await push(t, ben);
    expect(benRes.status).toBe(200);

    held.release();
    await held.done;
    expect((await anaPush).status).toBe(200);
  });

  it('con el cerrojo retenido, vence lock_timeout: 503 limpio, sin esperas colgadas y el semáforo se libera', async () => {
    const t = buildTestApp({ db, syncPush: { lockTimeoutMs: 200 } });
    const [ana] = await accounts(t);
    const held = await holdLock(ana.userId);

    const res = await push(t, ana);
    expect(res.status).toBe(503);
    expect(Number(res.headers.get('retry-after'))).toBeGreaterThanOrEqual(1);
    expect(((await res.json()) as any).error.code).toBe('service_unavailable');
    const [waiting] = await sql<{ n: number }[]>`
      SELECT count(*)::int AS n FROM pg_locks WHERE locktype = 'advisory' AND NOT granted`;
    expect(waiting!.n).toBe(0);

    held.release();
    await held.done;
    // El error liberó el semáforo (finally): el siguiente push ya no recibe 429.
    expect((await push(t, ana)).status).toBe(200);
  });

  it('el semáforo se libera tras un error no controlado', async () => {
    const t = buildTestApp({ db });
    const [ana] = await accounts(t);
    // Una tabla que falta hace fallar la transacción con un error inesperado (500).
    await sql`ALTER TABLE sync_changes RENAME TO sync_changes_x`;
    try {
      expect((await push(t, ana)).status).toBe(500);
    } finally {
      await sql`ALTER TABLE sync_changes_x RENAME TO sync_changes`;
    }
    expect((await push(t, ana)).status).toBe(200);
  });
});
