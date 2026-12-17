// Racha en TypeScript (spec 008, T013; research R4 y R12). Misma regla que
// `apps/app/lib/domain/cups/streaks.dart`: la vigilan TODOS los casos compartidos de
// `packages/contrato/casos/rachas.json` (principio VIII), más los bordes que no caben en la batería.
import { describe, expect, it } from 'vitest';
import { computeStreak, DEFAULT_STREAK_GOAL, goalFor } from '../../src/cups/streaks.js';
import { rachas } from './rachas.js';

describe('computeStreak: casos compartidos de rachas.json', () => {
  for (const caso of rachas.casos) {
    it(`[${caso.categoria}] ${caso.nombre}`, () => {
      const totals = new Map(Object.entries(caso.totales));
      expect(computeStreak(totals, caso.metas, caso.hoy)).toEqual(caso.esperado);
    });
  }
});

describe('goalFor', () => {
  const metas = [
    { effectiveFrom: '2026-12-10', goal: 3 },
    { effectiveFrom: '2026-12-01', goal: 2 },
  ];
  it('sin historial, la meta por defecto', () => {
    expect(goalFor('2026-12-16', [])).toBe(DEFAULT_STREAK_GOAL);
    expect(DEFAULT_STREAK_GOAL).toBe(1);
  });
  it('la del periodo con mayor effectiveFrom ≤ día, sin depender del orden', () => {
    expect(goalFor('2026-11-30', metas)).toBe(1);
    expect(goalFor('2026-12-01', metas)).toBe(2);
    expect(goalFor('2026-12-09', metas)).toBe(2);
    expect(goalFor('2026-12-10', metas)).toBe(3);
    expect(goalFor('2026-12-31', [...metas].reverse())).toBe(3);
  });
});

describe('bordes', () => {
  it('sin datos: 0 y 0', () => {
    expect(computeStreak(new Map(), [], '2026-12-16')).toEqual({ current: 0, longest: 0 });
  });

  it('1100 días seguidos hasta hoy (cruza bisiestos y cambios de hora)', () => {
    const totals = new Map<string, number>();
    const d = new Date('2026-12-16T00:00:00.000Z');
    for (let i = 0; i < 1100; i++) {
      totals.set(d.toISOString().slice(0, 10), 1);
      d.setUTCDate(d.getUTCDate() - 1);
    }
    expect(computeStreak(totals, [], '2026-12-16')).toEqual({ current: 1100, longest: 1100 });
  });

  it('los días posteriores a hoy y los totales a 0 no cuentan', () => {
    const totals = new Map([
      ['2026-12-15', 1],
      ['2026-12-16', 0],
      ['2026-12-17', 5],
    ]);
    expect(computeStreak(totals, [], '2026-12-16')).toEqual({ current: 1, longest: 1 });
  });
});
