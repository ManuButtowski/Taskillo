// 404 uniforme y respuesta estricta de las rutas sociales (T006; research R2 y R3, contracts/api.md
// §0). Test-primero: `socialNotFound` da siempre el mismo estado, cabeceras (salvo Date) y bytes y
// no sale antes del suelo de tiempo (con el reloj falso, sin medir tiempo real); `respondStrict` con
// un campo de más responde 500 sin enviar datos y sin escribir el valor en el log.
import { Hono } from 'hono';
import { z } from 'zod';
import { describe, expect, it } from 'vitest';
import { createLogger } from '../../src/lib/logger.js';
import {
  NOT_FOUND_BODY,
  notFoundFloor,
  respondStrict,
  socialNotFound,
  type SocialVariables,
} from '../../src/social/not-found.js';
import { FakeClock } from '../support/fake-clock.js';

const headersWithoutDate = (res: Response) =>
  [...res.headers.entries()].filter(([k]) => k.toLowerCase() !== 'date').sort();

function app(clock: FakeClock, floorMs = 50) {
  const a = new Hono<{ Variables: SocialVariables }>();
  a.use(notFoundFloor({ clock, floorMs }));
  // Dos caminos distintos ("no existe" y "sin permiso") que acaban igual.
  a.get('/rapido', (c) => socialNotFound(c));
  a.get('/lento/:ms', async (c) => {
    clock.advance(Number(c.req.param('ms')));
    return socialNotFound(c);
  });
  return a;
}

describe('socialNotFound', () => {
  it('cuerpo exacto del contrato', () => {
    expect(NOT_FOUND_BODY).toBe('{"error":{"code":"not_found","message":"No encontrado."}}');
  });

  it('mismo estado, cabeceras (salvo Date) y bytes por cualquier camino', async () => {
    const clock = new FakeClock();
    const a = app(clock);
    const r1 = await a.request('/rapido');
    const r2 = await a.request('/lento/120');
    expect(r1.status).toBe(404);
    expect(r2.status).toBe(404);
    expect(headersWithoutDate(r1)).toEqual(headersWithoutDate(r2));
    expect(r1.headers.get('content-type')).toBe('application/json');
    const b1 = new Uint8Array(await r1.arrayBuffer());
    const b2 = new Uint8Array(await r2.arrayBuffer());
    expect(b1).toEqual(b2);
    expect(new TextDecoder().decode(b1)).toBe(NOT_FOUND_BODY);
    expect(r1.headers.get('content-length') ?? String(b1.length)).toBe(String(b1.length));
  });

  it('espera lo que falte hasta el suelo, y nada si ya se pasó', async () => {
    const clock = new FakeClock();
    const a = app(clock, 50);
    await a.request('/lento/10');
    expect(clock.sleeps).toEqual([40]);
    clock.sleeps = [];
    await a.request('/rapido');
    expect(clock.sleeps).toEqual([50]);
    clock.sleeps = [];
    await a.request('/lento/70');
    expect(clock.sleeps).toEqual([]);
  });

  it('sin el middleware del suelo falla cerrado (error, nunca un 404 sin suelo)', async () => {
    const a = new Hono<{ Variables: SocialVariables }>();
    a.get('/x', (c) => socialNotFound(c));
    const res = await a.request('/x');
    expect(res.status).toBe(500);
  });
});

describe('respondStrict', () => {
  const Schema = z.strictObject({ username: z.string(), items: z.array(z.strictObject({ title: z.string() })) });

  function strictApp(body: unknown) {
    const logs: string[] = [];
    const logger = createLogger({ write: (l) => void logs.push(l) });
    const a = new Hono();
    a.get('/x', (c) => respondStrict(c, logger, Schema, body));
    return { a, logs };
  }

  it('un cuerpo que cumple el esquema sale tal cual con 200', async () => {
    const { a } = strictApp({ username: 'ana', items: [{ title: 'Pádel' }] });
    const res = await a.request('/x');
    expect(res.status).toBe(200);
    expect(await res.json()).toEqual({ username: 'ana', items: [{ title: 'Pádel' }] });
  });

  it('un campo de más (en cualquier nivel) es un 500 sin datos y el log no lleva el valor', async () => {
    for (const body of [
      { username: 'ana', items: [], notes: 'VALOR-SECRETO-1' },
      { username: 'ana', items: [{ title: 'x', groupId: 'VALOR-SECRETO-1' }] },
    ]) {
      const { a, logs } = strictApp(body);
      const res = await a.request('/x');
      expect(res.status).toBe(500);
      const text = await res.text();
      expect(text).toBe('{"error":{"code":"internal_error","message":"Error interno del servidor."}}');
      expect(logs.join('\n')).toContain('strict_response_violation');
      expect(logs.join('\n')).not.toContain('VALOR-SECRETO');
    }
  });

  it('un tipo incorrecto tampoco escribe el valor en el log', async () => {
    const { a, logs } = strictApp({ username: { secreto: 'VALOR-SECRETO-2' }, items: [] });
    expect((await a.request('/x')).status).toBe(500);
    expect(logs.join('\n')).not.toContain('VALOR-SECRETO');
  });
});
