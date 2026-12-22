// Plan de la consulta del timeline (T012; SC-005, research R7). Guardia: con datos suficientes y
// estadísticas al día (`ANALYZE`), la sentencia que ejecuta la ruta (`timelineQuery`) recorre
// `task_completions` solo por el índice parcial `idx_task_completions_published (user_id, published_at
// DESC, post_id DESC) WHERE published_at IS NOT NULL`, sin `Seq Scan`, en la primera página y con
// cursor. Muchos completados sin publicar (la mayoría de la tabla) no deben costar nada. El tiempo real lo
// mide el banco `scripts/bench-timeline.ts` (fuera de la CI).
import { randomUUID } from 'node:crypto';
import { sql } from 'drizzle-orm';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import type { Database } from '../../src/db/client.js';
import { timelineQuery } from '../../src/posts/timeline.js';
import { setupTestDb } from '../support/db.js';

const ARGON = '$argon2id$v=19$m=19456,t=2,p=1$c2FsdA$aGFzaA';
const FRIENDS = 60;
const PUBLISHED = 15;
const UNPUBLISHED = 600;

let db: Database;
let viewer: string;

beforeAll(async () => {
  db = await setupTestDb();
  const s = db.client;
  const insertUser = async (name: string) => {
    const id = randomUUID();
    await s`INSERT INTO users (id, email, password_hash, username, display_name, social_enabled)
            VALUES (${id}, ${`${name}@example.com`}, ${ARGON}, ${name}, ${name}, TRUE)`;
    return id;
  };
  viewer = await insertUser('plan_yo');
  // Amigos con publicaciones y muchos completados sin publicar; y otras cuentas que no son amigas.
  for (let i = 0; i < FRIENDS + 20; i++) {
    const id = await insertUser(`plan_${i}`);
    if (i < FRIENDS) {
      await s`INSERT INTO friendships (id, requester_id, addressee_id, status, accepted_at)
              VALUES (${randomUUID()}, ${i % 2 ? viewer : id}, ${i % 2 ? id : viewer}, 'accepted', now())`;
    }
    const group = randomUUID();
    await s`INSERT INTO task_groups (id, user_id, name, is_visible_to_friends) VALUES (${group}, ${id}, 'Grupo', TRUE)`;
    const task = randomUUID();
    await s`INSERT INTO tasks (id, user_id, group_id, title, recurrence_type, recurrence_start_date)
            VALUES (${task}, ${id}, ${group}, 'Plan', 'DAILY', '2000-01-01')`;
    await s`
      INSERT INTO task_completions (id, task_id, user_id, occurrence_date, completed_at, cup_date, received_on, published_at, post_id)
      SELECT gen_random_uuid(), ${task}, ${id}, DATE '2000-01-01' + g, now() - g * interval '1 hour',
             DATE '2026-12-17', DATE '2026-12-17',
             CASE WHEN g < ${PUBLISHED} THEN date_trunc('milliseconds', now() - g * interval '1 hour' - ${i} * interval '1 second') END,
             CASE WHEN g < ${PUBLISHED} THEN gen_random_uuid() END
      FROM generate_series(0, ${PUBLISHED + UNPUBLISHED - 1}) AS g`;
  }
  await s`ANALYZE`;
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

const nodes = (n: PlanNode): PlanNode[] => [n, ...(n.Plans ?? []).flatMap(nodes)];

/** Índices de `task_completions` (para saber qué nodos de índice son de esa tabla). */
const COMPLETION_INDEXES = [
  'task_completions_pkey',
  'task_completions_task_date_key',
  'task_completions_post_id_key',
  'idx_task_completions_sync',
  'idx_task_completions_purge',
  'idx_task_completions_cup_day',
  'idx_task_completions_published',
  'idx_task_completions_photo',
];

async function expectPublishedIndex(query: ReturnType<typeof sql>) {
  const rows = (await db.db.execute(sql`EXPLAIN (FORMAT JSON) ${query}`)) as unknown as { 'QUERY PLAN': [{ Plan: PlanNode }] }[];
  const all = nodes(rows[0]!['QUERY PLAN'][0].Plan);
  const onCompletions = all.filter((n) => n['Relation Name'] === 'task_completions');
  expect(onCompletions.length).toBeGreaterThan(0);
  expect(onCompletions.map((n) => n['Node Type'])).not.toContain('Seq Scan');
  // Index Scan, Index Only Scan o Bitmap Heap Scan con su Bitmap Index Scan: siempre por este índice.
  const used = all.map((n) => n['Index Name']).filter((x): x is string => x !== undefined && COMPLETION_INDEXES.includes(x));
  expect(used.length).toBeGreaterThan(0);
  expect(new Set(used)).toEqual(new Set(['idx_task_completions_published']));
}

describe('EXPLAIN del timeline', () => {
  it('primera página: idx_task_completions_published y ningún Seq Scan sobre task_completions', async () => {
    await expectPublishedIndex(timelineQuery(viewer, null, 20));
  });

  it('con cursor: el mismo índice', async () => {
    const [mid] = (await db.client`
      SELECT (extract(epoch FROM published_at) * 1000)::bigint::text AS t, post_id
      FROM task_completions WHERE published_at IS NOT NULL ORDER BY published_at DESC OFFSET 300 LIMIT 1`) as unknown as {
      t: string;
      post_id: string;
    }[];
    await expectPublishedIndex(timelineQuery(viewer, { t: Number(mid!.t), postId: mid!.post_id }, 20));
  });
});
