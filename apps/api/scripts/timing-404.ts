// Tiempos del 404 uniforme (spec 008, T027; quickstart G, SC-002). Fuera de la CI:
//   pnpm --filter api timing:404
// Usa SOLO la base de tests (TEST_DATABASE_URL, como los tests y el banco del ranking) y la deja de
// cero. Monta la app real en el proceso con el suelo de tiempo real (50 ms) y sin límites de
// frecuencia, y para cada ruta con destino pide, alternando, el mismo número de veces cada caso que
// debe dar el 404 uniforme: no existe, lo social apagado, me ha bloqueado y (en las rutas de datos de
// un amigo) no es mi amigo. Escribe una línea `TIMING|<ruta>|<caso>|mediana=…|p90=…` por caso y una
// `TIMING|<ruta>|spread|…` con la diferencia relativa máxima entre casos (objetivo: ±10 %).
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
  const routes: { name: string; cases: string[]; send: (x: Target) => Response | Promise<Response> }[] = [
    { name: 'POST /social/lookup', cases: ['no_existe', 'apagado', 'bloqueado'], send: (x) => t.app.request('/api/v1/social/lookup', json({ username: x.username })) },
    { name: 'POST /invites/preview', cases: ['no_existe', 'apagado', 'bloqueado'], send: (x) => t.app.request('/api/v1/invites/preview', json({ token: x.token })) },
    { name: 'GET /friends/{id}/schedule', cases: ['no_existe', 'apagado', 'bloqueado', 'no_amigo'], send: (x) => t.app.request(`/api/v1/friends/${x.id}/schedule?date=${today}`, { headers: auth }) },
    { name: 'GET /friends/{id}/cups', cases: ['no_existe', 'apagado', 'bloqueado', 'no_amigo'], send: (x) => t.app.request(`/api/v1/friends/${x.id}/cups?period=week&date=${today}`, { headers: auth }) },
  ];

  const pct = (xs: number[], p: number) => {
    const s = [...xs].sort((a, b) => a - b);
    return s[Math.min(s.length - 1, Math.floor((p / 100) * s.length))]!;
  };
  let worst = 0;
  for (const r of routes) {
    const times: Record<string, number[]> = Object.fromEntries(r.cases.map((c) => [c, []]));
    for (let i = 0; i < 3; i++) for (const c of r.cases) await (await r.send(cases[c]!)).text();
    for (let i = 0; i < N; i++) {
      for (const c of i % 2 === 0 ? r.cases : [...r.cases].reverse()) {
        const t0 = performance.now();
        const res = await r.send(cases[c]!);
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
