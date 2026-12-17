// Guardias de la superficie social (QA de los bloques 2 y 3 de la 008; research R2, R10 y R11).
// Cubren lo que la matriz de T010 no podía ver sola:
// 1. Cobertura: toda ruta registrada en la app bajo /social, /friends, /blocks, /invites y
//    /groups/{id}/privacy, y toda ruta declarada en un fichero de `src/routes/` que importe de
//    `../social/` (aunque tenga otro prefijo), está en `social-routes.ts` (matriz, idempotente o
//    exenta con motivo), y viceversa.
// 2. Sin 404 a mano (análisis del AST con el compilador de TypeScript; la API no tiene ESLint): en
//    los ficheros de rutas sociales, en `src/social/` (salvo `not-found.ts`, el único sitio del 404)
//    y en `src/auth/live-session.ts` no puede haber un literal 404 (salvo como clave de las
//    respuestas del OpenAPI), `.status(…)`, `HTTPException`, `.notFound()`, `.json/.body/…` con un
//    estado que no sea un literal numérico ni un `.bind` de esos métodos.
// 3. 404 dinámico: cada ruta del registro (también las exentas) recibe un destino inexistente; si
//    responde 404, son los mismos bytes, cabeceras y suelo de tiempo que el 404 de referencia, y una
//    ruta con parámetro solo puede dar 404 o 204.
// 4. Sesión viva: tras "cerrar sesión en todos", cada ruta social responde 401 con el token de acceso
//    aún válido y no cambia nada en la base.
// 5. Límite: cada ruta usa su clase de límite de R10 (se registran las claves del limitador).
import { randomUUID } from 'node:crypto';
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
import { FakeClock } from '../support/fake-clock.js';
import { bearer, patchJson, postJson } from '../support/http.js';
import { isSocialPath, SOCIAL_ROUTE_FILES, SOCIAL_ROUTES, type SampleIds } from './social-routes.js';

const SRC = fileURLToPath(new URL('../../src/', import.meta.url));
const ROUTES_DIR = `${SRC}routes/`;
const SOCIAL_DIR = `${SRC}social/`;

/** Rutas (`MÉTODO /api/v1/ruta`, formato de Hono) que declara un fichero de rutas, leídas del AST. */
function declaredRoutes(source: string): string[] {
  const file = ts.createSourceFile('r.ts', source, ts.ScriptTarget.Latest, true);
  const out: string[] = [];
  const norm = (method: string, path: string) => `${method.toUpperCase()} /api/v1${path.replace(/\{(\w+)\}/g, ':$1')}`;
  const visit = (node: ts.Node) => {
    // createRoute({ method: 'get', path: '/x' })
    if (ts.isObjectLiteralExpression(node)) {
      const prop = (name: string) => {
        const p = node.properties.find((x) => ts.isPropertyAssignment(x) && x.name.getText() === name) as
          | ts.PropertyAssignment
          | undefined;
        return p && ts.isStringLiteralLike(p.initializer) ? p.initializer.text : undefined;
      };
      const method = prop('method');
      const path = prop('path');
      if (method && path?.startsWith('/')) out.push(norm(method, path));
    }
    // r.get('/x', …)
    if (ts.isCallExpression(node) && ts.isPropertyAccessExpression(node.expression)) {
      const m = node.expression.name.text;
      const first = node.arguments[0];
      if (['get', 'post', 'put', 'patch', 'delete'].includes(m) && first && ts.isStringLiteralLike(first) && first.text.startsWith('/')) {
        out.push(norm(m, first.text));
      }
    }
    ts.forEachChild(node, visit);
  };
  visit(file);
  return out;
}

const importsSocial = (source: string) => /from '\.\.\/social\//.test(source);

describe('cobertura: toda ruta social está en social-routes.ts', () => {
  it('las rutas de la app (por prefijo y por fichero que importa ../social/) y las del registro coinciden', () => {
    const t = buildTestApp();
    const registered = new Set(t.app.routes.filter((r) => r.method !== 'ALL').map((r) => `${r.method} ${r.path}`));
    const social = new Set([...registered].filter((k) => isSocialPath(k.slice(k.indexOf(' ') + 1))));
    for (const f of readdirSync(ROUTES_DIR).filter((x) => x.endsWith('.ts'))) {
      const source = readFileSync(ROUTES_DIR + f, 'utf8');
      if (!importsSocial(source)) continue;
      for (const k of declaredRoutes(source)) {
        expect(registered.has(k), `${f}: ${k} no está montada en la app`).toBe(true);
        social.add(k);
      }
    }
    expect([...social].sort()).toEqual(SOCIAL_ROUTES.map((r) => r.key).sort());
  });

  it('el lector de rutas declaradas ve las dos formas', () => {
    expect(
      declaredRoutes(`createRoute({ method: 'get', path: '/leaderboard/{userId}' }); r.post('/me/amigos', h);`).sort(),
    ).toEqual(['GET /api/v1/leaderboard/:userId', 'POST /api/v1/me/amigos']);
  });

  it('cada exenta lleva su motivo', () => {
    for (const r of SOCIAL_ROUTES) {
      if (r.cover.kind === 'exempt') expect(r.cover.reason.length, r.key).toBeGreaterThan(10);
    }
  });
});

const RESPONSE_METHODS = ['json', 'body', 'text', 'html', 'newResponse'];

/** Construcciones prohibidas en un fichero de la superficie social: un 404 que no sale de socialNotFound. */
function forbidden404Calls(source: string, fileName = 'x.ts'): string[] {
  const file = ts.createSourceFile(fileName, source, ts.ScriptTarget.Latest, true);
  const found: string[] = [];
  const report = (node: ts.Node, why: string) => {
    const { line } = file.getLineAndCharacterOfPosition(node.getStart());
    found.push(`${fileName}:${line + 1}: ${why}: ${node.getText().slice(0, 80)}`);
  };
  const visit = (node: ts.Node) => {
    if (ts.isNumericLiteral(node) && Number(node.text) === 404) {
      // Única excepción: la clave `404:` del objeto `responses` del OpenAPI.
      const asKey = ts.isPropertyAssignment(node.parent) && node.parent.name === node;
      if (!asKey) report(node, 'literal 404');
    }
    if (ts.isIdentifier(node) && node.text === 'HTTPException') report(node, 'HTTPException');
    // Respuestas construidas a mano (`new Response`, `Response.json`): su estado puede calcularse.
    if (ts.isNewExpression(node) && ts.isIdentifier(node.expression) && node.expression.text === 'Response') {
      report(node, 'new Response');
    }
    if (
      ts.isCallExpression(node) &&
      ts.isPropertyAccessExpression(node.expression) &&
      ts.isIdentifier(node.expression.expression) &&
      node.expression.expression.text === 'Response'
    ) {
      report(node, 'Response.' + node.expression.name.text);
    }
    if (ts.isCallExpression(node) && ts.isPropertyAccessExpression(node.expression)) {
      const name = node.expression.name.text;
      if (name === 'notFound') report(node, '.notFound()');
      if (name === 'status') report(node, '.status()');
      if (RESPONSE_METHODS.includes(name) && node.arguments.length >= 2 && !ts.isNumericLiteral(node.arguments[1]!)) {
        report(node, 'estado no literal');
      }
      if (name === 'bind' && ts.isPropertyAccessExpression(node.expression.expression)) {
        if (RESPONSE_METHODS.includes(node.expression.expression.name.text)) report(node, '.bind de una respuesta');
      }
    }
    ts.forEachChild(node, visit);
  };
  visit(file);
  return found;
}

/**
 * Ficheros vigilados: rutas sociales, `src/social/` (salvo `not-found.ts`), la sesión viva y, desde la
 * spec 009 (T011), `src/posts/` y `src/photos/`.
 */
function watchedFiles(): string[] {
  return [
    ...SOCIAL_ROUTE_FILES.map((f) => ROUTES_DIR + f),
    ...readdirSync(SOCIAL_DIR)
      .filter((f) => f.endsWith('.ts') && f !== 'not-found.ts')
      .map((f) => SOCIAL_DIR + f),
    ...['posts/', 'photos/'].flatMap((d) =>
      readdirSync(SRC + d)
        // Los clientes del almacenamiento leen (s3-storage.ts) o imitan (memory-storage.ts, el doble de los
        // tests) los estados de R2: no responden a la app.
        .filter((f) => f.endsWith('.ts') && !['memory-storage.ts', 's3-storage.ts'].includes(f))
        .map((f) => SRC + d + f),
    ),
    `${SRC}auth/live-session.ts`,
  ];
}

describe('sin 404 a mano en la superficie social (solo socialNotFound)', () => {
  it('el detector se prueba a sí mismo (también con las variantes que burlaban la primera versión)', () => {
    const bad = [
      `r.get('/x', (c) => c.json(errorBody('not_found', 'Ese usuario no existe.'), 404));`,
      `r.get('/x', (c) => c.notFound());`,
      `r.get('/x', (c) => c.body(NOT_FOUND_BODY, 404));`,
      `return new Response('x', { status: 404 });`,
      `r.get('/x', (c) => c.json(x, 404 as const));`,
      `const NF = 404; r.get('/x', (c) => c.json(x, NF as never));`,
      `r.get('/x', (c) => { c.status(404); return c.body('Ese usuario no existe.'); });`,
      `r.get('/x', (c) => { const j = c.json.bind(c); return j(x, 410 - 6); });`,
      `import { HTTPException } from 'hono/http-exception'; throw new HTTPException(410 - 6);`,
      `export function helper(c) { return c.json(x, STATUS); }`,
      // QA del bloque 4, hallazgo 4: una respuesta construida a mano con un estado calculado.
      `return new Response(body, { status: 4 * 101 });`,
      `return Response.json(body, { status: s });`,
    ];
    for (const s of bad) expect(forbidden404Calls(s).length, s).toBeGreaterThan(0);
    expect(
      forbidden404Calls(`return socialNotFound(c); c.json(x, 409); c.body(null, 204); const r = { 404: notFound404 };`),
    ).toEqual([]);
  });

  it('ningún fichero vigilado escribe un 404', () => {
    const files = watchedFiles();
    expect(files.length).toBeGreaterThan(20);
    expect(files.some((f) => f.endsWith('posts/timeline.ts'))).toBe(true);
    expect(files.some((f) => f.endsWith('photos/upload.ts'))).toBe(true);
    for (const path of files) {
      expect(forbidden404Calls(readFileSync(path, 'utf8'), path.slice(SRC.length)), path).toEqual([]);
    }
  });

  it('todo fichero de rutas que usa ../social/ está en la lista vigilada', () => {
    const users = readdirSync(ROUTES_DIR).filter((f) => f.endsWith('.ts') && importsSocial(readFileSync(ROUTES_DIR + f, 'utf8')));
    expect(users.sort()).toEqual([...SOCIAL_ROUTE_FILES].sort());
  });
});

/** `id_conflict` como palabra (no `device_id_conflict`, que es del registro de dispositivos). */
const ID_CONFLICT = /(?<![A-Za-z0-9_])id_conflict(?![A-Za-z0-9_])/;

describe('ninguna ruta social responde id_conflict (T026; QA bloque 3, hallazgo 1)', () => {
  // Un conflicto de id del cliente con alcance global dice si una fila existe aunque quien llama no tenga
  // acceso a ella (oráculo de existencia). Las rutas sociales no lo documentan ni lo devuelven: la
  // idempotencia va con ámbito (publicación, autor, clave del cliente) o con ids del servidor.
  it('el detector se prueba a sí mismo', () => {
    expect(ID_CONFLICT.test(`c.json(errorBody('id_conflict', 'x'), 409)`)).toBe(true);
    expect(ID_CONFLICT.test(`409: errorResponse('id_conflict: el commentId ya es de otro comentario')`)).toBe(true);
    expect(ID_CONFLICT.test(`{ kind: 'device_id_conflict' }`)).toBe(false);
  });

  it('el OpenAPI de ninguna ruta del registro documenta id_conflict', async () => {
    const { buildOpenApiDocument } = await import('../../src/openapi.js');
    const doc = buildOpenApiDocument() as unknown as { paths: Record<string, Record<string, unknown>> };
    let checked = 0;
    for (const route of SOCIAL_ROUTES) {
      const [method, path] = route.key.split(' ') as [string, string];
      const openApiPath = path.replace(/^\/api\/v1/, '').replace(/:(\w+)/g, '{$1}');
      const op = doc.paths[`/api/v1${openApiPath}`]?.[method.toLowerCase()] ?? doc.paths[openApiPath]?.[method.toLowerCase()];
      expect(op, route.key).toBeDefined();
      expect(ID_CONFLICT.test(JSON.stringify(op)), route.key).toBe(false);
      checked++;
    }
    expect(checked).toBe(SOCIAL_ROUTES.length);
  });

  it('ningún fichero de rutas sociales ni de src/posts/ o src/photos/ lo devuelve', () => {
    const files = [
      ...SOCIAL_ROUTE_FILES.map((f) => ROUTES_DIR + f),
      ...['posts/', 'photos/', 'social/'].flatMap((d) =>
        readdirSync(SRC + d)
          .filter((f) => f.endsWith('.ts'))
          .map((f) => SRC + d + f),
      ),
    ];
    expect(files.some((f) => f.endsWith('routes/posts.ts'))).toBe(true);
    for (const path of files) expect(ID_CONFLICT.test(readFileSync(path, 'utf8')), path).toBe(false);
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
      completionId: uuidv7(),
      postId: uuidv7(),
      commentId: uuidv7(),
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

  it('404 dinámico: con un destino inexistente, cada ruta del registro (también las exentas) da el mismo 404 o 204', async () => {
    const clock = new FakeClock();
    let now = 0;
    const t = buildTestApp({ db, timing: { clock, floorMs: 50 }, limiter: new SlidingWindowLimiter(() => (now += 600_000)) });
    const { ana } = await scene(t);
    const ghost: SampleIds = {
      userId: randomUUID(),
      username: `nadie_${Date.now() % 100000}_x`,
      token: randomUUID() + randomUUID(),
      inviteId: randomUUID(),
      groupId: randomUUID(),
      date: '2026-12-16',
      completionId: randomUUID(),
      postId: randomUUID(),
      commentId: randomUUID(),
    };
    const capture = async (send: () => Response | Promise<Response>) => {
      clock.sleeps = [];
      const res = await send();
      const headers = JSON.stringify([...res.headers.entries()].filter(([k]) => k.toLowerCase() !== 'date').sort());
      return { status: res.status, text: await res.text(), headers, sleeps: [...clock.sleeps] };
    };
    const ref = await capture(() => postJson(t.app, '/social/lookup', { username: ghost.username }, bearer(ana.accessToken)));
    expect([ref.status, ref.text, ref.sleeps]).toEqual([404, '{"error":{"code":"not_found","message":"No encontrado."}}', [50]]);
    for (const route of SOCIAL_ROUTES) {
      const got = await capture(() => route.send(t, ana.accessToken, ghost));
      if (route.key.includes(':')) expect([404, 204], route.key).toContain(got.status);
      if (got.status === 404) {
        expect(got.text, route.key).toBe(ref.text);
        expect(got.headers, route.key).toBe(ref.headers);
        expect(got.sleeps, route.key).toEqual([50]);
      }
    }
  });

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
    const expected = {
      lookup: ['socialLookup', 'socialLookupHour'],
      write: ['socialWrite'],
      read: ['socialRead'],
      completionSocial: ['completionSocial'],
      photoUpload: ['photoUpload'],
      timelineRead: ['timelineRead'],
      postLike: ['postLike'],
      postComment: ['postComment', 'postCommentDay'],
    };
    for (const route of SOCIAL_ROUTES) {
      limiter.keys = [];
      await route.send(t, ana.accessToken, ids(bea.userId, bea.username));
      expect(limiter.keys, route.key).toEqual(expected[route.limit]);
    }
  });
});
