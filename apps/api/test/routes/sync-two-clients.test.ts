// Protocolo de sincronización con dos clientes simulados (T007; US2, US3, US4, SC-002, SC-003).
// Cada cliente es un dispositivo de la misma cuenta con su propio login, su cursor y su copia
// local de las filas; todo va por HTTP contra la app real y PostgreSQL real.
import { v7 as uuidv7 } from 'uuid';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { Database } from '../../src/db/client.js';
import { runSyncMaintenance } from '../../src/sync/maintenance.js';
import { freshIp, loginBody, registerAccount } from '../support/accounts.js';
import { buildTestApp, type TestApp } from '../support/app.js';
import { setupTestDb, truncateAll } from '../support/db.js';
import { bearer, getJson, postJson } from '../support/http.js';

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

interface Row {
  id: string;
  name: string;
  colorHex: string;
  icon: string | null;
  sortOrder: number;
  deletedAt: string | null;
  version: number;
  serverSeq: number;
}
interface PushResult {
  changeId: string;
  status: string;
  taskGroup?: Row | null;
  error?: { code: string };
}
type Input = { name: string; colorHex: string; icon: string | null; sortOrder: number };
interface Change {
  changeId: string;
  entity: 'taskGroup';
  op: 'upsert' | 'delete';
  id: string;
  baseVersion: number | null;
  taskGroup?: Input;
}

const input = (name: string, sortOrder = 0): Input => ({ name, colorHex: '#22C55E', icon: null, sortOrder });

/** Un dispositivo: token propio, cursor propio y copia local (sin lápidas, como el cliente real). */
class Client {
  cursor = 0;
  rows = new Map<string, Row>();
  constructor(
    private readonly t: TestApp,
    private readonly token: string,
  ) {}

  /** Cambio sobre una fila: toma la `version` local como `baseVersion` (null si nunca la vio). */
  upsert(id: string | null, taskGroup: Input): Change {
    const known = id ? this.rows.get(id) : undefined;
    return {
      changeId: uuidv7(),
      entity: 'taskGroup',
      op: 'upsert',
      id: id ?? uuidv7(),
      baseVersion: known?.version ?? null,
      taskGroup,
    };
  }
  remove(id: string): Change {
    return {
      changeId: uuidv7(),
      entity: 'taskGroup',
      op: 'delete',
      id,
      baseVersion: this.rows.get(id)?.version ?? null,
    };
  }

  /** Envía y guarda la fila final de cada resultado (no hay cambios locales pendientes en estos tests). */
  async push(changes: Change[]): Promise<PushResult[]> {
    const res = await postJson(this.t.app, '/sync/push', { changes }, bearer(this.token));
    expect(res.status).toBe(200);
    const { results } = (await res.json()) as { results: PushResult[] };
    expect(results.map((r) => r.changeId)).toEqual(changes.map((c) => c.changeId));
    results.forEach((r, i) => {
      if (r.status !== 'rejected') this.store(r.taskGroup ?? null, changes[i]!.id);
    });
    return results;
  }

  /** Baja todas las páginas desde su cursor hasta `hasMore = false`. Devuelve cuántas páginas. */
  async pullAll(): Promise<number> {
    let pages = 0;
    for (;;) {
      const res = await getJson(this.t.app, `/sync/pull?since=${this.cursor}`, bearer(this.token));
      expect(res.status).toBe(200);
      const body = (await res.json()) as { cursor: number; hasMore: boolean; taskGroups: Row[] };
      pages++;
      for (const row of body.taskGroups) this.store(row, row.id);
      this.cursor = body.cursor;
      if (!body.hasMore) return pages;
    }
  }

  /** Respuesta cruda del pull con un cursor dado (para el 410). */
  pullRaw(since: number) {
    return getJson(this.t.app, `/sync/pull?since=${since}`, bearer(this.token));
  }

  /** Descarga completa desde 0 tras un 410: se tira la copia local. */
  async resync(): Promise<void> {
    this.rows.clear();
    this.cursor = 0;
    await this.pullAll();
  }

  private store(row: Row | null, id: string) {
    if (!row || row.deletedAt) this.rows.delete(id);
    else this.rows.set(id, row);
  }

  /** Conjunto de filas vivas, comparable entre dispositivos y con la BD. */
  view() {
    return [...this.rows.values()]
      .map((r) => ({ id: r.id, name: r.name, sortOrder: r.sortOrder, version: r.version }))
      .sort((a, b) => a.id.localeCompare(b.id));
  }
}

/** Una cuenta con dos dispositivos: el registro (PC) y un segundo login (móvil). */
async function setup() {
  const t = buildTestApp({ db });
  const account = await registerAccount(t, 'ana@example.com');
  const res = await postJson(t.app, '/auth/login', loginBody(account, { platform: 'android' }), freshIp());
  expect(res.status).toBe(200);
  const { tokens } = (await res.json()) as { tokens: { accessToken: string } };
  const a = new Client(t, account.accessToken);
  const b = new Client(t, tokens.accessToken);
  return { t, account, a, b };
}

async function dbView(userId: string) {
  const rows = await sql<{ id: string; name: string; sort_order: number; version: number }[]>`
    SELECT id, name, sort_order, version FROM task_groups WHERE user_id = ${userId} AND deleted_at IS NULL`;
  return rows
    .map((r) => ({ id: r.id, name: r.name, sortOrder: r.sort_order, version: Number(r.version) }))
    .sort((x, y) => x.id.localeCompare(y.id));
}

describe('US2: lo creado en un dispositivo llega al otro', () => {
  it('A crea un grupo y B lo recibe en su pull; B no vuelve a recibirlo', async () => {
    const { a, b } = await setup();
    const change = a.upsert(null, input('Gimnasio'));
    expect((await a.push([change]))[0]!.status).toBe('applied');

    await b.pullAll();
    expect(b.view()).toEqual(a.view());
    expect(b.rows.get(change.id)!.name).toBe('Gimnasio');

    // Cursor al día: el siguiente pull no trae nada.
    const res = await b.pullRaw(b.cursor);
    expect(((await res.json()) as { taskGroups: unknown[] }).taskGroups).toEqual([]);
  });
});

describe('US3 y SC-002: B sin conexión, A borra otro grupo', () => {
  it('los dos dispositivos terminan con el mismo conjunto de filas', async () => {
    const { account, a, b } = await setup();
    // Estado inicial compartido: tres grupos.
    const seed = [a.upsert(null, input('Casa', 0)), a.upsert(null, input('Trabajo', 1)), a.upsert(null, input('Estudios', 2))];
    await a.push(seed);
    await b.pullAll();
    const [casa, trabajo, estudios] = seed.map((c) => c.id) as [string, string, string];

    // B, sin conexión, hace tres cambios (crear, renombrar, reordenar) que quedan en su cola.
    const colaB = [b.upsert(null, input('Gimnasio', 3)), b.upsert(casa, input('Hogar', 0)), b.upsert(trabajo, input('Trabajo', 5))];
    // Mientras tanto, A borra otro grupo.
    expect((await a.push([a.remove(estudios)]))[0]!.status).toBe('applied');

    // B reconecta: sube su cola y baja.
    const results = await b.push(colaB);
    expect(results.map((r) => r.status)).toEqual(['applied', 'applied', 'applied']);
    await b.pullAll();
    await a.pullAll();

    expect(a.view()).toEqual(b.view());
    expect(a.view().map((r) => r.name).sort()).toEqual(['Gimnasio', 'Hogar', 'Trabajo']);
    expect(a.view()).toEqual(await dbView(account.userId));
  });
});

describe('US4: edición simultánea del mismo grupo', () => {
  it('sube A y luego B: B recibe conflict con la fila final y A la recibe en su siguiente pull', async () => {
    const { a, b } = await setup();
    const base = a.upsert(null, input('Original'));
    await a.push([base]);
    await b.pullAll();

    // Los dos editan sin conexión desde la versión 1.
    const editA = a.upsert(base.id, input('Versión de A'));
    const editB = b.upsert(base.id, input('Versión de B'));
    expect(editA.baseVersion).toBe(1);
    expect(editB.baseVersion).toBe(1);

    const [ra] = await a.push([editA]);
    expect(ra!.status).toBe('applied');
    const [rb] = await b.push([editB]);
    expect(rb!.status).toBe('conflict');
    expect(rb!.taskGroup).toMatchObject({ id: base.id, name: 'Versión de B', version: 3 });

    // Gana el último en llegar (B); B ya tiene la fila final y A la recibe al bajar.
    expect(b.rows.get(base.id)!.name).toBe('Versión de B');
    await a.pullAll();
    expect(a.view()).toEqual(b.view());
    expect(a.rows.get(base.id)!.name).toBe('Versión de B');
    expect(a.rows.get(base.id)!.version).toBe(3);
  });

  it('un cambio con una version antigua devuelve la fila final para guardarla (US4-2)', async () => {
    const { a, b } = await setup();
    const base = a.upsert(null, input('Original'));
    await a.push([base]);
    await b.pullAll();
    await a.push([a.upsert(base.id, input('Cambio 1'))]);
    await a.push([a.upsert(base.id, input('Cambio 2'))]);
    const [r] = await b.push([b.upsert(base.id, input('Tardío'))]); // baseVersion 1, la actual es 3
    expect(r!.status).toBe('conflict');
    expect(r!.taskGroup!.version).toBe(4);
    expect(r!.taskGroup!.name).toBe('Tardío');
  });
});

describe('edición sin conexión de un grupo que el otro dispositivo borró', () => {
  it('gone: no resucita y desaparece en los dos dispositivos', async () => {
    const { account, a, b } = await setup();
    const g = a.upsert(null, input('Efímero'));
    await a.push([g]);
    await b.pullAll();

    const editB = b.upsert(g.id, input('Editado sin conexión'));
    expect((await a.push([a.remove(g.id)]))[0]!.status).toBe('applied');

    const [r] = await b.push([editB]);
    expect(r!.status).toBe('gone');
    expect(r!.taskGroup!.deletedAt).not.toBeNull();
    await a.pullAll();
    await b.pullAll();
    expect(a.view()).toEqual([]);
    expect(b.view()).toEqual([]);
    expect(await dbView(account.userId)).toEqual([]);
  });
});

describe('SC-003: corte a mitad de un push', () => {
  it('se descarta la respuesta y se reenvía el mismo lote: duplicate y estado igual', async () => {
    const { account, a, b } = await setup();
    const lote = [a.upsert(null, input('Uno', 0)), a.upsert(null, input('Dos', 1)), a.upsert(null, input('Tres', 2))];

    // Primer envío: el servidor lo aplica pero el cliente nunca ve la respuesta.
    const perdida = await postJson(a['t'].app, '/sync/push', { changes: lote }, bearer(a['token']));
    expect(perdida.status).toBe(200);
    const antes = await sql`SELECT id, version, server_seq FROM task_groups ORDER BY id`;

    // Reenvío del mismo lote (mismos changeId).
    const results = await a.push(lote);
    expect(results.map((r) => r.status)).toEqual(['duplicate', 'duplicate', 'duplicate']);
    expect(await sql`SELECT id, version, server_seq FROM task_groups ORDER BY id`).toEqual(antes);

    await b.pullAll();
    await a.pullAll();
    expect(a.view()).toEqual(b.view());
    expect(a.view()).toHaveLength(3);
    expect(a.view()).toEqual(await dbView(account.userId));
  });
});

describe('paginación', () => {
  it('1200 filas en páginas de 500: sin pérdidas ni duplicados', async () => {
    const { account, a, b } = await setup();
    const ids = new Set<string>();
    for (let lote = 0; lote < 6; lote++) {
      const changes = Array.from({ length: 200 }, (_, i) => {
        const c = a.upsert(null, input(`g${lote * 200 + i}`, lote * 200 + i));
        ids.add(c.id);
        return c;
      });
      const results = await a.push(changes);
      expect(results.every((r) => r.status === 'applied')).toBe(true);
    }
    expect(ids.size).toBe(1200);

    // Se cuentan las filas recibidas por página, no solo el resultado final.
    const seen: string[] = [];
    let pages = 0;
    for (;;) {
      const res = await getJson(b['t'].app, `/sync/pull?since=${b.cursor}`, bearer(b['token']));
      const body = (await res.json()) as { cursor: number; hasMore: boolean; taskGroups: Row[] };
      pages++;
      seen.push(...body.taskGroups.map((r) => r.id));
      b.cursor = body.cursor;
      if (!body.hasMore) break;
    }
    expect(pages).toBe(3);
    expect(seen).toHaveLength(1200);
    expect(new Set(seen)).toEqual(ids);
    expect(await dbView(account.userId)).toHaveLength(1200);
    // 30 s: inserta 1200 filas en 6 lotes contra PostgreSQL real y supera los 5 s por defecto.
  }, 30_000);
});

describe('purga, 410 y descarga desde 0', () => {
  it('un dispositivo atrasado recibe 410, descarga desde 0 y queda con el mismo estado', async () => {
    const { account, a, b } = await setup();
    const g = [a.upsert(null, input('Se queda', 0)), a.upsert(null, input('Se purga', 1)), a.upsert(null, input('Otro', 2))];
    await a.push(g);
    await b.pullAll();
    await a.pullAll();
    const staleCursor = b.cursor; // B se queda aquí "durante 90 días"

    // A borra un grupo; pasan más de 90 días y corre el mantenimiento diario.
    await a.push([a.remove(g[1]!.id)]);
    await sql`UPDATE task_groups SET deleted_at = now() - interval '91 days' WHERE id = ${g[1]!.id}`;
    await a.pullAll(); // A está al día (el UPDATE de prueba también mueve server_seq)
    const result = await runSyncMaintenance(db.db);
    expect(result.purged.taskGroup).toBe(1);
    expect(await sql`SELECT 1 FROM task_groups WHERE id = ${g[1]!.id}`).toHaveLength(0);

    // B vuelve con su cursor viejo: 410. Su copia aún tiene el grupo purgado.
    expect(b.rows.has(g[1]!.id)).toBe(true);
    const res = await b.pullRaw(staleCursor);
    expect(res.status).toBe(410);
    expect(((await res.json()) as { error: { code: string } }).error.code).toBe('resync_required');

    // Descarga desde 0: mismo estado que A y que la BD, sin el grupo purgado.
    await b.resync();
    await a.pullAll();
    expect(b.view()).toEqual(a.view());
    expect(b.view().map((r) => r.name).sort()).toEqual(['Otro', 'Se queda']);
    expect(b.view()).toEqual(await dbView(account.userId));

    // Un edit tardío con baseVersion de la fila purgada no la resucita.
    const [late] = await b.push([{ ...a.upsert(null, input('Zombi')), id: g[1]!.id, baseVersion: 1 }]);
    expect(late!.status).toBe('gone');
    expect(late!.taskGroup).toBeNull();
  });
});
