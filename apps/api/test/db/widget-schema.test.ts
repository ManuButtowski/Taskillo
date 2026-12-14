// Migración 0005 de la spec 006 (data-model.md) contra un PostgreSQL real: el token de avisos del
// dispositivo y la visibilidad del grupo en el widget, y que una base con datos las reciba bien.
import { randomUUID } from 'node:crypto';
import { cp, mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { drizzle } from 'drizzle-orm/postgres-js';
import { migrate } from 'drizzle-orm/postgres-js/migrator';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { createDb, createSqlClient, type Database } from '../../src/db/client.js';
import { MIGRATIONS_FOLDER, runMigrations } from '../../src/migrate.js';
import { testDatabaseUrl, truncateAll } from '../support/db.js';

const ARGON = '$argon2id$v=19$m=19456,t=2,p=1$c2FsdA$aGFzaA';
const quiet = { onnotice: () => {} };

let db: Database;
let sql: Database['client'];

// Fila creada con el esquema anterior (hasta 0004), antes de aplicar la 0005.
const previous = { userId: randomUUID(), groupId: randomUUID(), deviceId: randomUUID() };

/** Aplica solo las migraciones hasta `lastIdx` desde una copia recortada de la carpeta. */
async function migrateUpTo(url: string, lastIdx: number): Promise<void> {
  const folder = await mkdtemp(join(tmpdir(), 'taskillo-migraciones-'));
  const client = createSqlClient(url, { ...quiet, max: 1 });
  try {
    await cp(MIGRATIONS_FOLDER, folder, { recursive: true });
    const journalPath = join(folder, 'meta', '_journal.json');
    const journal = JSON.parse(await readFile(journalPath, 'utf8')) as { entries: { idx: number }[] };
    journal.entries = journal.entries.filter((e) => e.idx <= lastIdx);
    await writeFile(journalPath, JSON.stringify(journal));
    await migrate(drizzle(client), { migrationsFolder: folder });
  } finally {
    await client.end();
    await rm(folder, { recursive: true, force: true });
  }
}

beforeAll(async () => {
  const url = testDatabaseUrl();
  const admin = createSqlClient(url, { ...quiet, max: 1 });
  try {
    await admin.unsafe('DROP SCHEMA IF EXISTS drizzle CASCADE; DROP SCHEMA IF EXISTS public CASCADE; CREATE SCHEMA public;');
  } finally {
    await admin.end();
  }
  await migrateUpTo(url, 4);
  const seed = createSqlClient(url, { ...quiet, max: 1 });
  try {
    await seed`INSERT INTO users (id, email, password_hash, username, display_name)
               VALUES (${previous.userId}, 'previo@example.com', ${ARGON}, 'previo', 'Previo')`;
    await seed`INSERT INTO task_groups (id, user_id, name) VALUES (${previous.groupId}, ${previous.userId}, 'Casa')`;
    await seed`INSERT INTO devices (id, user_id, platform) VALUES (${previous.deviceId}, ${previous.userId}, 'android')`;
  } finally {
    await seed.end();
  }
  await runMigrations(url, quiet);
  db = createDb(url, quiet);
  sql = db.client;
});

afterAll(async () => {
  await sql?.end();
});

describe('migración 0005 sobre una base con datos', () => {
  it('el grupo previo queda visible en el widget y el dispositivo previo sin token', async () => {
    const [group] = await sql`SELECT is_visible_in_widget FROM task_groups WHERE id = ${previous.groupId}`;
    expect(group?.is_visible_in_widget).toBe(true);
    const [device] = await sql`SELECT fcm_token FROM devices WHERE id = ${previous.deviceId}`;
    expect(device?.fcm_token).toBeNull();
  });

  it('las columnas nuevas tienen el tipo, nulidad y valor por defecto del modelo', async () => {
    const cols = await sql`SELECT table_name || '.' || column_name AS col, data_type, is_nullable, column_default
                           FROM information_schema.columns
                           WHERE table_schema = 'public'
                             AND column_name IN ('fcm_token', 'is_visible_in_widget')
                           ORDER BY col`;
    expect(cols).toEqual([
      { col: 'devices.fcm_token', data_type: 'text', is_nullable: 'YES', column_default: null },
      { col: 'task_groups.is_visible_in_widget', data_type: 'boolean', is_nullable: 'NO', column_default: 'true' },
    ]);
  });
});

describe('devices.fcm_token', () => {
  let userId: string;

  beforeEach(async () => {
    await truncateAll(sql);
    userId = randomUUID();
    await sql`INSERT INTO users (id, email, password_hash, username, display_name)
              VALUES (${userId}, 'token@example.com', ${ARGON}, 'token', 'Token')`;
  });

  function insertDevice(platform: string, token: string | null) {
    return sql`INSERT INTO devices (id, user_id, platform, fcm_token)
               VALUES (${randomUUID()}, ${userId}, ${platform}, ${token}) RETURNING *`;
  }

  const violation = (constraint: string) => ({ constraint_name: constraint });

  it('admite el patrón del modelo en un Android, hasta 4096 caracteres', async () => {
    const [row] = await insertDevice('android', 'aZ09_:-');
    expect(row?.fcm_token).toBe('aZ09_:-');
    await insertDevice('android', 'a'.repeat(4096));
  });

  it('es único entre todas las filas, aunque sean de otra cuenta', async () => {
    await insertDevice('android', 'mismo-token');
    const otherId = randomUUID();
    await sql`INSERT INTO users (id, email, password_hash, username, display_name)
              VALUES (${otherId}, 'otro@example.com', ${ARGON}, 'otro', 'Otro')`;
    await expect(
      sql`INSERT INTO devices (id, user_id, platform, fcm_token)
          VALUES (${randomUUID()}, ${otherId}, 'android', 'mismo-token')`,
    ).rejects.toMatchObject(violation('devices_fcm_token_key'));
  });

  it('varios dispositivos pueden no tener token', async () => {
    await insertDevice('android', null);
    await insertDevice('android', null);
  });

  it('rechaza un token en un dispositivo que no es Android', async () => {
    await expect(insertDevice('windows', 'token-valido')).rejects.toMatchObject(violation('devices_fcm_token_chk'));
    await insertDevice('windows', null);
  });

  it('rechaza caracteres fuera del patrón, el vacío y más de 4096', async () => {
    for (const bad of ['con espacio', 'con.punto', 'con/barra', 'ñ', '', 'a'.repeat(4097), 'linea\n']) {
      await expect(insertDevice('android', bad)).rejects.toMatchObject(violation('devices_fcm_token_chk'));
    }
  });
});
