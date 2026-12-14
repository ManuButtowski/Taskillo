// Agrupación y envío de los avisos (spec 006, research R11). Test-primero (principio VII): como
// mucho un aviso por dispositivo cada 10 s, el diferido vuelve a comprobar el destino, un token
// inválido se olvida y un fallo no rompe el resto. Temporizadores simulados y destinos falsos; la
// consulta real está en targets.test.ts y abajo hay un caso con PostgreSQL de punta a punta.
import { v7 as uuidv7 } from 'uuid';
import { afterAll, afterEach, beforeAll, beforeEach, describe, expect, it, vi } from 'vitest';
import { createSession } from '../../src/auth/sessions.js';
import type { Database } from '../../src/db/client.js';
import { createLogger } from '../../src/lib/logger.js';
import { NOTIFY_WINDOW_MS, SyncNotifier } from '../../src/push/notifier.js';
import type { PushResult, PushSender } from '../../src/push/sender.js';
import { dbTargetStore, type PushTarget, type PushTargetStore } from '../../src/push/targets.js';
import { setupTestDb, truncateAll } from '../support/db.js';

const USER = uuidv7();
const EMITTER = uuidv7();

class FakeStore implements PushTargetStore {
  targets: PushTarget[] = [];
  selects: [string, string][] = [];
  cleared: [string, string, string][] = [];
  failSelect = false;
  async select(userId: string, emitterFamilyId: string) {
    this.selects.push([userId, emitterFamilyId]);
    if (this.failSelect) throw new Error(`fallo con ${userId}`);
    return this.targets.map((t) => ({ ...t }));
  }
  async clearInvalid(userId: string, deviceId: string, token: string) {
    this.cleared.push([userId, deviceId, token]);
  }
}

class FakeSender implements PushSender {
  sent: string[] = [];
  results = new Map<string, PushResult | 'throw'>();
  async send(token: string): Promise<PushResult> {
    this.sent.push(token);
    const r = this.results.get(token) ?? 'ok';
    if (r === 'throw') throw new Error(`explota ${token}`);
    return r;
  }
}

function setup() {
  const logs: string[] = [];
  const logger = createLogger({ write: (line: string) => void logs.push(line) });
  const store = new FakeStore();
  const sender = new FakeSender();
  const notifier = new SyncNotifier({ store, sender, logger });
  return { logs, store, sender, notifier };
}

const A = { deviceId: uuidv7(), token: 'token-a' };
const B = { deviceId: uuidv7(), token: 'token-b' };

/** Avanza el reloj simulado y espera el trabajo que disparen los temporizadores. */
async function advance(notifier: SyncNotifier, ms: number) {
  await vi.advanceTimersByTimeAsync(ms);
  await notifier.idle();
}

describe('SyncNotifier', () => {
  beforeEach(() => {
    vi.useFakeTimers({ toFake: ['setTimeout', 'clearTimeout', 'Date'] });
  });
  afterEach(() => {
    vi.useRealTimers();
  });

  it('un aviso: un envío inmediato a cada destino y nada más al pasar la ventana', async () => {
    const { store, sender, notifier } = setup();
    store.targets = [A, B];
    await notifier.notify(USER, EMITTER);
    expect(store.selects).toEqual([[USER, EMITTER]]);
    expect(sender.sent.sort()).toEqual(['token-a', 'token-b']);
    await advance(notifier, NOTIFY_WINDOW_MS * 3);
    expect(sender.sent).toHaveLength(2);
  });

  it('dos avisos en 10 s: uno inmediato y otro al final de la ventana', async () => {
    const { store, sender, notifier } = setup();
    store.targets = [A];
    await notifier.notify(USER, EMITTER);
    await advance(notifier, 3000);
    await notifier.notify(USER, EMITTER);
    expect(sender.sent).toEqual(['token-a']);
    await advance(notifier, NOTIFY_WINDOW_MS - 3000 - 1);
    expect(sender.sent).toEqual(['token-a']);
    await advance(notifier, 1);
    expect(sender.sent).toEqual(['token-a', 'token-a']);
    await advance(notifier, NOTIFY_WINDOW_MS * 3);
    expect(sender.sent).toHaveLength(2);
  });

  it('tres o más avisos en la ventana: igual, uno inmediato y uno al final', async () => {
    const { store, sender, notifier } = setup();
    store.targets = [A];
    for (let i = 0; i < 5; i++) {
      await notifier.notify(USER, EMITTER);
      await advance(notifier, 1000);
    }
    expect(sender.sent).toEqual(['token-a']);
    await advance(notifier, NOTIFY_WINDOW_MS);
    expect(sender.sent).toEqual(['token-a', 'token-a']);
    await advance(notifier, NOTIFY_WINDOW_MS * 3);
    expect(sender.sent).toHaveLength(2);
  });

  it('nunca más de un envío por dispositivo cada 10 s, aunque los avisos sigan llegando', async () => {
    const { store, sender, notifier } = setup();
    store.targets = [A];
    const sentAt: number[] = [];
    const send = sender.send.bind(sender);
    sender.send = async (token) => {
      sentAt.push(Date.now());
      return send(token);
    };
    for (let i = 0; i < 40; i++) {
      await notifier.notify(USER, EMITTER);
      await advance(notifier, 1000);
    }
    await advance(notifier, NOTIFY_WINDOW_MS * 2);
    expect(sentAt.length).toBeGreaterThanOrEqual(4);
    for (let i = 1; i < sentAt.length; i++) expect(sentAt[i]! - sentAt[i - 1]!).toBeGreaterThanOrEqual(NOTIFY_WINDOW_MS);
  });

  it('pasada la ventana sin nada pendiente, el siguiente aviso sale al momento', async () => {
    const { store, sender, notifier } = setup();
    store.targets = [A];
    await notifier.notify(USER, EMITTER);
    await advance(notifier, NOTIFY_WINDOW_MS);
    await notifier.notify(USER, EMITTER);
    expect(sender.sent).toEqual(['token-a', 'token-a']);
  });

  it('la ventana es por dispositivo: uno en espera no retrasa a otro', async () => {
    const { store, sender, notifier } = setup();
    store.targets = [A];
    await notifier.notify(USER, EMITTER);
    store.targets = [A, B];
    await notifier.notify(USER, EMITTER);
    expect(sender.sent).toEqual(['token-a', 'token-b']);
    await advance(notifier, NOTIFY_WINDOW_MS);
    expect(sender.sent).toEqual(['token-a', 'token-b', 'token-a']);
  });

  it('el envío diferido vuelve a consultar: si el dispositivo ya no es destino, no se envía', async () => {
    const { store, sender, notifier } = setup();
    store.targets = [A];
    await notifier.notify(USER, EMITTER);
    await notifier.notify(USER, EMITTER);
    store.targets = []; // cerró sesión entretanto
    await advance(notifier, NOTIFY_WINDOW_MS);
    expect(sender.sent).toEqual(['token-a']);
    expect(store.selects.at(-1)).toEqual([USER, EMITTER]);
  });

  it('el envío diferido usa el token vigente del dispositivo', async () => {
    const { store, sender, notifier } = setup();
    store.targets = [A];
    await notifier.notify(USER, EMITTER);
    await notifier.notify(USER, EMITTER);
    store.targets = [{ deviceId: A.deviceId, token: 'token-a2' }];
    await advance(notifier, NOTIFY_WINDOW_MS);
    expect(sender.sent).toEqual(['token-a', 'token-a2']);
  });

  it('invalid_token: olvida ese token de ese dispositivo; error: no toca nada', async () => {
    const { store, sender, notifier } = setup();
    store.targets = [A, B];
    sender.results.set('token-a', 'invalid_token');
    sender.results.set('token-b', 'error');
    await notifier.notify(USER, EMITTER);
    expect(store.cleared).toEqual([[USER, A.deviceId, 'token-a']]);
  });

  it('un send que lanza no rompe el resto ni el aviso, y el log no lleva token ni usuario', async () => {
    const { logs, store, sender, notifier } = setup();
    store.targets = [A, B];
    sender.results.set('token-a', 'throw');
    await expect(notifier.notify(USER, EMITTER)).resolves.toBeUndefined();
    expect(sender.sent.sort()).toEqual(['token-a', 'token-b']);
    expect(logs.join('\n')).toContain('push_send_failed');
    for (const secret of ['token-a', 'token-b', USER, A.deviceId]) expect(logs.join('\n')).not.toContain(secret);
  });

  it('un fallo en el envío diferido se registra sin datos de cuenta y no deja promesas rechazadas', async () => {
    const { logs, store, sender, notifier } = setup();
    store.targets = [A];
    await notifier.notify(USER, EMITTER);
    await notifier.notify(USER, EMITTER);
    store.failSelect = true;
    await advance(notifier, NOTIFY_WINDOW_MS);
    expect(sender.sent).toEqual(['token-a']);
    expect(logs.join('\n')).toContain('push_notify_failed');
    for (const secret of ['token-a', USER, A.deviceId]) expect(logs.join('\n')).not.toContain(secret);
  });

  it('si la consulta inicial falla, notify rechaza (lo registra quien llama)', async () => {
    const { store, sender, notifier } = setup();
    store.failSelect = true;
    await expect(notifier.notify(USER, EMITTER)).rejects.toThrow();
    expect(sender.sent).toEqual([]);
  });

  it('los temporizadores no retienen el proceso (unref)', async () => {
    const spy = vi.spyOn(globalThis, 'setTimeout');
    const { store, notifier } = setup();
    store.targets = [A];
    await notifier.notify(USER, EMITTER);
    await notifier.notify(USER, EMITTER);
    expect(spy).toHaveBeenCalled();
    for (const r of spy.mock.results) expect((r.value as NodeJS.Timeout).hasRef()).toBe(false);
    spy.mockRestore();
  });
});

describe('SyncNotifier con PostgreSQL', () => {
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

  it('avisa a los otros dispositivos del usuario y borra el token que FCM da por inválido', async () => {
    const userId = uuidv7();
    await sql`
      INSERT INTO users (id, email, password_hash, username, display_name)
      VALUES (${userId}, 'ana@example.com', '$argon2id$falso', 'ana', 'Ana')`;
    const session = async (token: string | null) => {
      const s = await createSession(db.db, { userId, deviceId: uuidv7(), platform: 'android', name: null });
      if (token) await sql`UPDATE devices SET fcm_token = ${token} WHERE id = ${s.deviceId}`;
      return s;
    };
    const emitter = await session('token-emisor');
    const ok = await session('token-bueno');
    const stale = await session('token-caducado');

    const sender = new FakeSender();
    sender.results.set('token-caducado', 'invalid_token');
    const notifier = new SyncNotifier({
      store: dbTargetStore(db.db),
      sender,
      logger: createLogger({ write: () => {} }),
    });
    await notifier.notify(userId, emitter.familyId);

    expect(sender.sent.sort()).toEqual(['token-bueno', 'token-caducado']);
    const rows = await sql<{ id: string; fcm_token: string | null }[]>`SELECT id, fcm_token FROM devices`;
    const tokenOf = (id: string) => rows.find((r) => r.id === id)?.fcm_token;
    expect(tokenOf(stale.deviceId)).toBeNull();
    expect(tokenOf(ok.deviceId)).toBe('token-bueno');
    expect(tokenOf(emitter.deviceId)).toBe('token-emisor');
  });
});
