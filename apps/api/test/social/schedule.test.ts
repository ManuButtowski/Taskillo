// Cuadrante de un amigo (T011; contracts/api.md §6, research R3). Test-primero (principio VII)
// contra PostgreSQL real: TODOS los casos de `privacidad.json` → `cuadrante` (cuerpo igual a
// `esperado` sin los `id`, ninguna cadena `prohibido` en el cuerpo en bruto), `classifyTask` contra
// `clasificacion`, ids aleatorios que no existen en la base y cambian en cada petición, y acceso
// según la matriz (no amigo, compartir o lo social apagados → el 404 uniforme).
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { Database } from '../../src/db/client.js';
import { SlidingWindowLimiter } from '../../src/lib/rate-limit.js';
import { classifyTask } from '../../src/social/classify.js';
import type { Account } from '../support/accounts.js';
import { buildTestApp, type TestApp } from '../support/app.js';
import { setupTestDb } from '../support/db.js';
import { bearer, getJson, patchJson } from '../support/http.js';
import { expectNoLeak } from './oracle.js';
import { privacidad } from './privacidad.js';
import { clearOwnerData, makeFriends, seedSchedule, socialAccount } from './seed-friend.js';

const NOT_FOUND = '{"error":{"code":"not_found","message":"No encontrado."}}';
const UUID_V4 = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;

describe('classifyTask: casos compartidos de privacidad.json → clasificacion', () => {
  for (const caso of privacidad.clasificacion) {
    it(`${caso.nombre} → ${caso.esperado}`, () => {
      const g = caso.grupo;
      expect(classifyTask(g === null ? null : { alive: g.vivo, visible: g.visible, mode: g.modo })).toBe(caso.esperado);
    });
  }
});

let db: Database;
let sql: Database['client'];
let t: TestApp;
let viewer: Account;
let friend: Account;

beforeAll(async () => {
  db = await setupTestDb();
  sql = db.client;
  let now = 0;
  t = buildTestApp({ db, limiter: new SlidingWindowLimiter(() => (now += 600_000)) });
  viewer = await socialAccount(t, 'quien_mira', true, false);
  friend = await socialAccount(t, 'amiga', true, true);
  await makeFriends(sql, viewer.userId, friend.userId);
});
beforeEach(async () => {
  await clearOwnerData(sql, friend.userId);
  await sql`UPDATE users SET social_enabled = TRUE, share_schedule = TRUE WHERE id = ${friend.userId}`;
  await sql`UPDATE users SET social_enabled = TRUE WHERE id = ${viewer.userId}`;
});
afterAll(async () => {
  await sql?.end();
});

/** Toda respuesta 200 del cuadrante pasa también por el oráculo. */
const schedule = async (userId: string, date: string, who: Account = viewer) => {
  const res = await getJson(t.app, `/friends/${userId}/schedule?date=${date}`, bearer(who.accessToken));
  if (res.status === 200) await expectNoLeak(sql, userId, await res.clone().text());
  return res;
};

interface Body {
  date: string;
  items: ({ id: string } & Record<string, unknown>)[];
}

/** Ningún UUID del cuerpo existe en ninguna tabla del dueño (ni es el de una persona). */
async function expectNoRealIds(text: string) {
  const uuids = text.match(/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/gi) ?? [];
  for (const id of uuids) {
    const [row] = await sql<{ n: number }[]>`
      SELECT (SELECT count(*) FROM tasks WHERE id = ${id}) + (SELECT count(*) FROM task_groups WHERE id = ${id})
           + (SELECT count(*) FROM task_exceptions WHERE id = ${id}) + (SELECT count(*) FROM task_completions WHERE id = ${id})
           + (SELECT count(*) FROM users WHERE id = ${id}) AS n`;
    expect(Number(row!.n), id).toBe(0);
  }
}

describe('GET /friends/{userId}/schedule: casos de privacidad.json → cuadrante', () => {
  for (const caso of privacidad.cuadrante) {
    it(caso.nombre, async () => {
      const seeded = await seedSchedule(sql, friend.userId, caso);
      const res = await schedule(friend.userId, caso.dia);
      expect(res.status).toBe(200);
      const text = await res.text();
      const body = JSON.parse(text) as Body;
      expect(body.date).toBe(caso.dia);
      expect(body.items.map(({ id: _id, ...rest }) => rest)).toEqual(caso.esperado);
      for (const item of body.items) expect(item.id).toMatch(UUID_V4);
      expect(new Set(body.items.map((i) => i.id)).size).toBe(body.items.length);
      for (const p of caso.prohibido) expect(text.toLowerCase(), p).not.toContain(p.toLowerCase());
      for (const id of [...seeded.tasks.values(), ...seeded.groups.values(), ...seeded.exceptions]) {
        expect(text).not.toContain(id);
      }
      await expectNoRealIds(text);
      await expectNoLeak(sql, friend.userId, text);
      expect(text).not.toContain('Europe/Madrid');
    });
  }
});

describe('forma y acceso', () => {
  const caso = privacidad.cuadrante[0]!;

  it('los id son UUID nuevos en cada petición', async () => {
    await seedSchedule(sql, friend.userId, caso);
    const a = (await (await schedule(friend.userId, caso.dia)).json()) as Body;
    const b = (await (await schedule(friend.userId, caso.dia)).json()) as Body;
    expect(a.items.length).toBeGreaterThan(0);
    const idsA = new Set(a.items.map((i) => i.id));
    for (const i of b.items) expect(idsA.has(i.id)).toBe(false);
  });

  it('cada elemento lleva solo los campos de su tipo, en lista blanca', async () => {
    await seedSchedule(sql, friend.userId, caso);
    const body = (await (await schedule(friend.userId, caso.dia)).json()) as Body;
    expect(Object.keys(body).sort()).toEqual(['date', 'items']);
    for (const i of body.items) {
      expect(Object.keys(i).sort()).toEqual(
        i.masked
          ? ['colorHex', 'date', 'durationMinutes', 'id', 'masked', 'startTime', 'title']
          : ['colorHex', 'date', 'durationMinutes', 'groupName', 'id', 'masked', 'startTime', 'title'],
      );
    }
  });

  it('no amigo, compartir apagado, lo social del amigo apagado, yo mismo o inexistente: el 404 uniforme', async () => {
    await seedSchedule(sql, friend.userId, caso);
    const stranger = await socialAccount(t, `desconocida_${Date.now() % 100000}`, true, true);
    await seedSchedule(sql, stranger.userId, caso);
    const check = async (userId: string) => {
      const res = await schedule(userId, caso.dia);
      expect(res.status, userId).toBe(404);
      expect(await res.text()).toBe(NOT_FOUND);
    };
    await check(stranger.userId);
    await check(viewer.userId);
    await check('0190a3e5-0000-7000-8000-000000000000');
    await check('no-es-un-uuid');
    await sql`UPDATE users SET share_schedule = FALSE WHERE id = ${friend.userId}`;
    await check(friend.userId);
    await sql`UPDATE users SET share_schedule = TRUE, social_enabled = FALSE WHERE id = ${friend.userId}`;
    await check(friend.userId);
  });

  it('quien mira con lo social apagado: 403', async () => {
    await patchJson(t.app, '/me', { socialEnabled: false }, bearer(viewer.accessToken));
    const res = await schedule(friend.userId, caso.dia);
    expect(res.status).toBe(403);
    expect(((await res.json()) as { error: { code: string } }).error.code).toBe('social_disabled');
  });

  it('fecha que falta, mal formada, inexistente o fuera de rango: 422', async () => {
    for (const q of ['', '?date=2026-13-01', '?date=2026-02-30', '?date=1999-12-31', '?date=2101-01-01', '?date=hoy']) {
      const res = await getJson(t.app, `/friends/${friend.userId}/schedule${q}`, bearer(viewer.accessToken));
      expect(res.status, q).toBe(422);
    }
  });

  it('día sin tareas: lista vacía', async () => {
    const res = await schedule(friend.userId, '2026-12-17');
    expect(await res.json()).toEqual({ date: '2026-12-17', items: [] });
  });

  it('el orden de R3: fecha, hora, duración (nulos primero), visibles antes que ocupados, título', async () => {
    await seedSchedule(sql, friend.userId, {
      grupos: [
        { clave: 'v', nombre: 'Visible', color: '#22C55E', visible: true, modo: 'BUSY' },
        { clave: 'o', nombre: 'Oculto', color: '#B91C1C', visible: false, modo: 'BUSY' },
      ],
      tareas: [
        { clave: 'a', grupo: 'v', titulo: 'Zeta', notas: null, fecha: '2026-12-16', hora: '09:00', duracion: 30, recurrencia: null },
        { clave: 'b', grupo: 'v', titulo: 'Alfa', notas: null, fecha: '2026-12-16', hora: '09:00', duracion: 30, recurrencia: null },
        { clave: 'c', grupo: 'o', titulo: 'Oculta', notas: null, fecha: '2026-12-16', hora: '09:00', duracion: 30, recurrencia: null },
        { clave: 'd', grupo: 'v', titulo: 'Sin duración', notas: null, fecha: '2026-12-16', hora: '09:00', duracion: null, recurrencia: null },
        { clave: 'e', grupo: 'o', titulo: 'Antes', notas: null, fecha: '2026-12-16', hora: '08:59', duracion: 600, recurrencia: null },
      ],
      excepciones: [],
    });
    const body = (await (await schedule(friend.userId, '2026-12-16')).json()) as Body;
    expect(body.items.map((i) => `${i.startTime} ${i.durationMinutes} ${i.title}`)).toEqual([
      '08:59 600 OCUPADO',
      '09:00 null Sin duración',
      '09:00 30 Alfa',
      '09:00 30 Zeta',
      '09:00 30 OCUPADO',
    ]);
  });
});
