// Migración 0006 de la spec 007 (data-model.md, servidor; research R1, R2 y R7) contra un
// PostgreSQL real: columnas de copas en task_completions, tabla streak_goals, las funciones de
// reparto (cups_recompute_day y cups_recompute_all, contra todos los casos de copas.json) y el
// relleno de los completados anteriores a la migración.
import { randomUUID } from 'node:crypto';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { Database } from '../../src/db/client.js';
import { copas, type CasoCopas } from '../cups/copas.js';
import { applyPendingMigrations, setupTestDb, setupTestDbUpTo, truncateAll } from '../support/db.js';

const ARGON = '$argon2id$v=19$m=19456,t=2,p=1$c2FsdA$aGFzaA';

type Sql = Database['client'];

async function expectViolation(query: Promise<unknown>, constraint: string) {
  await expect(query).rejects.toMatchObject({ constraint_name: constraint });
}

let userCounter = 0;
async function insertUser(sql: Sql, timezone = 'Europe/Madrid') {
  const id = randomUUID();
  const username = `cups_user_${++userCounter}`;
  await sql`INSERT INTO users (id, email, password_hash, username, display_name, timezone)
            VALUES (${id}, ${`${username}@example.com`}, ${ARGON}, ${username}, ${'Nombre'}, ${timezone})`;
  return id;
}

async function insertTask(sql: Sql, userId: string) {
  const id = randomUUID();
  await sql`INSERT INTO tasks (id, user_id, title) VALUES (${id}, ${userId}, 'Tarea')`;
  return id;
}

/** Fecha `YYYY-MM-DD` a `n` días de 2020-01-01: una occurrence_date distinta por fila. */
const occurrence = (n: number) => new Date(Date.UTC(2020, 0, 1) + n * 86_400_000).toISOString().slice(0, 10);

/** Fecha de calendario de un instante en una zona IANA (Intl, independiente de PostgreSQL). */
function dateInZone(instant: string, zone: string): string {
  const parts = new Intl.DateTimeFormat('en-CA', { timeZone: zone, year: 'numeric', month: '2-digit', day: '2-digit' })
    .formatToParts(new Date(instant));
  const v = (t: string) => parts.find((p) => p.type === t)!.value;
  return `${v('year')}-${v('month')}-${v('day')}`;
}

interface CupRow {
  id: string;
  cup_date: string;
  points_awarded: number;
  version: number;
  server_seq: string;
}

const readCups = (sql: Sql, userId: string) =>
  sql<CupRow[]>`SELECT id, to_char(cup_date, 'YYYY-MM-DD') AS cup_date, points_awarded, version, server_seq
                FROM task_completions WHERE user_id = ${userId} ORDER BY id`;

/**
 * Inserta los completados de un caso para un usuario con la zona del caso. `cup_date` se calcula en
 * SQL con `users.timezone`, como hará el push; `points_awarded` empieza en `initial`.
 */
async function loadCase(sql: Sql, caso: CasoCopas, initial: 0 | 1, idFor: (id: string) => string = (id) => id) {
  const userId = await insertUser(sql, caso.zona);
  const taskId = await insertTask(sql, userId);
  for (const [n, c] of caso.completados.entries()) {
    await sql`
      INSERT INTO task_completions (id, task_id, user_id, occurrence_date, completed_at, deleted_at,
                                    cup_date, received_on, points_awarded)
      SELECT ${idFor(c.id)}, ${taskId}, ${userId}, ${occurrence(n)}, ${c.completedAt}::timestamptz,
             ${c.deleted ? sql`now()` : null},
             (${c.completedAt}::timestamptz AT TIME ZONE u.timezone)::date,
             (${c.completedAt}::timestamptz AT TIME ZONE u.timezone)::date, ${initial}
      FROM users u WHERE u.id = ${userId}`;
  }
  return userId;
}

const caseDays = (caso: CasoCopas) => [...new Set(Object.values(caso.esperado).map((e) => e.cupDate))];

async function recomputeCase(sql: Sql, userId: string, caso: CasoCopas) {
  for (const day of caseDays(caso)) await sql`SELECT cups_recompute_day(${userId}, ${day}::date, ${caso.tope})`;
}

function expectCase(rows: CupRow[], caso: CasoCopas) {
  const got = Object.fromEntries(rows.map((r) => [r.id, { cupDate: r.cup_date, pointsAwarded: r.points_awarded }]));
  expect(got).toEqual(caso.esperado);
}

describe('migración 0006', () => {
  let db: Database;
  let sql: Sql;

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

  describe('objetos', () => {
    it('task_completions gana points_awarded SMALLINT NOT NULL DEFAULT 0 y cup_date DATE NOT NULL', async () => {
      const cols = await sql<{ column_name: string; data_type: string; is_nullable: string; column_default: string | null }[]>`
        SELECT column_name, data_type, is_nullable, column_default FROM information_schema.columns
        WHERE table_schema = 'public' AND table_name = 'task_completions'
          AND column_name IN ('points_awarded', 'cup_date') ORDER BY column_name`;
      expect(cols).toEqual([
        { column_name: 'cup_date', data_type: 'date', is_nullable: 'NO', column_default: null },
        { column_name: 'points_awarded', data_type: 'smallint', is_nullable: 'NO', column_default: '0' },
      ]);
    });

    it('task_completions_points_chk solo admite 0 y 1', async () => {
      const userId = await insertUser(sql);
      const taskId = await insertTask(sql, userId);
      const insert = (n: number, points: number) => sql`
        INSERT INTO task_completions (id, task_id, user_id, occurrence_date, completed_at, cup_date, received_on, points_awarded)
        VALUES (${randomUUID()}, ${taskId}, ${userId}, ${occurrence(n)}, now(), '2026-12-15', '2026-12-15', ${points})`;
      await expectViolation(insert(1, 2), 'task_completions_points_chk');
      await expectViolation(insert(2, -1), 'task_completions_points_chk');
      await insert(3, 0);
      await insert(4, 1);
    });

    it('crea el índice parcial idx_task_completions_cup_day (user_id, cup_date) de los vivos', async () => {
      const [idx] = await sql<{ indexdef: string }[]>`
        SELECT indexdef FROM pg_indexes WHERE schemaname = 'public' AND indexname = 'idx_task_completions_cup_day'`;
      expect(idx?.indexdef).toMatch(/ON public\.task_completions USING btree \(user_id, cup_date\) WHERE \(deleted_at IS NULL\)$/);
    });

    it('crea streak_goals con su clave primaria, FK en cascada y streak_goals_goal_chk', async () => {
      const cols = await sql<{ column_name: string; data_type: string; is_nullable: string }[]>`
        SELECT column_name, data_type, is_nullable FROM information_schema.columns
        WHERE table_schema = 'public' AND table_name = 'streak_goals' ORDER BY ordinal_position`;
      expect(cols).toEqual([
        { column_name: 'user_id', data_type: 'uuid', is_nullable: 'NO' },
        { column_name: 'effective_from', data_type: 'date', is_nullable: 'NO' },
        { column_name: 'goal', data_type: 'smallint', is_nullable: 'NO' },
        { column_name: 'created_at', data_type: 'timestamp with time zone', is_nullable: 'NO' },
      ]);
      const [pk] = await sql<{ cols: string[] }[]>`
        SELECT (SELECT array_agg(a.attname ORDER BY k.ord) FROM unnest(c.conkey) WITH ORDINALITY k(n, ord)
                  JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = k.n) AS cols
        FROM pg_constraint c WHERE c.conname = 'streak_goals_pkey' AND c.contype = 'p'`;
      expect(pk?.cols).toEqual(['user_id', 'effective_from']);
      const [fk] = await sql<{ confdeltype: string; ref: string }[]>`
        SELECT confdeltype, confrelid::regclass::text AS ref FROM pg_constraint
        WHERE conname = 'streak_goals_user_id_fkey'`;
      expect(fk).toEqual({ confdeltype: 'c', ref: 'users' });
      // Sin columnas de sincronización: no viaja por push/pull.
      const sync = cols.filter((c) => ['server_seq', 'version', 'deleted_at'].includes(c.column_name));
      expect(sync).toEqual([]);

      const userId = await insertUser(sql);
      const insert = (day: string, goal: number) =>
        sql`INSERT INTO streak_goals (user_id, effective_from, goal) VALUES (${userId}, ${day}, ${goal})`;
      await expectViolation(insert('2026-12-16', 0), 'streak_goals_goal_chk');
      await expectViolation(insert('2026-12-16', 1001), 'streak_goals_goal_chk');
      await insert('2026-12-16', 1);
      await insert('2026-12-17', 1000);
      await expectViolation(insert('2026-12-16', 3), 'streak_goals_pkey');
      await sql`DELETE FROM users WHERE id = ${userId}`;
      expect(await sql`SELECT 1 FROM streak_goals`).toHaveLength(0);
    });

    it('crea las funciones cups_recompute_day(uuid, date, integer) y cups_recompute_all(integer)', async () => {
      const fns = await sql<{ sig: string }[]>`
        SELECT p.oid::regprocedure::text AS sig FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'public' AND p.proname LIKE 'cups_recompute_%' ORDER BY 1`;
      expect(fns.map((f) => f.sig)).toEqual([
        'cups_recompute_all(integer)',
        'cups_recompute_day(uuid,date,integer)',
      ]);
    });

    it('cups_recompute_day rechaza un tope menor que 1', async () => {
      await expect(sql`SELECT cups_recompute_day(${randomUUID()}, '2026-12-15', 0)`).rejects.toThrow();
      await expect(sql`SELECT cups_recompute_all(0)`).rejects.toThrow();
    });
  });

  describe.each(copas.casos.map((c) => [c.nombre, c] as const))('cups_recompute_day: %s', (_nombre, caso) => {
    it('reparte como dice copas.json partiendo de copas a 0 y a 1', async () => {
      for (const initial of [0, 1] as const) {
        await truncateAll(sql);
        const userId = await loadCase(sql, caso, initial);
        await recomputeCase(sql, userId, caso);
        expectCase(await readCups(sql, userId), caso);
      }
    });

    it('es idempotente: otra pasada (y cups_recompute_all) no cambia version ni server_seq', async () => {
      const userId = await loadCase(sql, caso, 0);
      await recomputeCase(sql, userId, caso);
      const before = await readCups(sql, userId);
      await recomputeCase(sql, userId, caso);
      await sql`SELECT cups_recompute_all(${caso.tope})`;
      expect(await readCups(sql, userId)).toEqual(before);
    });
  });

  it('solo toca las filas del usuario y del día pedidos', async () => {
    const caso = copas.casos.find((c) => c.categoria === 'tope')!;
    const a = await loadCase(sql, caso, 1);
    const b = await loadCase(sql, caso, 1, () => randomUUID());
    const otherDay = caseDays(caso)[0] === '2026-12-01' ? '2026-12-02' : '2026-12-01';
    await sql`SELECT cups_recompute_day(${a}, ${otherDay}::date, ${caso.tope})`;
    expect((await readCups(sql, a)).every((r) => r.points_awarded === 1)).toBe(true);
    await recomputeCase(sql, a, caso);
    expectCase(await readCups(sql, a), caso);
    expect((await readCups(sql, b)).every((r) => r.points_awarded === 1 && r.version === 1)).toBe(true);
  });
});

describe('migración 0006: relleno de los completados anteriores', () => {
  let db: Database;
  let sql: Sql;

  beforeAll(async () => {
    db = await setupTestDbUpTo('0005_widget_push');
    sql = db.client;
  });

  afterAll(async () => {
    await sql?.end();
  });

  it('fija cup_date con la zona del usuario, reparte las copas y nunca pasa de 20 por día', async () => {
    const old = sql;
    // Datos en el esquema de la 0005 (sin cup_date ni points_awarded).
    interface Seed { id: string; userId: string; zone: string; completedAt: string; deleted: boolean }
    const seeds: Seed[] = [];
    const zones = ['Europe/Madrid', 'Asia/Kolkata', 'America/New_York', 'Pacific/Kiritimati'];
    let n = 0;
    for (const zone of zones) {
      const userId = await insertUser(old, zone);
      const taskId = await insertTask(old, userId);
      const add = async (completedAt: string, deleted: boolean) => {
        const id = randomUUID();
        await old`INSERT INTO task_completions (id, task_id, user_id, occurrence_date, completed_at, deleted_at)
                  VALUES (${id}, ${taskId}, ${userId}, ${occurrence(++n)}, ${completedAt}, ${deleted ? old`now()` : null})`;
        seeds.push({ id, userId, zone, completedAt, deleted });
      };
      // 25 vivos y 3 borrados alrededor de la medianoche UTC del 10-12-2026: según la zona caen en
      // uno o dos días locales, y alguno de ellos pasa del tope.
      for (let i = 0; i < 25; i++) await add(new Date(Date.UTC(2026, 11, 10, 20, 0) + i * 12 * 60_000).toISOString(), false);
      for (let i = 0; i < 3; i++) await add(new Date(Date.UTC(2026, 11, 10, 21, 1) + i * 60 * 60_000).toISOString(), true);
      // Unos pocos en otro mes.
      for (let i = 0; i < 4; i++) await add(new Date(Date.UTC(2026, 10, 3, 12, i)).toISOString(), i === 1);
    }

    await applyPendingMigrations();

    const rows = await sql<{ id: string; cup_date: string; points_awarded: number; completed_at: Date; deleted: boolean; user_id: string }[]>`
      SELECT id, user_id, to_char(cup_date, 'YYYY-MM-DD') AS cup_date, points_awarded, completed_at,
             deleted_at IS NOT NULL AS deleted
      FROM task_completions`;
    expect(rows).toHaveLength(seeds.length);
    const byId = new Map(rows.map((r) => [r.id, r]));

    // cup_date en la zona del usuario.
    for (const s of seeds) expect(byId.get(s.id)!.cup_date, `${s.zone} ${s.completedAt}`).toBe(dateInZone(s.completedAt, s.zone));

    // Regla de reparto por (usuario, día): los 20 primeros vivos por (completed_at, id).
    const groups = new Map<string, Seed[]>();
    for (const s of seeds) {
      const key = `${s.userId}|${byId.get(s.id)!.cup_date}`;
      groups.set(key, [...(groups.get(key) ?? []), s]);
    }
    let overCap = 0;
    for (const [key, list] of groups) {
      const live = list.filter((s) => !s.deleted).sort((a, b) =>
        a.completedAt < b.completedAt ? -1 : a.completedAt > b.completedAt ? 1 : a.id < b.id ? -1 : a.id > b.id ? 1 : 0);
      if (live.length > 20) overCap++;
      live.forEach((s, i) => expect(byId.get(s.id)!.points_awarded, `${key} #${i + 1}`).toBe(i < 20 ? 1 : 0));
      for (const s of list.filter((x) => x.deleted)) expect(byId.get(s.id)!.points_awarded, key).toBe(0);
      const total = list.reduce((acc, s) => acc + byId.get(s.id)!.points_awarded, 0);
      expect(total, key).toBeLessThanOrEqual(20);
    }
    expect(overCap).toBeGreaterThan(0); // el relleno ha tenido que dejar alguno sin copa

    // Repetible: otra pasada no cambia nada.
    const before = await sql`SELECT id, version, server_seq, points_awarded FROM task_completions ORDER BY id`;
    await sql`SELECT cups_recompute_all(20)`;
    expect(await sql`SELECT id, version, server_seq, points_awarded FROM task_completions ORDER BY id`).toEqual(before);
  });
});
