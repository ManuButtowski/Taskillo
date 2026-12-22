// Banco del timeline (spec 009, T012; SC-005, research R7). Fuera de la CI:
//   pnpm --filter api bench:timeline
// Usa SOLO la base de tests (TEST_DATABASE_URL, como los tests y el banco del ranking) y la deja de
// cero. Siembra 200 amigos con 1000 publicaciones repartidas (con me gusta y comentarios de amigos) y
// 50 000 completados sin publicar, y mide en el servidor (`readTimeline`, sin HTTP) la primera página y
// las tres siguientes (con el cursor de la anterior): mediana y p95 de 20 tras 3 de calentamiento.
// Escribe una línea `BENCH|timeline|<página>|...` por página. Presupuesto del servidor: 300 ms.
import { randomUUID } from 'node:crypto';
import { decodeCursor, readTimeline } from '../src/posts/timeline.js';
import { setupTestDb } from '../test/support/db.js';

const FRIENDS = 200;
const POSTS = 1000;
const UNPUBLISHED = 50_000;
const PAGES = 4;
const PAGE_SIZE = 20;
const RUNS = 20;
const WARMUP = 3;
const BUDGET_MS = 300;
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
  const friends = ids.slice(1);
  for (const id of friends) {
    await s`INSERT INTO friendships (id, requester_id, addressee_id, status, accepted_at)
            VALUES (${randomUUID()}, ${me}, ${id}, 'accepted', now())`;
  }
  const perFriendPosts = POSTS / FRIENDS;
  const perFriendUnpublished = UNPUBLISHED / FRIENDS;
  for (const [i, id] of friends.entries()) {
    const group = randomUUID();
    await s`INSERT INTO task_groups (id, user_id, name, color_hex, is_visible_to_friends)
            VALUES (${group}, ${id}, 'Deporte', '#22C55E', ${i % 10 !== 0})`;
    const task = randomUUID();
    await s`INSERT INTO tasks (id, user_id, group_id, title, recurrence_type, recurrence_start_date)
            VALUES (${task}, ${id}, ${group}, 'Correr', 'DAILY', '2000-01-01')`;
    // Las primeras `perFriendPosts` publicadas (una cada pocas horas en el último mes), el resto no.
    await s`
      INSERT INTO task_completions (id, task_id, user_id, occurrence_date, completed_at, cup_date, received_on, comment, published_at, post_id)
      SELECT gen_random_uuid(), ${task}, ${id}, DATE '2000-01-01' + g, now() - g * interval '3 hours',
             (now() - g * interval '3 hours')::date, (now() - g * interval '3 hours')::date,
             CASE WHEN g < ${perFriendPosts} THEN 'Hecho' END,
             CASE WHEN g < ${perFriendPosts} THEN date_trunc('milliseconds', now() - g * interval '3 hours' - ${i} * interval '1 minute') END,
             CASE WHEN g < ${perFriendPosts} THEN gen_random_uuid() END
      FROM generate_series(0, ${perFriendPosts + perFriendUnpublished - 1}) AS g`;
  }
  // Cada publicación con 5 me gusta y 3 comentarios de amigos (y algún bloqueo que filtrar).
  await s`
    INSERT INTO post_likes (post_id, user_id)
    SELECT c.post_id, f.id
    FROM task_completions c
    CROSS JOIN LATERAL (SELECT id FROM users WHERE id <> c.user_id ORDER BY md5(id::text || c.post_id::text) LIMIT 5) f
    WHERE c.post_id IS NOT NULL`;
  await s`
    INSERT INTO post_comments (client_id, post_id, user_id, body)
    SELECT gen_random_uuid(), c.post_id, f.id, '¡Bien!'
    FROM task_completions c
    CROSS JOIN LATERAL (SELECT id FROM users WHERE id <> c.user_id ORDER BY md5(c.post_id::text || id::text) LIMIT 3) f
    WHERE c.post_id IS NOT NULL`;
  for (let i = 0; i < 10; i++) {
    await s`INSERT INTO user_blocks (blocker_id, blocked_id) VALUES (${friends[i]!}, ${friends[i + 100]!})`;
  }
  await s`ANALYZE`;
  const [count] = await s<{ all: number; published: number; likes: number; comments: number }[]>`
    SELECT (SELECT count(*)::int FROM task_completions) AS all,
           (SELECT count(*)::int FROM task_completions WHERE published_at IS NOT NULL) AS published,
           (SELECT count(*)::int FROM post_likes) AS likes,
           (SELECT count(*)::int FROM post_comments) AS comments`;
  console.log(
    `BENCH|timeline|seed|friends=${FRIENDS}|completions=${count!.all}|posts=${count!.published}|likes=${count!.likes}|comments=${count!.comments}|ms=${Math.round(performance.now() - started)}`,
  );

  let cursor: string | null = null;
  let worst = 0;
  for (let page = 1; page <= PAGES; page++) {
    const decoded = cursor === null ? null : decodeCursor(cursor);
    const times: number[] = [];
    let items = 0;
    let next: string | null = null;
    for (let i = 0; i < WARMUP + RUNS; i++) {
      const t0 = performance.now();
      const r = await readTimeline(db.db, null, me, decoded, PAGE_SIZE);
      const ms = performance.now() - t0;
      if (!('items' in r)) throw new Error('timeline denegado');
      items = r.items.length;
      next = r.nextCursor;
      if (i >= WARMUP) times.push(ms);
    }
    times.sort((a, b) => a - b);
    const median = (times[RUNS / 2 - 1]! + times[RUNS / 2]!) / 2;
    const p95 = times[Math.ceil(RUNS * 0.95) - 1]!;
    worst = Math.max(worst, median);
    console.log(
      `BENCH|timeline|page${page}|median_ms=${median.toFixed(1)}|p95_ms=${p95.toFixed(1)}|items=${items}|budget_ms=${BUDGET_MS}|${median <= BUDGET_MS ? 'OK' : 'FUERA'}`,
    );
    if (next === null) throw new Error(`la página ${page} no tiene siguiente`);
    cursor = next;
  }
  console.log(`BENCH|timeline|total|peor_mediana_ms=${worst.toFixed(1)}|budget_ms=${BUDGET_MS}|${worst <= BUDGET_MS ? 'OK' : 'FUERA'}`);
} finally {
  await s`TRUNCATE users CASCADE`;
  await s.end();
}
