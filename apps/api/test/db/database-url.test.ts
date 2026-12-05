// Producción exige TLS hacia la base de datos (T013); desarrollo y tests no se ven afectados.
import { describe, expect, it } from 'vitest';
import { loadConfig } from '../../src/config.js';
import { assertSecureDatabaseUrl } from '../../src/db/database-url.js';

const U = 'postgres://u:clave-secreta@ep-x.neon.tech/db';

describe('assertSecureDatabaseUrl', () => {
  it.each(['require', 'verify-ca', 'verify-full'])('en producción acepta sslmode=%s', (m) => {
    expect(() => assertSecureDatabaseUrl(`${U}?sslmode=${m}`, 'production')).not.toThrow();
    expect(() => assertSecureDatabaseUrl(`${U}?foo=1&sslmode=${m}`, 'production')).not.toThrow();
  });

  it.each([
    ['disable', `${U}?sslmode=disable`],
    ['prefer', `${U}?sslmode=prefer`],
    ['allow', `${U}?sslmode=allow`],
    ['ausente', U],
    ['vacío', `${U}?sslmode=`],
  ])('en producción rechaza sslmode %s, sin imprimir la URL', (_n, url) => {
    let msg = '';
    try {
      assertSecureDatabaseUrl(url, 'production');
    } catch (e) {
      msg = (e as Error).message;
    }
    expect(msg).toMatch(/DATABASE_URL.*sslmode/);
    expect(msg).not.toContain('clave-secreta');
    expect(msg).not.toContain('neon.tech');
  });

  it('rechaza una URL ilegible sin imprimirla', () => {
    let msg = '';
    try {
      assertSecureDatabaseUrl('no es una url clave-secreta', 'production');
    } catch (e) {
      msg = (e as Error).message;
    }
    expect(msg).toMatch(/DATABASE_URL/);
    expect(msg).not.toContain('clave-secreta');
  });

  it('fuera de producción no exige nada (puerto 5433 local y tests)', () => {
    for (const env of ['development', 'test', undefined]) {
      expect(() =>
        assertSecureDatabaseUrl('postgres://taskillo:taskillo@localhost:5433/taskillo', env),
      ).not.toThrow();
    }
  });
});

describe('loadConfig aplica la misma validación', () => {
  const prod = {
    NODE_ENV: 'production',
    JWT_SECRET: 'q'.repeat(48),
    PUBLIC_BASE_URL: 'https://api.ejemplo.es',
  };

  it('producción con sslmode=disable falla y con require pasa', () => {
    expect(() => loadConfig({ ...prod, DATABASE_URL: `${U}?sslmode=disable` })).toThrow(
      /DATABASE_URL/,
    );
    expect(() => loadConfig({ ...prod, DATABASE_URL: `${U}?sslmode=require` })).not.toThrow();
  });

  it('desarrollo y test con la base local siguen valiendo', () => {
    const DATABASE_URL = 'postgres://taskillo:taskillo@localhost:5433/taskillo';
    expect(() => loadConfig({ DATABASE_URL, JWT_SECRET: 'x'.repeat(32) })).not.toThrow();
    expect(() =>
      loadConfig({ DATABASE_URL, JWT_SECRET: 'x'.repeat(32), NODE_ENV: 'test' }),
    ).not.toThrow();
  });
});

describe('sslmode repetido', () => {
  it('rechaza un sslmode repetido aunque el primero sea seguro (postgres.js usa el último)', () => {
    expect(() =>
      assertSecureDatabaseUrl(`${U}?sslmode=require&sslmode=disable`, 'production'),
    ).toThrow(/DATABASE_URL/);
    expect(() =>
      assertSecureDatabaseUrl(`${U}?sslmode=require&sslmode=require`, 'production'),
    ).toThrow(/DATABASE_URL/);
  });

  it('el error no incluye la URL', () => {
    expect(() =>
      assertSecureDatabaseUrl(`${U}?sslmode=require&sslmode=disable`, 'production'),
    ).toThrow(expect.objectContaining({ message: expect.not.stringContaining('@') }));
  });
});
