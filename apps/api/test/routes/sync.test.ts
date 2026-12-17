// POST /sync/push y GET /sync/pull (T006): sobre, autenticación, límites, 410, privacidad y forma.
import { v7 as uuidv7 } from 'uuid';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { Database } from '../../src/db/client.js';
import { completionId, exceptionId } from '../../src/sync/ids.js';
import { registerAccount, type Account } from '../support/accounts.js';
import { buildTestApp, type TestApp } from '../support/app.js';
import { setupTestDb, truncateAll } from '../support/db.js';
import { bearer, getJson, postJson } from '../support/http.js';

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
  return {
    changeId: uuidv7(),
    entity: 'taskGroup',
    op: 'upsert',
    id: uuidv7(),
    baseVersion: null,
    taskGroup,
    ...overrides,
  };
}

const push = (t: TestApp, a: Account, changes: unknown[]) =>
  postJson(t.app, '/sync/push', { changes }, bearer(a.accessToken));
const pull = (t: TestApp, a: Account, query = '') => getJson(t.app, `/sync/pull${query}`, bearer(a.accessToken));

async function twoUsers() {
  const t = buildTestApp({ db });
  const ana = await registerAccount(t, 'ana@example.com');
  const ben = await registerAccount(t, 'ben@example.com');
  return { t, ana, ben };
}

describe('autenticación', () => {
  it('401 sin token o con un token no válido, en las dos rutas', async () => {
    const t = buildTestApp({ db });
    for (const res of [
      await postJson(t.app, '/sync/push', { changes: [upsert(GYM)] }),
      await postJson(t.app, '/sync/push', { changes: [upsert(GYM)] }, bearer('basura')),
      await getJson(t.app, '/sync/pull'),
      await getJson(t.app, '/sync/pull', bearer('basura')),
    ]) {
      expect(res.status).toBe(401);
      expect(res.headers.get('www-authenticate')).toBe('Bearer');
      expect(((await res.json()) as { error: { code: string } }).error.code).toBe('unauthorized');
    }
  });
});

describe('POST /sync/push: sobre', () => {
  it('413 payload_too_large con un cuerpo de más de 2 MiB', async () => {
    const { t, ana } = await twoUsers();
    const res = await postJson(
      t.app,
      '/sync/push',
      { changes: [upsert({ ...GYM, name: 'x'.repeat(2_200_000) })] },
      bearer(ana.accessToken),
    );
    expect(res.status).toBe(413);
    expect(await res.json()).toEqual({
      error: { code: 'payload_too_large', message: expect.any(String) },
    });
  });

  const invalid: [string, () => unknown][] = [
    ['0 cambios', () => ({ changes: [] })],
    ['201 cambios', () => ({ changes: Array.from({ length: 201 }, () => upsert(GYM)) })],
    [
      'changeId repetido',
      () => {
        const id = uuidv7();
        return { changes: [upsert(GYM, { changeId: id }), upsert(GYM, { changeId: id })] };
      },
    ],
    ['upsert sin taskGroup', () => ({ changes: [upsert(undefined)] })],
    ['delete con taskGroup', () => ({ changes: [upsert(GYM, { op: 'delete' })] })],
    ['id que no es uuid', () => ({ changes: [upsert(GYM, { id: 'no-uuid' })] })],
    ['entidad desconocida', () => ({ changes: [upsert(GYM, { entity: 'task' })] })],
    ['taskGroup sin name', () => ({ changes: [upsert({ colorHex: '#22C55E', icon: null, sortOrder: 0 })] })],
    ['taskGroup sin icon', () => ({ changes: [upsert({ name: 'A', colorHex: '#22C55E', sortOrder: 0 })] })],
    ['name de tipo equivocado', () => ({ changes: [upsert({ ...GYM, name: 5 })] })],
    ['sortOrder no entero', () => ({ changes: [upsert({ ...GYM, sortOrder: 1.5 })] })],
    ['sin cuerpo changes', () => ({})],
  ];
  it.each(invalid)('422 validation_error: %s', async (_name, body) => {
    const { t, ana } = await twoUsers();
    const res = await postJson(t.app, '/sync/push', body(), bearer(ana.accessToken));
    expect(res.status).toBe(422);
    expect(((await res.json()) as { error: { code: string } }).error.code).toBe('validation_error');
    expect(await sql`SELECT 1 FROM task_groups`).toHaveLength(0);
  });
});

describe('POST /sync/push: reglas de la fila', () => {
  it('un nombre vacío y un color "verde" entre cambios válidos dan 200 con solo esos dos rejected', async () => {
    const { t, ana } = await twoUsers();
    const changes = [
      upsert(GYM),
      upsert({ ...GYM, name: '' }),
      upsert({ ...GYM, name: 'Casa' }),
      upsert({ ...GYM, colorHex: 'verde' }),
      upsert({ ...GYM, name: 'Trabajo', sortOrder: 2 }),
    ];
    const res = await push(t, ana, changes);
    expect(res.status).toBe(200);
    const { results } = (await res.json()) as { results: { changeId: string; status: string; error?: { code: string } }[] };
    expect(results.map((r) => r.changeId)).toEqual(changes.map((c) => c.changeId));
    expect(results.map((r) => r.status)).toEqual(['applied', 'rejected', 'applied', 'rejected', 'applied']);
    expect(results[1]!.error!.code).toBe('validation_error');
    expect(results[3]!.error!.code).toBe('validation_error');
    expect(await sql`SELECT 1 FROM task_groups`).toHaveLength(3);
  });

  it('200 con la forma de PushResponse: fila normalizada y completa', async () => {
    const { t, ana } = await twoUsers();
    const change = upsert({ ...GYM, name: '  Gimnasio  ' });
    const res = await push(t, ana, [change]);
    expect(res.status).toBe(200);
    expect(await res.json()).toEqual({
      results: [
        {
          changeId: change.changeId,
          status: 'applied',
          taskGroup: {
            id: change.id,
            name: 'Gimnasio',
            colorHex: '#22C55E',
            icon: 'fitness_center',
            sortOrder: 0,
            isVisibleInWidget: true,
            isVisibleToFriends: false, // spec 008: lo más privado por defecto
            privateScheduleMode: 'BUSY',
            createdAt: expect.stringMatching(/^\d{4}-\d\d-\d\dT[\d:.]+Z$/),
            updatedAt: expect.stringMatching(/^\d{4}-\d\d-\d\dT[\d:.]+Z$/),
            deletedAt: null,
            version: 1,
            serverSeq: expect.any(Number),
          },
        },
      ],
    });
  });
});

const TASK = {
  groupId: null,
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
const taskChange = (task: unknown, overrides: Record<string, unknown> = {}) => ({
  changeId: uuidv7(),
  entity: 'task',
  op: 'upsert',
  id: uuidv7(),
  baseVersion: null,
  task,
  ...overrides,
});

describe('POST /sync/push: tareas (422 de sobre y rejected de fila)', () => {
  const expect422 = async (t: TestApp, a: Account, change: unknown) => {
    const res = await push(t, a, [change]);
    expect(res.status).toBe(422);
    expect(((await res.json()) as any).error.code).toBe('validation_error');
  };

  it('422 con task en un delete', async () => {
    const { t, ana } = await twoUsers();
    await expect422(t, ana, { changeId: uuidv7(), entity: 'task', op: 'delete', id: uuidv7(), baseVersion: 1, task: TASK });
  });

  it('422 con taskCompletion en una entidad task', async () => {
    const { t, ana } = await twoUsers();
    const completion = { taskId: uuidv7(), occurrenceDate: '2026-11-01', completedAt: '2026-11-02T10:00:00.000Z' };
    await expect422(t, ana, taskChange(TASK, { taskCompletion: completion }));
  });

  it('422 con 8 recurrenceDays en el sobre y 200 con 7; el rechazo no llega al servicio', async () => {
    const { t, ana } = await twoUsers();
    const semanal = { ...TASK, recurrenceType: 'WEEKLY', recurrenceStartDate: '2026-12-01' };
    await expect422(t, ana, taskChange({ ...semanal, recurrenceDays: [1, 2, 3, 4, 5, 6, 7, 1] }));
    const ok = await push(t, ana, [taskChange({ ...semanal, recurrenceDays: [1, 2, 3, 4, 5, 6, 7] })]);
    expect(ok.status).toBe(200);
    expect(((await ok.json()) as any).results[0].status).toBe('applied');
    // El 422 sale del sobre: solo existe la fila del lote correcto.
    const filas = await sql`SELECT count(*)::int AS n FROM tasks`;
    expect(filas[0]!.n).toBe(1);
  });

  it('422 con recurrenceType YEARLY', async () => {
    const { t, ana } = await twoUsers();
    await expect422(t, ana, taskChange({ ...TASK, recurrenceType: 'YEARLY' }));
  });

  it('422 con un campo de tipo equivocado', async () => {
    const { t, ana } = await twoUsers();
    await expect422(t, ana, taskChange({ ...TASK, title: 42 }));
    await expect422(t, ana, taskChange({ ...TASK, durationMinutes: '60' }));
  });

  it('una tarea de título vacío entre cambios válidos da 200 y solo esa rejected', async () => {
    const { t, ana } = await twoUsers();
    const changes = [
      taskChange(TASK),
      taskChange({ ...TASK, title: '' }),
      taskChange({ ...TASK, title: 'Otra', scheduledDate: '2026-12-01' }),
    ];
    const res = await push(t, ana, changes);
    expect(res.status).toBe(200);
    const { results } = (await res.json()) as { results: { status: string; error?: { code: string } }[] };
    expect(results.map((r) => r.status)).toEqual(['applied', 'rejected', 'applied']);
    expect(results[1]!.error!.code).toBe('validation_error');
    expect(await sql`SELECT 1 FROM tasks`).toHaveLength(2);
  });
});

describe('privacidad de tareas (principio II)', () => {
  it('el cuerpo JSON de pull y push no contiene tareas, excepciones ni completados de otro usuario', async () => {
    const { t, ana, ben } = await twoUsers();
    const taskId = uuidv7();
    const secretTask = {
      ...TASK,
      title: 'Secreto-oncologo',
      notes: 'Notas-privadas-Ana',
      startTime: '09:00',
      recurrenceType: 'DAILY',
      recurrenceStartDate: '2026-12-01',
    };
    const exc = {
      changeId: uuidv7(),
      entity: 'taskException',
      op: 'upsert',
      id: exceptionId(taskId, '2026-12-02'),
      baseVersion: null,
      taskException: {
        taskId,
        occurrenceDate: '2026-12-02',
        kind: 'MOVE',
        newDate: '2026-12-09',
        newStartTime: null,
        newDurationMinutes: null,
      },
    };
    const comp = {
      changeId: uuidv7(),
      entity: 'taskCompletion',
      op: 'upsert',
      id: completionId(taskId, '2026-12-01'),
      baseVersion: null,
      taskCompletion: { taskId, occurrenceDate: '2026-12-01', completedAt: '2026-11-27T10:00:00.000Z' },
    };
    const res = await push(t, ana, [taskChange(secretTask, { id: taskId }), exc, comp]);
    expect(((await res.json()) as any).results.map((r: any) => r.status)).toEqual(['applied', 'applied', 'applied']);

    const leaks = ['Secreto-oncologo', 'Notas-privadas-Ana', taskId, '2026-12-09', exc.id, comp.id];
    const benPull = JSON.stringify(await (await pull(t, ben)).json());
    for (const leak of leaks) expect(benPull).not.toContain(leak);
    expect(JSON.parse(benPull)).toMatchObject({ tasks: [], taskExceptions: [], taskCompletions: [], taskGroups: [] });

    // Ben intenta escribir una excepción y un completado sobre la tarea de Ana: task_gone sin datos.
    const benPush = JSON.stringify(
      await (await push(t, ben, [{ ...exc, changeId: uuidv7() }, { ...comp, changeId: uuidv7() }])).json(),
    );
    expect(benPush).toContain('task_gone');
    for (const leak of ['Secreto-oncologo', 'Notas-privadas-Ana', taskId, '2026-12-09']) {
      expect(benPush).not.toContain(leak);
    }
    expect(await sql`SELECT 1 FROM task_exceptions WHERE user_id = ${ben.userId}`).toHaveLength(0);
    expect(await sql`SELECT 1 FROM task_completions WHERE user_id = ${ben.userId}`).toHaveLength(0);
  });

  it('el log de la petición no contiene títulos ni notas de tareas', async () => {
    const { t, ana } = await twoUsers();
    await push(t, ana, [taskChange({ ...TASK, title: 'Titulo-muy-privado', notes: 'Nota-muy-privada' })]);
    await pull(t, ana);
    const log = t.logs.join('\n');
    expect(log).toContain('/api/v1/sync/push');
    expect(log).not.toContain('Titulo-muy-privado');
    expect(log).not.toContain('Nota-muy-privada');
  });
});

describe('GET /sync/pull', () => {
  it('sin parámetros: since=0 y limit=500 (501 filas dan 500 y hasMore)', async () => {
    const { t, ana } = await twoUsers();
    await sql`INSERT INTO task_groups (id, user_id, name, color_hex, sort_order)
              SELECT gen_random_uuid(), ${ana.userId}, 'g' || n, '#22C55E', n FROM generate_series(1, 501) n`;
    const res = await pull(t, ana);
    expect(res.status).toBe(200);
    const body = (await res.json()) as { cursor: number; hasMore: boolean; taskGroups: unknown[] };
    expect(body.taskGroups).toHaveLength(500);
    expect(body.hasMore).toBe(true);
    expect(body.cursor).toBeGreaterThan(0);
    const rest = (await (await pull(t, ana, `?since=${body.cursor}`)).json()) as typeof body;
    expect(rest.taskGroups).toHaveLength(1);
    expect(rest.hasMore).toBe(false);
  });

  it('since vacío cuenta como 0 y limit se respeta', async () => {
    const { t, ana } = await twoUsers();
    await push(t, ana, [upsert(GYM), upsert({ ...GYM, name: 'Casa' })]);
    const res = await pull(t, ana, '?since=&limit=1');
    expect(res.status).toBe(200);
    const body = (await res.json()) as { taskGroups: unknown[]; hasMore: boolean };
    expect(body.taskGroups).toHaveLength(1);
    expect(body.hasMore).toBe(true);
  });

  it.each(['?since=-1', '?since=abc', '?since=1.5', '?since=9007199254740993', '?limit=0', '?limit=1001', '?limit=abc'])(
    '422 validation_error con %s',
    async (query) => {
      const { t, ana } = await twoUsers();
      const res = await pull(t, ana, query);
      expect(res.status).toBe(422);
      expect(((await res.json()) as { error: { code: string } }).error.code).toBe('validation_error');
    },
  );

  it('200 con la forma de PullResponse', async () => {
    const { t, ana } = await twoUsers();
    const change = upsert(GYM);
    await push(t, ana, [change]);
    const res = await pull(t, ana);
    expect(await res.json()).toEqual({
      cursor: expect.any(Number),
      hasMore: false,
      taskGroups: [
        expect.objectContaining({ id: change.id, name: 'Gimnasio', colorHex: '#22C55E', version: 1, deletedAt: null }),
      ],
      tasks: [],
      taskExceptions: [],
      taskCompletions: [],
    });
  });

  it('410 resync_required con el cuerpo de error común si since supera todo lo emitido', async () => {
    const { t, ana } = await twoUsers();
    const res = await pull(t, ana, '?since=900000000');
    expect(res.status).toBe(410);
    expect(await res.json()).toEqual({ error: { code: 'resync_required', message: expect.any(String) } });
  });

  it('410 también si since es anterior a la marca de purga del usuario', async () => {
    const { t, ana } = await twoUsers();
    await push(t, ana, [upsert(GYM), upsert({ ...GYM, name: 'Casa' })]);
    await sql`INSERT INTO sync_purge_marks (user_id, purged_seq) VALUES (${ana.userId}, 2)`;
    expect((await pull(t, ana, '?since=1')).status).toBe(410);
    expect((await pull(t, ana, '?since=0')).status).toBe(200);
  });
});

describe('privacidad (principio II)', () => {
  it('ni pull ni push devuelven filas de otro usuario ni las tocan', async () => {
    const { t, ana, ben } = await twoUsers();
    const secret = upsert({ name: 'Secreto médico', colorHex: '#ABCDEF', icon: 'lock', sortOrder: 7 });
    expect((await push(t, ana, [secret])).status).toBe(200);
    await push(t, ben, [upsert({ ...GYM, name: 'De Ben' })]);

    const benPull = JSON.stringify(await (await pull(t, ben)).json());
    expect(benPull).toContain('De Ben');
    for (const leak of ['Secreto', '#ABCDEF', secret.id as string]) expect(benPull).not.toContain(leak);

    // Ben intenta escribir sobre el id de Ana: id_conflict sin datos de ella.
    const res = await push(t, ben, [upsert({ ...GYM, name: 'Robo' }, { id: secret.id })]);
    const body = JSON.stringify(await res.json());
    expect(body).toContain('id_conflict');
    for (const leak of ['Secreto', '#ABCDEF', 'lock']) expect(body).not.toContain(leak);
    const [row] = await sql<{ name: string }[]>`SELECT name FROM task_groups WHERE id = ${secret.id as string}`;
    expect(row!.name).toBe('Secreto médico');
  });

  it('el log de la petición no contiene nombres de grupos', async () => {
    const { t, ana } = await twoUsers();
    await push(t, ana, [upsert({ ...GYM, name: 'Nombre-muy-privado' })]);
    await pull(t, ana);
    const log = t.logs.join('\n');
    expect(log).toContain('/api/v1/sync/push');
    expect(log).not.toContain('Nombre-muy-privado');
  });
});

describe('límites de frecuencia por usuario', () => {
  it('429 con Retry-After en el push 61 de un minuto; otro usuario no se ve afectado', async () => {
    const { t, ana, ben } = await twoUsers();
    for (let i = 0; i < 60; i++) {
      const res = await postJson(t.app, '/sync/push', { changes: [upsert(GYM)] }, bearer(ana.accessToken));
      expect(res.status).toBe(200);
    }
    const res = await push(t, ana, [upsert(GYM)]);
    expect(res.status).toBe(429);
    expect(Number(res.headers.get('retry-after'))).toBeGreaterThan(0);
    expect(((await res.json()) as { error: { code: string } }).error.code).toBe('rate_limited');
    expect((await push(t, ben, [upsert(GYM)])).status).toBe(200);
    // El push no gasta el cupo del pull.
    expect((await pull(t, ana)).status).toBe(200);
  });

  it('429 con Retry-After en el pull 121 de un minuto', async () => {
    const { t, ana } = await twoUsers();
    for (let i = 0; i < 120; i++) expect((await pull(t, ana)).status).toBe(200);
    const res = await pull(t, ana);
    expect(res.status).toBe(429);
    expect(Number(res.headers.get('retry-after'))).toBeGreaterThan(0);
  });
});

describe('isVisibleInWidget en push y pull (spec 006)', () => {
  it('un valor no booleano no da 422 al lote, y el pull lleva el campo de cada grupo', async () => {
    const { t, ana } = await twoUsers();
    const changes = [
      upsert({ ...GYM, isVisibleInWidget: false }),
      upsert({ ...GYM, name: 'Casa', isVisibleInWidget: 'si' }),
      upsert({ ...GYM, name: 'Trabajo' }),
    ];
    const res = await push(t, ana, changes);
    expect(res.status).toBe(200);
    const { results } = (await res.json()) as { results: { status: string }[] };
    expect(results.map((r) => r.status)).toEqual(['applied', 'rejected', 'applied']);

    const page = (await (await pull(t, ana)).json()) as {
      taskGroups: { name: string; isVisibleInWidget: boolean }[];
    };
    expect(page.taskGroups.map((g) => [g.name, g.isVisibleInWidget])).toEqual([
      ['Gimnasio', false],
      ['Trabajo', true],
    ]);
  });
});
