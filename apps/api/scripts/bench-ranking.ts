// Banco del ranking entre amigos (spec 008, T016; SC-005, research R4). Fuera de la CI:
//   pnpm --filter api bench:ranking
// Usa SOLO la base de tests (TEST_DATABASE_URL, que debe acabar en _test y no ser DATABASE_URL) y la
// deja de cero, como los tests. Siembra 200 amigos y yo con un año a 5 completados diarios hasta hoy
// (rachas de 365 días: obliga a ampliar la ventana de la racha de todos), y mide el ranking semanal,
// mensual y anual en el servidor (`friendRanking`, sin HTTP): mediana y p95 de 20 consultas tras 3 de
// calentamiento. Escribe una línea `BENCH|ranking|<periodo>|...` por periodo. Presupuesto: 500 ms el
// anual (research R4).
import { randomUUID } from 'node:crypto';
import { friendRanking } from '../src/social/ranking.js';
import { setupTestDb } from '../test/support/db.js';

const FRIENDS = 200;
const DAYS = 365;
const PER_DAY = 5;
const RUNS = 20;
const WARMUP = 3;
const BUDGET_MS = { week: 500, month: 500, year: 500 } as const;
const ARGON = '$argon2id$v=19$m=19456,t=2,p=1$c2FsdA$aGFzaA';

const db = await setupTestDb();
const s = db.client;
try {
  const started = performance.now();
  const ids: string[] = [];
  for (let i = 0; i <= FRIENDS; i++) {
    const id = randomUUID();
    ids.push(id);
    const username = i === 0 ? 'bench_yo' : `bench_${String(i).padStart(3, '0')}`;
    await s`INSERT INTO users (id, email, password_hash, username, display_name, social_enabled)
            VALUES (${id}, ${`${username}@example.com`}, ${ARGON}, ${username}, ${username}, TRUE)`;
  }
  const me = ids[0]!;
  for (const id of ids.slice(1)) {
    await s`INSERT INTO friendships (id, requester_id, addressee_id, status, accepted_at)
            VALUES (${randomUUID()}, ${me}, ${id}, 'accepted', now())`;
  }
  for (const id of ids) {
    const task = randomUUID();
    await s`INSERT INTO tasks (id, user_id, title, recurrence_type, recurrence_start_date)
            VALUES (${task}, ${id}, 'Banco', 'DAILY', '2000-01-01')`;
    // Un año hasta hoy (zona por defecto, Europe/Madrid), 5 al día; uno de cada 50 llega tarde.
    await s`
      INSERT INTO task_completions (id, task_id, user_id, occurrence_date, completed_at, points_awarded, cup_date, received_on)
      SELECT gen_random_uuid(), ${task}, ${id}, DATE '2000-01-01' + g, now(), 1,
             (now() AT TIME ZONE 'Europe/Madrid')::date - (g / ${PER_DAY}),
             (now() AT TIME ZONE 'Europe/Madrid')::date - (g / ${PER_DAY}) + CASE WHEN g % 50 = 0 THEN 10 ELSE 0 END
      FROM generate_series(0, ${DAYS * PER_DAY - 1}) AS g`;
  }
  await s`ANALYZE`;
  const [count] = await s<{ n: number }[]>`SELECT count(*)::int AS n FROM task_completions`;
  const n = count!.n;
  console.log(`BENCH|ranking|seed|members=${ids.length}|rows=${n}|ms=${Math.round(performance.now() - started)}`);

  for (const period of ['week', 'month', 'year'] as const) {
    const times: number[] = [];
    let entries = 0;
    let streak = 0;
    for (let i = 0; i < WARMUP + RUNS; i++) {
      const t0 = performance.now();
      const r = await friendRanking(db.db, me, period, undefined, 7);
      const ms = performance.now() - t0;
      if (!('ranking' in r)) throw new Error('ranking denegado');
      entries = r.ranking.entries.length;
      streak = r.ranking.entries[0]!.currentStreak;
      if (i >= WARMUP) times.push(ms);
    }
    times.sort((a, b) => a - b);
    const median = (times[RUNS / 2 - 1]! + times[RUNS / 2]!) / 2;
    const p95 = times[Math.ceil(RUNS * 0.95) - 1]!;
    const ok = median <= BUDGET_MS[period];
    console.log(
      `BENCH|ranking|${period}|median_ms=${median.toFixed(1)}|p95_ms=${p95.toFixed(1)}|entries=${entries}|streak=${streak}|budget_ms=${BUDGET_MS[period]}|${ok ? 'OK' : 'FUERA'}`,
    );
  }
} finally {
  await s`TRUNCATE users CASCADE`;
  await s.end();
}
