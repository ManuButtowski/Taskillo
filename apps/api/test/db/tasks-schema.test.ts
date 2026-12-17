// Esquema de tareas de la spec 003 (data-model.md, "Migración 0003" y "Migración 0004") contra un
// PostgreSQL real: restricciones, índices, FK compuestas, la FK SET NULL (group_id) y los
// disparadores sync_touch() de las tres tablas nuevas.
import { randomUUID } from 'node:crypto';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { Database } from '../../src/db/client.js';
import { setupTestDb, truncateAll } from '../support/db.js';

const ARGON = '$argon2id$v=19$m=19456,t=2,p=1$c2FsdA$aGFzaA';
const NEW_TABLES = ['tasks', 'task_exceptions', 'task_completions'];

let db: Database;
let sql: Database['client'];

async function expectViolation(query: Promise<unknown>, constraint: string) {
  await expect(query).rejects.toMatchObject({ constraint_name: constraint });
}

let userCounter = 0;
async function insertUser() {
  const id = randomUUID();
  const username = `task_user_${++userCounter}`;
  await sql`INSERT INTO users (id, email, password_hash, username, display_name)
            VALUES (${id}, ${`${username}@example.com`}, ${ARGON}, ${username}, ${'Nombre'})`;
  return id;
}

async function insertGroup(userId: string) {
  const id = randomUUID();
  await sql`INSERT INTO task_groups (id, user_id, name) VALUES (${id}, ${userId}, 'Casa')`;
  return id;
}

interface TaskRow {
  id: string;
  user_id: string;
  group_id: string | null;
  version: number;
  server_seq: string; // bigint como texto
  deleted_at: string | null;
}

type Fields = Record<string, string | number | null>;

/** Tarea "Sin fecha" válida (solo título) más los campos dados. Los arrays van como literal '{1,4}'. */
function insertTask(userId: string, fields: Fields = {}) {
  const row = { id: randomUUID(), user_id: userId, title: 'Comprar pan', ...fields };
  return sql<TaskRow[]>`INSERT INTO tasks ${sql(row)} RETURNING *`;
}

const WEEKLY: Fields = {
  recurrence_type: 'WEEKLY',
  recurrence_days: '{1,4}',
  recurrence_start_date: '2027-01-04',
};

async function insertWeeklyTask(userId: string) {
  const [task] = await insertTask(userId, WEEKLY);
  return task!;
}

function insertException(taskId: string, userId: string, fields: Fields = {}) {
  const row = {
    id: randomUUID(),
    task_id: taskId,
    user_id: userId,
    occurrence_date: '2027-01-04',
    kind: 'SKIP',
    ...fields,
  };
  return sql`INSERT INTO task_exceptions ${sql(row)} RETURNING *`;
}

function insertCompletion(taskId: string, userId: string, fields: Fields = {}) {
  const row = {
    id: randomUUID(),
    task_id: taskId,
    user_id: userId,
    occurrence_date: '2027-01-04',
    completed_at: '2027-01-04T10:00:00Z',
    cup_date: '2027-01-04', // spec 007: NOT NULL
    received_on: '2027-01-04', // spec 008: NOT NULL
    ...fields,
  };
  return sql`INSERT INTO task_completions ${sql(row)} RETURNING *`;
}

beforeAll(async () => {
  db = await setupTestDb();
  sql = db.client;
});

beforeEach(async () => {
  await truncateAll(sql);
});

afterAll(async () => {
  await sql?.end();
});

describe('migraciones 0003 y 0004: objetos', () => {
  it('crea las tablas tasks, task_exceptions y task_completions', async () => {
    const tables = await sql`SELECT table_name FROM information_schema.tables
                             WHERE table_schema = 'public' AND table_name IN ${sql(NEW_TABLES)}
                             ORDER BY table_name`;
    expect(tables.map((t) => t.table_name)).toEqual(['task_completions', 'task_exceptions', 'tasks']);
  });

  it('fija los nombres de restricciones del modelo', async () => {
    const rows = await sql`SELECT conname FROM pg_constraint c
                           JOIN pg_namespace n ON n.oid = c.connamespace
                           WHERE n.nspname = 'public'`;
    expect(rows.map((r) => r.conname)).toEqual(
      expect.arrayContaining([
        'task_groups_id_user_id_key',
        'tasks_pkey',
        'tasks_user_id_fkey',
        'tasks_group_fkey',
        'tasks_id_user_id_key',
        'tasks_title_chk',
        'tasks_notes_chk',
        'tasks_start_time_chk',
        'tasks_alarm_time_chk',
        'tasks_duration_chk',
        'tasks_alarm_offset_chk',
        'tasks_alarm_one_chk',
        'tasks_when_chk',
        'tasks_recurrence_chk',
        'tasks_recurrence_type_chk',
        'tasks_recurrence_days_chk',
        'tasks_version_chk',
        'task_exceptions_pkey',
        'task_exceptions_user_id_fkey',
        'task_exceptions_task_fkey',
        'task_exceptions_task_date_key',
        'task_exceptions_kind_chk',
        'task_exceptions_time_chk',
        'task_exceptions_duration_chk',
        'task_exceptions_version_chk',
        'task_completions_pkey',
        'task_completions_user_id_fkey',
        'task_completions_task_fkey',
        'task_completions_task_date_key',
        'task_completions_version_chk',
      ]),
    );
  });

  it('fija los índices del modelo, con los parciales de purga y de grupo', async () => {
    const indexes = await sql`SELECT indexname, indexdef FROM pg_indexes WHERE schemaname = 'public'`;
    const byName = Object.fromEntries(indexes.map((i) => [i.indexname, i.indexdef as string]));
    for (const table of NEW_TABLES) {
      const prefix = `idx_${table}`;
      expect(byName[`${prefix}_sync`], table).toMatch(/\(user_id, server_seq\)$/);
      expect(byName[`${prefix}_purge`], table).toMatch(/\(deleted_at\) WHERE \(deleted_at IS NOT NULL\)$/);
    }
    expect(byName.idx_tasks_group).toMatch(
      /\(group_id\) WHERE \(\(group_id IS NOT NULL\) AND \(deleted_at IS NULL\)\)$/,
    );
  });

  it('tasks_group_fkey es (group_id, user_id) → task_groups(id, user_id) con SET NULL solo de group_id', async () => {
    const [fk] = await sql<{ confdeltype: string; cols: string[]; refcols: string[]; setcols: string[]; ref: string }[]>`
      SELECT c.confdeltype,
             (SELECT array_agg(a.attname ORDER BY k.ord) FROM unnest(c.conkey) WITH ORDINALITY k(n, ord)
                JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = k.n) AS cols,
             (SELECT array_agg(a.attname ORDER BY k.ord) FROM unnest(c.confkey) WITH ORDINALITY k(n, ord)
                JOIN pg_attribute a ON a.attrelid = c.confrelid AND a.attnum = k.n) AS refcols,
             (SELECT array_agg(a.attname) FROM unnest(c.confdelsetcols) k(n)
                JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = k.n) AS setcols,
             c.confrelid::regclass::text AS ref
      FROM pg_constraint c WHERE c.conname = 'tasks_group_fkey'`;
    expect(fk).toBeDefined();
    expect(fk!.confdeltype).toBe('n');
    expect(fk!.cols).toEqual(['group_id', 'user_id']);
    expect(fk!.ref).toBe('task_groups');
    expect(fk!.refcols).toEqual(['id', 'user_id']);
    expect(fk!.setcols).toEqual(['group_id']);
  });

  it('las FK de excepciones y completados son compuestas hacia tasks(id, user_id) con CASCADE', async () => {
    const rows = await sql<{ conname: string; confdeltype: string; ref: string }[]>`
      SELECT conname, confdeltype, confrelid::regclass::text AS ref FROM pg_constraint
      WHERE conname IN ('task_exceptions_task_fkey', 'task_completions_task_fkey') ORDER BY conname`;
    expect(rows).toHaveLength(2);
    for (const r of rows) {
      expect(r.confdeltype, r.conname).toBe('c');
      expect(r.ref, r.conname).toBe('tasks');
    }
  });

  it('tipos de columna: date, time, smallint[] y timestamptz', async () => {
    const cols = await sql<{ col: string; data_type: string; udt_name: string }[]>`
      SELECT table_name || '.' || column_name AS col, data_type, udt_name FROM information_schema.columns
      WHERE table_schema = 'public' AND table_name IN ${sql(NEW_TABLES)}`;
    const byName = Object.fromEntries(cols.map((c) => [c.col, c]));
    for (const c of ['tasks.scheduled_date', 'tasks.recurrence_start_date', 'tasks.recurrence_end_date',
      'task_exceptions.occurrence_date', 'task_exceptions.new_date', 'task_completions.occurrence_date']) {
      expect(byName[c]?.data_type, c).toBe('date');
    }
    for (const c of ['tasks.start_time', 'tasks.alarm_time', 'task_exceptions.new_start_time']) {
      expect(byName[c]?.data_type, c).toBe('time without time zone');
    }
    expect(byName['tasks.recurrence_days']?.udt_name).toBe('_int2');
    for (const c of cols.filter((x) => x.data_type.startsWith('timestamp'))) {
      expect(c.data_type, c.col).toBe('timestamp with time zone');
    }
    expect(byName['task_completions.completed_at']?.data_type).toBe('timestamp with time zone');
  });

  it('los id no tienen DEFAULT y server_seq sale de sync_seq', async () => {
    const cols = await sql`SELECT table_name, column_name, column_default FROM information_schema.columns
                           WHERE table_schema = 'public' AND table_name IN ${sql(NEW_TABLES)}
                             AND column_name IN ('id', 'server_seq')`;
    for (const c of cols) {
      if (c.column_name === 'id') expect(c.column_default, c.table_name).toBeNull();
      else expect(c.column_default, c.table_name).toMatch(/nextval\('sync_seq'/);
    }
    expect(cols).toHaveLength(6);
  });

  // points_awarded llega con la spec 007 (migración 0006; test/db/gamification-schema.test.ts) y las
  // columnas de FR-014 de la red social, con la spec 009 (migración 0008; test/db/timeline-schema.test.ts):
  // solo en task_completions, y sin los índices de §5.2 que el timeline no usa.
  it('las columnas de FR-014 de la red social (Fase 4) solo están en task_completions', async () => {
    const cols = await sql`SELECT table_name || '.' || column_name AS col FROM information_schema.columns
                           WHERE table_schema = 'public'
                             AND column_name IN ('comment', 'photo_key', 'published_at')
                           ORDER BY 1`;
    expect(cols.map((c) => c.col)).toEqual([
      'task_completions.comment',
      'task_completions.photo_key',
      'task_completions.published_at',
    ]);
    const idx = await sql`SELECT indexname FROM pg_indexes WHERE schemaname = 'public'
                          AND indexname IN ('idx_completions_published', 'idx_completions_user_date')`;
    expect(idx).toEqual([]);
  });

  it('las tres tablas nuevas tienen su disparador trg_<tabla>_sync', async () => {
    const rows = await sql<{ tgname: string }[]>`
      SELECT tg.tgname FROM pg_trigger tg JOIN pg_proc p ON p.oid = tg.tgfoid
      WHERE NOT tg.tgisinternal AND p.proname = 'sync_touch'`;
    expect(rows.map((r) => r.tgname)).toEqual(
      expect.arrayContaining(['trg_tasks_sync', 'trg_task_exceptions_sync', 'trg_task_completions_sync']),
    );
  });
});

describe('tasks: combinaciones válidas', () => {
  it('admite una "Sin fecha" con solo el título y aplica version 1 del disparador', async () => {
    const userId = await insertUser();
    const [row] = await insertTask(userId, { version: 99 });
    expect(row?.version).toBe(1);
    expect(row?.group_id).toBeNull();
  });

  it('admite tareas completas puntuales y recurrentes en sus límites', async () => {
    const userId = await insertUser();
    const groupId = await insertGroup(userId);
    await insertTask(userId, {
      group_id: groupId,
      title: 'ñ'.repeat(200),
      notes: 'n'.repeat(2000),
      scheduled_date: '2027-03-28',
      start_time: '23:00',
      duration_minutes: 1440,
      alarm_offset_minutes: 1440,
    });
    await insertTask(userId, { scheduled_date: '2027-03-28', start_time: '09:00', alarm_offset_minutes: 0, duration_minutes: 1 });
    await insertTask(userId, { scheduled_date: '2027-03-28', alarm_time: '08:00' });
    await insertTask(userId, { scheduled_date: '2027-03-28' });
    await insertTask(userId, { recurrence_type: 'DAILY', recurrence_start_date: '2027-01-01', alarm_time: '07:30' });
    await insertTask(userId, {
      recurrence_type: 'WEEKLY',
      recurrence_days: '{1,2,3,4,5,6,7}',
      recurrence_start_date: '2027-01-01',
      recurrence_end_date: '2027-01-01',
      start_time: '18:00',
    });
    await insertTask(userId, { recurrence_type: 'MONTHLY', recurrence_days: '{31}', recurrence_start_date: '2027-01-31' });
    const [count] = await sql<{ n: number }[]>`SELECT count(*)::int AS n FROM tasks`;
    expect(count?.n).toBe(7);
  });
});

describe('tasks: restricciones', () => {
  const D = { scheduled_date: '2027-03-28' };

  it('título vacío, con espacios al borde o de 201', async () => {
    const userId = await insertUser();
    await expectViolation(insertTask(userId, { title: '' }), 'tasks_title_chk');
    await expectViolation(insertTask(userId, { title: ' Pan' }), 'tasks_title_chk');
    await expectViolation(insertTask(userId, { title: 'Pan ' }), 'tasks_title_chk');
    // varchar(200) rechaza antes que el CHECK: 22001 = string_data_right_truncation.
    await expect(insertTask(userId, { title: 'a'.repeat(201) })).rejects.toMatchObject({ code: '22001' });
  });

  it('notas vacías o de 2001', async () => {
    const userId = await insertUser();
    await expectViolation(insertTask(userId, { notes: '' }), 'tasks_notes_chk');
    await expectViolation(insertTask(userId, { notes: 'n'.repeat(2001) }), 'tasks_notes_chk');
  });

  it('duración 0, 1441 o sin hora', async () => {
    const userId = await insertUser();
    await expectViolation(insertTask(userId, { ...D, start_time: '09:00', duration_minutes: 0 }), 'tasks_duration_chk');
    await expectViolation(insertTask(userId, { ...D, start_time: '09:00', duration_minutes: 1441 }), 'tasks_duration_chk');
    await expectViolation(insertTask(userId, { ...D, duration_minutes: 30 }), 'tasks_duration_chk');
  });

  it('offset −1, 1441 o sin hora', async () => {
    const userId = await insertUser();
    await expectViolation(insertTask(userId, { ...D, start_time: '09:00', alarm_offset_minutes: -1 }), 'tasks_alarm_offset_chk');
    await expectViolation(insertTask(userId, { ...D, start_time: '09:00', alarm_offset_minutes: 1441 }), 'tasks_alarm_offset_chk');
    await expectViolation(insertTask(userId, { ...D, alarm_offset_minutes: 10 }), 'tasks_alarm_offset_chk');
  });

  it('offset y hora fija a la vez, u hora fija con start_time', async () => {
    const userId = await insertUser();
    await expectViolation(
      insertTask(userId, { ...D, start_time: '09:00', alarm_offset_minutes: 10, alarm_time: '08:00' }),
      'tasks_alarm_one_chk',
    );
    await expectViolation(insertTask(userId, { ...D, start_time: '09:00', alarm_time: '08:00' }), 'tasks_alarm_one_chk');
  });

  it('hora o alarma en una "Sin fecha"', async () => {
    const userId = await insertUser();
    await expectViolation(insertTask(userId, { start_time: '09:00' }), 'tasks_when_chk');
    await expectViolation(insertTask(userId, { alarm_time: '08:00' }), 'tasks_when_chk');
    await expectViolation(insertTask(userId, { start_time: '09:00', alarm_offset_minutes: 10 }), 'tasks_when_chk');
  });

  it('recurrencia sin inicio, con scheduled_date o con fin antes del inicio', async () => {
    const userId = await insertUser();
    await expectViolation(insertTask(userId, { recurrence_type: 'DAILY' }), 'tasks_recurrence_chk');
    await expectViolation(
      insertTask(userId, { ...D, recurrence_type: 'DAILY', recurrence_start_date: '2027-01-01' }),
      'tasks_recurrence_chk',
    );
    await expectViolation(
      insertTask(userId, {
        recurrence_type: 'DAILY',
        recurrence_start_date: '2027-01-02',
        recurrence_end_date: '2027-01-01',
      }),
      'tasks_recurrence_chk',
    );
    // Campos de recurrencia sin tipo.
    await expectViolation(insertTask(userId, { recurrence_start_date: '2027-01-01' }), 'tasks_recurrence_chk');
  });

  it('días de recurrencia: DAILY con días, WEEKLY con 0 o con 8, MONTHLY con dos o con 32', async () => {
    const userId = await insertUser();
    const R = { recurrence_start_date: '2027-01-01' };
    await expectViolation(insertTask(userId, { ...R, recurrence_type: 'DAILY', recurrence_days: '{1}' }), 'tasks_recurrence_days_chk');
    await expectViolation(insertTask(userId, { ...R, recurrence_type: 'WEEKLY', recurrence_days: '{0}' }), 'tasks_recurrence_days_chk');
    await expectViolation(insertTask(userId, { ...R, recurrence_type: 'WEEKLY', recurrence_days: '{1,8}' }), 'tasks_recurrence_days_chk');
    await expectViolation(insertTask(userId, { ...R, recurrence_type: 'WEEKLY', recurrence_days: '{}' }), 'tasks_recurrence_days_chk');
    await expectViolation(insertTask(userId, { ...R, recurrence_type: 'MONTHLY', recurrence_days: '{1,15}' }), 'tasks_recurrence_days_chk');
    await expectViolation(insertTask(userId, { ...R, recurrence_type: 'MONTHLY', recurrence_days: '{32}' }), 'tasks_recurrence_days_chk');
  });

  // T001b: un CHECK que da NULL acepta la fila; la expresión va en COALESCE(..., false) y exige
  // arrays de una dimensión, con límite inferior 1 y sin elementos NULL.
  it('días de recurrencia: WEEKLY sin días, vacío, con NULL, multidimensional o con otro límite', async () => {
    const userId = await insertUser();
    const R = { recurrence_start_date: '2027-01-01', recurrence_type: 'WEEKLY' };
    for (const days of [null, '{}', '{NULL}', '{1,NULL}', '{{1,2},{3,4}}', '[2:3]={1,2}']) {
      await expectViolation(insertTask(userId, { ...R, recurrence_days: days }), 'tasks_recurrence_days_chk');
    }
  });

  it('días de recurrencia: MONTHLY sin días, vacío, con NULL, multidimensional o con otro límite', async () => {
    const userId = await insertUser();
    const R = { recurrence_start_date: '2027-01-01', recurrence_type: 'MONTHLY' };
    for (const days of [null, '{}', '{NULL}', '{{5}}', '[0:0]={5}']) {
      await expectViolation(insertTask(userId, { ...R, recurrence_days: days }), 'tasks_recurrence_days_chk');
    }
  });

  it('días de recurrencia válidos se aceptan', async () => {
    const userId = await insertUser();
    const R = { recurrence_start_date: '2027-01-01' };
    const valid: Fields[] = [
      { ...R, recurrence_type: 'DAILY', recurrence_days: null },
      { ...R, recurrence_type: 'WEEKLY', recurrence_days: '{1,4}' },
      { ...R, recurrence_type: 'WEEKLY', recurrence_days: '{1,2,3,4,5,6,7}' },
      { ...R, recurrence_type: 'MONTHLY', recurrence_days: '{1}' },
      { ...R, recurrence_type: 'MONTHLY', recurrence_days: '{31}' },
      {},
    ];
    for (const fields of valid) {
      const [task] = await insertTask(userId, fields);
      expect(task).toBeDefined();
    }
  });

  it('tipo de recurrencia desconocido', async () => {
    const userId = await insertUser();
    await expect(
      insertTask(userId, { recurrence_type: 'YEARLY', recurrence_start_date: '2027-01-01' }),
    ).rejects.toMatchObject({ code: '23514' });
    // Con un día válido para MONTHLY tampoco pasa.
    await expect(
      insertTask(userId, { recurrence_type: 'YEARLY', recurrence_days: '{1}', recurrence_start_date: '2027-01-01' }),
    ).rejects.toMatchObject({ code: '23514' });
  });

  it('tipo de recurrencia desconocido: lo para tasks_recurrence_type_chk por sí solo', async () => {
    // PostgreSQL evalúa los CHECK por orden de nombre y tasks_recurrence_days_chk (que también
    // rechaza cualquier tipo desconocido) va antes; se quita dentro de una transacción que se deshace.
    const userId = await insertUser();
    const attempt = sql.begin(async (tx) => {
      await tx`ALTER TABLE tasks DROP CONSTRAINT tasks_recurrence_days_chk`;
      await tx`INSERT INTO tasks ${tx({
        id: randomUUID(),
        user_id: userId,
        title: 'Comprar pan',
        recurrence_type: 'YEARLY',
        recurrence_days: '{1}',
        recurrence_start_date: '2027-01-01',
      })}`;
    });
    await expect(attempt).rejects.toMatchObject({ code: '23514', constraint_name: 'tasks_recurrence_type_chk' });
    const [kept] = await sql`SELECT count(*)::int AS n FROM pg_constraint WHERE conname = 'tasks_recurrence_days_chk'`;
    expect(kept!.n).toBe(1);
  });

  it('horas con segundos distintos de 0', async () => {
    const userId = await insertUser();
    await expectViolation(insertTask(userId, { ...D, start_time: '09:00:30' }), 'tasks_start_time_chk');
    await expectViolation(insertTask(userId, { ...D, alarm_time: '08:00:15' }), 'tasks_alarm_time_chk');
  });
});

describe('task_exceptions: restricciones', () => {
  it('SKIP con new_*, MOVE sin ninguno y tipo desconocido', async () => {
    const userId = await insertUser();
    const task = await insertWeeklyTask(userId);
    await expectViolation(insertException(task.id, userId, { new_date: '2027-01-05' }), 'task_exceptions_kind_chk');
    await expectViolation(insertException(task.id, userId, { new_start_time: '10:00' }), 'task_exceptions_kind_chk');
    await expectViolation(insertException(task.id, userId, { new_duration_minutes: 30 }), 'task_exceptions_kind_chk');
    await expectViolation(insertException(task.id, userId, { kind: 'MOVE' }), 'task_exceptions_kind_chk');
    await expectViolation(insertException(task.id, userId, { kind: 'NOPE' }), 'task_exceptions_kind_chk');
  });

  it('MOVE válido con cualquiera de los tres campos', async () => {
    const userId = await insertUser();
    const task = await insertWeeklyTask(userId);
    await insertException(task.id, userId, { kind: 'MOVE', new_date: '2027-01-05' });
    await insertException(task.id, userId, { kind: 'MOVE', occurrence_date: '2027-01-07', new_start_time: '20:00' });
    await insertException(task.id, userId, { kind: 'MOVE', occurrence_date: '2027-01-11', new_duration_minutes: 1440 });
  });

  it('nueva hora con segundos y duración fuera de 1–1440', async () => {
    const userId = await insertUser();
    const task = await insertWeeklyTask(userId);
    await expectViolation(
      insertException(task.id, userId, { kind: 'MOVE', new_start_time: '10:00:01' }),
      'task_exceptions_time_chk',
    );
    await expectViolation(
      insertException(task.id, userId, { kind: 'MOVE', new_duration_minutes: 0 }),
      'task_exceptions_duration_chk',
    );
    await expectViolation(
      insertException(task.id, userId, { kind: 'MOVE', new_duration_minutes: 1441 }),
      'task_exceptions_duration_chk',
    );
  });
});

describe('unicidad por ocurrencia y FK compuestas', () => {
  it('UNIQUE (task_id, occurrence_date) en excepciones y completados', async () => {
    const userId = await insertUser();
    const task = await insertWeeklyTask(userId);
    await insertException(task.id, userId);
    await expectViolation(insertException(task.id, userId), 'task_exceptions_task_date_key');
    await insertCompletion(task.id, userId);
    await expectViolation(insertCompletion(task.id, userId), 'task_completions_task_date_key');
    // Otra fecha de la misma tarea sí.
    await insertException(task.id, userId, { occurrence_date: '2027-01-07' });
    await insertCompletion(task.id, userId, { occurrence_date: '2027-01-07' });
  });

  it('una excepción o un completado con user_id distinto al de su tarea falla', async () => {
    const userId = await insertUser();
    const otherId = await insertUser();
    const task = await insertWeeklyTask(userId);
    await expectViolation(insertException(task.id, otherId), 'task_exceptions_task_fkey');
    await expectViolation(insertCompletion(task.id, otherId), 'task_completions_task_fkey');
  });

  it('una tarea con el group_id de otro usuario falla; con uno propio, no', async () => {
    const userId = await insertUser();
    const otherId = await insertUser();
    const foreignGroup = await insertGroup(otherId);
    await expectViolation(insertTask(userId, { group_id: foreignGroup }), 'tasks_group_fkey');
    await expectViolation(insertTask(userId, { group_id: randomUUID() }), 'tasks_group_fkey');
    const ownGroup = await insertGroup(userId);
    const [row] = await insertTask(userId, { group_id: ownGroup });
    expect(row?.group_id).toBe(ownGroup);
  });
});

describe('purga (DELETE físico)', () => {
  it('purgar un grupo pone group_id a NULL en sus tareas y les sube version y server_seq', async () => {
    const userId = await insertUser();
    const groupId = await insertGroup(userId);
    const otherGroup = await insertGroup(userId);
    const [live] = await insertTask(userId, { group_id: groupId });
    const [deleted] = await insertTask(userId, { group_id: groupId, deleted_at: '2027-01-01T00:00:00Z' });
    const [untouched] = await insertTask(userId, { group_id: otherGroup });

    await sql`DELETE FROM task_groups WHERE id = ${groupId}`;

    const rows = await sql<TaskRow[]>`SELECT * FROM tasks`;
    const byId = Object.fromEntries(rows.map((r) => [r.id, r]));
    for (const before of [live!, deleted!]) {
      const after = byId[before.id]!;
      expect(after.group_id).toBeNull();
      expect(after.user_id).toBe(userId);
      expect(after.version).toBe(before.version + 1);
      expect(BigInt(after.server_seq)).toBeGreaterThan(BigInt(before.server_seq));
    }
    expect(byId[deleted!.id]!.deleted_at).not.toBeNull();
    expect(byId[untouched!.id]!.group_id).toBe(otherGroup);
    expect(byId[untouched!.id]!.version).toBe(1);
  });

  it('purgar una tarea borra sus excepciones y completados, y no los de otra', async () => {
    const userId = await insertUser();
    const task = await insertWeeklyTask(userId);
    const other = await insertWeeklyTask(userId);
    for (const t of [task, other]) {
      await insertException(t.id, userId);
      await insertCompletion(t.id, userId, { occurrence_date: '2027-01-07' });
    }
    await sql`DELETE FROM tasks WHERE id = ${task.id}`;
    for (const table of ['task_exceptions', 'task_completions']) {
      const mine = await sql`SELECT 1 FROM ${sql(table)} WHERE task_id = ${task.id}`;
      const theirs = await sql`SELECT 1 FROM ${sql(table)} WHERE task_id = ${other.id}`;
      expect(mine, table).toHaveLength(0);
      expect(theirs, table).toHaveLength(1);
    }
  });

  it('borrar el usuario borra sus tareas, excepciones y completados, y no los de otro', async () => {
    const userId = await insertUser();
    const otherId = await insertUser();
    for (const uid of [userId, otherId]) {
      const t = await insertWeeklyTask(uid);
      await insertException(t.id, uid);
      await insertCompletion(t.id, uid);
    }
    await sql`DELETE FROM users WHERE id = ${userId}`;
    for (const table of NEW_TABLES) {
      const mine = await sql`SELECT 1 FROM ${sql(table)} WHERE user_id = ${userId}`;
      const theirs = await sql`SELECT 1 FROM ${sql(table)} WHERE user_id = ${otherId}`;
      expect(mine, table).toHaveLength(0);
      expect(theirs, table).toHaveLength(1);
    }
  });
});
