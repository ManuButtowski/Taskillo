// Push de tareas, excepciones y completados (research R2, data-model.md "Ganchos del registro",
// contracts/api.md "Reglas por entidad"). Test-primero (principio VII): ganchos normalize,
// validate con id y onDeleted, cascadas y privacidad (principio II), contra PostgreSQL real.
import { randomUUID } from 'node:crypto';
import { v7 as uuidv7 } from 'uuid';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { Database } from '../../src/db/client.js';
import { completionId, exceptionId } from '../../src/sync/ids.js';
import { pullChanges } from '../../src/sync/pull.js';
import { pushChanges, type PushChangeInput } from '../../src/sync/push.js';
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
  const username = `tasks_push_${++counter}`;
  await main.client`INSERT INTO users (id, email, password_hash, username, display_name)
                    VALUES (${id}, ${`${username}@example.com`}, ${ARGON}, ${username}, 'Nombre')`;
  return id;
}

const push = (userId: string, changes: PushChangeInput[]) => pushChanges(main.db, userId, changes);

type Entity = 'taskGroup' | 'task' | 'taskException' | 'taskCompletion';

function up(entity: Entity, id: string, payload: unknown, baseVersion: number | null = null): PushChangeInput {
  return { changeId: uuidv7(), entity, op: 'upsert', id, baseVersion, [entity]: payload };
}
function del(entity: Entity, id: string, baseVersion: number | null): PushChangeInput {
  return { changeId: uuidv7(), entity, op: 'delete', id, baseVersion };
}

const GROUP = { name: 'Gimnasio', colorHex: '#22C55E', icon: null, sortOrder: 0 };

/** Tarea sin fecha, solo título. */
const PLAIN = {
  groupId: null as string | null,
  title: 'Comprar pan',
  notes: null,
  scheduledDate: null,
  startTime: null,
  durationMinutes: null,
  alarmOffsetMinutes: null,
  alarmTime: null,
  recurrenceType: null,
  recurrenceDays: null,
  recurrenceStartDate: null,
  recurrenceEndDate: null,
};

/** Recurrente lunes y jueves 18:00, 60 min. */
const WEEKLY = {
  ...PLAIN,
  title: 'Gimnasio',
  startTime: '18:00',
  durationMinutes: 60,
  recurrenceType: 'WEEKLY',
  recurrenceDays: [4, 1],
  recurrenceStartDate: '2026-12-01',
};

/** Puntual con fecha. */
const ONE_OFF = { ...PLAIN, title: 'Dentista', scheduledDate: '2026-12-07', startTime: '10:00' };

async function seedGroup(u: string): Promise<string> {
  const id = uuidv7();
  const [r] = await push(u, [up('taskGroup', id, GROUP)]);
  expect(r!.status).toBe('applied');
  return id;
}

async function seedTask(u: string, payload: Record<string, unknown> = WEEKLY): Promise<string> {
  const id = uuidv7();
  const [r] = await push(u, [up('task', id, payload)]);
  expect(r!.status).toBe('applied');
  return id;
}

const skip = (taskId: string, occurrenceDate: string) => ({
  taskId,
  occurrenceDate,
  kind: 'SKIP',
  newDate: null,
  newStartTime: null,
  newDurationMinutes: null,
});
const completion = (taskId: string, occurrenceDate: string, completedAt = '2026-11-02T17:10:00.000Z') => ({
  taskId,
  occurrenceDate,
  completedAt,
});

interface MetaRow {
  id: string;
  group_id?: string | null;
  deleted_at: Date | null;
  version: number;
  server_seq: string;
}

async function dbTask(id: string) {
  const [row] = await main.client<MetaRow[]>`SELECT id, group_id, deleted_at, version, server_seq FROM tasks WHERE id = ${id}`;
  return row;
}
async function dbException(id: string) {
  const [row] = await main.client<MetaRow[]>`SELECT id, deleted_at, version, server_seq FROM task_exceptions WHERE id = ${id}`;
  return row;
}
async function dbCompletion(id: string) {
  const [row] = await main.client<(MetaRow & { completed_iso: string })[]>`
    SELECT id, deleted_at, version, server_seq,
           to_char(completed_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"') AS completed_iso
    FROM task_completions WHERE id = ${id}`;
  return row;
}

describe('tarea: grupo que no es un grupo vivo del usuario (normalize)', () => {
  it('grupo inexistente, borrado o de otra cuenta → groupId null, mismo resultado en los tres casos', async () => {
    const u = await insertUser();
    const other = await insertUser();
    const deleted = await seedGroup(u);
    await push(u, [del('taskGroup', deleted, 1)]);
    const foreign = await seedGroup(other);

    const shapes = [];
    for (const groupId of [randomUUID(), deleted, foreign]) {
      const id = uuidv7();
      const [r] = await push(u, [up('task', id, { ...PLAIN, groupId })]);
      expect(r!.status).toBe('applied');
      expect(r!.error).toBeUndefined();
      expect(r!.task).toMatchObject({ id, groupId: null, title: 'Comprar pan', version: 1 });
      expect((await dbTask(id))!.group_id).toBeNull();
      // Misma forma de respuesta (sin ids, marcas ni contadores): no revela nada.
      const { id: _i, createdAt: _c, updatedAt: _u, serverSeq: _s, ...rest } = r!.task as Record<string, unknown>;
      shapes.push({ status: r!.status, keys: Object.keys(r!).sort(), rest });
    }
    expect(shapes[1]).toEqual(shapes[0]);
    expect(shapes[2]).toEqual(shapes[0]);
    // El grupo ajeno sigue intacto y nada de él sale en la respuesta.
    const [g] = await main.client`SELECT user_id, deleted_at FROM task_groups WHERE id = ${foreign}`;
    expect(g).toMatchObject({ user_id: other, deleted_at: null });
  });

  it('grupo vivo del usuario se conserva', async () => {
    const u = await insertUser();
    const g = await seedGroup(u);
    const id = uuidv7();
    const [r] = await push(u, [up('task', id, { ...PLAIN, groupId: g.toUpperCase() })]);
    expect(r!.status).toBe('applied');
    expect(r!.task).toMatchObject({ groupId: g });
  });

  it('repetir la tarea con el grupo inexistente es unchanged', async () => {
    const u = await insertUser();
    const id = uuidv7();
    const payload = { ...PLAIN, groupId: randomUUID() };
    await push(u, [up('task', id, payload)]);
    const before = await dbTask(id);
    const [r] = await push(u, [up('task', id, payload, 1)]);
    expect(r!.status).toBe('unchanged');
    expect(await dbTask(id)).toEqual(before);
  });

  it('una recurrente idéntica tras normalizar días y horas es unchanged', async () => {
    const u = await insertUser();
    const id = await seedTask(u);
    const [r] = await push(u, [up('task', id, { ...WEEKLY, recurrenceDays: [1, 4, 4] }, 1)]);
    expect(r!.status).toBe('unchanged');
    expect(r!.task).toMatchObject({ startTime: '18:00', recurrenceDays: [1, 4], durationMinutes: 60 });
  });

  it('upsert de una tarea borrada es gone (tombstone)', async () => {
    const u = await insertUser();
    const id = await seedTask(u, PLAIN);
    await push(u, [del('task', id, 1)]);
    const [r] = await push(u, [up('task', id, { ...PLAIN, title: 'Otra' }, 2)]);
    expect(r!.status).toBe('gone');
    expect(r!.task).toMatchObject({ id, title: 'Comprar pan' });
    expect(r!.task!.deletedAt).not.toBeNull();
  });
});

describe('cascadas de onDeleted', () => {
  it('borrar un grupo deja sin grupo sus tareas vivas (nueva version y server_seq) y no toca las borradas', async () => {
    const u = await insertUser();
    const g = await seedGroup(u);
    const live = await seedTask(u, { ...PLAIN, groupId: g });
    const dead = await seedTask(u, { ...PLAIN, groupId: g, title: 'Borrada' });
    await push(u, [del('task', dead, 1)]);
    const liveBefore = (await dbTask(live))!;
    const deadBefore = (await dbTask(dead))!;

    const [r] = await push(u, [del('taskGroup', g, 1)]);
    expect(r!.status).toBe('applied');
    expect(r!.taskGroup).toMatchObject({ id: g });
    expect(r!.task).toBeUndefined();

    const liveAfter = (await dbTask(live))!;
    expect(liveAfter.group_id).toBeNull();
    expect(liveAfter.version).toBe(liveBefore.version + 1);
    expect(BigInt(liveAfter.server_seq)).toBeGreaterThan(BigInt(liveBefore.server_seq));
    expect(await dbTask(dead)).toEqual(deadBefore);

    // Llega por el pull a los demás dispositivos.
    const page = await pullChanges(main.db, { userId: u, familyId: randomUUID() }, { since: Number(liveBefore.server_seq) });
    expect(page.tasks.find((t) => t.id === live)).toMatchObject({ groupId: null });
  });

  it('borrar un grupo no toca las tareas de otro usuario', async () => {
    const u = await insertUser();
    const other = await insertUser();
    const g = await seedGroup(u);
    const otherGroup = await seedGroup(other);
    const otherTask = await seedTask(other, { ...PLAIN, groupId: otherGroup });
    const before = await dbTask(otherTask);
    await push(u, [del('taskGroup', g, 1)]);
    expect(await dbTask(otherTask)).toEqual(before);
  });

  it('borrar una tarea borra sus excepciones vivas y no sus completados', async () => {
    const u = await insertUser();
    const t = await seedTask(u);
    const e1 = exceptionId(t, '2026-12-07');
    const e2 = exceptionId(t, '2026-12-10');
    const c1 = completionId(t, '2026-12-03');
    const res = await push(u, [
      up('taskException', e1, skip(t, '2026-12-07')),
      up('taskException', e2, skip(t, '2026-12-10')),
      up('taskCompletion', c1, completion(t, '2026-12-03')),
    ]);
    expect(res.map((r) => r.status)).toEqual(['applied', 'applied', 'applied']);
    await push(u, [del('taskException', e2, 1)]);
    const e2Before = (await dbException(e2))!;
    const e1Before = (await dbException(e1))!;
    const cBefore = await dbCompletion(c1);

    const [r] = await push(u, [del('task', t, 1)]);
    expect(r!.status).toBe('applied');
    const e1After = (await dbException(e1))!;
    expect(e1After.deleted_at).not.toBeNull();
    expect(e1After.version).toBe(e1Before.version + 1);
    expect(BigInt(e1After.server_seq)).toBeGreaterThan(BigInt(e1Before.server_seq));
    expect(await dbException(e2)).toEqual(e2Before);
    expect(await dbCompletion(c1)).toEqual(cBefore);
  });

  it('un delete que no se aplica (ya borrada) no repite la cascada', async () => {
    const u = await insertUser();
    const t = await seedTask(u);
    const e = exceptionId(t, '2026-12-07');
    await push(u, [up('taskException', e, skip(t, '2026-12-07'))]);
    await push(u, [del('task', t, 1)]);
    const before = await dbException(e);
    const [r] = await push(u, [del('task', t, 2)]);
    expect(r!.status).toBe('unchanged');
    expect(await dbException(e)).toEqual(before);
  });
});

describe('excepciones y completados: validate con id', () => {
  it('id no derivado → rejected / validation_error', async () => {
    const u = await insertUser();
    const t = await seedTask(u);
    const res = await push(u, [
      up('taskException', uuidv7(), skip(t, '2026-12-07')),
      up('taskCompletion', uuidv7(), completion(t, '2026-12-07')),
      // Derivado de otra fecha.
      up('taskCompletion', completionId(t, '2026-12-10'), completion(t, '2026-12-07')),
      // Derivado de la otra entidad.
      up('taskCompletion', exceptionId(t, '2026-12-07'), completion(t, '2026-12-07')),
    ]);
    for (const r of res) {
      expect(r.status).toBe('rejected');
      expect(r.error!.code).toBe('validation_error');
    }
    const [n] = await main.client<{ n: string }[]>`
      SELECT (SELECT count(*) FROM task_exceptions) + (SELECT count(*) FROM task_completions) AS n`;
    expect(Number(n!.n)).toBe(0);
  });

  it('id derivado con el taskId en mayúsculas se acepta', async () => {
    const u = await insertUser();
    const t = await seedTask(u);
    const [r] = await push(u, [up('taskCompletion', completionId(t, '2026-12-07').toUpperCase(), completion(t.toUpperCase(), '2026-12-07'))]);
    expect(r!.status).toBe('applied');
  });

  it('tarea inexistente, ajena o borrada → task_gone, mismo resultado y nada de la tarea ajena', async () => {
    const u = await insertUser();
    const other = await insertUser();
    const missing = randomUUID();
    const foreign = await seedTask(other, { ...WEEKLY, title: 'Secreto ajeno' });
    const deleted = await seedTask(u);
    await push(u, [del('task', deleted, 1)]);

    const shapes: unknown[] = [];
    for (const t of [missing, foreign, deleted]) {
      const res = await push(u, [
        up('taskException', exceptionId(t, '2026-12-07'), skip(t, '2026-12-07')),
        up('taskCompletion', completionId(t, '2026-12-07'), completion(t, '2026-12-07')),
      ]);
      for (const r of res) {
        expect(r.status).toBe('rejected');
        expect(r.error!.code).toBe('task_gone');
        const json = JSON.stringify(r);
        expect(json).not.toContain('Secreto ajeno');
        expect(json).not.toContain(other);
      }
      shapes.push(res.map(({ changeId: _c, ...rest }) => rest));
    }
    expect(shapes[1]).toEqual(shapes[0]);
    expect(shapes[2]).toEqual(shapes[0]);
    const [n] = await main.client<{ n: string }[]>`
      SELECT (SELECT count(*) FROM task_exceptions) + (SELECT count(*) FROM task_completions) AS n`;
    expect(Number(n!.n)).toBe(0);
  });

  it('excepción en una tarea puntual → validation_error', async () => {
    const u = await insertUser();
    const t = await seedTask(u, ONE_OFF);
    const [r] = await push(u, [up('taskException', exceptionId(t, '2026-12-07'), skip(t, '2026-12-07'))]);
    expect(r!.status).toBe('rejected');
    expect(r!.error!.code).toBe('validation_error');
  });

  it('MOVE con duración y sin hora efectiva → validation_error; con hora de la tarea se acepta', async () => {
    const u = await insertUser();
    const noTime = await seedTask(u, { ...WEEKLY, startTime: null, durationMinutes: null });
    const withTime = await seedTask(u);
    const move = (t: string) => ({
      taskId: t,
      occurrenceDate: '2026-12-07',
      kind: 'MOVE',
      newDate: null,
      newStartTime: null,
      newDurationMinutes: 30,
    });
    const res = await push(u, [
      up('taskException', exceptionId(noTime, '2026-12-07'), move(noTime)),
      up('taskException', exceptionId(withTime, '2026-12-07'), move(withTime)),
      up('taskException', exceptionId(noTime, '2026-12-10'), {
        ...move(noTime),
        occurrenceDate: '2026-12-10',
        newStartTime: '20:00',
      }),
    ]);
    expect(res[0]).toMatchObject({ status: 'rejected', error: { code: 'validation_error' } });
    expect(res[1]!.status).toBe('applied');
    expect(res[2]!.status).toBe('applied');
    expect(res[2]!.taskException).toMatchObject({ kind: 'MOVE', newStartTime: '20:00', newDurationMinutes: 30 });
  });
});

describe('completados: revive y completedAt', () => {
  it('completar dos veces la misma ocurrencia con distinto completedAt deja una fila con el primero (unchanged)', async () => {
    const u = await insertUser();
    const t = await seedTask(u);
    const id = completionId(t, '2026-12-07');
    const [first] = await push(u, [up('taskCompletion', id, completion(t, '2026-12-07', '2026-11-02T17:10:00.000Z'))]);
    expect(first!.status).toBe('applied');
    const before = await dbCompletion(id);
    const [second] = await push(u, [up('taskCompletion', id, completion(t, '2026-12-07', '2026-11-02T19:00:00.000Z'))]);
    expect(second!.status).toBe('unchanged');
    expect(second!.taskCompletion).toMatchObject({ id, completedAt: '2026-11-02T17:10:00.000Z' });
    expect(await dbCompletion(id)).toEqual(before);
    const [n] = await main.client<{ n: string }[]>`SELECT count(*) AS n FROM task_completions`;
    expect(Number(n!.n)).toBe(1);
  });

  it('desmarcar y volver a marcar revive la fila (mismo id, conflict)', async () => {
    const u = await insertUser();
    const t = await seedTask(u);
    const id = completionId(t, '2026-12-07');
    await push(u, [up('taskCompletion', id, completion(t, '2026-12-07'))]);
    const [d] = await push(u, [del('taskCompletion', id, 1)]);
    expect(d!.status).toBe('applied');
    expect(d!.taskCompletion!.deletedAt).not.toBeNull();

    const [r] = await push(u, [up('taskCompletion', id, completion(t, '2026-12-07', '2026-11-02T20:00:00.000Z'), 2)]);
    expect(r!.status).toBe('conflict');
    expect(r!.taskCompletion).toMatchObject({ id, deletedAt: null, completedAt: '2026-11-02T20:00:00.000Z' });
    const row = (await dbCompletion(id))!;
    expect(row.deleted_at).toBeNull();
    // Spec 007: el reparto de copas del día también escribe la fila (su copa pasa de 0 a 1), así que
    // la version sube más de una vez por cambio; el resultado lleva la de la fila final.
    expect(r!.taskCompletion!.version).toBe(row.version);
    expect(r!.taskCompletion!.version).toBeGreaterThan(d!.taskCompletion!.version);
  });

  it('deshacer un salto revive la excepción (conflict)', async () => {
    const u = await insertUser();
    const t = await seedTask(u);
    const id = exceptionId(t, '2026-12-07');
    await push(u, [up('taskException', id, skip(t, '2026-12-07'))]);
    await push(u, [del('taskException', id, 1)]);
    const [r] = await push(u, [up('taskException', id, skip(t, '2026-12-07'), 2)]);
    expect(r!.status).toBe('conflict');
    expect(r!.taskException).toMatchObject({ id, kind: 'SKIP', deletedAt: null });
  });

  it('completedAt futuro se guarda como now() del servidor', async () => {
    const u = await insertUser();
    const t = await seedTask(u);
    const id = completionId(t, '2026-12-07');
    const [before] = await main.client<{ now: string }[]>`SELECT to_char(now() AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"') AS now`;
    const [r] = await push(u, [up('taskCompletion', id, completion(t, '2026-12-07', '2999-01-01T00:00:00.000Z'))]);
    const [after] = await main.client<{ now: string }[]>`SELECT to_char(now() AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"') AS now`;
    expect(r!.status).toBe('applied');
    const saved = new Date(r!.taskCompletion!.completedAt).getTime();
    expect(saved).toBeGreaterThanOrEqual(Date.parse(String(before!.now)) - 1);
    expect(saved).toBeLessThanOrEqual(Date.parse(String(after!.now)));
    expect((await dbCompletion(id))!.completed_iso).toBe(r!.taskCompletion!.completedAt);
  });

  it('completedAt pasado se guarda tal cual', async () => {
    const u = await insertUser();
    const t = await seedTask(u);
    const id = completionId(t, '2026-12-07');
    const [r] = await push(u, [up('taskCompletion', id, completion(t, '2026-12-07', '2026-11-02T17:10:00.123Z'))]);
    expect(r!.taskCompletion!.completedAt).toBe('2026-11-02T17:10:00.123Z');
  });
});

describe('lote mixto y pull', () => {
  it('tarea, excepción y completado en el mismo lote, en ese orden, se aplican y salen en el pull', async () => {
    const u = await insertUser();
    const t = uuidv7();
    const e = exceptionId(t, '2026-12-10');
    const c = completionId(t, '2026-12-07');
    const res = await push(u, [
      up('task', t, WEEKLY),
      up('taskException', e, {
        taskId: t,
        occurrenceDate: '2026-12-10',
        kind: 'MOVE',
        newDate: null,
        newStartTime: '20:00',
        newDurationMinutes: null,
      }),
      up('taskCompletion', c, completion(t, '2026-12-07')),
    ]);
    expect(res.map((r) => r.status)).toEqual(['applied', 'applied', 'applied']);
    expect(res[0]!.task).toMatchObject({
      id: t,
      recurrenceType: 'WEEKLY',
      recurrenceDays: [1, 4],
      startTime: '18:00',
      recurrenceStartDate: '2026-12-01',
      recurrenceEndDate: null,
      scheduledDate: null,
    });

    const page = await pullChanges(main.db, { userId: u, familyId: randomUUID() });
    expect(page.tasks.map((x) => x.id)).toEqual([t]);
    expect(page.taskExceptions).toEqual([res[1]!.taskException]);
    expect(page.taskCompletions).toEqual([res[2]!.taskCompletion]);
    expect(page.tasks[0]).toEqual(res[0]!.task);
  });

  it('el pull no incluye tareas, excepciones ni completados de otra cuenta', async () => {
    const u = await insertUser();
    const other = await insertUser();
    const t = await seedTask(other, { ...WEEKLY, title: 'Secreto ajeno' });
    await push(other, [up('taskCompletion', completionId(t, '2026-12-07'), completion(t, '2026-12-07'))]);
    const page = await pullChanges(main.db, { userId: u, familyId: randomUUID() });
    expect(page.tasks).toEqual([]);
    expect(page.taskExceptions).toEqual([]);
    expect(page.taskCompletions).toEqual([]);
    expect(JSON.stringify(page)).not.toContain('Secreto ajeno');
  });

  it('una tarea con id de otra cuenta → id_conflict sin datos ajenos', async () => {
    const u = await insertUser();
    const other = await insertUser();
    const t = await seedTask(other, { ...PLAIN, title: 'Secreto ajeno' });
    const [r] = await push(u, [up('task', t, PLAIN)]);
    expect(r).toMatchObject({ status: 'rejected', error: { code: 'id_conflict' }, task: null });
    expect(JSON.stringify(r)).not.toContain('Secreto ajeno');
  });
});
