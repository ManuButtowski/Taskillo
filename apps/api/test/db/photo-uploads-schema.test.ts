// Migración 0009 de la spec 009 (T025; data-model.md "Servidor: migración 0009_photo_uploads"; research
// R5 "Cuotas"; decisiones.md 2026-12-17) contra un PostgreSQL real. Test-primero (principio VII): la tabla
// photo_uploads (sin clave de foto), su FK en cascada y su índice, el índice de la cuota antigua ya
// quitado de photo_objects, y el relleno al aplicar la 0009 sobre una base de la 0008: solo las subidas
// con dueño de las últimas 24 h (también las fallidas), sin tocar ningún completado.
import { randomBytes, randomUUID } from 'node:crypto';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import type { Database } from '../../src/db/client.js';
import { applyPendingMigrations, setupTestDb, setupTestDbUpTo } from '../support/db.js';

const ARGON = '$argon2id$v=19$m=19456,t=2,p=1$c2FsdA$aGFzaA';

type Sql = Database['client'];

let counter = 0;
async function insertUser(sql: Sql) {
  const id = randomUUID();
  const username = `uploads_user_${++counter}`;
  await sql`INSERT INTO users (id, email, password_hash, username, display_name)
            VALUES (${id}, ${`${username}@example.com`}, ${ARGON}, ${username}, ${'Nombre'})`;
  return id;
}

const photoKey = () => `p/${randomBytes(16).toString('base64url')}.webp`;

async function insertPhoto(sql: Sql, ownerId: string | null, hoursAgo: number, failed = false) {
  const key = photoKey();
  await sql`INSERT INTO photo_objects (key, owner_id, byte_size, created_at, upload_failed)
            VALUES (${key}, ${ownerId}, 1000, now() - make_interval(secs => ${hoursAgo * 3600}), ${failed})`;
  return key;
}

describe('migración 0009: tabla photo_uploads', () => {
  let db: Database;
  let sql: Sql;

  beforeAll(async () => {
    db = await setupTestDb();
    sql = db.client;
  });
  afterAll(async () => {
    await sql?.end();
  });

  it('columnas id (identidad), user_id y created_at; sin columna de clave de foto', async () => {
    const cols = await sql<{ column_name: string; data_type: string; is_nullable: string; column_default: string | null; is_identity: string; identity_generation: string | null }[]>`
      SELECT column_name, data_type, is_nullable, column_default, is_identity, identity_generation
      FROM information_schema.columns WHERE table_schema = 'public' AND table_name = 'photo_uploads'
      ORDER BY ordinal_position`;
    expect(cols).toEqual([
      { column_name: 'id', data_type: 'bigint', is_nullable: 'NO', column_default: null, is_identity: 'YES', identity_generation: 'ALWAYS' },
      { column_name: 'user_id', data_type: 'uuid', is_nullable: 'NO', column_default: null, is_identity: 'NO', identity_generation: null },
      { column_name: 'created_at', data_type: 'timestamp with time zone', is_nullable: 'NO', column_default: 'now()', is_identity: 'NO', identity_generation: null },
    ]);
  });

  it('clave primaria id, FK photo_uploads_user_fkey en cascada e idx_photo_uploads_user_created; sin disparadores', async () => {
    const [pk] = await sql<{ cols: string[] }[]>`
      SELECT (SELECT array_agg(a.attname) FROM unnest(c.conkey) k(n)
                JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = k.n) AS cols
      FROM pg_constraint c WHERE c.conrelid = 'photo_uploads'::regclass AND c.contype = 'p'`;
    expect(pk!.cols).toEqual(['id']);
    const [fk] = await sql<{ confdeltype: string; ref: string; cols: string[] }[]>`
      SELECT c.confdeltype, c.confrelid::regclass::text AS ref,
             (SELECT array_agg(a.attname) FROM unnest(c.conkey) k(n)
                JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = k.n) AS cols
      FROM pg_constraint c WHERE c.conname = 'photo_uploads_user_fkey' AND c.contype = 'f'`;
    expect(fk).toEqual({ confdeltype: 'c', ref: 'users', cols: ['user_id'] });
    const [idx] = await sql<{ indexdef: string }[]>`
      SELECT indexdef FROM pg_indexes WHERE schemaname = 'public' AND indexname = 'idx_photo_uploads_user_created'`;
    expect(idx!.indexdef).toMatch(/USING btree \(user_id, created_at\)$/);
    const triggers = await sql`SELECT tgname FROM pg_trigger WHERE NOT tgisinternal AND tgrelid = 'photo_uploads'::regclass`;
    expect(triggers).toEqual([]);
  });

  it('idx_photo_objects_owner_created ya no existe; idx_photo_objects_created sigue (barrido)', async () => {
    const rows = await sql<{ indexname: string }[]>`
      SELECT indexname FROM pg_indexes WHERE schemaname = 'public' AND tablename = 'photo_objects' ORDER BY indexname`;
    const names = rows.map((r) => r.indexname);
    expect(names).not.toContain('idx_photo_objects_owner_created');
    expect(names).toContain('idx_photo_objects_created');
  });

  it('una fila nueva lleva la hora de alta; borrar la cuenta borra sus filas', async () => {
    const user = await insertUser(sql);
    const other = await insertUser(sql);
    await sql`INSERT INTO photo_uploads (user_id) VALUES (${user}), (${user}), (${other})`;
    const [row] = await sql<{ recent: boolean }[]>`
      SELECT bool_and(created_at > now() - interval '1 minute') AS recent FROM photo_uploads WHERE user_id = ${user}`;
    expect(row!.recent).toBe(true);
    await sql`DELETE FROM users WHERE id = ${user}`;
    expect(await sql`SELECT user_id FROM photo_uploads ORDER BY id`).toEqual([{ user_id: other }]);
  });
});

describe('migración 0009 sobre una base de la 0008 con fotos', () => {
  let db: Database;
  let sql: Sql;

  beforeAll(async () => {
    db = await setupTestDbUpTo('0008_timeline');
    sql = db.client;
  });
  afterAll(async () => {
    await sql?.end();
  });

  it('rellena photo_uploads solo con las de dueño de las últimas 24 h (también fallidas) sin tocar ningún completado', async () => {
    const ana = await insertUser(sql);
    const bea = await insertUser(sql);
    const task = randomUUID();
    await sql`INSERT INTO tasks (id, user_id, title) VALUES (${task}, ${ana}, 'Correr')`;

    const linked = await insertPhoto(sql, ana, 2);
    await insertPhoto(sql, ana, 5, true); // fallida: cuenta
    await insertPhoto(sql, ana, 23.5);
    await insertPhoto(sql, ana, 25); // fuera de la ventana
    await insertPhoto(sql, bea, 1);
    await insertPhoto(sql, null, 1); // sin dueño (cuenta borrada)
    for (let i = 0; i < 3; i++) {
      const day = `2026-03-0${i + 1}`;
      await sql`INSERT INTO task_completions (id, task_id, user_id, occurrence_date, completed_at, cup_date, received_on, photo_key)
                VALUES (${randomUUID()}, ${task}, ${ana}, ${day}, now(), ${day}, ${day}, ${i === 0 ? linked : null})`;
    }
    await sql`UPDATE task_completions SET completed_at = now() WHERE user_id = ${ana}`;
    const before = await sql`SELECT id, version, server_seq, updated_at, photo_key FROM task_completions ORDER BY id`;
    const expected = await sql<{ user_id: string; created_at: Date }[]>`
      SELECT owner_id AS user_id, created_at FROM photo_objects
      WHERE owner_id IS NOT NULL AND created_at > now() - interval '24 hours' ORDER BY created_at`;
    expect(expected).toHaveLength(4);

    await applyPendingMigrations();

    expect(await sql`SELECT user_id, created_at FROM photo_uploads ORDER BY created_at`).toEqual(expected);
    expect(await sql`SELECT id, version, server_seq, updated_at, photo_key FROM task_completions ORDER BY id`).toEqual(before);
    const [objects] = await sql<{ n: number }[]>`SELECT count(*)::int AS n FROM photo_objects`;
    expect(objects!.n).toBe(6);
  });
});
