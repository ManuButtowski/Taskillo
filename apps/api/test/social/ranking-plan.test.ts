// Plan de la consulta del ranking (T016; SC-005, research R4). Guardia: con datos suficientes y
// estadísticas al día (`ANALYZE`), el total del periodo de cada miembro va por el índice parcial
// `idx_task_completions_cup_day (user_id, cup_date) WHERE deleted_at IS NULL`, sin recorrer
// `task_completions` entera (`Seq Scan`). Lo mismo para los totales diarios de la racha (la mayor
// parte del coste, ventana reciente y resto de la historia). Se explican las mismas sentencias que
// ejecuta el ranking (`periodCupsQuery` y `dailyTotalsQuery`). El tiempo real lo mide el banco `scripts/bench-ranking.ts` (fuera de la CI).
import { randomUUID } from 'node:crypto';
import { sql } from 'drizzle-orm';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import type { Database } from '../../src/db/client.js';
import { dailyTotalsQuery, periodCupsQuery, periodRange, STREAK_WINDOW_DAYS } from '../../src/social/ranking.js';
import { setupTestDb } from '../support/db.js';
import { insertTask, insertUser } from './seed-friend.js';

let db: Database;
const members: string[] = [];

beforeAll(async () => {
  db = await setupTestDb();
  const s = db.client;
  // 40 personas con un año a 5 completados al día (73 000 filas) y algunos desmarcados.
  for (let i = 0; i < 40; i++) {
    const id = await insertUser(s, `plan_${i}`);
    const task = await insertTask(s, id);
    members.push(id);
    await s`
      INSERT INTO task_completions (id, task_id, user_id, occurrence_date, completed_at, points_awarded, cup_date, received_on, deleted_at)
      SELECT gen_random_uuid(), ${task}, ${id}, DATE '2000-01-01' + g, now(), 1,
             DATE '2026-12-31' - (g / 5), DATE '2026-12-31' - (g / 5), CASE WHEN g % 97 = 0 THEN now() END
      FROM generate_series(0, 365 * 5 - 1) AS g`;
  }
  await s`ANALYZE task_completions`;
}, 120_000);
afterAll(async () => {
  await db?.client.end();
});

interface PlanNode {
  'Node Type': string;
  'Relation Name'?: string;
  'Index Name'?: string;
  Plans?: PlanNode[];
}

function nodes(n: PlanNode): PlanNode[] {
  return [n, ...(n.Plans ?? []).flatMap(nodes)];
}

async function expectIndexPlan(query: ReturnType<typeof sql>) {
  const rows = (await db.db.execute(sql`EXPLAIN (FORMAT JSON) ${query}`)) as unknown as { 'QUERY PLAN': [{ Plan: PlanNode }] }[];
  const all = nodes(rows[0]!['QUERY PLAN'][0].Plan);
  const onCompletions = all.filter((n) => n['Relation Name'] === 'task_completions');
  expect(onCompletions.length).toBeGreaterThan(0);
  expect(onCompletions.map((n) => n['Node Type'])).not.toContain('Seq Scan');
  // Index Scan, Index Only Scan o Bitmap Heap Scan con su Bitmap Index Scan: siempre por este índice.
  const indexes = all.map((n) => n['Index Name']).filter((x) => x !== undefined);
  expect(indexes.length).toBeGreaterThan(0);
  expect(new Set(indexes)).toEqual(new Set(['idx_task_completions_cup_day']));
}

describe('EXPLAIN de la racha (totales diarios)', () => {
  for (const part of ['recent', 'older'] as const) {
    it(`${part}: usa idx_task_completions_cup_day y no recorre task_completions`, async () => {
      const ms = [...members.map((id) => ({ id, username: 'x', displayName: 'x', today: '2026-12-31' }))];
      await expectIndexPlan(dailyTotalsQuery(ms, STREAK_WINDOW_DAYS, part));
    });
  }
});

describe('EXPLAIN del total del ranking', () => {
  for (const period of ['week', 'month', 'year'] as const) {
    it(`${period}: usa idx_task_completions_cup_day y no recorre task_completions`, async () => {
      const { from, to } = periodRange(period, '2026-12-16');
      await expectIndexPlan(periodCupsQuery([...members, randomUUID()], from, to, 7));
    });
  }
});
