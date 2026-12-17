// Migración 0010 de la spec 009 (T026; data-model.md "Servidor: migración 0010_comment_client_id"; research
// R8; decisiones.md 2026-12-18; QA bloque 3, hallazgo 1) contra un PostgreSQL real. Test-primero
// (principio VII): post_comments.id lo genera el servidor (DEFAULT gen_random_uuid()), la idempotencia va
// por client_id (NOT NULL) con ámbito (post_id, user_id, client_id), y aplicar la 0010 sobre una base de la
// 0009 con comentarios los conserva con client_id = id.
import { randomUUID } from 'node:crypto';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import type { Database } from '../../src/db/client.js';
import { applyPendingMigrations, setupTestDb, setupTestDbUpTo } from '../support/db.js';

const ARGON = '$argon2id$v=19$m=19456,t=2,p=1$c2FsdA$aGFzaA';

type Sql = Database['client'];

let counter = 0;
async function insertUser(sql: Sql) {
  const id = randomUUID();
  const username = `client_id_user_${++counter}`;
  await sql`INSERT INTO users (id, email, password_hash, username, display_name)
            VALUES (${id}, ${`${username}@example.com`}, ${ARGON}, ${username}, ${'Nombre'})`;
  return id;
}

/** Una publicación viva de `userId`; devuelve su post_id. */
async function insertPost(sql: Sql, userId: string) {
  const task = randomUUID();
  await sql`INSERT INTO tasks (id, user_id, title) VALUES (${task}, ${userId}, 'Correr')`;
  const postId = randomUUID();
  const day = `2026-03-${String(++counter % 28 + 1).padStart(2, '0')}`;
  await sql`INSERT INTO task_completions (id, task_id, user_id, occurrence_date, completed_at, cup_date, received_on, published_at, post_id)
            VALUES (${randomUUID()}, ${task}, ${userId}, ${day}, now(), ${day}, ${day}, date_trunc('milliseconds', now()), ${postId})`;
  return postId;
}

describe('migración 0010: post_comments.client_id', () => {
  let db: Database;
  let sql: Sql;

  beforeAll(async () => {
    db = await setupTestDb();
    sql = db.client;
  });
  afterAll(async () => {
    await sql?.end();
  });

  it('id con DEFAULT gen_random_uuid() y client_id uuid NOT NULL sin valor por defecto', async () => {
    const cols = await sql<{ column_name: string; data_type: string; is_nullable: string; column_default: string | null }[]>`
      SELECT column_name, data_type, is_nullable, column_default
      FROM information_schema.columns WHERE table_schema = 'public' AND table_name = 'post_comments'
        AND column_name IN ('id', 'client_id') ORDER BY column_name`;
    expect(cols).toEqual([
      { column_name: 'client_id', data_type: 'uuid', is_nullable: 'NO', column_default: null },
      { column_name: 'id', data_type: 'uuid', is_nullable: 'NO', column_default: 'gen_random_uuid()' },
    ]);
  });

  it('post_comments_client_key UNIQUE (post_id, user_id, client_id); la clave primaria sigue en id', async () => {
    const [uq] = await sql<{ contype: string; cols: string[] }[]>`
      SELECT c.contype, (SELECT array_agg(a.attname ORDER BY k.i) FROM unnest(c.conkey) WITH ORDINALITY k(n, i)
                           JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = k.n) AS cols
      FROM pg_constraint c WHERE c.conname = 'post_comments_client_key'`;
    expect(uq).toEqual({ contype: 'u', cols: ['post_id', 'user_id', 'client_id'] });
    const [pk] = await sql<{ cols: string[] }[]>`
      SELECT (SELECT array_agg(a.attname) FROM unnest(c.conkey) k(n)
                JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = k.n) AS cols
      FROM pg_constraint c WHERE c.conrelid = 'post_comments'::regclass AND c.contype = 'p'`;
    expect(pk!.cols).toEqual(['id']);
  });

  it('el id lo pone el servidor; el mismo client_id solo choca con el mismo autor en la misma publicación', async () => {
    const ana = await insertUser(sql);
    const beto = await insertUser(sql);
    const p1 = await insertPost(sql, beto);
    const p2 = await insertPost(sql, beto);
    const key = randomUUID();
    const [row] = await sql<{ id: string }[]>`
      INSERT INTO post_comments (post_id, user_id, client_id, body) VALUES (${p1}, ${ana}, ${key}, 'Uno') RETURNING id`;
    expect(row!.id).toMatch(/^[0-9a-f-]{36}$/);
    expect(row!.id).not.toBe(key);
    // Otra publicación u otra persona con la misma clave: sin conflicto.
    await sql`INSERT INTO post_comments (post_id, user_id, client_id, body) VALUES (${p2}, ${ana}, ${key}, 'Dos')`;
    await sql`INSERT INTO post_comments (post_id, user_id, client_id, body) VALUES (${p1}, ${beto}, ${key}, 'Tres')`;
    await expect(
      sql`INSERT INTO post_comments (post_id, user_id, client_id, body) VALUES (${p1}, ${ana}, ${key}, 'Cuatro')`,
    ).rejects.toMatchObject({ constraint_name: 'post_comments_client_key' });
    await expect(
      sql`INSERT INTO post_comments (post_id, user_id, body) VALUES (${p1}, ${ana}, 'Sin clave')`,
    ).rejects.toMatchObject({ code: '23502' });
  });
});

describe('migración 0010 sobre una base de la 0009 con comentarios', () => {
  let db: Database;
  let sql: Sql;

  beforeAll(async () => {
    db = await setupTestDbUpTo('0009_photo_uploads');
    sql = db.client;
  });
  afterAll(async () => {
    await sql?.end();
  });

  it('conserva los comentarios con client_id = id y sin cambiar nada más', async () => {
    const ana = await insertUser(sql);
    const beto = await insertUser(sql);
    const p1 = await insertPost(sql, beto);
    for (const [who, body] of [
      [ana, 'Uno'],
      [beto, 'Dos'],
      [ana, 'Tres'],
    ] as const) {
      await sql`INSERT INTO post_comments (id, post_id, user_id, body) VALUES (${randomUUID()}, ${p1}, ${who}, ${body})`;
    }
    const before = await sql`SELECT id, post_id, user_id, body, created_at FROM post_comments ORDER BY id`;

    await applyPendingMigrations();

    const after = await sql<{ id: string; client_id: string }[]>`
      SELECT id, post_id, user_id, body, created_at, client_id FROM post_comments ORDER BY id`;
    expect(after.map(({ client_id: _c, ...rest }) => rest)).toEqual(before);
    for (const r of after) expect(r.client_id).toBe(r.id);
  });
});
