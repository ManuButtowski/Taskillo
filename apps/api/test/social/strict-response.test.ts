// Guardia de respuesta estricta del cuadrante (T011; research R3, R13). Un mapeo que añade un campo
// (en el sobre o en cualquier elemento, visible u ocupado) produce un 500 sin datos, nunca una fuga:
// los esquemas de salida son `.strict()` en todos los niveles y la ruta pasa por `respondStrict`. Si
// alguien cambia un esquema a `z.object` (que descarta en silencio) o a `.passthrough()`, este test
// falla.
import { Hono } from 'hono';
import { describe, expect, it } from 'vitest';
import { createLogger } from '../../src/lib/logger.js';
import { respondStrict } from '../../src/social/not-found.js';
import { FriendScheduleResponse } from '../../src/social/schemas.js';

const visible = {
  id: '9b1deb4d-3b7d-4bad-9bdd-2b0d7b3dcb6d',
  masked: false,
  title: 'Pádel',
  date: '2026-12-16',
  startTime: '18:00',
  durationMinutes: 90,
  groupName: 'Deporte',
  colorHex: '#22C55E',
};
const busy = {
  id: '1b9d6bcd-bbfd-4b2d-9b5d-ab8dfbbd4bed',
  masked: true,
  title: 'OCUPADO',
  date: '2026-12-16',
  startTime: '10:00',
  durationMinutes: null,
  colorHex: '#9CA3AF',
};

async function send(body: unknown) {
  const logs: string[] = [];
  const a = new Hono();
  a.get('/x', (c) => respondStrict(c, createLogger({ write: (l) => void logs.push(l) }), FriendScheduleResponse, body));
  const res = await a.request('/x');
  return { status: res.status, text: await res.text(), logs: logs.join('\n') };
}

describe('respuesta estricta del cuadrante', () => {
  it('el cuerpo correcto sale con 200', async () => {
    const r = await send({ date: '2026-12-16', items: [visible, busy] });
    expect(r.status).toBe(200);
    expect(JSON.parse(r.text)).toEqual({ date: '2026-12-16', items: [visible, busy] });
  });

  const fugas: [string, unknown][] = [
    ['zona en el sobre', { date: '2026-12-16', items: [], timezone: 'SECRETO-ZONA' }],
    ['notas en un visible', { date: '2026-12-16', items: [{ ...visible, notes: 'SECRETO-NOTA' }] }],
    ['taskId en un visible', { date: '2026-12-16', items: [{ ...visible, taskId: 'SECRETO-ID' }] }],
    ['nombre de grupo en un ocupado', { date: '2026-12-16', items: [{ ...busy, groupName: 'SECRETO-GRUPO' }] }],
    ['título real en un ocupado', { date: '2026-12-16', items: [{ ...busy, title: 'SECRETO-TITULO' }] }],
    ['color real en un ocupado', { date: '2026-12-16', items: [{ ...busy, colorHex: '#B91C1C', note: 'SECRETO' }] }],
    ['done en un ocupado', { date: '2026-12-16', items: [{ ...busy, done: true, x: 'SECRETO' }] }],
  ];
  for (const [nombre, body] of fugas) {
    it(`${nombre}: 500 sin datos y el log sin el valor`, async () => {
      const r = await send(body);
      expect(r.status).toBe(500);
      expect(r.text).toBe('{"error":{"code":"internal_error","message":"Error interno del servidor."}}');
      expect(r.logs).toContain('strict_response_violation');
      expect(r.logs).not.toContain('SECRETO');
      expect(r.logs).not.toContain('#B91C1C');
    });
  }
});
