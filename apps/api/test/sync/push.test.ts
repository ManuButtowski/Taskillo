// Servicio push (research R5 y R6) contra PostgreSQL real. Test-primero (principio VII):
// una prueba por fila de la tabla R5, idempotencia (SC-003), lotes mixtos, privacidad y cerrojo.
import { randomUUID } from 'node:crypto';
import { v7 as uuidv7 } from 'uuid';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { createDb, type Database } from '../../src/db/client.js';
import { pushChanges, type PushChangeInput } from '../../src/sync/push.js';
import { setupTestDb, testDatabaseUrl, truncateAll } from '../support/db.js';

const ARGON = '$argon2id$v=19$m=19456,t=2,p=1$c2FsdA$aGFzaA';
let main: Database;
let counter = 0;

beforeAll(async () => {
  main = await setupTestDb();
});
beforeEach(async () => {
  await truncateAll(main.client);
});
afterAll(async () => {
  await main.client.end();
});

async function insertUser() {
  const id = randomUUID();
  const username = `push_user_${++counter}`;
  await main.client`INSERT INTO users (id, email, password_hash, username, display_name)
                    VALUES (${id}, ${`${username}@example.com`}, ${ARGON}, ${username}, 'Nombre')`;
  return id;
}

interface GroupInput {
  name: string;
  colorHex: string;
  icon: string | null;
  sortOrder: number;
}

const GYM: GroupInput = { name: 'Gimnasio', colorHex: '#22C55E', icon: 'fitness_center', sortOrder: 0 };
const WORK: GroupInput = { name: 'Trabajo', colorHex: '#3B82F6', icon: null, sortOrder: 1 };

function upsert(id: string, taskGroup: unknown, baseVersion: number | null, changeId = uuidv7()): PushChangeInput {
  return { changeId, entity: 'taskGroup', op: 'upsert', id, baseVersion, taskGroup };
}
function remove(id: string, baseVersion: number | null, changeId = uuidv7()): PushChangeInput {
  return { changeId, entity: 'taskGroup', op: 'delete', id, baseVersion };
}

const push = (userId: string, changes: PushChangeInput[]) => pushChanges(main.db, userId, changes);

interface DbGroup {
  id: string;
  user_id: string;
  name: string;
  color_hex: string;
  icon: string | null;
  sort_order: number;
  created_at: string;
  updated_at: string;
  deleted_at: string | null;
  version: number;
  server_seq: string;
  /** Marcas de tiempo en ISO con milisegundos, como las devuelve la API. */
  created_iso: string;
  deleted_iso: string | null;
}

const ISO = 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"';

async function dbGroup(id: string): Promise<DbGroup | undefined> {
  const [row] = await main.client<DbGroup[]>`
    SELECT *, to_char(created_at AT TIME ZONE 'UTC', ${ISO}) AS created_iso,
              to_char(deleted_at AT TIME ZONE 'UTC', ${ISO}) AS deleted_iso
    FROM task_groups WHERE id = ${id}`;
  return row;
}

/** Crea un grupo vivo de `userId` con el propio servicio y devuelve su fila en la BD. */
async function seedGroup(userId: string, input: GroupInput = GYM): Promise<DbGroup> {
  const id = uuidv7();
  const [res] = await push(userId, [upsert(id, input, null)]);
  expect(res!.status).toBe('applied');
  return (await dbGroup(id))!;
}

async function seedDeletedGroup(userId: string): Promise<DbGroup> {
  const g = await seedGroup(userId);
  const [res] = await push(userId, [remove(g.id, g.version)]);
  expect(res!.status).toBe('applied');
  return (await dbGroup(g.id))!;
}

/** Estado completo de las tablas que toca el push (para SC-003). */
async function snapshot() {
  const groups = await main.client`SELECT * FROM task_groups ORDER BY id`;
  const changes = await main.client`SELECT change_id, user_id, entity, row_id FROM sync_changes ORDER BY change_id`;
  const [seq] = await main.client<{ last_value: string }[]>`SELECT last_value FROM sync_seq`;
  return { groups: [...groups], changes: [...changes], seq: seq!.last_value };
}

const changeCount = async () =>
  Number((await main.client<{ n: string }[]>`SELECT count(*) AS n FROM sync_changes`)[0]!.n);

describe('tabla de resultados (research R5)', () => {
  it('changeId ya aplicado → duplicate, no escribe y devuelve la fila actual', async () => {
    const u = await insertUser();
    const id = uuidv7();
    const create = upsert(id, GYM, null);
    await push(u, [create]);
    const [edit] = await push(u, [upsert(id, { ...GYM, name: 'Pesas' }, 1)]);
    expect(edit!.status).toBe('applied');
    const before = await snapshot();

    const [res] = await push(u, [create]);
    expect(res).toMatchObject({ changeId: create.changeId, status: 'duplicate' });
    expect(res!.taskGroup).toMatchObject({ id, name: 'Pesas', version: 2 });
    expect(await snapshot()).toEqual(before);
  });

  it('upsert sobre fila viva con los mismos campos → unchanged sin escribir', async () => {
    const u = await insertUser();
    const g = await seedGroup(u);
    const before = await snapshot();
    // El color en minúsculas se normaliza: sigue siendo el mismo contenido.
    const [res] = await push(u, [upsert(g.id, { ...GYM, colorHex: '#22c55e', name: '  Gimnasio ' }, 1)]);
    expect(res!.status).toBe('unchanged');
    expect(res!.taskGroup).toMatchObject({ id: g.id, version: 1, serverSeq: Number(g.server_seq) });
    const after = await snapshot();
    expect(after.groups).toEqual(before.groups);
    expect(after.seq).toBe(before.seq);
    // Un unchanged sí se registra para la idempotencia.
    expect(after.changes.length).toBe(before.changes.length + 1);
  });

  it('upsert sobre fila viva con baseVersion igual a la actual → applied con la fila nueva', async () => {
    const u = await insertUser();
    const g = await seedGroup(u);
    const [res] = await push(u, [upsert(g.id, WORK, g.version)]);
    expect(res!.status).toBe('applied');
    expect(res!.taskGroup).toMatchObject({ id: g.id, name: 'Trabajo', icon: null, sortOrder: 1, version: 2 });
    expect(res!.taskGroup!.serverSeq).toBeGreaterThan(Number(g.server_seq));
    const row = await dbGroup(g.id);
    expect(row).toMatchObject({ name: 'Trabajo', version: 2, deleted_at: null });
  });

  it('upsert sobre fila viva con baseVersion distinta → conflict y se aplica igual', async () => {
    const u = await insertUser();
    const g = await seedGroup(u);
    await push(u, [upsert(g.id, { ...GYM, sortOrder: 5 }, 1)]); // versión 2 desde otro dispositivo
    const [res] = await push(u, [upsert(g.id, WORK, 1)]);
    expect(res!.status).toBe('conflict');
    expect(res!.taskGroup).toMatchObject({ name: 'Trabajo', sortOrder: 1, version: 3 });
    expect(await dbGroup(g.id)).toMatchObject({ name: 'Trabajo', version: 3 });
  });

  it('upsert sobre fila viva con baseVersion null → conflict y se aplica igual', async () => {
    const u = await insertUser();
    const g = await seedGroup(u);
    const [res] = await push(u, [upsert(g.id, WORK, null)]);
    expect(res!.status).toBe('conflict');
    expect(res!.taskGroup).toMatchObject({ name: 'Trabajo', version: 2 });
  });

  it('upsert sobre fila borrada → gone, devuelve la borrada y no la resucita', async () => {
    const u = await insertUser();
    const g = await seedDeletedGroup(u);
    const [res] = await push(u, [upsert(g.id, WORK, g.version)]);
    expect(res!.status).toBe('gone');
    expect(res!.taskGroup).toMatchObject({ id: g.id, name: 'Gimnasio', version: g.version });
    expect(res!.taskGroup!.deletedAt).not.toBeNull();
    const row = await dbGroup(g.id);
    expect(row).toEqual(g);
  });

  it('upsert de una fila que no existe con baseVersion no nula (purgada) → gone con fila null', async () => {
    const u = await insertUser();
    const id = uuidv7();
    const [res] = await push(u, [upsert(id, GYM, 4)]);
    expect(res!.status).toBe('gone');
    expect(res!.taskGroup).toBeNull();
    expect(await dbGroup(id)).toBeUndefined();
  });

  it('upsert de una fila nueva con baseVersion null → applied (INSERT) con user_id del token', async () => {
    const u = await insertUser();
    const other = await insertUser();
    const id = uuidv7();
    // Un userId en la entrada se ignora: el dueño siempre es el del token.
    const [res] = await push(u, [upsert(id, { ...GYM, name: ' Gimnasio  ', colorHex: '#22c55e', userId: other }, null)]);
    expect(res!.status).toBe('applied');
    expect(res!.taskGroup).toMatchObject({
      id,
      name: 'Gimnasio',
      colorHex: '#22C55E',
      icon: 'fitness_center',
      sortOrder: 0,
      deletedAt: null,
      version: 1,
    });
    const row = await dbGroup(id);
    expect(row!.user_id).toBe(u);
    expect(res!.taskGroup!.serverSeq).toBe(Number(row!.server_seq));
    expect(res!.taskGroup!.createdAt).toBe(row!.created_iso);
  });

  it('upsert con un id de otro usuario → rejected/id_conflict sin revelar ni tocar esa fila', async () => {
    const owner = await insertUser();
    const intruder = await insertUser();
    const foreign = await seedGroup(owner, { name: 'Secreto médico', colorHex: '#ABCDEF', icon: 'lock', sortOrder: 7 });

    for (const baseVersion of [null, 1]) {
      const [res] = await push(intruder, [upsert(foreign.id, WORK, baseVersion)]);
      expect(res!.status === 'rejected' || res!.status === 'gone').toBe(true);
      if (baseVersion === null) {
        expect(res).toMatchObject({ status: 'rejected', error: { code: 'id_conflict' } });
      }
      expect(res!.taskGroup ?? null).toBeNull();
      const json = JSON.stringify(res);
      for (const leak of ['Secreto', '#ABCDEF', 'lock', foreign.created_iso]) {
        expect(json).not.toContain(leak);
      }
      // server_seq no se busca como subcadena (puede aparecer dentro de un UUID): ningún valor
      // numérico del resultado puede ser el de la fila ajena.
      const numbers: number[] = [];
      const walk = (v: unknown): void => {
        if (typeof v === 'number') numbers.push(v);
        else if (v && typeof v === 'object') Object.values(v).forEach(walk);
      };
      walk(res);
      expect(numbers).not.toContain(Number(foreign.server_seq));
      const allowedKeys = ['changeId', 'status', 'error', ...(res!.taskGroup === null ? ['taskGroup'] : [])];
      for (const key of Object.keys(res!)) expect(allowedKeys).toContain(key);
    }
    expect(await dbGroup(foreign.id)).toEqual(foreign);
  });

  it('delete de una fila viva → applied con deleted_at del reloj del servidor', async () => {
    const u = await insertUser();
    const g = await seedGroup(u);
    const [res] = await push(u, [remove(g.id, g.version)]);
    expect(res!.status).toBe('applied');
    expect(res!.taskGroup).toMatchObject({ id: g.id, version: 2 });
    const row = await dbGroup(g.id);
    expect(row!.deleted_at).not.toBeNull();
    expect(res!.taskGroup!.deletedAt).toBe(row!.deleted_iso);
    const [clock] = await main.client<{ near: boolean }[]>`
      SELECT abs(extract(epoch FROM now() - deleted_at)) < 10 AS near FROM task_groups WHERE id = ${g.id}`;
    expect(clock!.near).toBe(true);
  });

  it('delete de una fila ya borrada → unchanged con la fila borrada y sin escribir', async () => {
    const u = await insertUser();
    const g = await seedDeletedGroup(u);
    const before = await snapshot();
    const [res] = await push(u, [remove(g.id, 1)]);
    expect(res!.status).toBe('unchanged');
    expect(res!.taskGroup).toMatchObject({ id: g.id, version: g.version });
    expect(res!.taskGroup!.deletedAt).toBe(g.deleted_iso);
    expect((await snapshot()).groups).toEqual(before.groups);
  });

  it('delete de una fila que no existe → unchanged con fila null', async () => {
    const u = await insertUser();
    const [res] = await push(u, [remove(uuidv7(), 2)]);
    expect(res).toMatchObject({ status: 'unchanged', taskGroup: null });
  });

  it('delete de un id de otro usuario → no lo borra ni revela nada', async () => {
    const owner = await insertUser();
    const intruder = await insertUser();
    const foreign = await seedGroup(owner, { name: 'Secreto', colorHex: '#ABCDEF', icon: null, sortOrder: 0 });
    const [res] = await push(intruder, [remove(foreign.id, 1)]);
    expect(res!.taskGroup ?? null).toBeNull();
    expect(JSON.stringify(res)).not.toContain('Secreto');
    expect(await dbGroup(foreign.id)).toEqual(foreign);
  });

  it('fila inválida (Zod) → rejected/validation_error con la fila actual o null', async () => {
    const u = await insertUser();
    const g = await seedGroup(u);
    const newId = uuidv7();
    const res = await push(u, [
      upsert(g.id, { ...GYM, name: '   ' }, 1),
      upsert(newId, { ...GYM, colorHex: 'verde' }, null),
      upsert(uuidv7(), undefined, null),
    ]);
    expect(res.map((r) => r.status)).toEqual(['rejected', 'rejected', 'rejected']);
    expect(res.every((r) => r.error?.code === 'validation_error')).toBe(true);
    expect(res[0]!.taskGroup).toMatchObject({ id: g.id, name: 'Gimnasio', version: 1 });
    expect(res[1]!.taskGroup).toBeNull();
    expect(await dbGroup(g.id)).toEqual(g);
    expect(await dbGroup(newId)).toBeUndefined();
  });

  it('la BD rechaza la fila → rejected/validation_error y no queda nada escrito', async () => {
    const u = await insertUser();
    const g = await seedGroup(u);
    // Zod admite cualquier entero ≥ 0, pero la columna es integer: la BD lo rechaza.
    const [res] = await push(u, [upsert(g.id, { ...GYM, sortOrder: 2 ** 31 }, 1)]);
    expect(res).toMatchObject({ status: 'rejected', error: { code: 'validation_error' } });
    expect(res!.taskGroup).toMatchObject({ id: g.id, sortOrder: 0, version: 1 });
    expect(await dbGroup(g.id)).toEqual(g);
  });

  it('entidad desconocida → rejected/validation_error', async () => {
    const u = await insertUser();
    const [res] = await push(u, [{ changeId: uuidv7(), entity: 'note', op: 'delete', id: uuidv7(), baseVersion: 1 }]);
    expect(res).toMatchObject({ status: 'rejected', error: { code: 'validation_error' } });
  });
});

describe('idempotencia (research R6, SC-003)', () => {
  it('repetir un push completo deja la BD idéntica y responde duplicate a todo', async () => {
    const u = await insertUser();
    const live = await seedGroup(u);
    const doomed = await seedGroup(u, WORK);
    const batch = [
      upsert(uuidv7(), { name: 'Casa', colorHex: '#ef4444', icon: 'home', sortOrder: 2 }, null),
      upsert(live.id, { ...GYM, name: 'Gym' }, live.version),
      remove(doomed.id, doomed.version),
      upsert(live.id, { ...GYM, name: 'Gym' }, 2), // unchanged
      remove(uuidv7(), 3), // unchanged, null
      upsert(uuidv7(), GYM, 9), // gone, null
    ];
    const first = await push(u, batch);
    expect(first.map((r) => r.status)).toEqual(['applied', 'applied', 'applied', 'unchanged', 'unchanged', 'gone']);
    const before = await snapshot();

    const second = await push(u, batch);
    expect(second.map((r) => r.status)).toEqual(Array(batch.length).fill('duplicate'));
    expect(second.map((r) => r.changeId)).toEqual(batch.map((c) => c.changeId));
    expect(await snapshot()).toEqual(before);
    // La respuesta repetida trae la fila actual (o null si no existe).
    expect(second[1]!.taskGroup).toEqual(first[3]!.taskGroup);
    expect(second[4]!.taskGroup).toBeNull();
    expect(second[5]!.taskGroup).toBeNull();
  });

  it('un reintento tardío no pisa una escritura posterior de otro dispositivo', async () => {
    const u = await insertUser();
    const g = await seedGroup(u);
    const lost = upsert(g.id, { ...GYM, name: 'Desde A' }, 1);
    await push(u, [lost]); // A sube; la respuesta se pierde
    await push(u, [upsert(g.id, { ...GYM, name: 'Desde B' }, 2)]); // B escribe después
    const [res] = await push(u, [lost]); // A reintenta
    expect(res!.status).toBe('duplicate');
    expect(res!.taskGroup).toMatchObject({ name: 'Desde B', version: 3 });
    expect(await dbGroup(g.id)).toMatchObject({ name: 'Desde B', version: 3 });
  });

  it('solo se registran los cambios no rechazados; un rechazado se puede reenviar', async () => {
    const u = await insertUser();
    const bad = upsert(uuidv7(), { ...GYM, name: '' }, null);
    expect((await push(u, [bad]))[0]!.status).toBe('rejected');
    expect(await changeCount()).toBe(0);
    expect((await push(u, [bad]))[0]!.status).toBe('rejected');
    const ok = upsert(uuidv7(), GYM, null);
    await push(u, [ok]);
    const rows = await main.client`SELECT change_id, user_id, entity, row_id FROM sync_changes`;
    expect([...rows]).toEqual([{ change_id: ok.changeId, user_id: u, entity: 'taskGroup', row_id: ok.id }]);
  });

  it('changeId repetido con otra fila u otra entidad → rejected', async () => {
    const u = await insertUser();
    const first = upsert(uuidv7(), GYM, null);
    await push(u, [first]);
    const before = await snapshot();
    const res = await push(u, [
      upsert(uuidv7(), WORK, null, first.changeId),
      { changeId: first.changeId, entity: 'task', op: 'delete', id: first.id, baseVersion: 1 },
    ]);
    expect(res.map((r) => r.status)).toEqual(['rejected', 'rejected']);
    expect(res[0]!.taskGroup ?? null).toBeNull();
    expect(await snapshot()).toEqual(before);
  });

  it('changeId usado por otro usuario → rejected sin revelar su fila', async () => {
    const owner = await insertUser();
    const intruder = await insertUser();
    const stolen = upsert(uuidv7(), { name: 'Secreto', colorHex: '#ABCDEF', icon: null, sortOrder: 0 }, null);
    await push(owner, [stolen]);
    const before = await snapshot();
    const [res] = await push(intruder, [stolen]);
    expect(res!.status).toBe('rejected');
    expect(res!.taskGroup ?? null).toBeNull();
    expect(JSON.stringify(res)).not.toContain('Secreto');
    expect(await snapshot()).toEqual(before);
  });
});

describe('lotes', () => {
  it('crear, editar y borrar la misma fila en un lote', async () => {
    const u = await insertUser();
    const id = uuidv7();
    const res = await push(u, [upsert(id, GYM, null), upsert(id, WORK, 1), remove(id, 2)]);
    expect(res.map((r) => r.status)).toEqual(['applied', 'applied', 'applied']);
    expect(res.map((r) => r.taskGroup!.version)).toEqual([1, 2, 3]);
    expect(res[1]!.taskGroup).toMatchObject({ name: 'Trabajo', deletedAt: null });
    expect(res[2]!.taskGroup!.deletedAt).not.toBeNull();
    const seqs = res.map((r) => r.taskGroup!.serverSeq);
    expect([...seqs].sort((a, b) => a - b)).toEqual(seqs);
    expect(await dbGroup(id)).toMatchObject({ name: 'Trabajo', version: 3 });
  });

  it('un cambio inválido en medio no impide los demás; resultados en el mismo orden', async () => {
    const u = await insertUser();
    const a = uuidv7();
    const b = uuidv7();
    const batch = [
      upsert(a, GYM, null),
      upsert(uuidv7(), { ...GYM, sortOrder: 2 ** 31 }, null), // lo rechaza la BD
      upsert(uuidv7(), { ...GYM, name: 'x'.repeat(81) }, null), // lo rechaza Zod
      upsert(b, WORK, null),
    ];
    const res = await push(u, batch);
    expect(res.map((r) => r.changeId)).toEqual(batch.map((c) => c.changeId));
    expect(res.map((r) => r.status)).toEqual(['applied', 'rejected', 'rejected', 'applied']);
    expect(await dbGroup(a)).toBeDefined();
    expect(await dbGroup(b)).toBeDefined();
    expect(Number((await main.client<{ n: string }[]>`SELECT count(*) AS n FROM task_groups`)[0]!.n)).toBe(2);
  });
});

describe('cerrojo por usuario (research R2)', () => {
  it('espera al cerrojo del usuario antes de escribir nada', async () => {
    const u = await insertUser();
    const holder = createDb(testDatabaseUrl(), { max: 1, onnotice: () => {} });
    let release!: () => void;
    const released = new Promise<void>((r) => (release = r));
    try {
      let locked!: () => void;
      const isLocked = new Promise<void>((r) => (locked = r));
      const holding = holder.client.begin(async (tx) => {
        await tx`SELECT sync_lock_user(${u}::uuid)`;
        locked();
        await released;
      });
      await isLocked;

      let done = false;
      const id = uuidv7();
      const pending = push(u, [upsert(id, GYM, null)]).finally(() => (done = true));
      pending.catch(() => {});

      const deadline = Date.now() + 5000;
      let waiting = 0;
      while (Date.now() < deadline) {
        const [row] = await main.client<{ n: string }[]>`
          SELECT count(*) AS n FROM pg_stat_activity WHERE wait_event = 'advisory'`;
        waiting = Number(row!.n);
        if (waiting > 0 || done) break;
        await new Promise((r) => setTimeout(r, 20));
      }
      expect(done).toBe(false);
      expect(waiting).toBeGreaterThan(0);
      expect(await dbGroup(id)).toBeUndefined();

      release();
      await holding;
      const [res] = await pending;
      expect(res!.status).toBe('applied');
    } finally {
      release();
      await holder.client.end();
    }
  });
});

// Spec 006 (contracts/api.md §1, research R14): el campo es opcional en la entrada para que los
// cambios encolados por una app anterior no pisen lo que otro dispositivo desmarcó.
describe('isVisibleInWidget del grupo', () => {
  const stored = async (id: string) =>
    (await main.client<{ is_visible_in_widget: boolean }[]>`
      SELECT is_visible_in_widget FROM task_groups WHERE id = ${id}`)[0]?.is_visible_in_widget;

  /** Grupo del usuario guardado como oculto en el widget. */
  async function seedHidden(u: string) {
    const id = uuidv7();
    const [res] = await push(u, [upsert(id, { ...GYM, isVisibleInWidget: false }, null)]);
    expect(res!.status).toBe('applied');
    return id;
  }

  it.each([
    ['sin el campo', {}],
    ['con null', { isVisibleInWidget: null }],
  ])('alta %s → visible', async (_name, extra) => {
    const u = await insertUser();
    const id = uuidv7();
    const [res] = await push(u, [upsert(id, { ...GYM, ...extra }, null)]);
    expect(res!.status).toBe('applied');
    expect(res!.taskGroup).toMatchObject({ isVisibleInWidget: true });
    expect(await stored(id)).toBe(true);
  });

  it.each([
    ['sin el campo', {}],
    ['con null', { isVisibleInWidget: null }],
  ])('edición %s conserva un false guardado', async (_name, extra) => {
    const u = await insertUser();
    const id = await seedHidden(u);
    const [res] = await push(u, [upsert(id, { ...WORK, ...extra }, 1)]);
    expect(res!.status).toBe('applied');
    expect(res!.taskGroup).toMatchObject({ name: 'Trabajo', isVisibleInWidget: false });
    expect(await stored(id)).toBe(false);
  });

  it('false y true se aplican, también si es lo único que cambia', async () => {
    const u = await insertUser();
    const g = await seedGroup(u);
    const [hidden] = await push(u, [upsert(g.id, { ...GYM, isVisibleInWidget: false }, 1)]);
    expect(hidden).toMatchObject({ status: 'applied', taskGroup: { isVisibleInWidget: false, version: 2 } });
    expect(await stored(g.id)).toBe(false);
    const [shown] = await push(u, [upsert(g.id, { ...GYM, isVisibleInWidget: true }, 2)]);
    expect(shown).toMatchObject({ status: 'applied', taskGroup: { isVisibleInWidget: true, version: 3 } });
    expect(await stored(g.id)).toBe(true);
  });

  it.each([
    ['igual', { isVisibleInWidget: false }],
    ['ausente', {}],
    ['null', { isVisibleInWidget: null }],
  ])('mismo contenido con el campo %s → unchanged', async (_name, extra) => {
    const u = await insertUser();
    const id = await seedHidden(u);
    const [res] = await push(u, [upsert(id, { ...GYM, ...extra }, 1)]);
    expect(res).toMatchObject({ status: 'unchanged', taskGroup: { version: 1, isVisibleInWidget: false } });
  });

  it('un valor no booleano rechaza solo ese cambio', async () => {
    const u = await insertUser();
    const g = await seedGroup(u);
    const other = uuidv7();
    const res = await push(u, [
      upsert(g.id, { ...GYM, isVisibleInWidget: 'no' }, 1),
      upsert(uuidv7(), { ...WORK, isVisibleInWidget: 0 }, null),
      upsert(other, { ...WORK, isVisibleInWidget: false }, null),
    ]);
    expect(res.map((r) => r.status)).toEqual(['rejected', 'rejected', 'applied']);
    expect(res[0]).toMatchObject({ error: { code: 'validation_error' }, taskGroup: { version: 1 } });
    expect(await stored(g.id)).toBe(true);
    expect(await stored(other)).toBe(false);
  });
});
