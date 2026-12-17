// Ranking entre amigos (T014; contracts/api.md §6, research R4; FR-014 a FR-019, SC-006). Test-primero
// contra PostgreSQL real: miembros, periodos (semana de lunes a domingo, mes y año, con fecha y por
// defecto hoy en mi zona), el día de copas de cada amigo, copas de grupos no visibles, el plazo de
// FR-019 (también en mi fila, y configurable), SC-006 de punta a punta, desmarcar en un periodo
// cerrado, orden y posiciones de competición estables, racha de cada miembro con su "hoy" y 403.
import { v7 as uuidv7 } from 'uuid';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { Database } from '../../src/db/client.js';
import { SlidingWindowLimiter } from '../../src/lib/rate-limit.js';
import { periodRange } from '../../src/social/ranking.js';
import { completionId } from '../../src/sync/ids.js';
import type { Account } from '../support/accounts.js';
import { buildTestApp, type TestApp } from '../support/app.js';
import { setupTestDb } from '../support/db.js';
import { bearer, getJson, patchJson, postJson } from '../support/http.js';
import { addDays, insertCup, insertGroup, insertTask, insertUser, makeFriends, socialAccount, todayIn } from './seed-friend.js';

interface Entry {
  userId: string;
  username: string;
  displayName: string;
  isMe: boolean;
  position: number;
  cups: number;
  currentStreak: number;
}
interface Ranking {
  period: string;
  from: string;
  to: string;
  lateDays: number;
  entries: Entry[];
}

let db: Database;
let sql: Database['client'];
let t: TestApp;
let t3: TestApp;
let me: Account;
let myTask: string;
let n = 0;

beforeAll(async () => {
  db = await setupTestDb();
  sql = db.client;
  let now = 0;
  const limiter = new SlidingWindowLimiter(() => (now += 600_000));
  t = buildTestApp({ db, limiter });
  t3 = buildTestApp({ db, limiter, rankingLateDays: 3 });
  me = await socialAccount(t, 'yo_rank', true, false);
  myTask = await insertTask(sql, me.userId);
});
beforeEach(async () => {
  await sql`DELETE FROM friendships WHERE requester_id = ${me.userId} OR addressee_id = ${me.userId}`;
  await sql`DELETE FROM user_blocks WHERE blocker_id = ${me.userId} OR blocked_id = ${me.userId}`;
  await sql`DELETE FROM task_completions WHERE user_id = ${me.userId}`;
  await sql`DELETE FROM streak_goals WHERE user_id = ${me.userId}`;
  await sql`UPDATE users SET social_enabled = TRUE, timezone = 'Europe/Madrid' WHERE id = ${me.userId}`;
});
afterAll(async () => {
  await sql?.end();
});

/** Amigo nuevo (aceptado) con nombre único y su tarea para colgarle copas. */
async function friend(prefix: string, opts: { social?: boolean; timezone?: string } = {}) {
  const username = `${prefix}_${++n}`;
  const id = await insertUser(sql, username, opts);
  await makeFriends(sql, me.userId, id);
  return { id, username, task: await insertTask(sql, id) };
}

async function ranking(period: string, date?: string, app = t): Promise<Ranking> {
  const res = await getJson(app.app, `/friends/ranking?period=${period}${date ? `&date=${date}` : ''}`, bearer(me.accessToken));
  expect(res.status).toBe(200);
  return (await res.json()) as Ranking;
}
const cupsOf = (r: Ranking) => Object.fromEntries(r.entries.map((e) => [e.isMe ? 'yo' : e.username.replace(/_\d+$/, ''), e.cups]));

describe('periodRange (puro)', () => {
  it('semana de lunes a domingo, mes natural y año natural', () => {
    expect(periodRange('week', '2026-12-16')).toEqual({ from: '2026-12-14', to: '2026-12-20' });
    expect(periodRange('week', '2026-12-14')).toEqual({ from: '2026-12-14', to: '2026-12-20' });
    expect(periodRange('week', '2026-12-20')).toEqual({ from: '2026-12-14', to: '2026-12-20' });
    expect(periodRange('week', '2027-01-01')).toEqual({ from: '2026-12-28', to: '2027-01-03' });
    expect(periodRange('month', '2026-12-16')).toEqual({ from: '2026-12-01', to: '2026-12-31' });
    expect(periodRange('month', '2028-02-10')).toEqual({ from: '2028-02-01', to: '2028-02-29' });
    expect(periodRange('month', '2027-02-10')).toEqual({ from: '2027-02-01', to: '2027-02-28' });
    expect(periodRange('year', '2026-06-30')).toEqual({ from: '2026-01-01', to: '2026-12-31' });
  });
});

describe('miembros', () => {
  it('yo y mis amigos aceptados con lo social encendido; el resto no sale', async () => {
    const ana = await friend('ana');
    const apagada = await friend('apagada', { social: false });
    const pendOut = await insertUser(sql, `pend_out_${++n}`);
    await sql`INSERT INTO friendships (id, requester_id, addressee_id, status) VALUES (${uuidv7()}, ${me.userId}, ${pendOut}, 'pending')`;
    const pendIn = await insertUser(sql, `pend_in_${++n}`);
    await sql`INSERT INTO friendships (id, requester_id, addressee_id, status) VALUES (${uuidv7()}, ${pendIn}, ${me.userId}, 'pending')`;
    const rech = await insertUser(sql, `rech_${++n}`);
    await sql`INSERT INTO friendships (id, requester_id, addressee_id, status) VALUES (${uuidv7()}, ${me.userId}, ${rech}, 'declined')`;
    // Defensa: una amistad aceptada con un bloqueo (no debería coexistir) no entra, en ningún sentido.
    const bloq1 = await friend('bloq1');
    await sql`INSERT INTO user_blocks (blocker_id, blocked_id) VALUES (${bloq1.id}, ${me.userId})`;
    const bloq2 = await friend('bloq2');
    await sql`INSERT INTO user_blocks (blocker_id, blocked_id) VALUES (${me.userId}, ${bloq2.id})`;
    const desconocida = await insertUser(sql, `desconocida_${++n}`);
    for (const id of [ana.id, apagada.id, pendOut, pendIn, rech, bloq1.id, bloq2.id, desconocida]) {
      const task = await insertTask(sql, id);
      await insertCup(sql, id, task, '2026-12-16');
    }
    const r = await ranking('week', '2026-12-16');
    expect(r.entries.map((e) => (e.isMe ? 'yo' : e.userId)).sort()).toEqual([ana.id, 'yo'].sort());
    const mine = r.entries.find((e) => e.isMe)!;
    expect(mine).toMatchObject({ userId: me.userId, username: 'yo_rank' });
    for (const e of r.entries) {
      expect(Object.keys(e).sort()).toEqual(['cups', 'currentStreak', 'displayName', 'isMe', 'position', 'userId', 'username']);
    }
    expect(Object.keys(r).sort()).toEqual(['entries', 'from', 'lateDays', 'period', 'to']);
  });

  it('apagar lo social, eliminar la amistad, bloquear o borrar la cuenta: fuera en la siguiente consulta', async () => {
    const a = await friend('a');
    const b = await friend('b');
    const c = await friend('c');
    const d = await friend('d');
    const names = async () => (await ranking('week', '2026-12-16')).entries.filter((e) => !e.isMe).map((e) => e.userId).sort();
    expect(await names()).toEqual([a.id, b.id, c.id, d.id].sort());
    await sql`UPDATE users SET social_enabled = FALSE WHERE id = ${a.id}`;
    expect(await names()).toEqual([b.id, c.id, d.id].sort());
    expect((await postJson(t.app, '/blocks', { userId: b.id }, bearer(me.accessToken))).status).toBe(204);
    expect(await names()).toEqual([c.id, d.id].sort());
    await sql`DELETE FROM friendships WHERE requester_id = ${c.id} OR addressee_id = ${c.id}`;
    expect(await names()).toEqual([d.id]);
    await sql`DELETE FROM users WHERE id = ${d.id}`;
    expect(await names()).toEqual([]);
    expect((await ranking('week', '2026-12-16')).entries).toHaveLength(1);
  });
});

describe('periodos y copas', () => {
  it('cuenta por cup_date en [from, to] (semana, mes y año), con fecha', async () => {
    const ana = await friend('ana');
    for (const d of ['2026-12-13', '2026-12-14', '2026-12-20', '2026-12-21', '2026-11-30', '2026-01-01', '2025-12-31']) {
      await insertCup(sql, ana.id, ana.task, d);
    }
    await insertCup(sql, ana.id, ana.task, '2026-12-15', { points: 0 }); // sin copa (tope)
    await insertCup(sql, ana.id, ana.task, '2026-12-16', { deleted: true }); // desmarcado
    const w = await ranking('week', '2026-12-16');
    expect([w.period, w.from, w.to]).toEqual(['week', '2026-12-14', '2026-12-20']);
    expect(cupsOf(w)).toEqual({ ana: 2, yo: 0 });
    const m = await ranking('month', '2026-12-16');
    expect([m.from, m.to]).toEqual(['2026-12-01', '2026-12-31']);
    expect(cupsOf(m).ana).toBe(4);
    const y = await ranking('year', '2026-12-16');
    expect([y.from, y.to]).toEqual(['2026-01-01', '2026-12-31']);
    expect(cupsOf(y).ana).toBe(6);
  });

  it('sin fecha: el periodo de hoy en mi zona', async () => {
    await patchJson(t.app, '/me', { timezone: 'Pacific/Kiritimati' }, bearer(me.accessToken));
    const today = todayIn('Pacific/Kiritimati');
    await insertCup(sql, me.userId, myTask, today);
    const r = await ranking('week');
    expect({ from: r.from, to: r.to }).toEqual(periodRange('week', today));
    expect(cupsOf(r).yo).toBe(1);
    const y = await ranking('year');
    expect(y.from).toBe(`${today.slice(0, 4)}-01-01`);
  });

  it('cada amigo cuenta con su día de copas (uno en Pacific/Kiritimati)', async () => {
    const kiri = await friend('kiri', { timezone: 'Pacific/Kiritimati' });
    // 11:00 UTC del domingo 13 = 01:00 del lunes 14 en Kiritimati: su día de copas es el 14.
    await insertCup(sql, kiri.id, kiri.task, '2026-12-14', { completedAt: '2026-12-13T11:00:00Z' });
    // 09:00 UTC del domingo 20 = 23:00 del domingo 20 en Kiritimati... su día es el 20 (dentro).
    await insertCup(sql, kiri.id, kiri.task, '2026-12-20', { completedAt: '2026-12-20T09:00:00Z' });
    // 11:00 UTC del domingo 20 = lunes 21 en Kiritimati: fuera de la semana aunque en UTC sea el 20.
    await insertCup(sql, kiri.id, kiri.task, '2026-12-21', { completedAt: '2026-12-20T11:00:00Z' });
    expect(cupsOf(await ranking('week', '2026-12-16')).kiri).toBe(2);
  });

  it('las copas de grupos no visibles, ocultos, borrados y sin grupo cuentan en el total (FR-015)', async () => {
    const ana = await friend('ana');
    const oculto = await insertGroup(sql, ana.id, 'SECRETO-GRUPO', { visible: false, mode: 'HIDDEN' });
    const borrado = await insertGroup(sql, ana.id, 'Borrado', { visible: true, deleted: true });
    const visible = await insertGroup(sql, ana.id, 'Deporte', { visible: true });
    for (const g of [oculto, borrado, visible, null]) await insertCup(sql, ana.id, await insertTask(sql, ana.id, g), '2026-12-16');
    const r = await ranking('week', '2026-12-16');
    expect(cupsOf(r).ana).toBe(4);
    expect(JSON.stringify(r)).not.toContain('SECRETO');
  });
});

describe('FR-019: copas registradas con retraso', () => {
  it('received_on - cup_date = 7 cuenta, = 8 no (también en mi fila)', async () => {
    const ana = await friend('ana');
    await insertCup(sql, ana.id, ana.task, '2026-12-14', { receivedOn: '2026-12-21' }); // 7
    await insertCup(sql, ana.id, ana.task, '2026-12-15', { receivedOn: '2026-12-23' }); // 8
    await insertCup(sql, me.userId, myTask, '2026-12-14', { receivedOn: '2026-12-21' });
    await insertCup(sql, me.userId, myTask, '2026-12-15', { receivedOn: '2026-12-23' });
    const r = await ranking('week', '2026-12-16');
    expect(cupsOf(r)).toEqual({ ana: 1, yo: 1 });
    expect(r.lateDays).toBe(7);
  });

  it('con RANKING_LATE_DAYS = 3 cambia el plazo', async () => {
    const ana = await friend('ana');
    await insertCup(sql, ana.id, ana.task, '2026-12-14', { receivedOn: '2026-12-17' }); // 3
    await insertCup(sql, ana.id, ana.task, '2026-12-15', { receivedOn: '2026-12-19' }); // 4
    await insertCup(sql, ana.id, ana.task, '2026-12-16', { receivedOn: '2026-12-16' }); // 0
    const r = await ranking('week', '2026-12-16', t3);
    expect(cupsOf(r).ana).toBe(2);
    expect(r.lateDays).toBe(3);
    expect(cupsOf(await ranking('week', '2026-12-16')).ana).toBe(3);
  });

  it('SC-006 de punta a punta: un push con completedAt de hace 10 días no sube posiciones', async () => {
    const today = todayIn('Europe/Madrid');
    const past = addDays(today, -10);
    const ana = await friend('ana');
    await insertCup(sql, ana.id, ana.task, past, { receivedOn: past });
    const before = await ranking('week', past);
    expect(cupsOf(before)).toEqual({ ana: 1, yo: 0 });
    // Tarea y completados reales por el push, con la fecha de hace 10 días.
    const taskId = uuidv7();
    const task = {
      groupId: null, title: 'Trampa', notes: null, scheduledDate: null, startTime: null, durationMinutes: null,
      alarmOffsetMinutes: null, alarmTime: null, recurrenceType: 'DAILY', recurrenceDays: null,
      recurrenceStartDate: '2020-01-01', recurrenceEndDate: null,
    };
    const occ = (i: number) => addDays('2020-01-01', i);
    const changes = [
      { changeId: uuidv7(), entity: 'task', op: 'upsert', id: taskId, baseVersion: null, task },
      ...[0, 1, 2].map((i) => ({
        changeId: uuidv7(),
        entity: 'taskCompletion',
        op: 'upsert',
        id: completionId(taskId, occ(i)),
        baseVersion: null,
        taskCompletion: { taskId, occurrenceDate: occ(i), completedAt: `${past}T11:00:00.000Z` },
      })),
    ];
    const res = await postJson(t.app, '/sync/push', { changes }, bearer(me.accessToken));
    expect(res.status).toBe(200);
    const [row] = await sql<{ n: number }[]>`
      SELECT count(*)::int AS n FROM task_completions
      WHERE user_id = ${me.userId} AND points_awarded = 1 AND cup_date = ${past} AND received_on = ${today}`;
    expect(row!.n).toBe(3); // son copas personales...
    const after = await ranking('week', past);
    expect(cupsOf(after)).toEqual({ ana: 1, yo: 0 }); // ...pero no cuentan para amigos
    expect(after.entries.map((e) => e.position)).toEqual(before.entries.map((e) => e.position));
  });

  it('desmarcar una copa de un periodo cerrado la quita en la siguiente consulta', async () => {
    const id = await insertCup(sql, me.userId, myTask, '2026-10-15');
    expect(cupsOf(await ranking('month', '2026-10-01')).yo).toBe(1);
    const res = await postJson(
      t.app,
      '/sync/push',
      { changes: [{ changeId: uuidv7(), entity: 'taskCompletion', op: 'delete', id, baseVersion: 1 }] },
      bearer(me.accessToken),
    );
    expect(res.status).toBe(200);
    expect(cupsOf(await ranking('month', '2026-10-01')).yo).toBe(0);
  });
});

describe('orden y posiciones', () => {
  it('cups DESC, username ASC; posiciones de competición (1, 1, 3) estables en 10 consultas', async () => {
    const b = await friend('bb');
    const a = await friend('aa');
    const c = await friend('cc');
    const z = await friend('zz');
    const cups: [string, string, number][] = [
      [b.id, b.task, 5],
      [a.id, a.task, 5],
      [c.id, c.task, 3],
      [me.userId, myTask, 3],
    ];
    for (const [id, task, k] of cups) for (let i = 0; i < k; i++) await insertCup(sql, id, task, '2026-12-16');
    const first = await ranking('week', '2026-12-16');
    expect(first.entries.map((e) => [e.isMe ? 'yo' : e.username.replace(/_\d+$/, ''), e.position, e.cups])).toEqual([
      ['aa', 1, 5],
      ['bb', 1, 5],
      ['cc', 3, 3],
      ['yo', 3, 3],
      ['zz', 5, 0],
    ]);
    expect(z.id).toBeTruthy();
    for (let i = 0; i < 10; i++) expect(await ranking('week', '2026-12-16')).toEqual(first);
  });
});

describe('racha actual de cada miembro con su "hoy"', () => {
  it('cada uno con el día de su zona; una de 100 días amplía la ventana; la meta cuenta', async () => {
    const kiri = await friend('kiri', { timezone: 'Pacific/Kiritimati' });
    const pago = await friend('pago', { timezone: 'Pacific/Pago_Pago' });
    const larga = await friend('larga');
    const meta = await friend('meta');
    const kToday = todayIn('Pacific/Kiritimati');
    const pToday = todayIn('Pacific/Pago_Pago');
    const mToday = todayIn('Europe/Madrid');
    for (let i = 0; i < 5; i++) await insertCup(sql, kiri.id, kiri.task, addDays(kToday, -i)); // hoy incluido: 5
    for (let i = 1; i <= 3; i++) await insertCup(sql, pago.id, pago.task, addDays(pToday, -i)); // hoy aún no: 3
    for (let i = 0; i < 100; i++) await insertCup(sql, larga.id, larga.task, addDays(mToday, -i));
    for (let i = 0; i < 4; i++) await insertCup(sql, meta.id, meta.task, addDays(mToday, -i)); // 1 al día
    await sql`INSERT INTO streak_goals (user_id, effective_from, goal) VALUES (${meta.id}, ${addDays(mToday, -1)}, 2)`;
    await insertCup(sql, me.userId, myTask, addDays(mToday, -1));
    const r = await ranking('week');
    const streak = Object.fromEntries(r.entries.map((e) => [e.isMe ? 'yo' : e.username.replace(/_\d+$/, ''), e.currentStreak]));
    // meta: hoy y ayer piden 2 y tienen 1; la racha se corta (antes de ayer con meta 1 no basta: el
    // día en curso no rompe, pero ayer sí).
    expect(streak).toEqual({ kiri: 5, pago: 3, larga: 100, meta: 0, yo: 1 });
  });

  it('la racha usa todas las copas, también las registradas tarde', async () => {
    const ana = await friend('ana');
    const today = todayIn('Europe/Madrid');
    await insertCup(sql, ana.id, ana.task, addDays(today, -2), { receivedOn: today });
    await insertCup(sql, ana.id, ana.task, addDays(today, -1));
    const e = (await ranking('week')).entries.find((x) => x.userId === ana.id)!;
    expect(e.currentStreak).toBe(2);
  });
});

describe('acceso y validación', () => {
  it('quien llama con lo social apagado: 403', async () => {
    await sql`UPDATE users SET social_enabled = FALSE WHERE id = ${me.userId}`;
    const res = await getJson(t.app, '/friends/ranking?period=week', bearer(me.accessToken));
    expect(res.status).toBe(403);
    expect(((await res.json()) as { error: { code: string } }).error.code).toBe('social_disabled');
  });

  it('periodo o fecha no válidos: 422', async () => {
    for (const q of ['', '?period=day', '?period=week&date=2026-02-30', '?period=year&date=1999-01-01']) {
      expect((await getJson(t.app, `/friends/ranking${q}`, bearer(me.accessToken))).status, q).toBe(422);
    }
  });

  it('sin amigos: solo mi entrada', async () => {
    const r = await ranking('month', '2026-12-16');
    expect(r.entries).toEqual([
      { userId: me.userId, username: 'yo_rank', displayName: expect.any(String), isMe: true, position: 1, cups: 0, currentStreak: 0 },
    ]);
  });
});
