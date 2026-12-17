// Privacidad del cuadrante con el oráculo (T012; FR-009, FR-011, FR-021, SC-001, SC-003). Datos
// centinela (`SECRETO-…`) en títulos, notas, nombres y colores de grupos no visibles, ocultos y
// borrados, tareas sin grupo, excepciones y completados: el oráculo no encuentra nada en el cuerpo en
// bruto. El oráculo se prueba a sí mismo. Y cada cambio del dueño rige en la siguiente petición, sin
// que quien mira sincronice nada.
import { randomUUID } from 'node:crypto';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { Database } from '../../src/db/client.js';
import { SlidingWindowLimiter } from '../../src/lib/rate-limit.js';
import type { Account } from '../support/accounts.js';
import { buildTestApp, type TestApp } from '../support/app.js';
import { setupTestDb } from '../support/db.js';
import { bearer, del, getJson, patchJson, postJson } from '../support/http.js';
import { expectNoLeak, forbiddenStrings, oracleFindings } from './oracle.js';
import { clearOwnerData, makeFriends, seedSchedule, socialAccount, type Seeded } from './seed-friend.js';

const DAY = '2026-12-16';
const NOT_FOUND = '{"error":{"code":"not_found","message":"No encontrado."}}';

let db: Database;
let sql: Database['client'];
let t: TestApp;
let viewer: Account;
let owner: Account;
let seeded: Seeded;

/** Un poco de todo: visible, ocupado, oculto, borrado, sin grupo, recurrentes con excepciones y completados. */
const SCENE = {
  grupos: [
    { clave: 'vis', nombre: 'Deporte', color: '#22C55E', visible: true, modo: 'BUSY' as const },
    { clave: 'ocu', nombre: 'SECRETO-GRUPO-TRABAJO', color: '#B91C1C', visible: false, modo: 'BUSY' as const },
    { clave: 'hid', nombre: 'SECRETO-GRUPO-MÉDICO', color: '#7C3AED', visible: false, modo: 'HIDDEN' as const },
    { clave: 'bor', nombre: 'SECRETO-GRUPO-BORRADO', color: '#0E7490', visible: true, modo: 'BUSY' as const, borrado: true },
  ],
  tareas: [
    { clave: 'padel', grupo: 'vis', titulo: 'Pádel', notas: 'SECRETO-NOTA-VISIBLE', fecha: DAY, hora: '18:00', duracion: 90, recurrencia: null },
    { clave: 'reunion', grupo: 'ocu', titulo: 'SECRETO-TITULO-REUNION', notas: 'SECRETO-NOTA-REUNION', fecha: DAY, hora: '10:00', duracion: 60, recurrencia: null },
    { clave: 'cita', grupo: 'hid', titulo: 'SECRETO-TITULO-CITA', notas: 'SECRETO-NOTA-CITA', fecha: DAY, hora: '12:00', duracion: 30, recurrencia: null },
    { clave: 'huerfana', grupo: 'bor', titulo: 'SECRETO-TITULO-HUERFANA', notas: null, fecha: DAY, hora: '11:00', duracion: 15, recurrencia: null },
    { clave: 'suelta', grupo: null, titulo: 'SECRETO-TITULO-SIN-GRUPO', notas: 'SECRETO-NOTA-SIN-GRUPO', fecha: DAY, hora: '08:00', duracion: 20, recurrencia: null },
    {
      clave: 'diaria',
      grupo: 'ocu',
      titulo: 'SECRETO-TITULO-DIARIA',
      notas: 'SECRETO-NOTA-DIARIA',
      fecha: null,
      hora: '07:00',
      duracion: 30,
      recurrencia: { tipo: 'DAILY' as const, dias: null, desde: '2026-12-01', hasta: null },
    },
    {
      clave: 'semanal',
      grupo: 'vis',
      titulo: 'Natación',
      notas: 'SECRETO-NOTA-SEMANAL',
      fecha: null,
      hora: '20:00',
      duracion: 45,
      recurrencia: { tipo: 'WEEKLY' as const, dias: [3], desde: '2026-12-01', hasta: null },
    },
  ],
  excepciones: [
    { tarea: 'diaria', fecha: DAY, tipo: 'MOVE' as const, nuevaFecha: null, nuevaHora: '07:30', nuevaDuracion: 40 },
    { tarea: 'diaria', fecha: '2026-12-15', tipo: 'SKIP' as const, nuevaFecha: null, nuevaHora: null, nuevaDuracion: null },
  ],
};

beforeAll(async () => {
  db = await setupTestDb();
  sql = db.client;
  let now = 0;
  t = buildTestApp({ db, limiter: new SlidingWindowLimiter(() => (now += 600_000)) });
  viewer = await socialAccount(t, 'mira_priv', true, false);
  owner = await socialAccount(t, 'duena_priv', true, true, 'Pacific/Kiritimati');
});
beforeEach(async () => {
  await sql`DELETE FROM friendships WHERE requester_id IN (${viewer.userId}, ${owner.userId}) OR addressee_id IN (${viewer.userId}, ${owner.userId})`;
  await sql`DELETE FROM user_blocks WHERE blocker_id IN (${viewer.userId}, ${owner.userId})`;
  await sql`UPDATE users SET social_enabled = TRUE, share_schedule = TRUE WHERE id = ${owner.userId}`;
  await makeFriends(sql, viewer.userId, owner.userId);
  await clearOwnerData(sql, owner.userId);
  seeded = await seedSchedule(sql, owner.userId, SCENE);
  for (const clave of ['padel', 'reunion', 'diaria']) {
    await sql`INSERT INTO task_completions (id, task_id, user_id, occurrence_date, completed_at, points_awarded, cup_date, received_on)
              VALUES (${randomUUID()}, ${seeded.tasks.get(clave)!}, ${owner.userId}, ${DAY}, now(), 1, ${DAY}, ${DAY})`;
  }
});
afterAll(async () => {
  await sql?.end();
});

/** Toda respuesta del cuadrante pasa por el oráculo (con el estado de la base en ese momento). */
const fetchSchedule = async () => {
  const res = await getJson(t.app, `/friends/${owner.userId}/schedule?date=${DAY}`, bearer(viewer.accessToken));
  const out = { status: res.status, text: await res.text() };
  await expectNoLeak(sql, owner.userId, out.text);
  return out;
};
const lines = (text: string) =>
  (JSON.parse(text) as { items: { title: string; startTime: string }[] }).items.map((i) => `${i.startTime} ${i.title}`);

describe('oráculo', () => {
  it('el cuerpo del cuadrante no lleva nada prohibido', async () => {
    const r = await fetchSchedule();
    expect(r.status).toBe(200);
    expect(lines(r.text)).toEqual([
      '07:30 OCUPADO',
      '08:00 OCUPADO',
      '10:00 OCUPADO',
      '11:00 OCUPADO',
      '18:00 Pádel',
      '20:00 Natación',
    ]);
    await expectNoLeak(sql, owner.userId, r.text);
    expect(r.text).not.toMatch(/"done"|"notes"|"taskId"|"groupId"|"timezone"/);
  });

  it('reúne lo que debe (y no lo visible)', async () => {
    const f = await forbiddenStrings(sql, owner.userId);
    for (const s of ['SECRETO-NOTA-VISIBLE', 'SECRETO-TITULO-REUNION', 'SECRETO-GRUPO-MÉDICO', '#B91C1C', '#0E7490', 'Pacific/Kiritimati', 'duena_priv@example.com']) {
      expect(f, s).toContain(s);
    }
    for (const s of seeded.exceptions) expect(f).toContain(s);
    for (const s of ['Pádel', 'Natación', 'Deporte', '#22C55E']) expect(f, s).not.toContain(s);
  });

  it('se prueba a sí mismo: encuentra un dato prohibido, también escapado o en otras mayúsculas, y un id real', async () => {
    const ok = (await fetchSchedule()).text;
    const leak = (extra: string) => ok.replace('"items":[', `"items":[${extra},`);
    expect(await oracleFindings(sql, owner.userId, leak('{"x":"secreto-titulo-reunion"}'))).toContain('SECRETO-TITULO-REUNION');
    expect(await oracleFindings(sql, owner.userId, leak('{"x":"Pacific\\/Kiritimati"}'))).toContain('Pacific/Kiritimati');
    expect(await oracleFindings(sql, owner.userId, leak('{"x":"#b91c1c"}'))).toContain('#B91C1C');
    expect(await oracleFindings(sql, owner.userId, leak('{"x":"secreto-grupo-m\\u00c9dico"}'))).toContain('SECRETO-GRUPO-MÉDICO');
    // Normalizada (NFD), con espacios cambiados, recortada y un uuid sin guiones.
    expect(await oracleFindings(sql, owner.userId, leak(`{"x":"${'SECRETO-GRUPO-MÉDICO'.normalize('NFD')}"}`))).toContain('SECRETO-GRUPO-MÉDICO');
    expect(await oracleFindings(sql, owner.userId, leak('{"x":"secreto - grupo - médico"}'))).toContain('SECRETO-GRUPO-MÉDICO');
    expect(await oracleFindings(sql, owner.userId, leak('{"x":"SECRETO-TITULO-REUN"}'))).toContain('SECRETO-TITULO-REUNION');
    const bareId = seeded.tasks.get('reunion')!.replace(/-/g, '');
    expect((await oracleFindings(sql, owner.userId, leak(`{"x":"${bareId}"}`))).length).toBeGreaterThan(0);
    expect((await oracleFindings(sql, owner.userId, leak(`{"x":"${bareId.toUpperCase()}"}`))).length).toBeGreaterThan(0);
    const taskId = seeded.tasks.get('padel')!;
    expect(await oracleFindings(sql, owner.userId, leak(`{"x":"${taskId}"}`))).toContain(taskId);
    const [c] = await sql<{ id: string }[]>`SELECT id FROM task_completions WHERE user_id = ${owner.userId} LIMIT 1`;
    expect((await oracleFindings(sql, owner.userId, leak(`{"x":"${c!.id}"}`))).length).toBeGreaterThan(0);
    expect(await oracleFindings(sql, owner.userId, leak(`{"x":"${viewer.userId}"}`))).toContain(`uuid existente: ${viewer.userId}`);
  });
});

describe('cada cambio rige en la siguiente petición (sin sincronizar nada en quien mira)', () => {
  const groupId = (clave: string) => seeded.groups.get(clave)!;
  const ownerAuth = () => bearer(owner.accessToken);

  it('grupo visible → no visible: sus tareas pasan a OCUPADO', async () => {
    expect(lines((await fetchSchedule()).text)).toContain('18:00 Pádel');
    expect((await patchJson(t.app, `/groups/${groupId('vis')}/privacy`, { isVisibleToFriends: false }, ownerAuth())).status).toBe(200);
    const r = await fetchSchedule();
    expect(lines(r.text)).toContain('18:00 OCUPADO');
    expect(lines(r.text)).toContain('20:00 OCUPADO');
    expect(r.text).not.toContain('Pádel');
    expect(r.text).not.toContain('Deporte');
    await expectNoLeak(sql, owner.userId, r.text);
  });

  it('Ocupado → Ocultas: sus tareas desaparecen', async () => {
    expect((await patchJson(t.app, `/groups/${groupId('ocu')}/privacy`, { privateScheduleMode: 'HIDDEN' }, ownerAuth())).status).toBe(200);
    expect(lines((await fetchSchedule()).text)).toEqual(['08:00 OCUPADO', '11:00 OCUPADO', '18:00 Pádel', '20:00 Natación']);
  });

  it('no visible → visible: aparecen título, grupo y color', async () => {
    expect((await patchJson(t.app, `/groups/${groupId('hid')}/privacy`, { isVisibleToFriends: true }, ownerAuth())).status).toBe(200);
    const r = await fetchSchedule();
    expect(lines(r.text)).toContain('12:00 SECRETO-TITULO-CITA');
    expect(r.text).toContain('SECRETO-GRUPO-MÉDICO');
    expect(r.text).not.toContain('SECRETO-NOTA-CITA');
  });

  it('apagar compartir: el 404 uniforme', async () => {
    expect((await patchJson(t.app, '/me', { shareSchedule: false }, ownerAuth())).status).toBe(200);
    expect(await fetchSchedule()).toEqual({ status: 404, text: NOT_FOUND });
  });

  it('apagar lo social: el 404 uniforme', async () => {
    expect((await patchJson(t.app, '/me', { socialEnabled: false }, ownerAuth())).status).toBe(200);
    expect(await fetchSchedule()).toEqual({ status: 404, text: NOT_FOUND });
  });

  it('eliminar la amistad (cualquiera de los dos): el 404 uniforme', async () => {
    expect((await del(t.app, `/friends/${viewer.userId}`, ownerAuth())).status).toBe(204);
    expect(await fetchSchedule()).toEqual({ status: 404, text: NOT_FOUND });
  });

  it('la dueña bloquea a quien mira: el 404 uniforme', async () => {
    expect((await postJson(t.app, '/blocks', { userId: viewer.userId }, ownerAuth())).status).toBe(204);
    expect(await fetchSchedule()).toEqual({ status: 404, text: NOT_FOUND });
  });

  it('quien mira bloquea a la dueña: el 404 uniforme', async () => {
    expect((await postJson(t.app, '/blocks', { userId: owner.userId }, bearer(viewer.accessToken))).status).toBe(204);
    expect(await fetchSchedule()).toEqual({ status: 404, text: NOT_FOUND });
  });

  it('cambiar la hora de una tarea (US3-6): sale a la hora nueva', async () => {
    await sql`UPDATE tasks SET start_time = '19:15', version = version + 1 WHERE id = ${seeded.tasks.get('padel')!}`;
    const l = lines((await fetchSchedule()).text);
    expect(l).toContain('19:15 Pádel');
    expect(l).not.toContain('18:00 Pádel');
  });
});
