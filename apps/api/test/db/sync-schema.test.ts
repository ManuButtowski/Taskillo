// Esquema de sincronización de la spec 002 (data-model.md, "Migración 0001" y "Migración 0002")
// contra un PostgreSQL real: restricciones, índices y el disparador común sync_touch().
import { randomUUID } from 'node:crypto';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { Database } from '../../src/db/client.js';
import { setupTestDb, truncateAll } from '../support/db.js';

const ARGON = '$argon2id$v=19$m=19456,t=2,p=1$c2FsdA$aGFzaA';

let db: Database;
let sql: Database['client'];

async function expectViolation(query: Promise<unknown>, constraint: string) {
  await expect(query).rejects.toMatchObject({ constraint_name: constraint });
}

let userCounter = 0;
async function insertUser() {
  const id = randomUUID();
  const username = `sync_user_${++userCounter}`;
  await sql`INSERT INTO users (id, email, password_hash, username, display_name)
            VALUES (${id}, ${`${username}@example.com`}, ${ARGON}, ${username}, ${'Nombre'})`;
  return id;
}

interface GroupRow {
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
  server_seq: string; // bigint y fechas llegan como texto (cliente de Drizzle)
}

function insertGroup(
  userId: string,
  fields: { id?: string; name?: string; colorHex?: string; icon?: string | null; sortOrder?: number } = {},
) {
  const id = fields.id ?? randomUUID();
  return sql<GroupRow[]>`
    INSERT INTO task_groups (id, user_id, name, color_hex, icon, sort_order)
    VALUES (${id}, ${userId}, ${fields.name ?? 'Casa'}, ${fields.colorHex ?? '#3B82F6'},
            ${fields.icon === undefined ? null : fields.icon}, ${fields.sortOrder ?? 0})
    RETURNING *`;
}

// Las fechas se comparan en SQL para no perder los microsegundos de timestamptz.
async function isAfter(a: string, b: string): Promise<boolean> {
  const [row] = await sql<{ ok: boolean }[]>`SELECT ${a}::timestamptz > ${b}::timestamptz AS ok`;
  return row!.ok;
}

async function sameInstant(a: string, b: string): Promise<boolean> {
  const [row] = await sql<{ ok: boolean }[]>`SELECT ${a}::timestamptz = ${b}::timestamptz AS ok`;
  return row!.ok;
}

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

describe('migración 0001: objetos', () => {
  it('crea la secuencia sync_seq de tipo bigint', async () => {
    const [seq] = await sql`SELECT data_type FROM information_schema.sequences
                            WHERE sequence_schema = 'public' AND sequence_name = 'sync_seq'`;
    expect(seq?.data_type).toBe('bigint');
  });

  it('crea las tablas task_groups, sync_changes y sync_purge_marks', async () => {
    const tables = await sql`SELECT table_name FROM information_schema.tables
                             WHERE table_schema = 'public'
                               AND table_name IN ('task_groups', 'sync_changes', 'sync_purge_marks')
                             ORDER BY table_name`;
    expect(tables.map((t) => t.table_name)).toEqual(['sync_changes', 'sync_purge_marks', 'task_groups']);
  });

  it('fija los nombres de restricciones del modelo', async () => {
    const rows = await sql`SELECT conname FROM pg_constraint c
                           JOIN pg_namespace n ON n.oid = c.connamespace
                           WHERE n.nspname = 'public'`;
    expect(rows.map((r) => r.conname)).toEqual(
      expect.arrayContaining([
        'task_groups_pkey',
        'task_groups_user_id_fkey',
        'task_groups_name_chk',
        'task_groups_color_hex_chk',
        'task_groups_icon_chk',
        'task_groups_sort_order_chk',
        'task_groups_version_chk',
        'sync_changes_pkey',
        'sync_changes_user_id_fkey',
        'sync_purge_marks_pkey',
        'sync_purge_marks_user_id_fkey',
        'sync_purge_marks_seq_chk',
      ]),
    );
  });

  it('fija los índices del modelo, con el de purga parcial', async () => {
    const indexes = await sql`SELECT indexname, indexdef FROM pg_indexes WHERE schemaname = 'public'`;
    const byName = Object.fromEntries(indexes.map((i) => [i.indexname, i.indexdef as string]));
    expect(Object.keys(byName)).toEqual(
      expect.arrayContaining([
        'idx_task_groups_sync',
        'idx_task_groups_purge',
        'idx_sync_changes_user',
        'idx_sync_changes_received',
      ]),
    );
    expect(byName.idx_task_groups_sync).toMatch(/\(user_id, server_seq\)$/);
    expect(byName.idx_task_groups_sync).not.toMatch(/ WHERE /);
    expect(byName.idx_task_groups_purge).toMatch(/\(deleted_at\) WHERE \(deleted_at IS NOT NULL\)$/);
    expect(byName.idx_sync_changes_user).toMatch(/\(user_id\)$/);
    expect(byName.idx_sync_changes_received).toMatch(/\(received_at\)$/);
  });

  it('las fechas de las tablas nuevas son timestamptz', async () => {
    const cols = await sql`SELECT table_name || '.' || column_name AS col, data_type
                           FROM information_schema.columns
                           WHERE table_schema = 'public'
                             AND table_name IN ('task_groups', 'sync_changes', 'sync_purge_marks')
                             AND data_type LIKE 'timestamp%'`;
    expect(cols.map((c) => c.col).sort()).toEqual(
      [
        'sync_changes.received_at',
        'sync_purge_marks.purged_at',
        'task_groups.created_at',
        'task_groups.deleted_at',
        'task_groups.updated_at',
      ].sort(),
    );
    for (const c of cols) expect(c.data_type, c.col).toBe('timestamp with time zone');
  });

  it('task_groups.id no tiene DEFAULT y server_seq sale de sync_seq', async () => {
    const cols = await sql`SELECT column_name, column_default FROM information_schema.columns
                           WHERE table_schema = 'public' AND table_name = 'task_groups'`;
    const byName = Object.fromEntries(cols.map((c) => [c.column_name, c.column_default as string | null]));
    expect(byName.id).toBeNull();
    expect(byName.server_seq).toMatch(/nextval\('sync_seq'/);
  });

  // Las columnas de privacidad del grupo llegan con la spec 008 (migración 0007;
  // test/db/social-schema.test.ts). Las de FR-014 (timeline y fotos) llegan con la spec 009 (migración
  // 0008; test/db/timeline-schema.test.ts), solo en task_completions.
  it('las columnas de privacidad del grupo están solo en task_groups; las de FR-014, solo en task_completions', async () => {
    const cols = await sql`SELECT table_name || '.' || column_name AS col FROM information_schema.columns
                           WHERE table_schema = 'public'
                             AND column_name IN ('is_visible_to_friends', 'private_schedule_mode')
                           ORDER BY 1`;
    expect(cols.map((c) => c.col)).toEqual(['task_groups.is_visible_to_friends', 'task_groups.private_schedule_mode']);
    const social = await sql`SELECT table_name || '.' || column_name AS col FROM information_schema.columns
                             WHERE table_schema = 'public'
                               AND column_name IN ('comment', 'photo_key', 'published_at', 'post_id')
                             ORDER BY 1`;
    expect(social.map((c) => c.col)).toEqual([
      'hidden_posts.post_id',
      'post_comments.post_id',
      'post_likes.post_id',
      'task_completions.comment',
      'task_completions.photo_key',
      'task_completions.post_id',
      'task_completions.published_at',
    ]);
  });
});

describe('task_groups: restricciones', () => {
  it('aplica los valores por defecto de color y orden', async () => {
    const userId = await insertUser();
    const [row] = await sql<GroupRow[]>`
      INSERT INTO task_groups (id, user_id, name) VALUES (${randomUUID()}, ${userId}, 'Casa') RETURNING *`;
    expect(row?.color_hex).toBe('#3B82F6');
    expect(row?.sort_order).toBe(0);
    expect(row?.icon).toBeNull();
    expect(row?.deleted_at).toBeNull();
  });

  it('el nombre no puede estar vacío ni tener espacios al borde', async () => {
    const userId = await insertUser();
    await expectViolation(insertGroup(userId, { name: '' }), 'task_groups_name_chk');
    await expectViolation(insertGroup(userId, { name: ' Casa' }), 'task_groups_name_chk');
    await expectViolation(insertGroup(userId, { name: 'Casa ' }), 'task_groups_name_chk');
  });

  it('el nombre admite hasta 80 caracteres y rechaza 81', async () => {
    const userId = await insertUser();
    await insertGroup(userId, { name: 'ñ'.repeat(80) });
    // varchar(80) rechaza antes que el CHECK: 22001 = string_data_right_truncation.
    await expect(insertGroup(userId, { name: 'a'.repeat(81) })).rejects.toMatchObject({ code: '22001' });
  });

  it('el color se guarda en mayúsculas: #rrggbb en minúsculas se rechaza en la BD', async () => {
    const userId = await insertUser();
    await expectViolation(insertGroup(userId, { colorHex: '#3b82f6' }), 'task_groups_color_hex_chk');
    await expectViolation(insertGroup(userId, { colorHex: '3B82F6A' }), 'task_groups_color_hex_chk');
    await expectViolation(insertGroup(userId, { colorHex: '#3B82FG' }), 'task_groups_color_hex_chk');
    await insertGroup(userId, { colorHex: '#00FFAA' });
  });

  it('el icono solo admite [a-z0-9_] de 1 a 50', async () => {
    const userId = await insertUser();
    await expectViolation(insertGroup(userId, { icon: 'Star' }), 'task_groups_icon_chk');
    await expectViolation(insertGroup(userId, { icon: '' }), 'task_groups_icon_chk');
    await expectViolation(insertGroup(userId, { icon: 'con-guion' }), 'task_groups_icon_chk');
    await insertGroup(userId, { icon: 'shopping_cart_2' });
    await insertGroup(userId, { icon: null });
  });

  it('sort_order no puede ser negativo', async () => {
    const userId = await insertUser();
    await expectViolation(insertGroup(userId, { sortOrder: -1 }), 'task_groups_sort_order_chk');
    await insertGroup(userId, { sortOrder: 0 });
  });

  it('sync_purge_marks exige purged_seq > 0', async () => {
    const userId = await insertUser();
    await expectViolation(
      sql`INSERT INTO sync_purge_marks (user_id, purged_seq) VALUES (${userId}, 0)`,
      'sync_purge_marks_seq_chk',
    );
    await sql`INSERT INTO sync_purge_marks (user_id, purged_seq) VALUES (${userId}, 1)`;
  });
});

describe('disparador sync_touch()', () => {
  it('en INSERT ignora version, server_seq y created_at enviados', async () => {
    const userId = await insertUser();
    const [seq] = await sql<{ last: string }[]>`SELECT nextval('sync_seq')::text AS last`;
    const last = seq!.last;
    const [row] = await sql<GroupRow[]>`
      INSERT INTO task_groups (id, user_id, name, version, server_seq, created_at, updated_at)
      VALUES (${randomUUID()}, ${userId}, 'Casa', 99, 1, '2000-01-01T00:00:00Z', '2000-01-01T00:00:00Z')
      RETURNING *`;
    expect(row?.version).toBe(1);
    expect(BigInt(row!.server_seq)).toBeGreaterThan(BigInt(last));
    expect(await isAfter(row!.created_at, '2000-01-01T00:00:00Z')).toBe(true);
    expect(await isAfter(row!.updated_at, '2000-01-01T00:00:00Z')).toBe(true);
  });

  it('en UPDATE sube version, da un server_seq mayor, conserva created_at y cambia updated_at', async () => {
    const userId = await insertUser();
    const [first] = await insertGroup(userId);
    const [second] = await sql<GroupRow[]>`
      UPDATE task_groups SET name = 'Trabajo' WHERE id = ${first!.id} RETURNING *`;
    expect(second?.version).toBe(2);
    expect(BigInt(second!.server_seq)).toBeGreaterThan(BigInt(first!.server_seq));
    expect(await sameInstant(second!.created_at, first!.created_at)).toBe(true);
    expect(await isAfter(second!.updated_at, first!.updated_at)).toBe(true);

    const [third] = await sql<GroupRow[]>`
      UPDATE task_groups
         SET version = 50, server_seq = 1, created_at = '2000-01-01T00:00:00Z',
             updated_at = '2000-01-01T00:00:00Z'
       WHERE id = ${first!.id} RETURNING *`;
    expect(third?.version).toBe(3);
    expect(BigInt(third!.server_seq)).toBeGreaterThan(BigInt(second!.server_seq));
    expect(await sameInstant(third!.created_at, first!.created_at)).toBe(true);
    expect(await isAfter(third!.updated_at, second!.updated_at)).toBe(true);
  });

  it('falla al cambiar id o user_id', async () => {
    const userId = await insertUser();
    const otherId = await insertUser();
    const [row] = await insertGroup(userId);
    await expect(sql`UPDATE task_groups SET id = ${randomUUID()} WHERE id = ${row!.id}`).rejects.toMatchObject({
      code: '23514',
    });
    await expect(sql`UPDATE task_groups SET user_id = ${otherId} WHERE id = ${row!.id}`).rejects.toMatchObject({
      code: '23514',
    });
    const [still] = await sql<GroupRow[]>`SELECT * FROM task_groups WHERE id = ${row!.id}`;
    expect(still?.user_id).toBe(userId);
    expect(still?.version).toBe(1);
  });

  it('toda tabla con columna server_seq tiene el disparador trg_<tabla>_sync con sync_touch', async () => {
    const tables = await sql<{ table_name: string }[]>`
      SELECT c.table_name FROM information_schema.columns c
      JOIN information_schema.tables t
        ON t.table_schema = c.table_schema AND t.table_name = c.table_name
      WHERE c.table_schema = 'public' AND c.column_name = 'server_seq' AND t.table_type = 'BASE TABLE'`;
    expect(tables.map((t) => t.table_name)).toContain('task_groups');
    for (const { table_name } of tables) {
      const triggers = await sql<{ tgtype: number; tgenabled: string; fn: string }[]>`
        SELECT tg.tgtype, tg.tgenabled, p.proname AS fn
        FROM pg_trigger tg
        JOIN pg_class cl ON cl.oid = tg.tgrelid
        JOIN pg_namespace n ON n.oid = cl.relnamespace
        JOIN pg_proc p ON p.oid = tg.tgfoid
        WHERE n.nspname = 'public' AND cl.relname = ${table_name}
          AND tg.tgname = ${`trg_${table_name}_sync`} AND NOT tg.tgisinternal`;
      expect(triggers, table_name).toHaveLength(1);
      const trg = triggers[0]!;
      expect(trg.fn, table_name).toBe('sync_touch');
      expect(trg.tgenabled, table_name).toBe('O'); // activo
      // tgtype: ROW = 1, BEFORE = 2, INSERT = 4, DELETE = 8, UPDATE = 16.
      expect(trg.tgtype & 0b11111, table_name).toBe(1 | 2 | 4 | 16);
    }
  });
});

describe('borrado del usuario', () => {
  it('borra sus grupos, sus sync_changes y su marca de purga, y no los de otro usuario', async () => {
    const userId = await insertUser();
    const otherId = await insertUser();
    for (const uid of [userId, otherId]) {
      await insertGroup(uid);
      await sql`INSERT INTO sync_changes (change_id, user_id, entity, row_id)
                VALUES (${randomUUID()}, ${uid}, 'taskGroup', ${randomUUID()})`;
      await sql`INSERT INTO sync_purge_marks (user_id, purged_seq) VALUES (${uid}, 5)`;
    }
    await sql`DELETE FROM users WHERE id = ${userId}`;
    for (const table of ['task_groups', 'sync_changes', 'sync_purge_marks']) {
      const mine = await sql`SELECT 1 FROM ${sql(table)} WHERE user_id = ${userId}`;
      const theirs = await sql`SELECT 1 FROM ${sql(table)} WHERE user_id = ${otherId}`;
      expect(mine, table).toHaveLength(0);
      expect(theirs, table).toHaveLength(1);
    }
  });
});
