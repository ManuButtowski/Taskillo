// `received_on` del completado (T003; research R4, FR-019; data-model.md "task_completions.received_on").
// Test-primero (principio VII) contra PostgreSQL real por pushChanges: el día, en la zona del perfil
// según now() de la base, en que el servidor aplica el alta o el revivir. Guardia: un `receivedOn`
// en la entrada del push no se usa y `TaskCompletionRow` no lo lleva.
import { randomUUID } from 'node:crypto';
import { v7 as uuidv7 } from 'uuid';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { Database } from '../../src/db/client.js';
import { completionId } from '../../src/sync/ids.js';
import { pushChanges, type PushChangeInput } from '../../src/sync/push.js';
import { TaskCompletionRow } from '../../src/sync/schemas.js';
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

async function insertUser(timezone: string) {
  const id = randomUUID();
  const username = `received_on_${++counter}`;
  await main.client`INSERT INTO users (id, email, password_hash, username, display_name, timezone)
                    VALUES (${id}, ${`${username}@example.com`}, ${ARGON}, ${username}, 'Nombre', ${timezone})`;
  return id;
}

interface Result {
  status: string;
  taskCompletion?: Record<string, unknown> | null;
}
const push = (userId: string, changes: PushChangeInput[]) =>
  pushChanges(main.db, userId, changes, undefined, { dailyCupCap: 20 }) as Promise<Result[]>;

const up = (entity: string, id: string, payload: unknown, baseVersion: number | null = null): PushChangeInput => ({
  changeId: uuidv7(),
  entity,
  op: 'upsert',
  id,
  baseVersion,
  [entity]: payload,
});
const del = (entity: string, id: string, baseVersion: number): PushChangeInput => ({
  changeId: uuidv7(),
  entity,
  op: 'delete',
  id,
  baseVersion,
});

const DAILY = {
  groupId: null,
  title: 'Diaria',
  notes: null,
  scheduledDate: null,
  startTime: null,
  durationMinutes: null,
  alarmOffsetMinutes: null,
  alarmTime: null,
  recurrenceType: 'DAILY',
  recurrenceDays: null,
  recurrenceStartDate: '2020-01-01',
  recurrenceEndDate: null,
};

async function seedTask(userId: string): Promise<string> {
  const id = uuidv7();
  const [r] = await push(userId, [up('task', id, DAILY)]);
  expect(r!.status).toBe('applied');
  return id;
}

/** Hoy, y el instante de hace `days` días, según el reloj de la base y la zona dada. */
async function clock(zone: string, days = 0) {
  const [r] = await main.client<{ today: string; past_day: string; past_iso: string }[]>`
    SELECT to_char((now() AT TIME ZONE ${zone})::date, 'YYYY-MM-DD') AS today,
           to_char(((now() - make_interval(days => ${days})) AT TIME ZONE ${zone})::date, 'YYYY-MM-DD') AS past_day,
           to_char((now() - make_interval(days => ${days})) AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"') AS past_iso`;
  return r!;
}

async function stored(id: string) {
  const [r] = await main.client<{ received_on: string; cup_date: string; version: number }[]>`
    SELECT to_char(received_on, 'YYYY-MM-DD') AS received_on, to_char(cup_date, 'YYYY-MM-DD') AS cup_date, version
    FROM task_completions WHERE id = ${id}`;
  return r!;
}

/** Mueve received_on de una fila al pasado (simula que llegó hace `days` días). */
async function ageReceivedOn(id: string, days: number) {
  await main.client`ALTER TABLE task_completions DISABLE TRIGGER trg_task_completions_sync`;
  await main.client`UPDATE task_completions SET received_on = received_on - ${days}::int WHERE id = ${id}`;
  await main.client`ALTER TABLE task_completions ENABLE TRIGGER trg_task_completions_sync`;
}

describe('received_on al dar de alta', () => {
  it.each(['Pacific/Kiritimati', 'Pacific/Pago_Pago'])('es hoy en la zona del perfil (%s) según now() de la base', async (zone) => {
    const u = await insertUser(zone);
    const taskId = await seedTask(u);
    const id = completionId(taskId, '2026-01-05');
    const { today } = await clock(zone);
    const [r] = await push(u, [up('taskCompletion', id, { taskId, occurrenceDate: '2026-01-05', completedAt: new Date().toISOString() })]);
    expect(r!.status).toBe('applied');
    expect((await stored(id)).received_on).toBe(today);
  });

  it('Kiritimati y Pago Pago reciben el mismo instante en días distintos', async () => {
    const a = await insertUser('Pacific/Kiritimati');
    const b = await insertUser('Pacific/Pago_Pago');
    const ta = await seedTask(a);
    const tb = await seedTask(b);
    const now = new Date().toISOString();
    await push(a, [up('taskCompletion', completionId(ta, '2026-01-05'), { taskId: ta, occurrenceDate: '2026-01-05', completedAt: now })]);
    await push(b, [up('taskCompletion', completionId(tb, '2026-01-05'), { taskId: tb, occurrenceDate: '2026-01-05', completedAt: now })]);
    const ra = (await stored(completionId(ta, '2026-01-05'))).received_on;
    const rb = (await stored(completionId(tb, '2026-01-05'))).received_on;
    expect(ra).not.toBe(rb); // UTC+14 frente a UTC−11: siempre un día de diferencia o más
  });

  it('un completedAt de hace 10 días da su cup_date de ese día y received_on de hoy', async () => {
    const zone = 'Europe/Madrid';
    const u = await insertUser(zone);
    const taskId = await seedTask(u);
    const id = completionId(taskId, '2026-01-05');
    const c = await clock(zone, 10);
    const [r] = await push(u, [up('taskCompletion', id, { taskId, occurrenceDate: '2026-01-05', completedAt: c.past_iso })]);
    expect(r!.status).toBe('applied');
    expect(await stored(id)).toMatchObject({ cup_date: c.past_day, received_on: c.today });
  });
});

describe('received_on al repetir, desmarcar y revivir', () => {
  it('completar dos veces la misma ocurrencia (unchanged) no lo cambia', async () => {
    const u = await insertUser('Europe/Madrid');
    const taskId = await seedTask(u);
    const id = completionId(taskId, '2026-01-05');
    const payload = { taskId, occurrenceDate: '2026-01-05', completedAt: new Date().toISOString() };
    await push(u, [up('taskCompletion', id, payload)]);
    await ageReceivedOn(id, 3);
    const before = await stored(id);
    const [again] = await push(u, [up('taskCompletion', id, payload, before.version)]);
    expect(again!.status).toBe('unchanged');
    expect(await stored(id)).toEqual(before);
  });

  it('desmarcar y revivir 9 días después fija un received_on nuevo (el día del revivir)', async () => {
    const zone = 'America/New_York';
    const u = await insertUser(zone);
    const taskId = await seedTask(u);
    const id = completionId(taskId, '2026-01-05');
    const c = await clock(zone, 9);
    await push(u, [up('taskCompletion', id, { taskId, occurrenceDate: '2026-01-05', completedAt: c.past_iso })]);
    await ageReceivedOn(id, 9); // como si hubiera llegado hace 9 días
    const first = await stored(id);
    expect(first.received_on).not.toBe(c.today);
    const [off] = await push(u, [del('taskCompletion', id, first.version)]);
    expect(off!.status).toBe('applied');
    const deleted = await stored(id);
    expect(deleted.received_on).toBe(first.received_on); // desmarcar no lo toca
    // Revive con la hora de hace 9 días (un móvil que estuvo sin red): el día de copas es aquel,
    // pero el servidor lo recibe hoy.
    const [revived] = await push(u, [
      up('taskCompletion', id, { taskId, occurrenceDate: '2026-01-05', completedAt: c.past_iso }, deleted.version),
    ]);
    expect(revived!.status).toBe('conflict'); // revivir sobre una lápida: se aplica igual (003)
    expect(await stored(id)).toMatchObject({ cup_date: c.past_day, received_on: c.today });
  });
});

describe('guardia: el cliente no fija received_on', () => {
  it('un receivedOn en la entrada del push no se usa (alta y revivir)', async () => {
    const zone = 'Europe/Madrid';
    const u = await insertUser(zone);
    const taskId = await seedTask(u);
    const id = completionId(taskId, '2026-01-05');
    const c = await clock(zone, 10);
    const [r] = await push(u, [
      up('taskCompletion', id, { taskId, occurrenceDate: '2026-01-05', completedAt: c.past_iso, receivedOn: c.past_day }),
    ]);
    expect(r!.status).toBe('applied');
    expect((await stored(id)).received_on).toBe(c.today);
    const [off] = await push(u, [del('taskCompletion', id, (await stored(id)).version)]);
    expect(off!.status).toBe('applied');
    const [revived] = await push(u, [
      up('taskCompletion', id, { taskId, occurrenceDate: '2026-01-05', completedAt: c.past_iso, receivedOn: '2000-01-01' }, (await stored(id)).version),
    ]);
    expect(revived!.status).toBe('conflict'); // revivir sobre una lápida: se aplica igual (003)
    expect((await stored(id)).received_on).toBe(c.today);
  });

  it('TaskCompletionRow no lleva receivedOn (no sale en el pull ni en el resultado del push)', async () => {
    expect(Object.keys(TaskCompletionRow.shape)).not.toContain('receivedOn');
    const u = await insertUser('Europe/Madrid');
    const taskId = await seedTask(u);
    const [r] = await push(u, [
      up('taskCompletion', completionId(taskId, '2026-01-05'), { taskId, occurrenceDate: '2026-01-05', completedAt: new Date().toISOString() }),
    ]);
    expect(r!.taskCompletion).toBeDefined();
    expect(Object.keys(r!.taskCompletion!)).not.toContain('receivedOn');
    expect(JSON.stringify(r)).not.toMatch(/received/i);
  });
});
