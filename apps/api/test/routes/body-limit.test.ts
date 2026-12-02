// Límite de tamaño del cuerpo (T039): 64 KB global, 2 MB en POST /sync/push, 413 con el sobre del
// contrato, también sin Content-Length, y aviso (no error) sin el cuerpo en el log.
import { v7 as uuidv7 } from 'uuid';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { Database } from '../../src/db/client.js';
import { MAX_BODY_BYTES, MAX_PUSH_BYTES } from '../../src/lib/body-limit.js';
import { registerAccount } from '../support/accounts.js';
import { buildTestApp } from '../support/app.js';
import { setupTestDb, truncateAll } from '../support/db.js';
import { bearer, postJson } from '../support/http.js';

let db: Database;
beforeAll(async () => {
  db = await setupTestDb();
});
beforeEach(async () => {
  await truncateAll(db.client);
});
afterAll(async () => {
  await db.client.end();
});

const ENVELOPE = { error: { code: 'payload_too_large', message: 'El cuerpo de la petición es demasiado grande.' } };

/** JSON de exactamente `size` bytes (relleno ASCII en un campo). */
function jsonOfSize(size: number) {
  const base = JSON.stringify({ email: 'a@example.com', pad: '' });
  return JSON.stringify({ email: 'a@example.com', pad: 'x'.repeat(size - base.length) });
}

function rawPost(t: ReturnType<typeof buildTestApp>, path: string, body: string | ReadableStream, headers: Record<string, string> = {}) {
  return t.app.request(`/api/v1${path}`, {
    method: 'POST',
    headers: { 'content-type': 'application/json', ...headers },
    body,
    ...(typeof body === 'string' ? {} : { duplex: 'half' }),
  });
}

describe('límite global de 64 KB', () => {
  it('POST /auth/register con 64 KB + 1 devuelve 413 con el sobre, antes de validar', async () => {
    const t = buildTestApp({ db });
    const res = await rawPost(t, '/auth/register', jsonOfSize(MAX_BODY_BYTES + 1));
    expect(res.status).toBe(413);
    expect(await res.json()).toEqual(ENVELOPE);
  });

  it('un cuerpo justo por debajo de 64 KB no devuelve 413 (llega a la validación)', async () => {
    const t = buildTestApp({ db });
    const res = await rawPost(t, '/auth/register', jsonOfSize(MAX_BODY_BYTES));
    expect(res.status).not.toBe(413);
  });

  it('el 413 se registra como aviso, sin el cuerpo y sin error', async () => {
    const t = buildTestApp({ db });
    await rawPost(t, '/auth/register', jsonOfSize(MAX_BODY_BYTES + 1));
    const lines = t.logs.map((l) => JSON.parse(l) as Record<string, unknown>);
    expect(lines.some((l) => l.msg === 'payload_too_large' || l.message === 'payload_too_large')).toBe(true);
    expect(lines.some((l) => l.level === 'error')).toBe(false);
    expect(t.logs.join('\n')).not.toContain('xxxxxxxxxx');
  });

  it('un cuerpo grande sin Content-Length (troceado) también da 413', async () => {
    const t = buildTestApp({ db });
    const chunk = new TextEncoder().encode(jsonOfSize(MAX_BODY_BYTES + 1));
    const stream = new ReadableStream({
      start(controller) {
        for (let i = 0; i < chunk.length; i += 8192) controller.enqueue(chunk.slice(i, i + 8192));
        controller.close();
      },
    });
    const res = await rawPost(t, '/auth/register', stream);
    expect(res.status).toBe(413);
    expect(await res.json()).toEqual(ENVELOPE);
  });
});

describe('POST /sync/push: 2 MB', () => {
  async function account() {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    return { t, auth: bearer(ana.accessToken) };
  }
  const task = (title: string, notes: string) => ({
    changeId: uuidv7(),
    entity: 'task',
    op: 'upsert',
    id: uuidv7(),
    baseVersion: null,
    task: {
      groupId: null,
      title,
      notes,
      scheduledDate: null,
      startTime: null,
      durationMinutes: null,
      alarmOffsetMinutes: null,
      alarmTime: null,
      recurrenceType: null,
      recurrenceDays: null,
      recurrenceStartDate: null,
      recurrenceEndDate: null,
    },
  });

  it('más de 64 KB y menos de 2 MB no devuelve 413', async () => {
    const { t, auth } = await account();
    const res = await rawPost(t, '/sync/push', jsonOfSize(MAX_BODY_BYTES * 4), auth);
    expect(res.status).not.toBe(413);
  });

  it('2 MB + 1 devuelve 413 con el sobre', async () => {
    const { t, auth } = await account();
    const res = await rawPost(t, '/sync/push', jsonOfSize(MAX_PUSH_BYTES + 1), auth);
    expect(res.status).toBe(413);
    expect(await res.json()).toEqual(ENVELOPE);
  });

  it('2 MB + 1 sin Content-Length (troceado) devuelve 413', async () => {
    const { t, auth } = await account();
    const chunk = new TextEncoder().encode(jsonOfSize(MAX_PUSH_BYTES + 1));
    const stream = new ReadableStream({
      start(controller) {
        for (let i = 0; i < chunk.length; i += 65536) controller.enqueue(chunk.slice(i, i + 65536));
        controller.close();
      },
    });
    const res = await rawPost(t, '/sync/push', stream, auth);
    expect(res.status).toBe(413);
  });

  it('200 cambios con título de 200 y notas de 2000 caracteres (peor caso real) devuelve 200', async () => {
    const { t, auth } = await account();
    const changes = Array.from({ length: 200 }, () => task('t'.repeat(200), 'n'.repeat(2000)));
    const res = await postJson(t.app, '/sync/push', { changes }, auth);
    expect(res.status).toBe(200);
  });
});
