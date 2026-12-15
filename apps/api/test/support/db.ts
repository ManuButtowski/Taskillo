// Utilidades comunes para los tests que usan PostgreSQL real.
// La base sale SIEMPRE de TEST_DATABASE_URL y se vacía en cada ejecución: por eso se niegan a
// arrancar si falta o si apunta a la misma base que DATABASE_URL (nunca tocar datos reales).
import { cpSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { drizzle } from 'drizzle-orm/postgres-js';
import { migrate } from 'drizzle-orm/postgres-js/migrator';
import { createDb, createSqlClient, type Database } from '../../src/db/client.js';
import { MIGRATIONS_FOLDER, runMigrations } from '../../src/migrate.js';

const quiet = { onnotice: () => {} };

function sameDatabase(a: string, b: string): boolean {
  if (a === b) return true;
  try {
    const ua = new URL(a);
    const ub = new URL(b);
    return ua.hostname === ub.hostname && ua.port === ub.port && ua.pathname === ub.pathname;
  } catch {
    return false;
  }
}

function databaseName(url: string): string {
  try {
    return decodeURIComponent(new URL(url).pathname.replace(/^\//, ''));
  } catch {
    return '';
  }
}

/** Valida las URLs y devuelve la de tests. Lanza un error sin incluir ninguna URL (llevan credenciales). */
export function assertTestDatabaseUrl(testUrl: string | undefined, databaseUrl: string | undefined): string {
  if (!testUrl) {
    throw new Error('Falta TEST_DATABASE_URL: los tests de base de datos necesitan su propia base');
  }
  if (!databaseName(testUrl).endsWith('_test')) {
    throw new Error('El nombre de la base de TEST_DATABASE_URL debe terminar en _test');
  }
  if (databaseUrl && sameDatabase(testUrl, databaseUrl)) {
    throw new Error('TEST_DATABASE_URL no puede coincidir con DATABASE_URL');
  }
  return testUrl;
}

export function testDatabaseUrl(): string {
  return assertTestDatabaseUrl(process.env.TEST_DATABASE_URL, process.env.DATABASE_URL);
}

async function dropSchemas(url: string): Promise<void> {
  const admin = createDb(url, { max: 1, ...quiet });
  try {
    await admin.client.unsafe(
      'DROP SCHEMA IF EXISTS drizzle CASCADE; DROP SCHEMA IF EXISTS public CASCADE; CREATE SCHEMA public;',
    );
  } finally {
    await admin.client.end();
  }
}

/** Parte de cero: borra los esquemas, aplica las migraciones reales y devuelve la conexión. */
export async function setupTestDb(): Promise<Database> {
  const url = testDatabaseUrl();
  await dropSchemas(url);
  await runMigrations(url, quiet);
  return createDb(url, quiet);
}

/**
 * Parte de cero y aplica las migraciones reales solo hasta `lastTag` incluida (p. ej.
 * `0005_widget_push`), para probar el relleno de datos de una migración posterior: se copian a un
 * directorio temporal con `_journal.json` recortado. Después, `applyPendingMigrations()` aplica el
 * resto con la carpeta real, como en un despliegue.
 */
export async function setupTestDbUpTo(lastTag: string): Promise<Database> {
  const url = testDatabaseUrl();
  await dropSchemas(url);
  const dir = mkdtempSync(join(tmpdir(), 'taskillo-migraciones-'));
  try {
    cpSync(MIGRATIONS_FOLDER, dir, { recursive: true });
    const journalPath = join(dir, 'meta', '_journal.json');
    const journal = JSON.parse(readFileSync(journalPath, 'utf8')) as { entries: { tag: string }[] };
    const last = journal.entries.findIndex((e) => e.tag === lastTag);
    if (last < 0) throw new Error(`no existe la migración ${lastTag}`);
    journal.entries = journal.entries.slice(0, last + 1);
    writeFileSync(journalPath, JSON.stringify(journal));
    const client = createSqlClient(url, { ...quiet, max: 1 });
    try {
      await migrate(drizzle(client), { migrationsFolder: dir });
    } finally {
      await client.end();
    }
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
  return createDb(url, quiet);
}

/** Aplica las migraciones reales pendientes (la carpeta `apps/api/drizzle/` completa). */
export async function applyPendingMigrations(): Promise<void> {
  await runMigrations(testDatabaseUrl(), quiet);
}

/** Vacía todas las tablas del esquema public (también las que añadan specs futuras). */
export async function truncateAll(sql: Database['client']): Promise<void> {
  const rows = await sql<{ name: string }[]>`
    SELECT quote_ident(tablename) AS name FROM pg_tables WHERE schemaname = 'public'`;
  if (rows.length === 0) return;
  await sql.unsafe(`TRUNCATE ${rows.map((r) => r.name).join(', ')} CASCADE`);
}
