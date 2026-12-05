// Cierre ordenado ante promesas rechazadas o excepciones sin capturar, y statement_timeout (T008).
import { EventEmitter } from 'node:events';
import { afterAll, describe, expect, it, vi } from 'vitest';
import { createDb, dbOptions } from '../../src/db/client.js';
import { installProcessGuards } from '../../src/lib/process-guards.js';
import { createLogger } from '../../src/lib/logger.js';
import { testDatabaseUrl } from '../support/db.js';

function setup() {
  const proc = new EventEmitter();
  const lines: string[] = [];
  const logger = createLogger({ write: (l: string) => void lines.push(l) });
  const shutdown = vi.fn();
  const forceExit = vi.fn();
  const timers: Array<() => void> = [];
  const dispose = installProcessGuards({
    proc,
    logger,
    shutdown,
    forceExit,
    graceMs: 50,
    setTimer: (fn) => {
      timers.push(fn);
      return { unref() {} } as unknown as NodeJS.Timeout;
    },
  });
  return { proc, lines, shutdown, forceExit, timers, dispose };
}

describe('installProcessGuards', () => {
  it('unhandledRejection registra sin datos del usuario y llama al cierre ordenado con código 1', () => {
    const { proc, lines, shutdown } = setup();
    const err = new Error('fallo con maria@example.com y un hash secreto');
    proc.emit('unhandledRejection', err, Promise.resolve());
    expect(shutdown).toHaveBeenCalledTimes(1);
    expect(shutdown).toHaveBeenCalledWith(1);
    const log = lines.join('\n');
    expect(log).toContain('unhandledRejection');
    expect(log).not.toContain('maria@example.com');
    expect(log).not.toContain('hash secreto');
  });

  it('uncaughtException también cierra, y una segunda señal no vuelve a cerrar', () => {
    const { proc, shutdown } = setup();
    proc.emit('uncaughtException', new Error('x'));
    proc.emit('unhandledRejection', 'cadena con datos', Promise.resolve());
    expect(shutdown).toHaveBeenCalledTimes(1);
  });

  it('una razón que no es un Error no se vuelca al log', () => {
    const { proc, lines } = setup();
    proc.emit('unhandledRejection', { email: 'maria@example.com' }, Promise.resolve());
    expect(lines.join('\n')).not.toContain('maria@example.com');
  });

  it('si el cierre ordenado no acaba en el plazo, fuerza la salida con código 1', () => {
    const { proc, forceExit, timers } = setup();
    proc.emit('uncaughtException', new Error('x'));
    expect(forceExit).not.toHaveBeenCalled();
    timers[0]!();
    expect(forceExit).toHaveBeenCalledWith(1);
  });

  it('dispose quita los manejadores', () => {
    const { proc, shutdown, dispose } = setup();
    dispose();
    expect(proc.listenerCount('unhandledRejection')).toBe(0);
    expect(proc.listenerCount('uncaughtException')).toBe(0);
    expect(shutdown).not.toHaveBeenCalled();
  });
});

describe('statement_timeout de la conexión', () => {
  const quiet = { onnotice: () => {} };
  const dbs: Array<ReturnType<typeof createDb>> = [];
  afterAll(async () => {
    await Promise.all(dbs.map((d) => d.client.end()));
  });

  it('una consulta que supera el límite falla con 57014', async () => {
    const d = createDb(testDatabaseUrl(), { ...quiet, max: 1, connection: { statement_timeout: 200 } });
    dbs.push(d);
    const t0 = Date.now();
    await expect(d.client`SELECT pg_sleep(3)`).rejects.toMatchObject({ code: '57014' });
    expect(Date.now() - t0).toBeLessThan(2_500);
    // La conexión sigue sirviendo después del timeout.
    expect((await d.client`SELECT 1 AS n`)[0]).toEqual({ n: 1 });
  });

  it('el límite no pisa la zona UTC de la sesión', async () => {
    const d = createDb(testDatabaseUrl(), { ...quiet, max: 1, connection: { statement_timeout: 5000 } });
    dbs.push(d);
    expect((await d.client`SHOW timezone`)[0]).toEqual({ TimeZone: 'UTC' });
  });
});

describe('dbOptions (parámetros de arranque de la conexión)', () => {
  it('sin DB_STATEMENT_TIMEOUT_MS no envía statement_timeout (el pooler de Neon puede rechazarlo)', () => {
    const o = dbOptions({ DB_POOL_MAX: 10, DB_STATEMENT_TIMEOUT_MS: undefined });
    expect(o.max).toBe(10);
    expect(o.connection).toBeUndefined();
  });

  it('con valor lo envía como parámetro de arranque', () => {
    const o = dbOptions({ DB_POOL_MAX: 4, DB_STATEMENT_TIMEOUT_MS: 5000 });
    expect(o.max).toBe(4);
    expect(o.connection).toEqual({ statement_timeout: 5000 });
  });
});
