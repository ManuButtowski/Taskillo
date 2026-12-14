// Aviso a los otros móviles tras POST /sync/push (spec 006, T007, research R11, FR-008 y FR-011).
// Test-primero (principio VII): solo si algún cambio se aplicó o entró en conflicto, con el usuario y
// la familia del token, y un aviso que falla o no termina no cambia ni retrasa la respuesta.
import { v7 as uuidv7 } from 'uuid';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { Database } from '../../src/db/client.js';
import type { PushNotifier } from '../../src/push/notifier.js';
import { freshIp, loginBody, registerAccount, type Account } from '../support/accounts.js';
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

function upsert(taskGroup: unknown, overrides: Record<string, unknown> = {}) {
  return { changeId: uuidv7(), entity: 'taskGroup', op: 'upsert', id: uuidv7(), baseVersion: null, taskGroup, ...overrides };
}

class RecordingNotifier implements PushNotifier {
  calls: [string, string][] = [];
  impl: () => Promise<void> = async () => {};
  notify(userId: string, emitterFamilyId: string): Promise<void> {
    this.calls.push([userId, emitterFamilyId]);
    return this.impl();
  }
}

const push = (t: TestApp, a: Account, changes: unknown[]) =>
  postJson(t.app, '/sync/push', { changes }, bearer(a.accessToken));

async function familyOf(a: Account): Promise<string> {
  const [row] = await sql<{ family_id: string }[]>`SELECT family_id FROM sessions WHERE device_id = ${a.deviceId}`;
  return row!.family_id;
}

async function setup() {
  const notifier = new RecordingNotifier();
  const t = buildTestApp({ db, syncNotifier: notifier });
  const ana = await registerAccount(t, 'ana@example.com');
  return { t, ana, notifier };
}

const statuses = async (res: Response) =>
  ((await res.json()) as { results: { status: string }[] }).results.map((r) => r.status);

/** Falla si la promesa no resuelve en `ms` (la respuesta no debe esperar al aviso). */
function within<T>(p: T | Promise<T>, ms = 3000, failure = 'la respuesta esperó al aviso'): Promise<T> {
  return Promise.race([
    Promise.resolve(p),
    new Promise<T>((_, reject) => setTimeout(() => reject(new Error(failure)), ms).unref()),
  ]);
}

describe('POST /sync/push avisa a los otros dispositivos', () => {
  it('con algún applied llama a notify una vez, con el usuario y la familia del token', async () => {
    const { t, ana, notifier } = await setup();
    const res = await push(t, ana, [upsert(GYM), upsert({ ...GYM, name: 'Casa' })]);
    expect(res.status).toBe(200);
    expect(await statuses(res)).toEqual(['applied', 'applied']);
    expect(notifier.calls).toEqual([[ana.userId, await familyOf(ana)]]);
  });

  it('con solo un conflict también avisa (el dato cambió)', async () => {
    const { t, ana, notifier } = await setup();
    const id = uuidv7();
    await push(t, ana, [upsert(GYM, { id })]);
    notifier.calls = [];
    const res = await push(t, ana, [upsert({ ...GYM, name: 'Otro' }, { id, baseVersion: 99 })]);
    expect(await statuses(res)).toEqual(['conflict']);
    expect(notifier.calls).toEqual([[ana.userId, await familyOf(ana)]]);
  });

  it('con solo unchanged, duplicate, gone o rejected no avisa', async () => {
    const { t, ana, notifier } = await setup();
    const id = uuidv7();
    const first = upsert(GYM, { id });
    await push(t, ana, [first]);
    notifier.calls = [];
    const res = await push(t, ana, [
      first, // mismo changeId → duplicate
      upsert(GYM, { id, baseVersion: 1 }), // mismo contenido → unchanged
      upsert(GYM, { baseVersion: 3 }), // la fila ya no existe → gone
      upsert({ ...GYM, colorHex: 'verde' }), // fila no válida → rejected
    ]);
    expect(res.status).toBe(200);
    expect(await statuses(res)).toEqual(['duplicate', 'unchanged', 'gone', 'rejected']);
    expect(notifier.calls).toEqual([]);
  });

  it('un 422 de sobre no avisa', async () => {
    const { t, ana, notifier } = await setup();
    expect((await push(t, ana, [])).status).toBe(422);
    expect(notifier.calls).toEqual([]);
  });

  it('un 429 (otro push en vuelo) y un 503 (vence el cerrojo) no avisan', async () => {
    const notifier = new RecordingNotifier();
    const t = buildTestApp({ db, syncNotifier: notifier, syncPush: { lockTimeoutMs: 200 } });
    const ana = await registerAccount(t, 'ana@example.com');

    let release!: () => void;
    const gate = new Promise<void>((r) => (release = r));
    let acquired!: () => void;
    const ready = new Promise<void>((r) => (acquired = r));
    const held = sql.begin(async (tx) => {
      await tx`SELECT sync_lock_user(${ana.userId}::uuid)`;
      acquired();
      await gate;
    });
    await ready;

    const first = push(t, ana, [upsert(GYM)]);
    // Mientras el primero espera el cerrojo, el segundo recibe 429.
    for (let i = 0; ; i++) {
      const [row] = await sql<{ n: number }[]>`
        SELECT count(*)::int AS n FROM pg_locks WHERE locktype = 'advisory' AND NOT granted`;
      if (row!.n > 0) break;
      if (i > 100) throw new Error('el push no llegó a esperar el cerrojo');
      await new Promise((r) => setTimeout(r, 10));
    }
    expect((await push(t, ana, [upsert(GYM)])).status).toBe(429);
    expect((await first).status).toBe(503);
    release();
    await held;
    expect(notifier.calls).toEqual([]);
  });

  it('si notify rechaza, la respuesta es la misma 200 y se registra push_notify_failed sin datos de cuenta', async () => {
    const { t, ana, notifier } = await setup();
    notifier.impl = async () => {
      throw new Error(`fallo para ${ana.userId} ${ana.email}`);
    };
    const res = await push(t, ana, [upsert(GYM)]);
    expect(res.status).toBe(200);
    expect(await statuses(res)).toEqual(['applied']);
    await new Promise((r) => setImmediate(r));
    const logs = t.logs.join('\n');
    expect(logs).toContain('push_notify_failed');
    for (const secret of [ana.userId, ana.email, await familyOf(ana)]) expect(logs).not.toContain(secret);
  });

  it('si notify lanza de forma síncrona, la respuesta es la misma 200', async () => {
    const { t, ana, notifier } = await setup();
    notifier.notify = () => {
      throw new Error('síncrono');
    };
    const res = await push(t, ana, [upsert(GYM)]);
    expect(res.status).toBe(200);
    expect(await statuses(res)).toEqual(['applied']);
    expect(t.logs.join('\n')).toContain('push_notify_failed');
  });

  it('si notify no termina nunca, la respuesta no lo espera', async () => {
    const { t, ana, notifier } = await setup();
    notifier.impl = () => new Promise<void>(() => {});
    const res = await within(push(t, ana, [upsert(GYM)]));
    expect(res.status).toBe(200);
    expect(await statuses(res)).toEqual(['applied']);
    expect(notifier.calls).toHaveLength(1);
    // El semáforo del usuario se liberó: el siguiente push no recibe 429.
    expect((await within(push(t, ana, [upsert(GYM)]))).status).toBe(200);
  });

  // Guardia del cableado (QA del bloque 2, hallazgo 2): sin él, producción no avisaría a nadie.
  it('sin notificador inyectado, el aviso sale por el pushSender de la app al otro móvil', async () => {
    const sent: string[] = [];
    let delivered!: () => void;
    const first = new Promise<void>((r) => (delivered = r));
    const t = buildTestApp({
      db,
      pushSender: {
        send: async (token) => {
          sent.push(token);
          delivered();
          return 'ok';
        },
      },
    });
    const ana = await registerAccount(t, 'ana@example.com');
    const login = await postJson(t.app, '/auth/login', loginBody(ana), freshIp());
    const phone = (await login.json()) as { tokens: { accessToken: string } };
    const registered = await t.app.request('/api/v1/me/push-token', {
      method: 'PUT',
      headers: { 'content-type': 'application/json', ...bearer(phone.tokens.accessToken) },
      body: JSON.stringify({ token: 'token-del-movil' }),
    });
    expect(registered.status).toBe(204);

    expect((await push(t, ana, [upsert(GYM)])).status).toBe(200);
    await within(first, 3000, 'el aviso no llegó al pushSender de la app');
    expect(sent).toEqual(['token-del-movil']);
  });

  it('sin notificador inyectado, la app usa uno real con NoopPushSender y el push va igual', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    const res = await push(t, ana, [upsert(GYM)]);
    expect(res.status).toBe(200);
    expect(await statuses(res)).toEqual(['applied']);
  });
});
