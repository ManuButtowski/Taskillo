// Migración 0008 de la spec 009 (data-model.md, "Servidor: migración 0008_timeline"; research R0, R1 y
// R5) contra un PostgreSQL real. Test-primero (principio VII): columnas sociales del completado con sus
// restricciones e índices, las tablas photo_objects, post_likes, post_comments y hidden_posts, el
// disparador trg_task_completions_social (desmarcar vacía lo social; cambiar o anular post_id borra me
// gusta, comentarios y ocultaciones de la publicación anterior), el borrado de una cuenta y la
// migración sobre una base de la 0007 con completados (no cambia version, server_seq ni updated_at).
import { randomBytes, randomUUID } from 'node:crypto';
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

let counter = 0;
async function insertUser(sql: Sql) {
  const id = randomUUID();
  const username = `timeline_user_${++counter}`;
  await sql`INSERT INTO users (id, email, password_hash, username, display_name)
            VALUES (${id}, ${`${username}@example.com`}, ${ARGON}, ${username}, ${'Nombre'})`;
  return id;
}

async function insertTask(sql: Sql, userId: string) {
  const id = randomUUID();
  await sql`INSERT INTO tasks (id, user_id, title) VALUES (${id}, ${userId}, 'Correr')`;
  return id;
}

interface CompletionFields {
  deleted?: boolean;
  comment?: string | null;
  photoKey?: string | null;
}

async function insertCompletion(sql: Sql, userId: string, taskId: string, f: CompletionFields = {}) {
  const id = randomUUID();
  const day = new Date(Date.UTC(2026, 0, 1) + ++counter * 86_400_000).toISOString().slice(0, 10);
  await sql`INSERT INTO task_completions (id, task_id, user_id, occurrence_date, completed_at, cup_date, received_on,
                                          deleted_at, comment, photo_key)
            VALUES (${id}, ${taskId}, ${userId}, ${day}, now(), ${day}, ${day},
                    ${f.deleted ? sql`now()` : null}, ${f.comment ?? null}, ${f.photoKey ?? null})`;
  return id;
}

/** Publica (como lo hará el servidor): post_id aleatorio y published_at truncado a ms. */
async function publish(sql: Sql, completionId: string): Promise<string> {
  const [row] = await sql<{ post_id: string }[]>`
    UPDATE task_completions SET published_at = date_trunc('milliseconds', now()), post_id = gen_random_uuid()
    WHERE id = ${completionId} RETURNING post_id`;
  return row!.post_id;
}

const photoKey = () => `p/${randomBytes(16).toString('base64url')}.webp`;

async function insertPhoto(sql: Sql, ownerId: string | null, key = photoKey(), size = 1000) {
  await sql`INSERT INTO photo_objects (key, owner_id, byte_size) VALUES (${key}, ${ownerId}, ${size})`;
  return key;
}

async function like(sql: Sql, postId: string, userId: string) {
  await sql`INSERT INTO post_likes (post_id, user_id) VALUES (${postId}, ${userId})`;
}

async function comment(sql: Sql, postId: string, userId: string, body = '¡Bien!') {
  const id = randomUUID();
  // client_id (0010, T026): la clave de idempotencia del cliente; aquí la misma que el id.
  await sql`INSERT INTO post_comments (id, post_id, user_id, body, client_id) VALUES (${id}, ${postId}, ${userId}, ${body}, ${id})`;
  return id;
}

async function hide(sql: Sql, postId: string, userId: string) {
  await sql`INSERT INTO hidden_posts (user_id, post_id) VALUES (${userId}, ${postId})`;
}

async function socialCounts(sql: Sql, postId: string) {
  const [row] = await sql<{ likes: number; comments: number; hidden: number }[]>`
    SELECT (SELECT count(*)::int FROM post_likes WHERE post_id = ${postId}) AS likes,
           (SELECT count(*)::int FROM post_comments WHERE post_id = ${postId}) AS comments,
           (SELECT count(*)::int FROM hidden_posts WHERE post_id = ${postId}) AS hidden`;
  return row!;
}

async function allColumns(sql: Sql, table: string) {
  return sql<{ column_name: string; data_type: string; is_nullable: string; column_default: string | null }[]>`
    SELECT column_name, data_type, is_nullable, column_default FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = ${table} ORDER BY ordinal_position`;
}

async function indexDef(sql: Sql, name: string): Promise<string | undefined> {
  const [row] = await sql<{ indexdef: string }[]>`
    SELECT indexdef FROM pg_indexes WHERE schemaname = 'public' AND indexname = ${name}`;
  return row?.indexdef;
}

async function foreignKey(sql: Sql, name: string) {
  const [row] = await sql<{ confdeltype: string; ref: string; cols: string[]; refcols: string[] }[]>`
    SELECT c.confdeltype, c.confrelid::regclass::text AS ref,
           (SELECT array_agg(a.attname ORDER BY k.ord) FROM unnest(c.conkey) WITH ORDINALITY k(n, ord)
              JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = k.n) AS cols,
           (SELECT array_agg(a.attname ORDER BY k.ord) FROM unnest(c.confkey) WITH ORDINALITY k(n, ord)
              JOIN pg_attribute a ON a.attrelid = c.confrelid AND a.attnum = k.n) AS refcols
    FROM pg_constraint c WHERE c.conname = ${name} AND c.contype = 'f'`;
  return row;
}

async function primaryKey(sql: Sql, name: string) {
  const [row] = await sql<{ cols: string[] }[]>`
    SELECT (SELECT array_agg(a.attname ORDER BY k.ord) FROM unnest(c.conkey) WITH ORDINALITY k(n, ord)
              JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = k.n) AS cols
    FROM pg_constraint c WHERE c.conname = ${name} AND c.contype = 'p'`;
  return row?.cols;
}

describe('migración 0008', () => {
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

  describe('task_completions: parte social (R1)', () => {
    it('comment, published_at, post_id y photo_key, nulos y sin valor por defecto', async () => {
      const cols = (await allColumns(sql, 'task_completions')).filter((c) =>
        ['comment', 'published_at', 'post_id', 'photo_key'].includes(c.column_name),
      );
      expect(cols).toEqual([
        { column_name: 'comment', data_type: 'text', is_nullable: 'YES', column_default: null },
        { column_name: 'published_at', data_type: 'timestamp with time zone', is_nullable: 'YES', column_default: null },
        { column_name: 'post_id', data_type: 'uuid', is_nullable: 'YES', column_default: null },
        { column_name: 'photo_key', data_type: 'text', is_nullable: 'YES', column_default: null },
      ]);
    });

    it('task_completions_comment_chk: de 1 a 200 caracteres y sin espacios al borde', async () => {
      const user = await insertUser(sql);
      const task = await insertTask(sql, user);
      // btrim quita solo espacios (data-model.md); el recorte de saltos de línea y tabuladores lo hace la API.
      for (const bad of ['', ' ', ' hola', 'hola ', 'a'.repeat(201), '😀'.repeat(201)]) {
        await expectViolation(insertCompletion(sql, user, task, { comment: bad }), 'task_completions_comment_chk');
      }
      for (const good of ['a', 'a'.repeat(200), '😀'.repeat(200), 'Con lluvia\ny viento', '<b>no es HTML</b>']) {
        const id = await insertCompletion(sql, user, task, { comment: good });
        const [row] = await sql`SELECT comment FROM task_completions WHERE id = ${id}`;
        expect(row?.comment).toBe(good);
      }
    });

    it('task_completions_post_chk: published_at y post_id a la vez o ninguno', async () => {
      const user = await insertUser(sql);
      const task = await insertTask(sql, user);
      const id = await insertCompletion(sql, user, task);
      await expectViolation(
        sql`UPDATE task_completions SET published_at = now() WHERE id = ${id}`,
        'task_completions_post_chk',
      );
      await expectViolation(
        sql`UPDATE task_completions SET post_id = gen_random_uuid() WHERE id = ${id}`,
        'task_completions_post_chk',
      );
      const postId = await publish(sql, id);
      expect(postId).toMatch(/^[0-9a-f-]{36}$/);
      await expectViolation(
        sql`UPDATE task_completions SET published_at = NULL WHERE id = ${id}`,
        'task_completions_post_chk',
      );
      await sql`UPDATE task_completions SET published_at = NULL, post_id = NULL WHERE id = ${id}`;
    });

    it('task_completions_post_id_key: un post_id no se repite', async () => {
      const user = await insertUser(sql);
      const task = await insertTask(sql, user);
      const a = await insertCompletion(sql, user, task);
      const b = await insertCompletion(sql, user, task);
      const postId = await publish(sql, a);
      await expectViolation(
        sql`UPDATE task_completions SET published_at = now(), post_id = ${postId} WHERE id = ${b}`,
        'task_completions_post_id_key',
      );
    });

    it('task_completions_tombstone_social_chk: un completado borrado no lleva nada social', async () => {
      // El disparador solo actúa en UPDATE: un INSERT de una fila borrada con datos sociales choca con
      // la restricción (defensa en profundidad).
      const user = await insertUser(sql);
      const task = await insertTask(sql, user);
      const key = await insertPhoto(sql, user);
      await expectViolation(
        insertCompletion(sql, user, task, { deleted: true, comment: 'hola' }),
        'task_completions_tombstone_social_chk',
      );
      await expectViolation(
        insertCompletion(sql, user, task, { deleted: true, photoKey: key }),
        'task_completions_tombstone_social_chk',
      );
      await expectViolation(
        sql`INSERT INTO task_completions (id, task_id, user_id, occurrence_date, completed_at, cup_date, received_on,
                                          deleted_at, published_at, post_id)
            VALUES (${randomUUID()}, ${task}, ${user}, '2026-03-01', now(), '2026-03-01', '2026-03-01',
                    now(), now(), gen_random_uuid())`,
        'task_completions_tombstone_social_chk',
      );
      await insertCompletion(sql, user, task, { deleted: true });
    });

    it('task_completions_photo_fkey: la clave existe en photo_objects y una foto enlazada no se puede borrar (RESTRICT)', async () => {
      expect(await foreignKey(sql, 'task_completions_photo_fkey')).toEqual({
        confdeltype: 'r',
        ref: 'photo_objects',
        cols: ['photo_key'],
        refcols: ['key'],
      });
      const user = await insertUser(sql);
      const task = await insertTask(sql, user);
      await expectViolation(
        insertCompletion(sql, user, task, { photoKey: photoKey() }),
        'task_completions_photo_fkey',
      );
      const key = await insertPhoto(sql, user);
      const id = await insertCompletion(sql, user, task, { photoKey: key });
      await expectViolation(sql`DELETE FROM photo_objects WHERE key = ${key}`, 'task_completions_photo_fkey');
      await sql`UPDATE task_completions SET photo_key = NULL WHERE id = ${id}`;
      await sql`DELETE FROM photo_objects WHERE key = ${key}`;
    });

    it('índices del timeline y de la recolección', async () => {
      expect(await indexDef(sql, 'idx_task_completions_published')).toMatch(
        /USING btree \(user_id, published_at DESC, post_id DESC\) WHERE \(published_at IS NOT NULL\)$/,
      );
      expect(await indexDef(sql, 'idx_task_completions_photo')).toMatch(
        /USING btree \(photo_key\) WHERE \(photo_key IS NOT NULL\)$/,
      );
      expect(await indexDef(sql, 'task_completions_post_id_key')).toMatch(/^CREATE UNIQUE INDEX .*\(post_id\)$/);
    });
  });

  describe('photo_objects (R5)', () => {
    it('columnas, FK a users con SET NULL e índices de la cuota y del barrido', async () => {
      expect(await allColumns(sql, 'photo_objects')).toEqual([
        { column_name: 'key', data_type: 'text', is_nullable: 'NO', column_default: null },
        { column_name: 'owner_id', data_type: 'uuid', is_nullable: 'YES', column_default: null },
        { column_name: 'byte_size', data_type: 'integer', is_nullable: 'NO', column_default: null },
        { column_name: 'created_at', data_type: 'timestamp with time zone', is_nullable: 'NO', column_default: 'now()' },
        { column_name: 'linked_at', data_type: 'timestamp with time zone', is_nullable: 'YES', column_default: null },
        { column_name: 'upload_failed', data_type: 'boolean', is_nullable: 'NO', column_default: 'false' },
      ]);
      expect(await primaryKey(sql, 'photo_objects_pkey')).toEqual(['key']);
      expect(await foreignKey(sql, 'photo_objects_owner_fkey')).toEqual({
        confdeltype: 'n',
        ref: 'users',
        cols: ['owner_id'],
        refcols: ['id'],
      });
      // El índice de la cuota antigua lo quita la 0009 (la cuota se cuenta en photo_uploads, T025).
      expect(await indexDef(sql, 'idx_photo_objects_owner_created')).toBeUndefined();
      expect(await indexDef(sql, 'idx_photo_objects_created')).toMatch(/USING btree \(created_at\)$/);
      const triggers = await sql`SELECT tgname FROM pg_trigger WHERE NOT tgisinternal
                                   AND tgrelid IN ('photo_objects'::regclass, 'post_likes'::regclass,
                                                   'post_comments'::regclass, 'hidden_posts'::regclass)`;
      expect(triggers).toEqual([]);
    });

    it('photo_objects_key_chk: p/ + 22 caracteres base64url + .webp', async () => {
      const user = await insertUser(sql);
      const ok = `p/${'A'.repeat(20)}-_.webp`;
      await insertPhoto(sql, user, ok);
      for (const bad of [
        'p/abc.webp',
        `p/${'A'.repeat(21)}.webp`,
        `p/${'A'.repeat(23)}.webp`,
        `x/${'A'.repeat(22)}.webp`,
        `p/${'A'.repeat(22)}.jpg`,
        `p/${'A'.repeat(21)}+.webp`,
        `p/${'A'.repeat(21)}/.webp`,
        `${'A'.repeat(22)}.webp`,
        `p/${'A'.repeat(22)}.webp\n`,
      ]) {
        await expectViolation(insertPhoto(sql, user, bad), 'photo_objects_key_chk');
      }
    });

    it('photo_objects_size_chk: de 1 a 300 000 bytes', async () => {
      const user = await insertUser(sql);
      await insertPhoto(sql, user, photoKey(), 1);
      await insertPhoto(sql, user, photoKey(), 300_000);
      await expectViolation(insertPhoto(sql, user, photoKey(), 0), 'photo_objects_size_chk');
      await expectViolation(insertPhoto(sql, user, photoKey(), 300_001), 'photo_objects_size_chk');
    });

    it('una fila nueva: sin enlazar, sin fallo y con la hora de alta', async () => {
      const user = await insertUser(sql);
      const key = await insertPhoto(sql, user);
      const [row] = await sql`SELECT linked_at, upload_failed, created_at > now() - interval '1 minute' AS fresh
                              FROM photo_objects WHERE key = ${key}`;
      expect(row).toEqual({ linked_at: null, upload_failed: false, fresh: true });
    });
  });

  describe('post_likes, post_comments y hidden_posts (R8)', () => {
    async function seedPost() {
      const owner = await insertUser(sql);
      const other = await insertUser(sql);
      const task = await insertTask(sql, owner);
      const completion = await insertCompletion(sql, owner, task);
      const postId = await publish(sql, completion);
      return { owner, other, task, completion, postId };
    }

    it('post_likes: clave (post_id, user_id), FK en cascada e índice por usuario', async () => {
      expect(await allColumns(sql, 'post_likes')).toEqual([
        { column_name: 'post_id', data_type: 'uuid', is_nullable: 'NO', column_default: null },
        { column_name: 'user_id', data_type: 'uuid', is_nullable: 'NO', column_default: null },
        { column_name: 'created_at', data_type: 'timestamp with time zone', is_nullable: 'NO', column_default: 'now()' },
      ]);
      expect(await primaryKey(sql, 'post_likes_pkey')).toEqual(['post_id', 'user_id']);
      expect(await foreignKey(sql, 'post_likes_post_fkey')).toEqual({
        confdeltype: 'c',
        ref: 'task_completions',
        cols: ['post_id'],
        refcols: ['post_id'],
      });
      expect(await foreignKey(sql, 'post_likes_user_fkey')).toEqual({ confdeltype: 'c', ref: 'users', cols: ['user_id'], refcols: ['id'] });
      expect(await indexDef(sql, 'idx_post_likes_user')).toMatch(/USING btree \(user_id\)$/);

      const { owner, other, postId } = await seedPost();
      await like(sql, postId, other);
      await expectViolation(like(sql, postId, other), 'post_likes_pkey');
      await like(sql, postId, owner); // el dueño también puede
      await expectViolation(like(sql, randomUUID(), other), 'post_likes_post_fkey');
    });

    it('post_comments: id (del servidor desde la 0010), cuerpo de 1 a 500 sin espacios al borde, FK en cascada e índices', async () => {
      expect(await allColumns(sql, 'post_comments')).toEqual([
        { column_name: 'id', data_type: 'uuid', is_nullable: 'NO', column_default: 'gen_random_uuid()' },
        { column_name: 'post_id', data_type: 'uuid', is_nullable: 'NO', column_default: null },
        { column_name: 'user_id', data_type: 'uuid', is_nullable: 'NO', column_default: null },
        { column_name: 'body', data_type: 'text', is_nullable: 'NO', column_default: null },
        { column_name: 'created_at', data_type: 'timestamp with time zone', is_nullable: 'NO', column_default: 'now()' },
        // 0010 (T026): clave de idempotencia del cliente (comment-client-id-schema.test.ts).
        { column_name: 'client_id', data_type: 'uuid', is_nullable: 'NO', column_default: null },
      ]);
      expect(await primaryKey(sql, 'post_comments_pkey')).toEqual(['id']);
      expect(await foreignKey(sql, 'post_comments_post_fkey')).toEqual({
        confdeltype: 'c',
        ref: 'task_completions',
        cols: ['post_id'],
        refcols: ['post_id'],
      });
      expect(await foreignKey(sql, 'post_comments_user_fkey')).toEqual({ confdeltype: 'c', ref: 'users', cols: ['user_id'], refcols: ['id'] });
      expect(await indexDef(sql, 'idx_post_comments_post')).toMatch(/USING btree \(post_id, created_at, id\)$/);
      expect(await indexDef(sql, 'idx_post_comments_user')).toMatch(/USING btree \(user_id\)$/);

      const { other, postId } = await seedPost();
      for (const bad of ['', '   ', ' hola', 'hola ', 'a'.repeat(501), '😀'.repeat(501)]) {
        await expectViolation(comment(sql, postId, other, bad), 'post_comments_body_chk');
      }
      for (const good of ['a', 'a'.repeat(500), '😀'.repeat(500), '¡Bien!\nMañana voy', '<b>tal cual</b>']) {
        const id = await comment(sql, postId, other, good);
        const [row] = await sql`SELECT body FROM post_comments WHERE id = ${id}`;
        expect(row?.body).toBe(good);
      }
      await expectViolation(comment(sql, randomUUID(), other), 'post_comments_post_fkey');
    });

    it('hidden_posts: clave (user_id, post_id) y FK en cascada', async () => {
      expect(await allColumns(sql, 'hidden_posts')).toEqual([
        { column_name: 'user_id', data_type: 'uuid', is_nullable: 'NO', column_default: null },
        { column_name: 'post_id', data_type: 'uuid', is_nullable: 'NO', column_default: null },
        { column_name: 'created_at', data_type: 'timestamp with time zone', is_nullable: 'NO', column_default: 'now()' },
      ]);
      expect(await primaryKey(sql, 'hidden_posts_pkey')).toEqual(['user_id', 'post_id']);
      expect(await foreignKey(sql, 'hidden_posts_user_fkey')).toEqual({ confdeltype: 'c', ref: 'users', cols: ['user_id'], refcols: ['id'] });
      expect(await foreignKey(sql, 'hidden_posts_post_fkey')).toEqual({
        confdeltype: 'c',
        ref: 'task_completions',
        cols: ['post_id'],
        refcols: ['post_id'],
      });
      const { other, postId } = await seedPost();
      await hide(sql, postId, other);
      await expectViolation(hide(sql, postId, other), 'hidden_posts_pkey');
      await expectViolation(hide(sql, randomUUID(), other), 'hidden_posts_post_fkey');
    });

    it('borrar físicamente un completado publicado (purga) borra sus me gusta, comentarios y ocultaciones', async () => {
      const { other, completion, postId } = await seedPost();
      await like(sql, postId, other);
      await comment(sql, postId, other);
      await hide(sql, postId, other);
      await sql`DELETE FROM task_completions WHERE id = ${completion}`;
      expect(await socialCounts(sql, postId)).toEqual({ likes: 0, comments: 0, hidden: 0 });
    });
  });

  describe('disparador trg_task_completions_social (R1; FR-003, FR-005, FR-016)', () => {
    async function seedTwoPosts() {
      const owner = await insertUser(sql);
      const a = await insertUser(sql);
      const b = await insertUser(sql);
      const task = await insertTask(sql, owner);
      const key = await insertPhoto(sql, owner);
      const first = await insertCompletion(sql, owner, task, { comment: 'Con lluvia', photoKey: key });
      const second = await insertCompletion(sql, owner, task, { comment: 'Otra' });
      const firstPost = await publish(sql, first);
      const secondPost = await publish(sql, second);
      for (const p of [firstPost, secondPost]) {
        await like(sql, p, a);
        await like(sql, p, b);
        await comment(sql, p, a);
        await hide(sql, p, b);
      }
      return { owner, task, key, first, second, firstPost, secondPost };
    }

    it('es BEFORE UPDATE FOR EACH ROW con task_completions_social_guard y va antes que el de sincronización', async () => {
      const rows = await sql<{ tgname: string; tgtype: number; tgenabled: string; fn: string }[]>`
        SELECT tg.tgname, tg.tgtype, tg.tgenabled, p.proname AS fn
        FROM pg_trigger tg JOIN pg_proc p ON p.oid = tg.tgfoid
        WHERE tg.tgrelid = 'task_completions'::regclass AND NOT tg.tgisinternal ORDER BY tg.tgname`;
      // PostgreSQL ejecuta los BEFORE de la misma tabla por orden alfabético del nombre.
      expect(rows.map((r) => r.tgname)).toEqual(['trg_task_completions_social', 'trg_task_completions_sync']);
      const social = rows[0]!;
      expect(social.fn).toBe('task_completions_social_guard');
      expect(social.tgenabled).toBe('O');
      // tgtype: ROW = 1, BEFORE = 2, INSERT = 4, DELETE = 8, UPDATE = 16.
      expect(social.tgtype & 0b11111).toBe(1 | 2 | 16);
    });

    it('marcar deleted_at (desmarcar) vacía published_at, post_id, comment y photo_key, y borra lo de su publicación', async () => {
      const { first, firstPost, secondPost } = await seedTwoPosts();
      await sql`UPDATE task_completions SET deleted_at = now() WHERE id = ${first}`;
      const [row] = await sql`SELECT published_at, post_id, comment, photo_key, deleted_at IS NOT NULL AS deleted
                              FROM task_completions WHERE id = ${first}`;
      expect(row).toEqual({ published_at: null, post_id: null, comment: null, photo_key: null, deleted: true });
      expect(await socialCounts(sql, firstPost)).toEqual({ likes: 0, comments: 0, hidden: 0 });
      expect(await socialCounts(sql, secondPost)).toEqual({ likes: 2, comments: 1, hidden: 1 });
    });

    it('desmarcar aunque el UPDATE intente dejar datos sociales: el disparador gana', async () => {
      const { first } = await seedTwoPosts();
      await sql`UPDATE task_completions SET deleted_at = now(), comment = 'se cuela', published_at = now(),
                                            post_id = gen_random_uuid() WHERE id = ${first}`;
      const [row] = await sql`SELECT published_at, post_id, comment, photo_key FROM task_completions WHERE id = ${first}`;
      expect(row).toEqual({ published_at: null, post_id: null, comment: null, photo_key: null });
    });

    it('retirar (post_id a NULL) borra me gusta, comentarios y ocultaciones de esa publicación y no toca los de otra', async () => {
      const { first, firstPost, secondPost } = await seedTwoPosts();
      await sql`UPDATE task_completions SET published_at = NULL, post_id = NULL WHERE id = ${first}`;
      expect(await socialCounts(sql, firstPost)).toEqual({ likes: 0, comments: 0, hidden: 0 });
      expect(await socialCounts(sql, secondPost)).toEqual({ likes: 2, comments: 1, hidden: 1 });
      // El comentario del completado y la foto siguen (retirar la foto es cosa de la ruta, no del disparador).
      const [row] = await sql`SELECT comment, photo_key IS NOT NULL AS photo FROM task_completions WHERE id = ${first}`;
      expect(row).toEqual({ comment: 'Con lluvia', photo: true });
    });

    it('volver a publicar con otro post_id borra lo de la publicación anterior; la nueva empieza vacía', async () => {
      const { first, firstPost, secondPost } = await seedTwoPosts();
      const [row] = await sql<{ post_id: string }[]>`
        UPDATE task_completions SET published_at = now(), post_id = gen_random_uuid() WHERE id = ${first} RETURNING post_id`;
      expect(row!.post_id).not.toBe(firstPost);
      expect(await socialCounts(sql, firstPost)).toEqual({ likes: 0, comments: 0, hidden: 0 });
      expect(await socialCounts(sql, row!.post_id)).toEqual({ likes: 0, comments: 0, hidden: 0 });
      expect(await socialCounts(sql, secondPost)).toEqual({ likes: 2, comments: 1, hidden: 1 });
    });

    it('un UPDATE que no cambia post_id (comentario, foto, completed_at) no toca me gusta ni comentarios', async () => {
      const { owner, first, firstPost } = await seedTwoPosts();
      const other = await insertPhoto(sql, owner);
      await sql`UPDATE task_completions SET comment = 'Cambiado', photo_key = ${other}, completed_at = now() WHERE id = ${first}`;
      await sql`UPDATE task_completions SET published_at = published_at WHERE id = ${first}`;
      expect(await socialCounts(sql, firstPost)).toEqual({ likes: 2, comments: 1, hidden: 1 });
    });

    it('revivir un completado no le devuelve nada social', async () => {
      const { first, firstPost } = await seedTwoPosts();
      await sql`UPDATE task_completions SET deleted_at = now() WHERE id = ${first}`;
      await sql`UPDATE task_completions SET deleted_at = NULL WHERE id = ${first}`;
      const [row] = await sql`SELECT published_at, post_id, comment, photo_key FROM task_completions WHERE id = ${first}`;
      expect(row).toEqual({ published_at: null, post_id: null, comment: null, photo_key: null });
      expect(await socialCounts(sql, firstPost)).toEqual({ likes: 0, comments: 0, hidden: 0 });
    });

    it('sigue pasando por sync_touch: cada cambio sube version y server_seq', async () => {
      const { first } = await seedTwoPosts();
      const [before] = await sql`SELECT version, server_seq FROM task_completions WHERE id = ${first}`;
      await sql`UPDATE task_completions SET published_at = NULL, post_id = NULL WHERE id = ${first}`;
      const [after] = await sql`SELECT version, server_seq FROM task_completions WHERE id = ${first}`;
      expect(after!.version).toBe(before!.version + 1);
      expect(Number(after!.server_seq)).toBeGreaterThan(Number(before!.server_seq));
    });
  });

  it('borrar un usuario borra sus completados, me gusta, comentarios y ocultaciones, y deja owner_id = NULL en sus fotos', async () => {
    const gone = await insertUser(sql);
    const friend = await insertUser(sql);
    const goneTask = await insertTask(sql, gone);
    const friendTask = await insertTask(sql, friend);
    const goneKey = await insertPhoto(sql, gone);
    const unlinkedKey = await insertPhoto(sql, gone);
    const friendKey = await insertPhoto(sql, friend);
    const goneCompletion = await insertCompletion(sql, gone, goneTask, { comment: 'mío', photoKey: goneKey });
    const friendCompletion = await insertCompletion(sql, friend, friendTask, { photoKey: friendKey });
    const gonePost = await publish(sql, goneCompletion);
    const friendPost = await publish(sql, friendCompletion);
    // En la publicación del que se va: un amigo da me gusta, comenta y la oculta.
    await like(sql, gonePost, friend);
    await comment(sql, gonePost, friend);
    await hide(sql, gonePost, friend);
    // En la publicación del amigo: el que se va da me gusta, comenta y la oculta; el amigo también.
    await like(sql, friendPost, gone);
    await comment(sql, friendPost, gone);
    await hide(sql, friendPost, gone);
    await like(sql, friendPost, friend);
    const friendComment = await comment(sql, friendPost, friend);

    await sql`DELETE FROM users WHERE id = ${gone}`;

    expect(await sql`SELECT 1 FROM task_completions WHERE user_id = ${gone}`).toHaveLength(0);
    expect(await socialCounts(sql, gonePost)).toEqual({ likes: 0, comments: 0, hidden: 0 });
    expect(await sql`SELECT user_id FROM post_likes`).toEqual([{ user_id: friend }]);
    expect(await sql`SELECT id FROM post_comments`).toEqual([{ id: friendComment }]);
    expect(await sql`SELECT 1 FROM hidden_posts`).toHaveLength(0);
    const photos = await sql<{ key: string; owner_id: string | null }[]>`SELECT key, owner_id FROM photo_objects ORDER BY key`;
    expect(new Map(photos.map((p) => [p.key, p.owner_id]))).toEqual(
      new Map([
        [goneKey, null],
        [unlinkedKey, null],
        [friendKey, friend],
      ]),
    );
    // Ya sin referencia, el registro de la foto del que se fue se puede borrar (lo hará la recolección).
    await sql`DELETE FROM photo_objects WHERE key IN (${goneKey}, ${unlinkedKey})`;
    await expectViolation(sql`DELETE FROM photo_objects WHERE key = ${friendKey}`, 'task_completions_photo_fkey');
  });
});

describe('migración 0008 sobre una base de la 0007 con completados', () => {
  let db: Database;
  let sql: Sql;

  beforeAll(async () => {
    db = await setupTestDbUpTo('0007_social');
    sql = db.client;
  });

  afterAll(async () => {
    await sql?.end();
  });

  it('no cambia version, server_seq ni updated_at de ningún completado y los deja sin nada social', async () => {
    const user = await insertUser(sql);
    const task = await insertTask(sql, user);
    // Esquema de la 0007: sin las columnas sociales.
    for (let i = 0; i < 4; i++) {
      const day = `2026-02-0${i + 1}`;
      await sql`INSERT INTO task_completions (id, task_id, user_id, occurrence_date, completed_at, cup_date, received_on, deleted_at)
                VALUES (${randomUUID()}, ${task}, ${user}, ${day}, now(), ${day}, ${day}, ${i === 3 ? sql`now()` : null})`;
    }
    // Un completado con varias versiones.
    await sql`UPDATE task_completions SET completed_at = now() WHERE user_id = ${user}`;
    const before = await sql`SELECT id, version, server_seq, updated_at FROM task_completions ORDER BY id`;
    expect(before).toHaveLength(4);

    await applyPendingMigrations();

    expect(await sql`SELECT id, version, server_seq, updated_at FROM task_completions ORDER BY id`).toEqual(before);
    const social = await sql`SELECT 1 FROM task_completions
                             WHERE comment IS NOT NULL OR published_at IS NOT NULL OR post_id IS NOT NULL OR photo_key IS NOT NULL`;
    expect(social).toHaveLength(0);
  });
});

describe('migración 0008: atómica ante un fallo a mitad', () => {
  let db: Database;
  let sql: Sql;

  beforeAll(async () => {
    db = await setupTestDbUpTo('0007_social');
    sql = db.client;
  });

  afterAll(async () => {
    await sql?.end();
  });

  it('si la 0008 falla al final, la base queda como en la 0007 y se puede volver a aplicar entera', async () => {
    const dir = mkdtempSync(join(tmpdir(), 'taskillo-0008-rota-'));
    try {
      cpSync(MIGRATIONS_FOLDER, dir, { recursive: true });
      const file = join(dir, '0008_timeline.sql');
      writeFileSync(file, `${readFileSync(file, 'utf8')}\n--> statement-breakpoint\nSELECT 1/0;`);
      const client = createSqlClient(testDatabaseUrl(), { max: 1, onnotice: () => {} });
      try {
        await expect(migrate(drizzle(client), { migrationsFolder: dir })).rejects.toThrow();
      } finally {
        await client.end();
      }
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }

    const [tables] = await sql<{ n: number }[]>`
      SELECT count(*)::int AS n FROM pg_tables
      WHERE schemaname = 'public' AND tablename IN ('photo_objects', 'post_likes', 'post_comments', 'hidden_posts')`;
    expect(tables!.n).toBe(0);
    const cols = await sql`SELECT column_name FROM information_schema.columns
                           WHERE table_schema = 'public' AND table_name = 'task_completions'
                             AND column_name IN ('comment', 'published_at', 'post_id', 'photo_key')`;
    expect(cols).toEqual([]);
    const [fn] = await sql<{ n: number }[]>`SELECT count(*)::int AS n FROM pg_proc WHERE proname = 'task_completions_social_guard'`;
    expect(fn!.n).toBe(0);

    await applyPendingMigrations();
    const [after] = await sql<{ n: number }[]>`
      SELECT count(*)::int AS n FROM pg_tables
      WHERE schemaname = 'public' AND tablename IN ('photo_objects', 'post_likes', 'post_comments', 'hidden_posts')`;
    expect(after!.n).toBe(4);
  });
});
