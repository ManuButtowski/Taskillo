// Reparto de copas en el push (T003; research R1, R2 y R9; contracts/api.md §1). Test-primero
// (principio VII) contra PostgreSQL real: los casos de copas.json a través de pushChanges, el tope
// al desmarcar y revivir, que el cliente no fija la copa ni el día (guardia), el día con la zona
// del perfil al aplicar y que los cambios que no escriben no recalculan.
import { randomUUID } from 'node:crypto';
import { v7 as uuidv7 } from 'uuid';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { Database } from '../../src/db/client.js';
import { completionId } from '../../src/sync/ids.js';
import { pushChanges, type PushChangeInput } from '../../src/sync/push.js';
import { setupTestDb, truncateAll } from '../support/db.js';
import { copas, type CasoCopas } from './copas.js';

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

async function insertUser(timezone = 'Europe/Madrid') {
  const id = randomUUID();
  const username = `push_cups_${++counter}`;
  await main.client`INSERT INTO users (id, email, password_hash, username, display_name, timezone)
                    VALUES (${id}, ${`${username}@example.com`}, ${ARGON}, ${username}, 'Nombre', ${timezone})`;
  return id;
}

interface CompletionRow {
  id: string;
  completedAt: string;
  cupDate: string;
  pointsAwarded: number;
  deletedAt: string | null;
  version: number;
  serverSeq: number;
}
interface Result {
  changeId: string;
  status: string;
  taskCompletion?: CompletionRow | null;
  error?: { code: string };
}

const push = (userId: string, changes: PushChangeInput[], cap = 20) =>
  pushChanges(main.db, userId, changes, undefined, { dailyCupCap: cap }) as Promise<Result[]>;

const up = (entity: string, id: string, payload: unknown, baseVersion: number | null = null): PushChangeInput => ({
  changeId: uuidv7(),
  entity,
  op: 'upsert',
  id,
  baseVersion,
  [entity]: payload,
});
const del = (entity: string, id: string, baseVersion: number | null = 1): PushChangeInput => ({
  changeId: uuidv7(),
  entity,
  op: 'delete',
  id,
  baseVersion,
});

/** Recurrente diaria desde 2020: admite un completado por día en occurrence_date. */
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

/** occurrence_date número n (una por completado de la misma tarea). */
const occ = (n: number) => new Date(Date.UTC(2020, 0, 1) + n * 86_400_000).toISOString().slice(0, 10);
const done = (taskId: string, n: number, completedAt: string) => ({ taskId, occurrenceDate: occ(n), completedAt });
const cid = (taskId: string, n: number) => completionId(taskId, occ(n));

/** Instante del 01-12-2026 a las 08:00 UTC más `m` minutos. */
const at = (m: number, day = '2026-12-01') => new Date(Date.parse(`${day}T08:00:00.000Z`) + m * 60_000).toISOString();

interface DbCup {
  id: string;
  cup_date: string;
  points_awarded: number;
  deleted: boolean;
  version: number;
  server_seq: string;
}
const dbCups = (userId: string) =>
  main.client<DbCup[]>`
    SELECT id, to_char(cup_date, 'YYYY-MM-DD') AS cup_date, points_awarded, deleted_at IS NOT NULL AS deleted,
           version, server_seq
    FROM task_completions WHERE user_id = ${userId} ORDER BY id`;
async function dayTotal(userId: string, day: string) {
  const [r] = await main.client<{ n: number }[]>`
    SELECT COALESCE(sum(points_awarded), 0)::int AS n FROM task_completions WHERE user_id = ${userId} AND cup_date = ${day}`;
  return r!.n;
}
async function points(id: string) {
  const [r] = await main.client<{ p: number }[]>`SELECT points_awarded AS p FROM task_completions WHERE id = ${id}`;
  return r!.p;
}

/** `n` completados vivos de una tarea el 01-12-2026, uno por minuto desde las 08:00 UTC. */
async function completeMany(userId: string, taskId: string, n: number, cap = 20) {
  const results = await push(
    userId,
    Array.from({ length: n }, (_, i) => up('taskCompletion', cid(taskId, i), done(taskId, i, at(i)))),
    cap,
  );
  for (const r of results) expect(r.status).toBe('applied');
  return results;
}

// ---------------------------------------------------------------------------------------------
// Casos compartidos
// ---------------------------------------------------------------------------------------------

/**
 * Lleva un caso de copas.json al push: cada fila es una ocurrencia de una tarea (su id es el
 * derivado, no el del caso). Para que el desempate por id se conserve, dentro de cada grupo de
 * filas con el mismo completedAt se reparten las fechas de modo que el orden de los ids derivados
 * sea el de los ids del caso.
 */
function mapCase(caso: CasoCopas, taskId: string) {
  const dateOf = new Map<string, number>();
  caso.completados.forEach((c, i) => dateOf.set(c.id, i));
  const ties = new Map<string, string[]>();
  for (const c of caso.completados) ties.set(c.completedAt, [...(ties.get(c.completedAt) ?? []), c.id]);
  for (const ids of ties.values()) {
    if (ids.length < 2) continue;
    const ns = ids.map((id) => dateOf.get(id)!).sort((a, b) => cid(taskId, a).localeCompare(cid(taskId, b)));
    [...ids].sort().forEach((id, k) => dateOf.set(id, ns[k]!));
  }
  const idOf = (caseId: string) => cid(taskId, dateOf.get(caseId)!);
  const changes = (order: 'file' | 'reverse') => {
    const rows = order === 'file' ? caso.completados : [...caso.completados].reverse();
    const ups = rows.map((c) => up('taskCompletion', idOf(c.id), done(taskId, dateOf.get(c.id)!, c.completedAt)));
    const dels = rows.filter((c) => c.deleted).map((c) => del('taskCompletion', idOf(c.id)));
    return [...ups, ...dels];
  };
  const expected = Object.fromEntries(Object.entries(caso.esperado).map(([id, e]) => [idOf(id), e]));
  return { changes, expected };
}

describe.each(copas.casos.map((c) => [c.nombre, c] as const))('copas.json por el push: %s', (_nombre, caso) => {
  it('da el esperado completando en el orden del fichero y en el inverso', async () => {
    for (const order of ['file', 'reverse'] as const) {
      const u = await insertUser(caso.zona);
      const taskId = await seedTask(u);
      const { changes, expected } = mapCase(caso, taskId);
      const results = await push(u, changes(order), caso.tope);
      for (const r of results) expect(r.status, order).toBe('applied');
      const got = Object.fromEntries((await dbCups(u)).map((r) => [r.id, { cupDate: r.cup_date, pointsAwarded: r.points_awarded }]));
      expect(got, order).toEqual(expected);
    }
  });
});

// ---------------------------------------------------------------------------------------------
// Tope, desmarcar y revivir
// ---------------------------------------------------------------------------------------------

describe('tope diario en el push', () => {
  it('22 completados del mismo día → las 20 primeras por hora tienen copa', async () => {
    const u = await insertUser();
    const taskId = await seedTask(u);
    const results = await completeMany(u, taskId, 22);
    expect(results.map((r) => r.taskCompletion!.pointsAwarded)).toEqual([...Array(20).fill(1), 0, 0]);
    expect(results.every((r) => r.taskCompletion!.cupDate === '2026-12-01')).toBe(true);
    expect(await dayTotal(u, '2026-12-01')).toBe(20);
  });

  it('el tope sale del contexto del push', async () => {
    const u = await insertUser();
    const taskId = await seedTask(u);
    const results = await completeMany(u, taskId, 5, 3);
    expect(results.map((r) => r.taskCompletion!.pointsAwarded)).toEqual([1, 1, 1, 0, 0]);
  });

  it('desmarcar una con copa en el tope: la 21.ª pasa a 1 y la recibe otro cliente en el pull', async () => {
    const u = await insertUser();
    const taskId = await seedTask(u);
    await completeMany(u, taskId, 21);
    expect(await points(cid(taskId, 20))).toBe(0);
    const [seq] = await main.client<{ max: string }[]>`SELECT max(server_seq)::text AS max FROM task_completions`;
    const cursor = seq!.max;

    const [r] = await push(u, [del('taskCompletion', cid(taskId, 3))]);
    expect(r!.status).toBe('applied');
    expect(r!.taskCompletion).toMatchObject({ pointsAwarded: 0, cupDate: '2026-12-01' });
    expect(r!.taskCompletion!.deletedAt).not.toBeNull();
    expect(await points(cid(taskId, 20))).toBe(1);
    expect(await dayTotal(u, '2026-12-01')).toBe(20);
    const [moved] = await main.client<{ server_seq: string }[]>`SELECT server_seq FROM task_completions WHERE id = ${cid(taskId, 20)}`;
    expect(BigInt(moved!.server_seq)).toBeGreaterThan(BigInt(cursor));

    // Desmarcar otra: ya no quedan sin copa, el día baja a 19.
    await push(u, [del('taskCompletion', cid(taskId, 7))]);
    expect(await dayTotal(u, '2026-12-01')).toBe(19);
  });

  it('marcar y desmarcar 30 veces en el tope: nunca más de 20 y una sola copa por ocurrencia (SC-006)', async () => {
    const u = await insertUser();
    const taskId = await seedTask(u);
    await completeMany(u, taskId, 21);
    const id = cid(taskId, 0);
    for (let k = 0; k < 30; k++) {
      await push(u, [del('taskCompletion', id)]);
      expect(await dayTotal(u, '2026-12-01')).toBe(20);
      const [r] = await push(u, [up('taskCompletion', id, done(taskId, 0, at(100 + k)), 1)]);
      expect(r!.status).toBe('conflict'); // revivir sobre una lápida: se aplica igual
      expect(r!.taskCompletion!.deletedAt).toBeNull();
      expect(await dayTotal(u, '2026-12-01')).toBe(20);
      const rows = await main.client`SELECT points_awarded FROM task_completions WHERE task_id = ${taskId} AND occurrence_date = ${occ(0)}`;
      expect(rows).toHaveLength(1);
    }
    // La revivida cuenta con su hora nueva: es la última del día y queda sin copa.
    expect(await points(id)).toBe(0);
  });

  it('la misma ocurrencia desde dos clientes da una sola copa (US1-7)', async () => {
    const u = await insertUser();
    const taskId = await seedTask(u);
    const id = cid(taskId, 0);
    const [a] = await push(u, [up('taskCompletion', id, done(taskId, 0, at(0)))]);
    const [b] = await push(u, [up('taskCompletion', id, done(taskId, 0, at(5)))]);
    expect(a!.status).toBe('applied');
    expect(b!.status).toBe('unchanged');
    expect(b!.taskCompletion!.pointsAwarded).toBe(1);
    expect(await dayTotal(u, '2026-12-01')).toBe(1);
  });

  it('borrar la tarea no cambia las copas de sus completados', async () => {
    const u = await insertUser();
    const taskId = await seedTask(u);
    await completeMany(u, taskId, 3);
    const before = await dbCups(u);
    const [r] = await push(u, [del('task', taskId)]);
    expect(r!.status).toBe('applied');
    expect(await dbCups(u)).toEqual(before);
  });
});

// ---------------------------------------------------------------------------------------------
// Guardia: el cliente no fija la copa ni el día
// ---------------------------------------------------------------------------------------------

describe('guardia: pointsAwarded y cupDate de la entrada no se usan', () => {
  it('pointsAwarded: 1 en el tope queda en 0; pointsAwarded: 0 con sitio queda en 1; cupDate se ignora', async () => {
    const u = await insertUser();
    const taskId = await seedTask(u);
    const [first] = await push(u, [
      up('taskCompletion', cid(taskId, 0), { ...done(taskId, 0, at(0)), pointsAwarded: 0, cupDate: '2020-01-01' }),
    ]);
    expect(first!.status).toBe('applied');
    expect(first!.taskCompletion).toMatchObject({ pointsAwarded: 1, cupDate: '2026-12-01' });

    await push(u, Array.from({ length: 19 }, (_, i) => up('taskCompletion', cid(taskId, i + 1), done(taskId, i + 1, at(i + 1)))));
    const [late] = await push(u, [
      up('taskCompletion', cid(taskId, 30), { ...done(taskId, 30, at(60)), pointsAwarded: 1, cupDate: '2026-12-02' }),
    ]);
    expect(late!.status).toBe('applied');
    expect(late!.taskCompletion).toMatchObject({ pointsAwarded: 0, cupDate: '2026-12-01' });
    expect(await dayTotal(u, '2026-12-01')).toBe(20);
    expect(await dayTotal(u, '2026-12-02')).toBe(0);
  });
});

// ---------------------------------------------------------------------------------------------
// Día de copas
// ---------------------------------------------------------------------------------------------

describe('día de copas', () => {
  it('usa la zona del perfil al aplicar: cambiar de zona no mueve los ya guardados', async () => {
    const u = await insertUser('Europe/Madrid');
    const taskId = await seedTask(u);
    // 23:30 UTC del 1 = 00:30 del 2 en Madrid = 13:30 del 2 en Kiritimati.
    const [a] = await push(u, [up('taskCompletion', cid(taskId, 0), done(taskId, 0, '2026-12-01T23:30:00.000Z'))]);
    expect(a!.taskCompletion!.cupDate).toBe('2026-12-02');
    await main.client`UPDATE users SET timezone = 'America/New_York' WHERE id = ${u}`;
    // La misma hora en Nueva York es el día 1.
    const [b] = await push(u, [up('taskCompletion', cid(taskId, 1), done(taskId, 1, '2026-12-01T23:30:00.000Z'))]);
    expect(b!.taskCompletion!.cupDate).toBe('2026-12-01');
    const rows = await dbCups(u);
    expect(rows.find((r) => r.id === cid(taskId, 0))!.cup_date).toBe('2026-12-02');
    expect(rows.find((r) => r.id === cid(taskId, 1))!.cup_date).toBe('2026-12-01');
  });

  it('un completado de hace tres días cuenta para ese día', async () => {
    const u = await insertUser('Europe/Madrid');
    const taskId = await seedTask(u);
    const [ref] = await main.client<{ day: string; iso: string }[]>`
      SELECT to_char(((now() - interval '3 days') AT TIME ZONE 'Europe/Madrid')::date, 'YYYY-MM-DD') AS day,
             to_char((now() - interval '3 days') AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"') AS iso`;
    const [r] = await push(u, [up('taskCompletion', cid(taskId, 0), done(taskId, 0, ref!.iso))]);
    expect(r!.taskCompletion).toMatchObject({ cupDate: ref!.day, pointsAwarded: 1, completedAt: ref!.iso });
  });

  it('un completedAt futuro se guarda como now() y cuenta para el día de hoy', async () => {
    const u = await insertUser('Pacific/Kiritimati');
    const taskId = await seedTask(u);
    const [r] = await push(u, [up('taskCompletion', cid(taskId, 0), done(taskId, 0, '2099-01-01T00:00:00.000Z'))]);
    const [now] = await main.client<{ today: string; before: boolean }[]>`
      SELECT to_char((now() AT TIME ZONE 'Pacific/Kiritimati')::date, 'YYYY-MM-DD') AS today,
             ${r!.taskCompletion!.completedAt}::timestamptz <= now() AS before`;
    expect(now!.before).toBe(true);
    expect(r!.taskCompletion!.cupDate).toBe(now!.today);
  });
});

// ---------------------------------------------------------------------------------------------
// Los cambios que no escriben no recalculan
// ---------------------------------------------------------------------------------------------

describe('unchanged, duplicate, gone y rejected no recalculan el día', () => {
  it('una copa puesta a mano fuera de la regla sigue igual tras cada uno', async () => {
    const u = await insertUser();
    const taskId = await seedTask(u);
    const firsts = await completeMany(u, taskId, 3);
    // Se rompe la regla a propósito: si algo recalculara el día, volvería a 1.
    await main.client`UPDATE task_completions SET points_awarded = 0 WHERE id = ${cid(taskId, 0)}`;
    const broken = await dbCups(u);
    const otherTask = await seedTask(u);
    await push(u, [del('task', otherTask)]);

    const replay = up('taskCompletion', cid(taskId, 1), done(taskId, 1, at(1)));
    const results = await push(u, [
      replay, // unchanged
      { ...replay, changeId: firsts[0]!.changeId }, // changeId de otro cambio: rejected (id_conflict)
      up('taskCompletion', cid(taskId, 9), done(taskId, 9, at(9)), 4), // gone: el cliente la conocía y no existe
      up('taskCompletion', cid(otherTask, 2), done(otherTask, 2, at(2))), // rejected: task_gone
      up('taskCompletion', randomUUID(), done(taskId, 4, at(4))), // rejected: id no derivado
      del('taskCompletion', cid(taskId, 8)), // unchanged: no existe
    ]);
    expect(results.map((r) => r.status)).toEqual(['unchanged', 'rejected', 'gone', 'rejected', 'rejected', 'unchanged']);
    const [dup] = await push(u, [replay]); // mismo changeId
    expect(dup!.status).toBe('duplicate');
    expect(await dbCups(u)).toEqual(broken);
  });
});
