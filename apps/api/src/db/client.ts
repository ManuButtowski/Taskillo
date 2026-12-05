import { drizzle } from 'drizzle-orm/postgres-js';
import postgres from 'postgres';
import * as schema from './schema.js';

export type SqlClient = postgres.Sql;

/**
 * Cliente `postgres` con la zona de la sesión fijada a UTC: las fechas se guardan como
 * TIMESTAMPTZ y las caducidades se calculan en SQL con now() (data-model.md, "Tiempo").
 */
export function createSqlClient(url: string, options: postgres.Options<{}> = {}): SqlClient {
  return postgres(url, {
    ...options,
    connection: { ...options.connection, TimeZone: 'UTC' },
  });
}

export function createDb(url: string, options: postgres.Options<{}> = {}) {
  const client = createSqlClient(url, options);
  return { client, db: drizzle(client, { schema }) };
}

export type Database = ReturnType<typeof createDb>;

/**
 * Opciones del pool a partir de la configuración. `statement_timeout` solo se envía como
 * parámetro de arranque si se configuró: el pooler de Neon (PgBouncer, host `-pooler`)
 * puede rechazarlo. Sin valor, el tope se fija en el servidor (`ALTER ROLE ... SET`).
 */
export function dbOptions(c: {
  DB_POOL_MAX: number;
  DB_STATEMENT_TIMEOUT_MS?: number | undefined;
}): postgres.Options<{}> {
  return {
    max: c.DB_POOL_MAX,
    ...(c.DB_STATEMENT_TIMEOUT_MS
      ? { connection: { statement_timeout: c.DB_STATEMENT_TIMEOUT_MS } }
      : {}),
  };
}
