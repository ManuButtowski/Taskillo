// Migración 0007 de la spec 008 (data-model.md, "Servidor: migración 0007_social"; research R0, R1,
// R4 y R7) contra un PostgreSQL real: ajustes de privacidad del usuario y del grupo, `received_on`
// de los completados, las tablas friendships, user_blocks y friend_invites con todas sus
// restricciones e índices, el borrado en cascada de un usuario y el relleno de `received_on`.
import { createHash, randomUUID } from 'node:crypto';
import { cpSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { drizzle } from 'drizzle-orm/postgres-js';
import { migrate } from 'drizzle-orm/postgres-js/migrator';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { createSqlClient, type Database } from '../../src/db/client.js';
import { MIGRATIONS_FOLDER } from '../../src/migrate.js';
import {
  applyPendingMigrations,
  setupTestDb,
  setupTestDbUpTo,
  testDatabaseUrl,
  truncateAll,
} from '../support/db.js';

const ARGON = '$argon2id$v=19$m=19456,t=2,p=1$c2FsdA$aGFzaA';

type Sql = Database['client'];

async function expectViolation(query: Promise<unknown>, constraint: string) {
  await expect(query).rejects.toMatchObject({ constraint_name: constraint });
}

let userCounter = 0;
async function insertUser(sql: Sql, timezone = 'Europe/Madrid') {
  const id = randomUUID();
  const username = `social_user_${++userCounter}`;
  await sql`INSERT INTO users (id, email, password_hash, username, display_name, timezone)
            VALUES (${id}, ${`${username}@example.com`}, ${ARGON}, ${username}, ${'Nombre'}, ${timezone})`;
  return id;
}

const hash = (s: string) => createHash('sha256').update(s).digest('hex');

interface ColumnInfo {
  column_name: string;
  data_type: string;
  is_nullable: string;
  column_default: string | null;
  character_maximum_length: number | null;
}

async function columns(sql: Sql, table: string, names: string[]) {
  return sql<ColumnInfo[]>`
    SELECT column_name, data_type, is_nullable, column_default, character_maximum_length
    FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = ${table} AND column_name IN ${sql(names)}
    ORDER BY column_name`;
}

async function allColumns(sql: Sql, table: string) {
  return sql<{ column_name: string; data_type: string; is_nullable: string }[]>`
    SELECT column_name, data_type, is_nullable FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = ${table} ORDER BY ordinal_position`;
}

async function indexDef(sql: Sql, name: string): Promise<string | undefined> {
  const [row] = await sql<{ indexdef: string }[]>`
    SELECT indexdef FROM pg_indexes WHERE schemaname = 'public' AND indexname = ${name}`;
  return row?.indexdef;
}

async function foreignKey(sql: Sql, name: string) {
  const [row] = await sql<{ confdeltype: string; ref: string; cols: string[] }[]>`
    SELECT c.confdeltype, c.confrelid::regclass::text AS ref,
           (SELECT array_agg(a.attname ORDER BY k.ord) FROM unnest(c.conkey) WITH ORDINALITY k(n, ord)
              JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = k.n) AS cols
    FROM pg_constraint c WHERE c.conname = ${name} AND c.contype = 'f'`;
  return row;
}

describe('migración 0007', () => {
  let db: Database;
  let sql: Sql;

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

  describe('users: ajustes de privacidad (R5)', () => {
    it('social_enabled y share_schedule son BOOLEAN NOT NULL DEFAULT FALSE', async () => {
      expect(await columns(sql, 'users', ['social_enabled', 'share_schedule'])).toEqual([
        { column_name: 'share_schedule', data_type: 'boolean', is_nullable: 'NO', column_default: 'false', character_maximum_length: null },
        { column_name: 'social_enabled', data_type: 'boolean', is_nullable: 'NO', column_default: 'false', character_maximum_length: null },
      ]);
      const id = await insertUser(sql);
      const [row] = await sql`SELECT social_enabled, share_schedule FROM users WHERE id = ${id}`;
      expect(row).toEqual({ social_enabled: false, share_schedule: false });
    });
  });

  describe('task_groups: privacidad del grupo (R5)', () => {
    it('is_visible_to_friends BOOLEAN NOT NULL DEFAULT FALSE y private_schedule_mode VARCHAR(6) NOT NULL DEFAULT BUSY', async () => {
      expect(await columns(sql, 'task_groups', ['is_visible_to_friends', 'private_schedule_mode'])).toEqual([
        { column_name: 'is_visible_to_friends', data_type: 'boolean', is_nullable: 'NO', column_default: 'false', character_maximum_length: null },
        {
          column_name: 'private_schedule_mode',
          data_type: 'character varying',
          is_nullable: 'NO',
          column_default: "'BUSY'::character varying",
          character_maximum_length: 6,
        },
      ]);
    });

    it('un grupo nuevo es el más privado y task_groups_private_mode_chk solo admite BUSY y HIDDEN', async () => {
      const userId = await insertUser(sql);
      const insert = (mode?: string) => {
        const id = randomUUID();
        return mode === undefined
          ? sql`INSERT INTO task_groups (id, user_id, name) VALUES (${id}, ${userId}, 'Casa')
                RETURNING is_visible_to_friends, private_schedule_mode`
          : sql`INSERT INTO task_groups (id, user_id, name, private_schedule_mode) VALUES (${id}, ${userId}, 'Casa', ${mode})
                RETURNING is_visible_to_friends, private_schedule_mode`;
      };
      expect((await insert())[0]).toEqual({ is_visible_to_friends: false, private_schedule_mode: 'BUSY' });
      expect((await insert('HIDDEN'))[0]).toEqual({ is_visible_to_friends: false, private_schedule_mode: 'HIDDEN' });
      await expectViolation(insert('OTHER'), 'task_groups_private_mode_chk');
      await expectViolation(insert('busy'), 'task_groups_private_mode_chk');
    });
  });

  describe('task_completions.received_on (R4, FR-019)', () => {
    it('es DATE NOT NULL sin valor por defecto (lo escribe normalize)', async () => {
      expect(await columns(sql, 'task_completions', ['received_on'])).toEqual([
        { column_name: 'received_on', data_type: 'date', is_nullable: 'NO', column_default: null, character_maximum_length: null },
      ]);
    });
  });

  describe('friendships (R1)', () => {
    it('tiene las columnas del modelo, sin columnas de sincronización ni disparador', async () => {
      expect(await allColumns(sql, 'friendships')).toEqual([
        { column_name: 'id', data_type: 'uuid', is_nullable: 'NO' },
        { column_name: 'requester_id', data_type: 'uuid', is_nullable: 'NO' },
        { column_name: 'addressee_id', data_type: 'uuid', is_nullable: 'NO' },
        { column_name: 'status', data_type: 'character varying', is_nullable: 'NO' },
        { column_name: 'created_at', data_type: 'timestamp with time zone', is_nullable: 'NO' },
        { column_name: 'updated_at', data_type: 'timestamp with time zone', is_nullable: 'NO' },
        { column_name: 'accepted_at', data_type: 'timestamp with time zone', is_nullable: 'YES' },
      ]);
      const [def] = await sql`SELECT column_default FROM information_schema.columns
                              WHERE table_schema = 'public' AND table_name = 'friendships' AND column_name = 'id'`;
      expect(def?.column_default).toBeNull();
      const triggers = await sql`SELECT tgname FROM pg_trigger WHERE NOT tgisinternal
                                   AND tgrelid IN ('friendships'::regclass, 'user_blocks'::regclass, 'friend_invites'::regclass)`;
      expect(triggers).toEqual([]);
    });

    it('FK en cascada a users y los índices de la pareja y de cada lado', async () => {
      expect(await foreignKey(sql, 'friendships_requester_fkey')).toEqual({ confdeltype: 'c', ref: 'users', cols: ['requester_id'] });
      expect(await foreignKey(sql, 'friendships_addressee_fkey')).toEqual({ confdeltype: 'c', ref: 'users', cols: ['addressee_id'] });
      expect(await indexDef(sql, 'uq_friendships_pair')).toMatch(
        /^CREATE UNIQUE INDEX uq_friendships_pair ON public\.friendships USING btree \(LEAST\(requester_id, addressee_id\), GREATEST\(requester_id, addressee_id\)\)$/,
      );
      expect(await indexDef(sql, 'idx_friendships_requester')).toMatch(/USING btree \(requester_id, status\)$/);
      expect(await indexDef(sql, 'idx_friendships_addressee')).toMatch(/USING btree \(addressee_id, status\)$/);
    });

    it('una sola fila por pareja, en cualquier orden', async () => {
      const a = await insertUser(sql);
      const b = await insertUser(sql);
      const c = await insertUser(sql);
      const insert = (from: string, to: string) =>
        sql`INSERT INTO friendships (id, requester_id, addressee_id, status) VALUES (${randomUUID()}, ${from}, ${to}, 'pending')`;
      await insert(a, b);
      await expectViolation(insert(a, b), 'uq_friendships_pair');
      await expectViolation(insert(b, a), 'uq_friendships_pair');
      await insert(a, c);
      await insert(c, b);
    });

    it('rechaza requester = addressee, un estado fuera del conjunto y accepted_at incoherente', async () => {
      const a = await insertUser(sql);
      const b = await insertUser(sql);
      const insert = (from: string, to: string, status: string, acceptedAt: string | null = null) =>
        sql`INSERT INTO friendships (id, requester_id, addressee_id, status, accepted_at)
            VALUES (${randomUUID()}, ${from}, ${to}, ${status}, ${acceptedAt})`;
      await expectViolation(insert(a, a, 'pending'), 'friendships_not_self_chk');
      await expectViolation(insert(a, b, 'blocked'), 'friendships_status_chk');
      await expectViolation(insert(a, b, 'PENDING'), 'friendships_status_chk');
      await expectViolation(insert(a, b, 'accepted'), 'friendships_accepted_chk');
      await expectViolation(insert(a, b, 'pending', new Date().toISOString()), 'friendships_accepted_chk');
      await expectViolation(insert(a, b, 'declined', new Date().toISOString()), 'friendships_accepted_chk');
      const [row] = await sql`INSERT INTO friendships (id, requester_id, addressee_id, status, accepted_at)
                              VALUES (${randomUUID()}, ${a}, ${b}, 'accepted', now())
                              RETURNING created_at IS NOT NULL AND updated_at IS NOT NULL AS dated`;
      expect(row?.dated).toBe(true);
      await expectViolation(sql`UPDATE friendships SET status = 'declined' WHERE requester_id = ${a}`, 'friendships_accepted_chk');
      await sql`UPDATE friendships SET status = 'declined', accepted_at = NULL WHERE requester_id = ${a}`;
    });
  });

  describe('user_blocks (R1)', () => {
    it('clave (blocker_id, blocked_id), FK en cascada, no a uno mismo e índice por bloqueado', async () => {
      expect(await allColumns(sql, 'user_blocks')).toEqual([
        { column_name: 'blocker_id', data_type: 'uuid', is_nullable: 'NO' },
        { column_name: 'blocked_id', data_type: 'uuid', is_nullable: 'NO' },
        { column_name: 'created_at', data_type: 'timestamp with time zone', is_nullable: 'NO' },
      ]);
      const [pk] = await sql<{ cols: string[] }[]>`
        SELECT (SELECT array_agg(a.attname ORDER BY k.ord) FROM unnest(c.conkey) WITH ORDINALITY k(n, ord)
                  JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = k.n) AS cols
        FROM pg_constraint c WHERE c.conname = 'user_blocks_pkey' AND c.contype = 'p'`;
      expect(pk?.cols).toEqual(['blocker_id', 'blocked_id']);
      expect(await foreignKey(sql, 'user_blocks_blocker_fkey')).toEqual({ confdeltype: 'c', ref: 'users', cols: ['blocker_id'] });
      expect(await foreignKey(sql, 'user_blocks_blocked_fkey')).toEqual({ confdeltype: 'c', ref: 'users', cols: ['blocked_id'] });
      expect(await indexDef(sql, 'idx_user_blocks_blocked')).toMatch(/USING btree \(blocked_id\)$/);

      const a = await insertUser(sql);
      const b = await insertUser(sql);
      const block = (x: string, y: string) => sql`INSERT INTO user_blocks (blocker_id, blocked_id) VALUES (${x}, ${y})`;
      await expectViolation(block(a, a), 'user_blocks_not_self_chk');
      await block(a, b);
      await expectViolation(block(a, b), 'user_blocks_pkey');
      await block(b, a); // bloqueo mutuo: dos filas dirigidas
      expect(await sql`SELECT 1 FROM user_blocks`).toHaveLength(2);
    });
  });

  describe('friend_invites (R7)', () => {
    it('columnas, FK, índice parcial de las activas y restricciones', async () => {
      expect(await allColumns(sql, 'friend_invites')).toEqual([
        { column_name: 'id', data_type: 'uuid', is_nullable: 'NO' },
        { column_name: 'inviter_id', data_type: 'uuid', is_nullable: 'NO' },
        { column_name: 'token_hash', data_type: 'text', is_nullable: 'NO' },
        { column_name: 'expires_at', data_type: 'timestamp with time zone', is_nullable: 'NO' },
        { column_name: 'revoked_at', data_type: 'timestamp with time zone', is_nullable: 'YES' },
        { column_name: 'used_at', data_type: 'timestamp with time zone', is_nullable: 'YES' },
        { column_name: 'used_by', data_type: 'uuid', is_nullable: 'YES' },
        { column_name: 'created_at', data_type: 'timestamp with time zone', is_nullable: 'NO' },
      ]);
      expect(await foreignKey(sql, 'friend_invites_inviter_fkey')).toEqual({ confdeltype: 'c', ref: 'users', cols: ['inviter_id'] });
      expect(await foreignKey(sql, 'friend_invites_used_by_fkey')).toEqual({ confdeltype: 'n', ref: 'users', cols: ['used_by'] });
      expect(await indexDef(sql, 'idx_friend_invites_inviter')).toMatch(
        /USING btree \(inviter_id\) WHERE \(\(revoked_at IS NULL\) AND \(used_at IS NULL\)\)$/,
      );
      expect(await indexDef(sql, 'friend_invites_token_hash_key')).toMatch(/^CREATE UNIQUE INDEX/);
    });

    it('rechaza un hash mal formado o repetido, caducidad incoherente y used_by sin used_at', async () => {
      const a = await insertUser(sql);
      const b = await insertUser(sql);
      const insert = (f: { tokenHash?: string; expires?: string; usedAt?: string | null; usedBy?: string | null } = {}) =>
        sql`INSERT INTO friend_invites (id, inviter_id, token_hash, expires_at, used_at, used_by)
            VALUES (${randomUUID()}, ${a}, ${f.tokenHash ?? hash(randomUUID())},
                    ${f.expires ? sql`${f.expires}::timestamptz` : sql`now() + interval '7 days'`},
                    ${f.usedAt ?? null}, ${f.usedBy ?? null})`;
      await expectViolation(insert({ tokenHash: 'abc' }), 'friend_invites_token_hash_chk');
      await expectViolation(insert({ tokenHash: hash('x').toUpperCase() }), 'friend_invites_token_hash_chk');
      await expectViolation(insert({ tokenHash: `${hash('x')}0` }), 'friend_invites_token_hash_chk');
      await expectViolation(insert({ expires: '2000-01-01T00:00:00Z' }), 'friend_invites_expires_chk');
      await expectViolation(insert({ usedBy: b }), 'friend_invites_used_chk');
      await insert({ tokenHash: hash('único') });
      await expectViolation(insert({ tokenHash: hash('único') }), 'friend_invites_token_hash_key');
      await insert({ usedAt: new Date().toISOString(), usedBy: b });
      await insert({ usedAt: new Date().toISOString(), usedBy: null }); // quien la usó borró su cuenta
    });
  });

  it('borrar un usuario borra sus amistades, bloqueos e invitaciones y deja a NULL el used_by de las ajenas', async () => {
    const gone = await insertUser(sql);
    const a = await insertUser(sql);
    const b = await insertUser(sql);
    await sql`INSERT INTO friendships (id, requester_id, addressee_id, status, accepted_at) VALUES
                (${randomUUID()}, ${gone}, ${a}, 'accepted', now()),
                (${randomUUID()}, ${b}, ${gone}, 'pending', NULL),
                (${randomUUID()}, ${a}, ${b}, 'accepted', now())`;
    await sql`INSERT INTO user_blocks (blocker_id, blocked_id) VALUES (${gone}, ${b}), (${a}, ${gone}), (${b}, ${a})`;
    const foreign = randomUUID();
    await sql`INSERT INTO friend_invites (id, inviter_id, token_hash, expires_at, used_at, used_by) VALUES
                (${randomUUID()}, ${gone}, ${hash('1')}, now() + interval '7 days', NULL, NULL),
                (${foreign}, ${a}, ${hash('2')}, now() + interval '7 days', now(), ${gone})`;

    await sql`DELETE FROM users WHERE id = ${gone}`;

    const friendships = await sql`SELECT requester_id, addressee_id FROM friendships`;
    expect(friendships).toEqual([{ requester_id: a, addressee_id: b }]);
    expect(await sql`SELECT blocker_id, blocked_id FROM user_blocks`).toEqual([{ blocker_id: b, blocked_id: a }]);
    const invites = await sql`SELECT id, inviter_id, used_by, used_at IS NOT NULL AS used FROM friend_invites`;
    expect(invites).toEqual([{ id: foreign, inviter_id: a, used_by: null, used: true }]);
  });
});

describe('migración 0007: relleno de received_on', () => {
  let db: Database;
  let sql: Sql;

  beforeAll(async () => {
    db = await setupTestDbUpTo('0006_gamification');
    sql = db.client;
  });

  afterAll(async () => {
    await sql?.end();
  });

  /** Fecha de calendario de un instante en una zona IANA (Intl, independiente de PostgreSQL). */
  function dateInZone(instant: string, zone: string): string {
    const parts = new Intl.DateTimeFormat('en-CA', { timeZone: zone, year: 'numeric', month: '2-digit', day: '2-digit' })
      .formatToParts(new Date(instant));
    const v = (t: string) => parts.find((p) => p.type === t)!.value;
    return `${v('year')}-${v('month')}-${v('day')}`;
  }

  it('received_on = GREATEST(día de created_at en la zona, cup_date) sin cambiar version, server_seq ni updated_at', async () => {
    // Datos en el esquema de la 0006 (sin received_on). created_at y cup_date se fijan a mano con el
    // disparador apagado (sync_touch impone created_at = now()): un alta antigua y un revivir.
    interface Seed { id: string; zone: string; createdAt: string; cupDate: string }
    const seeds: Seed[] = [];
    const zones = ['Europe/Madrid', 'Pacific/Kiritimati', 'Pacific/Pago_Pago', 'America/New_York'];
    let n = 0;
    await sql`ALTER TABLE task_completions DISABLE TRIGGER trg_task_completions_sync`;
    for (const zone of zones) {
      const userId = await insertUser(sql, zone);
      const taskId = randomUUID();
      await sql`INSERT INTO tasks (id, user_id, title) VALUES (${taskId}, ${userId}, 'Tarea')`;
      const add = async (createdAt: string, cupDate: string, deleted: boolean) => {
        const id = randomUUID();
        const occurrenceDate = new Date(Date.UTC(2020, 0, 1) + ++n * 86_400_000).toISOString().slice(0, 10);
        await sql`INSERT INTO task_completions (id, task_id, user_id, occurrence_date, completed_at, cup_date,
                                                points_awarded, created_at, updated_at, deleted_at, version, server_seq)
                  VALUES (${id}, ${taskId}, ${userId}, ${occurrenceDate}, ${createdAt}::timestamptz, ${cupDate},
                          ${deleted ? 0 : 1}, ${createdAt}::timestamptz, ${createdAt}::timestamptz,
                          ${deleted ? sql`now()` : null}, ${3 + n}, nextval('sync_seq'))`;
        seeds.push({ id, zone, createdAt, cupDate });
      };
      // Alta alrededor de la medianoche UTC: según la zona cae en un día local u otro.
      await add('2026-12-10T23:30:00.000Z', '2026-12-09', false);
      await add('2026-12-11T00:30:00.000Z', '2026-12-05', false);
      // Revivido: alta antigua y día de copas posterior (el del revivir).
      await add('2026-11-01T12:00:00.000Z', '2026-12-12', false);
      // Desmarcado.
      await add('2026-12-01T10:00:00.000Z', '2026-12-01', true);
    }
    await sql`ALTER TABLE task_completions ENABLE TRIGGER trg_task_completions_sync`;
    const before = await sql`SELECT id, version, server_seq, updated_at FROM task_completions ORDER BY id`;

    await applyPendingMigrations();

    const rows = await sql<{ id: string; received_on: string }[]>`
      SELECT id, to_char(received_on, 'YYYY-MM-DD') AS received_on FROM task_completions`;
    expect(rows).toHaveLength(seeds.length);
    const byId = new Map(rows.map((r) => [r.id, r.received_on]));
    let fromCreated = 0;
    let fromCup = 0;
    for (const s of seeds) {
      const created = dateInZone(s.createdAt, s.zone);
      const expected = created > s.cupDate ? created : s.cupDate;
      if (created > s.cupDate) fromCreated++;
      else fromCup++;
      expect(byId.get(s.id), `${s.zone} ${s.createdAt} ${s.cupDate}`).toBe(expected);
    }
    expect(fromCreated).toBeGreaterThan(0);
    expect(fromCup).toBeGreaterThan(0);
    // Kiritimati (UTC+14) y Pago Pago (UTC−11) ven la misma alta en días distintos.
    const kiritimati = seeds.find((s) => s.zone === 'Pacific/Kiritimati' && s.createdAt.startsWith('2026-12-10'))!;
    const pagoPago = seeds.find((s) => s.zone === 'Pacific/Pago_Pago' && s.createdAt.startsWith('2026-12-10'))!;
    expect(byId.get(kiritimati.id)).toBe('2026-12-11');
    expect(byId.get(pagoPago.id)).toBe('2026-12-10');

    // El relleno no pasa por sync_touch: los dispositivos no vuelven a bajar los completados.
    expect(await sql`SELECT id, version, server_seq, updated_at FROM task_completions ORDER BY id`).toEqual(before);
    // El disparador queda encendido después de la migración.
    const [trigger] = await sql`SELECT tgenabled FROM pg_trigger WHERE tgname = 'trg_task_completions_sync'`;
    expect(trigger?.tgenabled).toBe('O');
  });
});

describe('migración 0007: atómica ante un fallo a mitad (QA bloque 1, hallazgo 2)', () => {
  let db: Database;
  let sql: Sql;

  beforeAll(async () => {
    db = await setupTestDbUpTo('0006_gamification');
    sql = db.client;
  });

  afterAll(async () => {
    await sql?.end();
  });

  it('si la 0007 falla con el disparador apagado, la base queda como en la 0006 y trg_task_completions_sync encendido', async () => {
    // Copia de las migraciones reales con un error justo después de DISABLE TRIGGER (antes del
    // ENABLE), el riesgo real: el disparador apagado para siempre. Todo debe volver atrás en la
    // misma transacción.
    const dir = mkdtempSync(join(tmpdir(), 'taskillo-0007-rota-'));
    try {
      cpSync(MIGRATIONS_FOLDER, dir, { recursive: true });
      const file = join(dir, '0007_social.sql');
      const disable = 'ALTER TABLE "task_completions" DISABLE TRIGGER "trg_task_completions_sync";--> statement-breakpoint';
      const original = readFileSync(file, 'utf8');
      expect(original).toContain(disable);
      writeFileSync(file, original.replace(disable, `${disable}\nSELECT 1/0;--> statement-breakpoint`));
      const client = createSqlClient(testDatabaseUrl(), { max: 1, onnotice: () => {} });
      try {
        await expect(migrate(drizzle(client), { migrationsFolder: dir })).rejects.toThrow();
      } finally {
        await client.end();
      }
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }

    const [trigger] = await sql`SELECT tgenabled FROM pg_trigger WHERE tgname = 'trg_task_completions_sync'`;
    expect(trigger?.tgenabled).toBe('O');
    expect(await columns(sql, 'users', ['social_enabled', 'share_schedule'])).toEqual([]);
    expect(await columns(sql, 'task_completions', ['received_on'])).toEqual([]);
    const [tables] = await sql<{ n: number }[]>`
      SELECT count(*)::int AS n FROM pg_tables
      WHERE schemaname = 'public' AND tablename IN ('friendships', 'user_blocks', 'friend_invites')`;
    expect(tables!.n).toBe(0);

    // Con el fichero bueno se aplica entera y el disparador sigue encendido.
    await applyPendingMigrations();
    expect(await columns(sql, 'task_completions', ['received_on'])).toHaveLength(1);
    const [after] = await sql`SELECT tgenabled FROM pg_trigger WHERE tgname = 'trg_task_completions_sync'`;
    expect(after?.tgenabled).toBe('O');
  });
});
