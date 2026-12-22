// Desglose de copas de un amigo (T015; contracts/api.md §6, research R4; FR-016, FR-017). Test-primero
// contra PostgreSQL real: `groups` solo con grupos vivos y visibles, por el grupo efectivo actual de la
// tarea; el resto en `others`; `sum(groups) + others = total` = `cups` del ranking; orden; el oráculo
// no encuentra nada de los grupos no visibles; no exige compartir el cuadrante; acceso (404 uniforme);
// y ninguna otra ruta del OpenAPI devuelve grupos de otra persona (FR-017).
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { Database } from '../../src/db/client.js';
import { SlidingWindowLimiter } from '../../src/lib/rate-limit.js';
import type { Account } from '../support/accounts.js';
import { buildTestApp, type TestApp } from '../support/app.js';
import { setupTestDb } from '../support/db.js';
import { bearer, getJson } from '../support/http.js';
import { expectNoLeak } from './oracle.js';
import { insertCup, insertGroup, insertTask, insertUser, makeFriends, socialAccount } from './seed-friend.js';

const NOT_FOUND = '{"error":{"code":"not_found","message":"No encontrado."}}';

interface Cups {
  period: string;
  from: string;
  to: string;
  total: number;
  groups: { name: string; colorHex: string; cups: number }[];
  others: number;
}

let db: Database;
let sql: Database['client'];
let t: TestApp;
let me: Account;
let n = 0;

beforeAll(async () => {
  db = await setupTestDb();
  sql = db.client;
  let now = 0;
  t = buildTestApp({ db, limiter: new SlidingWindowLimiter(() => (now += 600_000)) });
  me = await socialAccount(t, 'yo_cups', true, false);
});
beforeEach(async () => {
  await sql`UPDATE users SET social_enabled = TRUE WHERE id = ${me.userId}`;
});
afterAll(async () => {
  await sql?.end();
});

async function friend(opts: { social?: boolean; share?: boolean } = {}) {
  const id = await insertUser(sql, `amiga_cups_${++n}`, { share: false, timezone: 'Pacific/Kiritimati', ...opts });
  await makeFriends(sql, me.userId, id);
  return id;
}

const cupsRaw = async (userId: string, q = 'period=month&date=2026-12-16') => {
  const res = await getJson(t.app, `/friends/${userId}/cups?${q}`, bearer(me.accessToken));
  const out = { status: res.status, text: await res.text() };
  // Toda respuesta del desglose pasa por el oráculo (con el estado de la base en ese momento).
  if (userId !== me.userId && /^[0-9a-f-]{36}$/.test(userId)) await expectNoLeak(sql, userId, out.text, { forbidOwnerId: true });
  return out;
};
async function cups(userId: string, q?: string): Promise<Cups> {
  const r = await cupsRaw(userId, q);
  expect(r.status).toBe(200);
  return JSON.parse(r.text) as Cups;
}

/** Una amiga con copas en grupos de todo tipo, tareas borradas y copas que no cuentan. */
async function scene() {
  const owner = await friend();
  const deporte = await insertGroup(sql, owner, 'Deporte', { color: '#22C55E', visible: true });
  const casa = await insertGroup(sql, owner, 'Casa', { color: '#F59E0B', visible: true });
  const trabajo = await insertGroup(sql, owner, 'SECRETO-GRUPO-TRABAJO', { color: '#B91C1C', visible: false, mode: 'BUSY' });
  const medico = await insertGroup(sql, owner, 'SECRETO-GRUPO-MEDICO', { color: '#7C3AED', visible: false, mode: 'HIDDEN' });
  const borrado = await insertGroup(sql, owner, 'SECRETO-GRUPO-BORRADO', { color: '#0E7490', visible: true, deleted: true });
  const tasks = {
    deporte: await insertTask(sql, owner, deporte, 'Pádel'),
    casa: await insertTask(sql, owner, casa, 'Limpiar'),
    trabajo: await insertTask(sql, owner, trabajo, 'SECRETO-TITULO-TRABAJO'),
    medico: await insertTask(sql, owner, medico, 'SECRETO-TITULO-MEDICO'),
    borrado: await insertTask(sql, owner, borrado, 'SECRETO-TITULO-BORRADO'),
    suelta: await insertTask(sql, owner, null, 'SECRETO-TITULO-SUELTA'),
    muerta: await insertTask(sql, owner, deporte, 'SECRETO-TITULO-MUERTA'),
  };
  await sql`UPDATE tasks SET deleted_at = now() WHERE id = ${tasks.muerta}`;
  const add = async (task: string, k: number, day = '2026-12-10') => {
    for (let i = 0; i < k; i++) await insertCup(sql, owner, task, day);
  };
  await add(tasks.deporte, 4);
  await add(tasks.casa, 4);
  await add(tasks.trabajo, 3);
  await add(tasks.medico, 2);
  await add(tasks.borrado, 1);
  await add(tasks.suelta, 1);
  await add(tasks.muerta, 2); // tarea borrada: "Sin grupo" → others
  await add(tasks.deporte, 5, '2026-11-30'); // otro mes
  await insertCup(sql, owner, tasks.deporte, '2026-12-11', { receivedOn: '2026-12-25' }); // tarde (14 días)
  await insertCup(sql, owner, tasks.deporte, '2026-12-11', { points: 0 }); // sin copa
  await insertCup(sql, owner, tasks.deporte, '2026-12-11', { deleted: true }); // desmarcado
  return { owner, groups: { deporte, casa, trabajo, medico, borrado }, tasks };
}

describe('desglose', () => {
  it('grupos vivos y visibles por nombre; todo lo demás en others; total = ranking', async () => {
    const { owner } = await scene();
    const r = await cupsRaw(owner);
    expect(r.status).toBe(200);
    const body = JSON.parse(r.text) as Cups;
    expect(body).toEqual({
      period: 'month',
      from: '2026-12-01',
      to: '2026-12-31',
      total: 17,
      groups: [
        { name: 'Casa', colorHex: '#F59E0B', cups: 4 },
        { name: 'Deporte', colorHex: '#22C55E', cups: 4 },
      ],
      others: 9,
    });
    expect(body.groups.reduce((s, g) => s + g.cups, 0) + body.others).toBe(body.total);
    const ranking = await getJson(t.app, '/friends/ranking?period=month&date=2026-12-16', bearer(me.accessToken));
    const entry = ((await ranking.json()) as { entries: { userId: string; cups: number }[] }).entries.find((e) => e.userId === owner)!;
    expect(entry.cups).toBe(body.total);
    await expectNoLeak(sql, owner, r.text, { forbidOwnerId: true });
    expect(r.text).not.toMatch(/"id"|groupId|userId/);
    for (const g of body.groups) expect(Object.keys(g).sort()).toEqual(['colorHex', 'cups', 'name']);
  });

  it('por el grupo efectivo actual: mover una tarea de un grupo oculto a uno visible mueve sus copas pasadas', async () => {
    const { owner, groups, tasks } = await scene();
    await sql`UPDATE tasks SET group_id = ${groups.deporte} WHERE id = ${tasks.trabajo}`;
    const body = await cups(owner);
    expect(body.groups).toEqual([
      { name: 'Deporte', colorHex: '#22C55E', cups: 7 },
      { name: 'Casa', colorHex: '#F59E0B', cups: 4 },
    ]);
    expect(body.others).toBe(6);
    expect(body.total).toBe(17);
  });

  it('un grupo visible que pasa a no visible se va a others en la siguiente consulta', async () => {
    const { owner, groups } = await scene();
    await sql`UPDATE task_groups SET is_visible_to_friends = FALSE WHERE id = ${groups.casa}`;
    const r = await cupsRaw(owner);
    const body = JSON.parse(r.text) as Cups;
    expect(body.groups.map((g) => g.name)).toEqual(['Deporte']);
    expect(body.others).toBe(13);
    expect(r.text).not.toContain('Casa');
    expect(r.text).not.toContain('#F59E0B');
  });

  it('orden cups DESC, name ASC; sin grupos con 0 copas', async () => {
    const owner = await friend();
    const mk = async (name: string, k: number) => {
      const g = await insertGroup(sql, owner, name, { visible: true, color: '#3B82F6' });
      const task = await insertTask(sql, owner, g);
      for (let i = 0; i < k; i++) await insertCup(sql, owner, task, '2026-12-16');
    };
    await mk('beta', 2);
    await mk('Alfa', 2);
    await mk('gamma', 5);
    await mk('vacío', 0);
    const body = await cups(owner);
    expect(body.groups.map((g) => `${g.name}:${g.cups}`)).toEqual(['gamma:5', 'Alfa:2', 'beta:2']);
    expect(body.others).toBe(0);
  });

  it('semana y año, y sin fecha (hoy en mi zona)', async () => {
    const { owner } = await scene();
    const w = await cups(owner, 'period=week&date=2026-12-10');
    expect([w.from, w.to, w.total]).toEqual(['2026-12-07', '2026-12-13', 17]);
    const y = await cups(owner, 'period=year&date=2026-12-10');
    expect(y.total).toBe(22);
    const now = await cups(owner, 'period=year');
    expect(now.period).toBe('year');
  });

  it('no exige compartir el cuadrante', async () => {
    const owner = await friend({ share: false });
    expect((await cupsRaw(owner)).status).toBe(200);
  });
});

describe('acceso', () => {
  it('yo mismo, no amiga, lo social de la amiga apagado, inexistente o mal formado: el 404 uniforme', async () => {
    const stranger = await insertUser(sql, `extrana_cups_${++n}`);
    const off = await friend({ social: false });
    for (const id of [me.userId, stranger, off, '0190a3e5-0000-7000-8000-000000000000', 'no-es-un-uuid']) {
      expect(await cupsRaw(id), id).toEqual({ status: 404, text: NOT_FOUND });
    }
  });

  it('quien mira con lo social apagado: 403', async () => {
    const owner = await friend();
    await sql`UPDATE users SET social_enabled = FALSE WHERE id = ${me.userId}`;
    expect((await cupsRaw(owner)).status).toBe(403);
  });

  it('periodo o fecha no válidos: 422', async () => {
    const owner = await friend();
    for (const q of ['', 'period=day', 'period=month&date=2026-13-01']) {
      expect((await cupsRaw(owner, q)).status, q).toBe(422);
    }
  });
});

describe('FR-017: ninguna otra ruta devuelve grupos de otra persona', () => {
  it('en todo el OpenAPI, solo el desglose de un amigo, el cuadrante y las publicaciones (un grupo visible por elemento) llevan grupos', () => {
    const doc = JSON.parse(
      readFileSync(fileURLToPath(new URL('../../../../packages/contrato/openapi.json', import.meta.url)), 'utf8'),
    ) as { paths: Record<string, Record<string, { responses: Record<string, unknown> }>>; components: { schemas: Record<string, unknown> } };
    /** Nombres de propiedad que alcanza un esquema (resolviendo $ref). */
    const props = (schema: unknown, seen = new Set<string>()): Set<string> => {
      const out = new Set<string>();
      const walk = (s: unknown) => {
        if (s === null || typeof s !== 'object') return;
        const o = s as Record<string, unknown>;
        if (typeof o.$ref === 'string') {
          const name = o.$ref.split('/').pop()!;
          if (seen.has(name)) return;
          seen.add(name);
          walk(doc.components.schemas[name]);
          return;
        }
        if (o.properties && typeof o.properties === 'object') for (const k of Object.keys(o.properties)) out.add(k);
        for (const v of Object.values(o)) walk(v);
      };
      walk(schema);
      return out;
    };
    // TODAS las rutas del OpenAPI (no solo por nombre), salvo las de mis propios grupos: `/groups`,
    // `/sync` y `/me` solo devuelven datos de quien llama.
    const own = (path: string) => /^\/api\/v1\/(groups|sync|me)(\/|$)/.test(path);
    const all = Object.entries(doc.paths).flatMap(([path, item]) =>
      Object.entries(item).map(([method, op]) => ({ path, key: `${method.toUpperCase()} ${path}`, op })),
    );
    expect(all.length).toBeGreaterThan(30);
    const withGroups = all
      .filter(({ path, op }) => !own(path) && Object.values(op.responses).some((r) => [...props(r)].some((k) => /group/i.test(k))))
      .map((o) => o.key)
      .sort();
    // Spec 009: el timeline y el detalle llevan el grupo de cada publicación, que el filtro en SQL exige vivo
    // y visible (timeline-privacy.test.ts; en mi propia publicación, el mío).
    expect(withGroups).toEqual([
      'GET /api/v1/friends/{userId}/cups',
      'GET /api/v1/friends/{userId}/schedule',
      'GET /api/v1/posts/{postId}',
      'GET /api/v1/timeline',
    ]);
  });
});
