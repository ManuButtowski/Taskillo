// POST /sync/push y GET /sync/pull (T006): sobre, autenticación, límites, 410, privacidad y forma.
import { v7 as uuidv7 } from 'uuid';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { Database } from '../../src/db/client.js';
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
  it('413 payload_too_large con un cuerpo de más de 1 MiB', async () => {
    const { t, ana } = await twoUsers();
    const res = await postJson(
      t.app,
      '/sync/push',
      { changes: [upsert({ ...GYM, name: 'x'.repeat(1_100_000) })] },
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
