// PATCH /groups/{groupId}/privacy (T005; contracts/api.md §2, research R5). Test-primero (principio
// VII) contra PostgreSQL real: cambia la privacidad del grupo con red, sube version y server_seq y
// llega a los demás dispositivos por el pull; sin cambios no toca la fila; grupo ajeno, borrado o
// inexistente dan el mismo 404; avisa al notificador como un push. Guardia (R13): el push no puede
// cambiar isVisibleToFriends ni privateScheduleMode, ni en un alta ni en una edición atrasada.
import { v7 as uuidv7 } from 'uuid';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { Database } from '../../src/db/client.js';
import type { PushNotifier } from '../../src/push/notifier.js';
import { freshIp, loginBody, registerAccount, type Account } from '../support/accounts.js';
import { buildTestApp, type TestApp } from '../support/app.js';
import { setupTestDb, truncateAll } from '../support/db.js';
import { FakeClock } from '../support/fake-clock.js';
import { bearer, getJson, patchJson, postJson } from '../support/http.js';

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

const NOT_FOUND = '{"error":{"code":"not_found","message":"No encontrado."}}';
const GYM = { name: 'Gimnasio', colorHex: '#22C55E', icon: 'fitness_center', sortOrder: 0 };

class RecordingNotifier implements PushNotifier {
  calls: [string, string][] = [];
  notify(userId: string, emitterFamilyId: string): Promise<void> {
    this.calls.push([userId, emitterFamilyId]);
    return Promise.resolve();
  }
}

interface GroupRow {
  id: string;
  name: string;
  isVisibleToFriends: boolean;
  privateScheduleMode: string;
  version: number;
  serverSeq: number;
  updatedAt: string;
  [k: string]: unknown;
}

const upsert = (id: string, taskGroup: unknown, baseVersion: number | null = null) => ({
  changeId: uuidv7(),
  entity: 'taskGroup',
  op: 'upsert',
  id,
  baseVersion,
  taskGroup,
});

async function push(t: TestApp, a: Account, changes: unknown[]) {
  const res = await postJson(t.app, '/sync/push', { changes }, bearer(a.accessToken));
  expect(res.status).toBe(200);
  return ((await res.json()) as { results: { status: string; taskGroup?: GroupRow }[] }).results;
}

async function createGroup(t: TestApp, a: Account, fields: Record<string, unknown> = {}): Promise<GroupRow> {
  const id = uuidv7();
  const [r] = await push(t, a, [upsert(id, { ...GYM, ...fields })]);
  expect(r!.status).toBe('applied');
  return r!.taskGroup!;
}

const patchPrivacy = (t: TestApp, a: Account, groupId: string, body: unknown) =>
  patchJson(t.app, `/groups/${groupId}/privacy`, body, bearer(a.accessToken));

async function dbGroup(id: string) {
  const [r] = await sql<{ is_visible_to_friends: boolean; private_schedule_mode: string; version: number; server_seq: string }[]>`
    SELECT is_visible_to_friends, private_schedule_mode, version, server_seq FROM task_groups WHERE id = ${id}`;
  return r!;
}

async function familyOf(a: Account): Promise<string> {
  const [row] = await sql<{ family_id: string }[]>`SELECT family_id FROM sessions WHERE device_id = ${a.deviceId}`;
  return row!.family_id;
}

async function setup() {
  const notifier = new RecordingNotifier();
  const t = buildTestApp({ db, syncNotifier: notifier });
  const ana = await registerAccount(t, 'ana@example.com');
  return { t, ana, notifier };
}

describe('PATCH /groups/{groupId}/privacy', () => {
  it('sin sesión: 401', async () => {
    const { t } = await setup();
    expect((await patchJson(t.app, `/groups/${uuidv7()}/privacy`, { isVisibleToFriends: true })).status).toBe(401);
  });

  it('un grupo nuevo es no visible y OCUPADO, y TaskGroupRow lleva los dos campos', async () => {
    const { t, ana } = await setup();
    const g = await createGroup(t, ana);
    expect(g).toMatchObject({ isVisibleToFriends: false, privateScheduleMode: 'BUSY' });
  });

  it('cambia cada campo y los dos a la vez; cada cambio sube version y server_seq', async () => {
    const { t, ana } = await setup();
    const g = await createGroup(t, ana);

    let res = await patchPrivacy(t, ana, g.id, { isVisibleToFriends: true });
    expect(res.status).toBe(200);
    const a = ((await res.json()) as { taskGroup: GroupRow }).taskGroup;
    expect(a).toMatchObject({ id: g.id, name: 'Gimnasio', isVisibleToFriends: true, privateScheduleMode: 'BUSY', version: g.version + 1 });
    expect(a.serverSeq).toBeGreaterThan(g.serverSeq);

    // HIDDEN sin ser visible: se guarda (el modo solo actúa si el grupo no es visible).
    res = await patchPrivacy(t, ana, g.id, { isVisibleToFriends: false, privateScheduleMode: 'HIDDEN' });
    expect(res.status).toBe(200);
    const b = ((await res.json()) as { taskGroup: GroupRow }).taskGroup;
    expect(b).toMatchObject({ isVisibleToFriends: false, privateScheduleMode: 'HIDDEN', version: a.version + 1 });
    expect(b.serverSeq).toBeGreaterThan(a.serverSeq);

    res = await patchPrivacy(t, ana, g.id, { privateScheduleMode: 'BUSY' });
    const c = ((await res.json()) as { taskGroup: GroupRow }).taskGroup;
    expect(c).toMatchObject({ isVisibleToFriends: false, privateScheduleMode: 'BUSY', version: b.version + 1 });

    expect(await dbGroup(g.id)).toMatchObject({ is_visible_to_friends: false, private_schedule_mode: 'BUSY', version: c.version });
  });

  it('sin cambios: 200 con la fila tal cual, sin tocar version, server_seq ni updated_at, y sin aviso', async () => {
    const { t, ana, notifier } = await setup();
    const g = await createGroup(t, ana);
    const calls = notifier.calls.length;
    const res = await patchPrivacy(t, ana, g.id, { isVisibleToFriends: false, privateScheduleMode: 'BUSY' });
    expect(res.status).toBe(200);
    expect(((await res.json()) as { taskGroup: GroupRow }).taskGroup).toEqual(g);
    expect(notifier.calls.length).toBe(calls);
  });

  it('otro dispositivo de la cuenta recibe el cambio en el pull con los dos campos', async () => {
    const { t, ana } = await setup();
    const g = await createGroup(t, ana);
    const login = await postJson(t.app, '/auth/login', loginBody(ana, { id: uuidv7(), platform: 'android', name: 'Móvil' }), freshIp());
    const other = ((await login.json()) as { tokens: { accessToken: string } }).tokens.accessToken;

    await patchPrivacy(t, ana, g.id, { isVisibleToFriends: true, privateScheduleMode: 'HIDDEN' });

    const pull = await getJson(t.app, `/sync/pull?since=${g.serverSeq}`, bearer(other));
    expect(pull.status).toBe(200);
    const groups = ((await pull.json()) as { taskGroups: GroupRow[] }).taskGroups;
    expect(groups).toHaveLength(1);
    expect(groups[0]).toMatchObject({ id: g.id, isVisibleToFriends: true, privateScheduleMode: 'HIDDEN' });
  });

  it('avisa a los otros dispositivos con el usuario y la familia del token', async () => {
    const { t, ana, notifier } = await setup();
    const g = await createGroup(t, ana);
    notifier.calls = [];
    await patchPrivacy(t, ana, g.id, { isVisibleToFriends: true });
    expect(notifier.calls).toEqual([[ana.userId, await familyOf(ana)]]);
  });

  it('grupo de otra cuenta, borrado, inexistente o id mal formado: el mismo 404, sin tocar nada', async () => {
    const { t, ana } = await setup();
    const luis = await registerAccount(t, 'luis@example.com');
    const ajeno = await createGroup(t, luis);
    const borrado = await createGroup(t, ana);
    const [del] = await push(t, ana, [{ changeId: uuidv7(), entity: 'taskGroup', op: 'delete', id: borrado.id, baseVersion: borrado.version }]);
    expect(del!.status).toBe('applied');
    const antes = await dbGroup(ajeno.id);
    const antesBorrado = await dbGroup(borrado.id);

    const bodies: string[] = [];
    const headers: string[] = [];
    for (const id of [ajeno.id, borrado.id, uuidv7(), 'no-es-un-uuid']) {
      const res = await patchPrivacy(t, ana, id, { isVisibleToFriends: true });
      expect(res.status, id).toBe(404);
      headers.push(JSON.stringify([...res.headers.entries()].filter(([k]) => k !== 'date').sort()));
      expect(res.headers.get('content-type')).toMatch(/^application\/json/);
      bodies.push(await res.text());
    }
    expect(new Set(bodies)).toEqual(new Set([NOT_FOUND]));
    expect(new Set(headers)).toHaveProperty('size', 1);
    expect(await dbGroup(ajeno.id)).toEqual(antes);
    expect(await dbGroup(borrado.id)).toEqual(antesBorrado);
  });

  it('el 404 pasa por socialNotFound: no sale antes del suelo de tiempo (reloj falso)', async () => {
    const clock = new FakeClock();
    const t = buildTestApp({ db, timing: { clock, floorMs: 50 } });
    const ana = await registerAccount(t, 'ana@example.com');
    const g = await createGroup(t, ana);
    clock.sleeps = [];
    expect((await patchPrivacy(t, ana, uuidv7(), { isVisibleToFriends: true })).status).toBe(404);
    expect(clock.sleeps).toEqual([50]);
    clock.sleeps = [];
    expect((await patchPrivacy(t, ana, g.id, { isVisibleToFriends: true })).status).toBe(200);
    expect(clock.sleeps).toEqual([]);
  });

  it('sesión viva (R11): tras cerrar sesión en todos, el token de acceso aún válido recibe 401 y no cambia nada', async () => {
    const { t, ana } = await setup();
    const g = await createGroup(t, ana);
    expect((await postJson(t.app, '/auth/logout-all', undefined, bearer(ana.accessToken))).status).toBe(204);
    expect((await patchPrivacy(t, ana, g.id, { isVisibleToFriends: true })).status).toBe(401);
    expect(await dbGroup(g.id)).toMatchObject({ is_visible_to_friends: false, version: g.version });
  });

  it('límite socialWrite (R10): el cambio 31 en un minuto da 429 con Retry-After, antes de consultar nada', async () => {
    const { t, ana } = await setup();
    const g = await createGroup(t, ana);
    for (let i = 0; i < 30; i++) {
      expect((await patchPrivacy(t, ana, g.id, { isVisibleToFriends: i % 2 === 0 })).status).toBe(200);
    }
    for (const id of [g.id, uuidv7()]) {
      const res = await patchPrivacy(t, ana, id, { isVisibleToFriends: true });
      expect(res.status).toBe(429);
      expect(res.headers.get('retry-after')).toMatch(/^\d+$/);
    }
  });

  it('cuerpo vacío, modo no válido o tipo no booleano: 422', async () => {
    const { t, ana } = await setup();
    const g = await createGroup(t, ana);
    for (const body of [{}, { privateScheduleMode: 'OTHER' }, { privateScheduleMode: 'busy' }, { isVisibleToFriends: 'true' }, { isVisibleToFriends: null }]) {
      const res = await patchPrivacy(t, ana, g.id, body);
      expect(res.status, JSON.stringify(body)).toBe(422);
      expect(((await res.json()) as { error: { code: string } }).error.code).toBe('validation_error');
    }
    expect(await dbGroup(g.id)).toMatchObject({ is_visible_to_friends: false, private_schedule_mode: 'BUSY', version: g.version });
  });
});

describe('guardia: el push no toca la privacidad del grupo', () => {
  it('un alta con isVisibleToFriends: true y privateScheduleMode: HIDDEN queda no visible y OCUPADO', async () => {
    const { t, ana } = await setup();
    const g = await createGroup(t, ana, { isVisibleToFriends: true, privateScheduleMode: 'HIDDEN' });
    expect(g).toMatchObject({ isVisibleToFriends: false, privateScheduleMode: 'BUSY' });
    expect(await dbGroup(g.id)).toMatchObject({ is_visible_to_friends: false, private_schedule_mode: 'BUSY' });
  });

  it('una edición con los campos de privacidad no los cambia', async () => {
    const { t, ana } = await setup();
    const g = await createGroup(t, ana);
    await patchPrivacy(t, ana, g.id, { isVisibleToFriends: true });
    const current = (await dbGroup(g.id)).version;
    const [r] = await push(t, ana, [
      upsert(g.id, { ...GYM, name: 'Gym', isVisibleToFriends: false, privateScheduleMode: 'HIDDEN' }, current),
    ]);
    expect(r!.status).toBe('applied');
    expect(r!.taskGroup).toMatchObject({ name: 'Gym', isVisibleToFriends: true, privateScheduleMode: 'BUSY' });
    expect(await dbGroup(g.id)).toMatchObject({ is_visible_to_friends: true, private_schedule_mode: 'BUSY' });
  });

  it('un dispositivo atrasado que renombra el grupo (baseVersion antigua) no deshace la privacidad', async () => {
    const { t, ana } = await setup();
    const g = await createGroup(t, ana);
    // Otro dispositivo oculta el grupo.
    await patchPrivacy(t, ana, g.id, { isVisibleToFriends: true });
    await patchPrivacy(t, ana, g.id, { isVisibleToFriends: false, privateScheduleMode: 'HIDDEN' });
    // El atrasado aún cree que va por la versión 1 y sube la fila entera.
    const [r] = await push(t, ana, [upsert(g.id, { ...GYM, name: 'Gimnasio nuevo' }, g.version)]);
    expect(r!.status).toBe('conflict'); // gana el último en llegar: el nombre se aplica
    expect(r!.taskGroup).toMatchObject({ name: 'Gimnasio nuevo', isVisibleToFriends: false, privateScheduleMode: 'HIDDEN' });
    expect(await dbGroup(g.id)).toMatchObject({ is_visible_to_friends: false, private_schedule_mode: 'HIDDEN' });
  });
});
