// T005 · meta diaria de racha (spec 007, contracts/api.md §2-3, research R4): GET /me/gamification y
// PUT /me/gamification/streak-goal contra la app real y PostgreSQL real.
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { Database } from '../../src/db/client.js';
import { registerAccount, type Account } from '../support/accounts.js';
import { buildTestApp } from '../support/app.js';
import { setupTestDb, truncateAll } from '../support/db.js';
import { bearer, getJson } from '../support/http.js';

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

type App = ReturnType<typeof buildTestApp>['app'];

function putJson(app: App, path: string, body: unknown, headers: Record<string, string> = {}) {
  return app.request(`/api/v1${path}`, {
    method: 'PUT',
    headers: { 'content-type': 'application/json', ...headers },
    body: JSON.stringify(body),
  });
}

const putGoal = (app: App, a: Account, body: unknown) => putJson(app, '/me/gamification/streak-goal', body, bearer(a.accessToken));
const getGamification = (app: App, a: Account) => getJson(app, '/me/gamification', bearer(a.accessToken));

/** "Mañana" en la zona, con el reloj de la base (el mismo que usa la API). */
async function tomorrowIn(zone: string) {
  const [r] = await sql<{ d: string }[]>`SELECT to_char((now() AT TIME ZONE ${zone})::date + 1, 'YYYY-MM-DD') AS d`;
  return r!.d;
}

describe('sin sesión', () => {
  it('GET y PUT dan 401 sin Bearer', async () => {
    const t = buildTestApp({ db });
    expect((await getJson(t.app, '/me/gamification')).status).toBe(401);
    expect((await putJson(t.app, '/me/gamification/streak-goal', { goal: 3 })).status).toBe(401);
  });

  it('con la cuenta borrada y un token aún vivo, 401', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    await sql`DELETE FROM users WHERE id = ${ana.userId}`;
    expect((await getGamification(t.app, ana)).status).toBe(401);
    expect((await putGoal(t.app, ana, { goal: 3 })).status).toBe(401);
  });
});

describe('GET /me/gamification', () => {
  it('sin metas: el tope de la configuración y un historial vacío', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    const res = await getGamification(t.app, ana);
    expect(res.status).toBe(200);
    expect(await res.json()).toEqual({ dailyCupCap: 20, streakGoals: [] });
  });

  it('el tope sale de la configuración', async () => {
    const t = buildTestApp({ db, dailyCupCap: 7 });
    const ana = await registerAccount(t, 'ana@example.com');
    expect(await (await getGamification(t.app, ana)).json()).toEqual({ dailyCupCap: 7, streakGoals: [] });
  });

  it('devuelve el historial en orden ascendente y nunca las metas de otro usuario', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    const luis = await registerAccount(t, 'luis@example.com');
    await sql`INSERT INTO streak_goals (user_id, effective_from, goal) VALUES
      (${ana.userId}, '2026-11-20', 5), (${ana.userId}, '2026-10-01', 2), (${luis.userId}, '2026-10-15', 9)`;
    const body = (await (await getGamification(t.app, ana)).json()) as { streakGoals: unknown[] };
    expect(body.streakGoals).toEqual([
      { effectiveFrom: '2026-10-01', goal: 2 },
      { effectiveFrom: '2026-11-20', goal: 5 },
    ]);
    const other = (await (await getGamification(t.app, luis)).json()) as { streakGoals: unknown[] };
    expect(other.streakGoals).toEqual([{ effectiveFrom: '2026-10-15', goal: 9 }]);
  });
});

describe('PUT /me/gamification/streak-goal', () => {
  it('guarda la meta desde mañana en la zona del usuario y devuelve el historial completo', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    await sql`INSERT INTO streak_goals (user_id, effective_from, goal) VALUES (${ana.userId}, '2026-10-01', 2)`;
    const res = await putGoal(t.app, ana, { goal: 3 });
    expect(res.status).toBe(200);
    expect(await res.json()).toEqual({
      dailyCupCap: 20,
      streakGoals: [
        { effectiveFrom: '2026-10-01', goal: 2 },
        { effectiveFrom: await tomorrowIn('Europe/Madrid'), goal: 3 },
      ],
    });
  });

  it('"mañana" es el de la zona del perfil: Pacific/Kiritimati y Pacific/Pago_Pago nunca coinciden', async () => {
    const t = buildTestApp({ db });
    const kiri = await registerAccount(t, 'kiri@example.com');
    const pago = await registerAccount(t, 'pago@example.com');
    await sql`UPDATE users SET timezone = 'Pacific/Kiritimati' WHERE id = ${kiri.userId}`;
    await sql`UPDATE users SET timezone = 'Pacific/Pago_Pago' WHERE id = ${pago.userId}`;
    const a = (await (await putGoal(t.app, kiri, { goal: 2 })).json()) as { streakGoals: { effectiveFrom: string }[] };
    const b = (await (await putGoal(t.app, pago, { goal: 2 })).json()) as { streakGoals: { effectiveFrom: string }[] };
    expect(a.streakGoals).toEqual([{ effectiveFrom: await tomorrowIn('Pacific/Kiritimati'), goal: 2 }]);
    expect(b.streakGoals).toEqual([{ effectiveFrom: await tomorrowIn('Pacific/Pago_Pago'), goal: 2 }]);
    // UTC+14 y UTC−11: 25 horas de diferencia, sus fechas nunca son la misma.
    expect(a.streakGoals[0]!.effectiveFrom).not.toBe(b.streakGoals[0]!.effectiveFrom);
  });

  it('dos cambios el mismo día dejan una sola fila, con la última meta', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    await putGoal(t.app, ana, { goal: 3 });
    const res = await putGoal(t.app, ana, { goal: 5 });
    expect(((await res.json()) as { streakGoals: unknown[] }).streakGoals).toEqual([
      { effectiveFrom: await tomorrowIn('Europe/Madrid'), goal: 5 },
    ]);
    expect(await sql`SELECT goal FROM streak_goals WHERE user_id = ${ana.userId}`).toEqual([{ goal: 5 }]);
  });

  it('solo cambia las metas del usuario del token', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    const luis = await registerAccount(t, 'luis@example.com');
    await putGoal(t.app, ana, { goal: 4 });
    expect(await (await getGamification(t.app, luis)).json()).toEqual({ dailyCupCap: 20, streakGoals: [] });
  });

  it('422 con meta 0, por encima del tope, decimal, texto, sin meta o con campos de más', async () => {
    const t = buildTestApp({ db });
    const ana = await registerAccount(t, 'ana@example.com');
    for (const body of [{ goal: 0 }, { goal: 21 }, { goal: 2.5 }, { goal: '3' }, {}, { goal: 3, effectiveFrom: '2026-01-01' }, { goal: -1 }]) {
      const res = await putGoal(t.app, ana, body);
      expect(res.status, JSON.stringify(body)).toBe(422);
      expect(((await res.json()) as { error: { code: string } }).error.code).toBe('validation_error');
    }
    expect(await sql`SELECT 1 FROM streak_goals`).toHaveLength(0);
  });

  it('el máximo es el tope de la configuración', async () => {
    const t = buildTestApp({ db, dailyCupCap: 30 });
    const ana = await registerAccount(t, 'ana@example.com');
    expect((await putGoal(t.app, ana, { goal: 30 })).status).toBe(200);
    expect((await putGoal(t.app, ana, { goal: 31 })).status).toBe(422);
    const small = buildTestApp({ db, dailyCupCap: 2 });
    const luis = await registerAccount(small, 'luis@example.com');
    expect((await putGoal(small.app, luis, { goal: 3 })).status).toBe(422);
    expect((await putGoal(small.app, luis, { goal: 2 })).status).toBe(200);
  });
});
