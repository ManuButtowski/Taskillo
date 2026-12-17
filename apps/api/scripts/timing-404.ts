// Tiempos del 404 uniforme (spec 008, T027; quickstart G, SC-002). Fuera de la CI:
//   pnpm --filter api timing:404
// Usa SOLO la base de tests (TEST_DATABASE_URL, como los tests y el banco del ranking) y la deja de
// cero. Monta la app real en el proceso con el suelo de tiempo real (50 ms) y sin límites de
// frecuencia, y para cada ruta con destino pide, alternando, el mismo número de veces cada caso que
// debe dar el 404 uniforme: no existe, lo social apagado, me ha bloqueado y (en las rutas de datos de
// un amigo) no es mi amigo. Escribe una línea `TIMING|<ruta>|<caso>|mediana=…|p90=…` por caso y una
// `TIMING|<ruta>|spread|…` con la diferencia relativa máxima entre casos (objetivo: ±10 %).
// Spec 009 (T011, quickstart H.1): también las rutas con `{postId}` (detalle, me gusta, comentarios y
// ocultar) con: no existe, el id del completado, retirada, oculta por mí, no es mi amigo, me ha
// bloqueado, grupo no visible e id mal formado.
import { createHash, randomUUID } from 'node:crypto';
import { SlidingWindowLimiter } from '../src/lib/rate-limit.js';
import { registerAccount } from '../test/support/accounts.js';
import { buildTestApp } from '../test/support/app.js';
import { setupTestDb } from '../test/support/db.js';

const N = Number(process.env.TIMING_N ?? 200);
const ARGON = '$argon2id$v=19$m=19456,t=2,p=1$c2FsdA$aGFzaA';
const NOT_FOUND = '{"error":{"code":"not_found","message":"No encontrado."}}';
const sha256 = (s: string) => createHash('sha256').update(s).digest('hex');

/** Sin límites: el script mide tiempos, no la política de frecuencia. */
class NoLimits extends SlidingWindowLimiter {
  override hit() {
    return { allowed: true } as const;
  }
}

interface Target {
  id: string;
  username: string;
  token: string;
}

const db = await setupTestDb();
const sql = db.client;
try {
  const t = buildTestApp({ db, limiter: new NoLimits() });
  const viewer = await registerAccount(t, 'cronometro@example.com', { username: 'cronometro' });
  await sql`UPDATE users SET social_enabled = TRUE WHERE id = ${viewer.userId}`;
  const auth = { authorization: `Bearer ${viewer.accessToken}` };

  let n = 0;
  async function target(social: boolean, opts: { blocksViewer?: boolean; friend?: boolean } = {}): Promise<Target> {
    const id = randomUUID();
    const username = `crono_${++n}`;
    await sql`INSERT INTO users (id, email, password_hash, username, display_name, social_enabled, share_schedule)
              VALUES (${id}, ${`${username}@example.com`}, ${ARGON}, ${username}, ${username}, ${social}, TRUE)`;
    const token = randomUUID() + randomUUID();
    await sql`INSERT INTO friend_invites (id, inviter_id, token_hash, expires_at)
              VALUES (${randomUUID()}, ${id}, ${sha256(token)}, now() + interval '7 days')`;
    if (opts.blocksViewer) await sql`INSERT INTO user_blocks (blocker_id, blocked_id) VALUES (${id}, ${viewer.userId})`;
    if (opts.friend) {
      await sql`INSERT INTO friendships (id, requester_id, addressee_id, status, accepted_at)
                VALUES (${randomUUID()}, ${viewer.userId}, ${id}, 'accepted', now())`;
    }
    return { id, username, token };
  }
  const ghost: Target = { id: randomUUID(), username: 'crono_no_existe', token: randomUUID() + randomUUID() };
  // Los que pueden quedar amigos para que "apagado" y "bloqueado" se midan también con amistad.
  const cases: Record<string, Target> = {
    no_existe: ghost,
    apagado: await target(false, { friend: true }),
    bloqueado: await target(true, { blocksViewer: true, friend: true }),
    no_amigo: await target(true),
  };

  const today = new Date().toISOString().slice(0, 10);
  const json = (body: unknown) => ({ method: 'POST', headers: { ...auth, 'content-type': 'application/json' }, body: JSON.stringify(body) });
  const userRoutes: { name: string; cases: string[]; send: (x: Target) => Response | Promise<Response> }[] = [
    { name: 'POST /social/lookup', cases: ['no_existe', 'apagado', 'bloqueado'], send: (x) => t.app.request('/api/v1/social/lookup', json({ username: x.username })) },
    { name: 'POST /invites/preview', cases: ['no_existe', 'apagado', 'bloqueado'], send: (x) => t.app.request('/api/v1/invites/preview', json({ token: x.token })) },
    { name: 'GET /friends/{id}/schedule', cases: ['no_existe', 'apagado', 'bloqueado', 'no_amigo'], send: (x) => t.app.request(`/api/v1/friends/${x.id}/schedule?date=${today}`, { headers: auth }) },
    { name: 'GET /friends/{id}/cups', cases: ['no_existe', 'apagado', 'bloqueado', 'no_amigo'], send: (x) => t.app.request(`/api/v1/friends/${x.id}/cups?period=week&date=${today}`, { headers: auth }) },
  ];
  const routes: { name: string; cases: string[]; send: (c: string) => Response | Promise<Response> }[] = userRoutes.map((r) => ({
    ...r,
    send: (c: string) => r.send(cases[c]!),
  }));

  // Publicaciones de un amigo (el autor de "bloqueado" me bloquea; el de "no_amigo" no es mi amigo).
  async function post(author: Target, opts: { groupVisible?: boolean; retired?: boolean } = {}) {
    const groupId = randomUUID();
    await sql`INSERT INTO task_groups (id, user_id, name, is_visible_to_friends) VALUES (${groupId}, ${author.id}, 'Grupo', ${opts.groupVisible ?? true})`;
    const taskId = randomUUID();
    await sql`INSERT INTO tasks (id, user_id, group_id, title) VALUES (${taskId}, ${author.id}, ${groupId}, 'Tarea')`;
    const completionId = randomUUID();
    const postId = randomUUID();
    const day = new Date(Date.UTC(2021, 0, 1) + ++n * 86_400_000).toISOString().slice(0, 10);
    await sql`INSERT INTO task_completions (id, task_id, user_id, occurrence_date, completed_at, cup_date, received_on, published_at, post_id)
              VALUES (${completionId}, ${taskId}, ${author.id}, ${day}, now(), ${day}, ${day},
                      ${opts.retired ? null : sql`date_trunc('milliseconds', now())`}, ${opts.retired ? null : postId})`;
    return { postId, completionId };
  }
  const friend = await target(true, { friend: true });
  const hidden = await post(friend);
  await sql`INSERT INTO hidden_posts (user_id, post_id) VALUES (${viewer.userId}, ${hidden.postId})`;
  const postCases: Record<string, string> = {
    no_existe: randomUUID(),
    id_completado: (await post(friend)).completionId,
    retirada: (await post(friend, { retired: true })).postId,
    oculta: hidden.postId,
    no_amigo: (await post(cases.no_amigo!)).postId,
    bloqueado: (await post(cases.bloqueado!)).postId,
    grupo_oculto: (await post(friend, { groupVisible: false })).postId,
    mal_formado: 'no-es-un-uuid',
  };
  const postNames = Object.keys(postCases);
  const method = (m: string, body?: unknown) => ({
    method: m,
    headers: body === undefined ? auth : { ...auth, 'content-type': 'application/json' },
    ...(body === undefined ? {} : { body: JSON.stringify(body) }),
  });
  for (const [name, path, init] of [
    ['GET /posts/{id}', '', () => ({ headers: auth })],
    ['PUT /posts/{id}/like', '/like', () => method('PUT')],
    ['GET /posts/{id}/comments', '/comments', () => ({ headers: auth })],
    ['POST /posts/{id}/comments', '/comments', () => method('POST', { commentId: randomUUID(), body: 'Hola' })],
    ['DELETE /posts/{id}/comments/{c}', `/comments/${randomUUID()}`, () => method('DELETE')],
    ['POST /posts/{id}/hide', '/hide', () => method('POST')],
  ] as const) {
    // Ocultar la que ya oculté es 204 (idempotente): ese caso no entra en ocultar.
    const names = name === 'POST /posts/{id}/hide' ? postNames.filter((c) => c !== 'oculta') : postNames;
    routes.push({ name, cases: names, send: (c) => t.app.request(`/api/v1/posts/${postCases[c]}${path}`, init()) });
  }

  const pct = (xs: number[], p: number) => {
    const s = [...xs].sort((a, b) => a - b);
    return s[Math.min(s.length - 1, Math.floor((p / 100) * s.length))]!;
  };
  let worst = 0;
  for (const r of routes) {
    const times: Record<string, number[]> = Object.fromEntries(r.cases.map((c) => [c, []]));
    for (let i = 0; i < 3; i++) for (const c of r.cases) await (await r.send(c)).text();
    for (let i = 0; i < N; i++) {
      for (const c of i % 2 === 0 ? r.cases : [...r.cases].reverse()) {
        const t0 = performance.now();
        const res = await r.send(c);
        const body = await res.text();
        times[c]!.push(performance.now() - t0);
        if (res.status !== 404 || body !== NOT_FOUND) throw new Error(`${r.name} ${c}: ${res.status} (no es el 404 uniforme)`);
      }
    }
    const medians = r.cases.map((c) => pct(times[c]!, 50));
    const p90s = r.cases.map((c) => pct(times[c]!, 90));
    for (const [i, c] of r.cases.entries()) {
      console.log(`TIMING|${r.name}|${c}|n=${N}|mediana=${medians[i]!.toFixed(1)}ms|p90=${p90s[i]!.toFixed(1)}ms`);
    }
    const spread = (xs: number[]) => (Math.max(...xs) - Math.min(...xs)) / Math.min(...xs);
    const s = Math.max(spread(medians), spread(p90s));
    worst = Math.max(worst, s);
    console.log(`TIMING|${r.name}|spread|mediana=${(spread(medians) * 100).toFixed(1)}%|p90=${(spread(p90s) * 100).toFixed(1)}%`);
  }
  console.log(`TIMING|total|peor=${(worst * 100).toFixed(1)}%|objetivo=10%|${worst <= 0.1 ? 'OK' : 'FUERA'}`);
} finally {
  await sql`DELETE FROM users`;
  await sql.end();
}
