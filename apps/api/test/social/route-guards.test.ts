// Guardias de la superficie social (QA del bloque 2 de la 008, hallazgos 1 a 3; research R2, R10 y
// R11). Cubren lo que la matriz de T010 no podía ver sola:
// 1. Cobertura: toda ruta registrada en la app bajo /social, /friends, /blocks, /invites y
//    /groups/{id}/privacy está en `social-routes.ts` (matriz, idempotente o exenta con motivo).
// 2. Sin 404 a mano: los ficheros de rutas sociales no contienen `.json(…, 404)`, `.body(…, 404)`,
//    `.text(…, 404)` ni `.notFound()` (análisis del AST con el compilador de TypeScript; la API no
//    tiene ESLint y añadirlo exigiría dependencias nuevas).
// 3. Sesión viva: tras "cerrar sesión en todos", cada ruta social responde 401 con el token de acceso
//    aún válido y no cambia nada en la base.
// 4. Límite: cada ruta usa su clase de límite de R10 (se registran las claves del limitador).
import { readdirSync, readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import ts from 'typescript';
import { v7 as uuidv7 } from 'uuid';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { Database } from '../../src/db/client.js';
import { SlidingWindowLimiter, type Limit } from '../../src/lib/rate-limit.js';
import { registerAccount, type Account } from '../support/accounts.js';
import { buildTestApp, type TestApp } from '../support/app.js';
import { setupTestDb, truncateAll } from '../support/db.js';
import { bearer, patchJson, postJson } from '../support/http.js';
import { isSocialPath, SOCIAL_ROUTE_FILES, SOCIAL_ROUTES, type SampleIds } from './social-routes.js';

const ROUTES_DIR = fileURLToPath(new URL('../../src/routes/', import.meta.url));

describe('cobertura: toda ruta social registrada está en social-routes.ts', () => {
  it('las rutas de la app y las del registro coinciden', () => {
    const t = buildTestApp();
    const registered = new Set(
      t.app.routes.filter((r) => r.method !== 'ALL' && isSocialPath(r.path)).map((r) => `${r.method} ${r.path}`),
    );
    expect([...registered].sort()).toEqual(SOCIAL_ROUTES.map((r) => r.key).sort());
  });

  it('cada exenta lleva su motivo', () => {
    for (const r of SOCIAL_ROUTES) {
      if (r.cover.kind === 'exempt') expect(r.cover.reason.length, r.key).toBeGreaterThan(10);
    }
  });
});

/** Llamadas prohibidas en un fichero de rutas sociales: un 404 que no sale de socialNotFound. */
function forbidden404Calls(source: string, fileName = 'x.ts'): string[] {
  const file = ts.createSourceFile(fileName, source, ts.ScriptTarget.Latest, true);
  const found: string[] = [];
  const visit = (node: ts.Node) => {
    if (ts.isCallExpression(node) && ts.isPropertyAccessExpression(node.expression)) {
      const name = node.expression.name.text;
      const has404 = node.arguments.some((a) => ts.isNumericLiteral(a) && a.text === '404');
      if (name === 'notFound' || (['json', 'body', 'text', 'html', 'newResponse'].includes(name) && has404)) {
        const { line } = file.getLineAndCharacterOfPosition(node.getStart());
        found.push(`${fileName}:${line + 1}: ${node.getText().slice(0, 80)}`);
      }
    }
    if (ts.isNewExpression(node) && node.getText().startsWith('new Response') && /\b404\b/.test(node.getText())) {
      found.push(`${fileName}: ${node.getText().slice(0, 80)}`);
    }
    ts.forEachChild(node, visit);
  };
  visit(file);
  return found;
}

describe('sin 404 a mano en las rutas sociales (solo socialNotFound)', () => {
  it('el detector se prueba a sí mismo', () => {
    expect(forbidden404Calls(`r.get('/x', (c) => c.json(errorBody('not_found', 'Ese usuario no existe.'), 404));`)).toHaveLength(1);
    expect(forbidden404Calls(`r.get('/x', (c) => c.notFound());`)).toHaveLength(1);
    expect(forbidden404Calls(`r.get('/x', (c) => c.body(NOT_FOUND_BODY, 404));`)).toHaveLength(1);
    expect(forbidden404Calls(`return new Response('x', { status: 404 });`)).toHaveLength(1);
    expect(forbidden404Calls(`return socialNotFound(c); c.json(x, 409); c.body(null, 204);`)).toEqual([]);
  });

  it('ningún fichero de rutas sociales escribe un 404', () => {
    for (const name of SOCIAL_ROUTE_FILES) {
      expect(forbidden404Calls(readFileSync(ROUTES_DIR + name, 'utf8'), name)).toEqual([]);
    }
  });

  it('todo fichero de rutas que usa ../social/ está en la lista vigilada', () => {
    const users = readdirSync(ROUTES_DIR).filter(
      (f) => f.endsWith('.ts') && /from '\.\.\/social\//.test(readFileSync(ROUTES_DIR + f, 'utf8')),
    );
    expect(users.sort()).toEqual([...SOCIAL_ROUTE_FILES].sort());
  });
});

let db: Database;
let sql: Database['client'];

describe('con la base', () => {
  beforeAll(async () => {
    db = await setupTestDb();
    sql = db.client;
  });
  beforeEach(async () => {
    await truncateAll(sql);
  });
  afterAll(async () => {
    await sql?.end();
  });

  async function account(t: TestApp, name: string): Promise<Account> {
    const a = await registerAccount(t, `${name}@example.com`, { username: name });
    expect((await patchJson(t.app, '/me', { socialEnabled: true, shareSchedule: true }, bearer(a.accessToken))).status).toBe(200);
    return a;
  }

  /** Quien mira con una amiga, una solicitud recibida, una invitación propia, una ajena y un grupo. */
  async function scene(t: TestApp) {
    const ana = await account(t, 'ana');
    const bea = await account(t, 'bea');
    const carla = await account(t, 'carla');
    await postJson(t.app, '/friends/requests', { username: 'ana' }, bearer(bea.accessToken));
    await postJson(t.app, `/friends/requests/${bea.userId}/accept`, undefined, bearer(ana.accessToken));
    await postJson(t.app, '/friends/requests', { username: 'ana' }, bearer(carla.accessToken));
    const own = (await (await postJson(t.app, '/invites', undefined, bearer(ana.accessToken))).json()) as {
      invite: { id: string };
    };
    const other = (await (await postJson(t.app, '/invites', undefined, bearer(carla.accessToken))).json()) as {
      invite: { token: string };
    };
    const groupId = uuidv7();
    const push = await postJson(
      t.app,
      '/sync/push',
      {
        changes: [
          {
            changeId: uuidv7(),
            entity: 'taskGroup',
            op: 'upsert',
            id: groupId,
            baseVersion: null,
            taskGroup: { name: 'Casa', colorHex: '#22C55E', icon: 'home', sortOrder: 0 },
          },
        ],
      },
      bearer(ana.accessToken),
    );
    expect(push.status).toBe(200);
    // Destino distinto por ruta: el de una amistad o una solicitud reales, para que un efecto se notara.
    const ids = (userId: string, username: string): SampleIds => ({
      userId,
      username,
      token: other.invite.token,
      inviteId: own.invite.id,
      groupId,
      date: '2026-12-16',
    });
    return { ana, bea, carla, ids };
  }

  async function snapshot() {
    return JSON.stringify({
      friendships: await sql`SELECT requester_id, addressee_id, status FROM friendships ORDER BY id`,
      blocks: await sql`SELECT blocker_id, blocked_id FROM user_blocks ORDER BY blocker_id, blocked_id`,
      invites: await sql`SELECT id, revoked_at, used_at FROM friend_invites ORDER BY id`,
      groups: await sql`SELECT id, is_visible_to_friends, version FROM task_groups ORDER BY id`,
    });
  }

  it('sesión viva (R11): tras logout-all, cada ruta social da 401 con el token aún válido y no cambia nada', async () => {
    let now = 0;
    const t = buildTestApp({ db, limiter: new SlidingWindowLimiter(() => (now += 600_000)) });
    const { ana, bea, carla, ids } = await scene(t);
    expect((await postJson(t.app, '/auth/logout-all', undefined, bearer(ana.accessToken))).status).toBe(204);
    const before = await snapshot();
    for (const route of SOCIAL_ROUTES) {
      // Las de escritura sobre una persona apuntan a quien tendría efecto (amiga o solicitud recibida).
      const target = route.key.includes('accept') || route.key.includes('decline') ? carla : bea;
      const res = await route.send(t, ana.accessToken, ids(target.userId, target.username));
      expect(res.status, route.key).toBe(401);
      expect(await res.text(), route.key).toBe('{"error":{"code":"unauthorized","message":"Sesión no válida o caducada."}}');
    }
    expect(await snapshot()).toBe(before);
  });

  it('límite (R10): cada ruta social usa su clase de límite', async () => {
    class RecordingLimiter extends SlidingWindowLimiter {
      keys: string[] = [];
      override hit(key: string, limit: Limit) {
        this.keys.push(key.split(':')[0]!);
        return super.hit(key, limit);
      }
    }
    let now = 0;
    const limiter = new RecordingLimiter(() => (now += 600_000));
    const t = buildTestApp({ db, limiter });
    const { ana, bea, ids } = await scene(t);
    const expected = { lookup: ['socialLookup', 'socialLookupHour'], write: ['socialWrite'], read: ['socialRead'] };
    for (const route of SOCIAL_ROUTES) {
      limiter.keys = [];
      await route.send(t, ana.accessToken, ids(bea.userId, bea.username));
      expect(limiter.keys, route.key).toEqual(expected[route.limit]);
    }
  });
});
