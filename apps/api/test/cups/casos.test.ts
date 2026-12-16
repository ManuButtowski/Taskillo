// Forma y coherencia interna de las baterías compartidas de copas (T001; research R1, R2 y R11)
// y de rachas (T010; research R3, R4 y R11).
// No prueba el servidor (eso es la función SQL y el push): comprueba que el fichero es válido y
// que cada `esperado` cumple la regla por sí mismo. No sustituye a la revisión a mano.
import { describe, expect, it } from 'vitest';
import { CATEGORIAS_COPAS, copas } from './copas.js';
import { CATEGORIAS_RACHAS, rachas } from './rachas.js';

/** Fecha de calendario de un instante en una zona IANA (Intl, independiente de PostgreSQL). */
function fechaEnZona(instante: string, zona: string): string {
  const partes = new Intl.DateTimeFormat('en-CA', {
    timeZone: zona,
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).formatToParts(new Date(instante));
  const v = (t: string) => partes.find((p) => p.type === t)!.value;
  return `${v('year')}-${v('month')}-${v('day')}`;
}

const cmp = (a: string, b: string) => (a < b ? -1 : a > b ? 1 : 0);

describe('batería compartida de copas', () => {
  it('cubre todas las categorías y los nombres son únicos', () => {
    expect([...new Set(copas.casos.map((c) => c.categoria))].sort()).toEqual([...CATEGORIAS_COPAS].sort());
    const nombres = copas.casos.map((c) => c.nombre);
    expect(new Set(nombres).size).toBe(nombres.length);
  });

  describe.each(copas.casos.map((c) => [c.nombre, c] as const))('%s', (_nombre, caso) => {
    it('la zona es un nombre IANA válido', () => {
      expect(() => new Intl.DateTimeFormat('es', { timeZone: caso.zona })).not.toThrow();
    });

    it('los ids son únicos y el esperado lleva exactamente esos ids', () => {
      const ids = caso.completados.map((c) => c.id);
      expect(new Set(ids).size).toBe(ids.length);
      expect(Object.keys(caso.esperado).sort()).toEqual([...ids].sort());
    });

    it('el día de copas es la fecha de completedAt en la zona del caso', () => {
      for (const c of caso.completados) {
        expect(caso.esperado[c.id]!.cupDate, c.id).toBe(fechaEnZona(c.completedAt, caso.zona));
      }
    });

    it('los borrados valen 0 y cada día da min(vivos, tope) a los primeros por (completedAt, id)', () => {
      for (const c of caso.completados) {
        if (c.deleted) expect(caso.esperado[c.id]!.pointsAwarded, c.id).toBe(0);
      }
      const dias = new Set(Object.values(caso.esperado).map((e) => e.cupDate));
      for (const dia of dias) {
        const vivos = caso.completados
          .filter((c) => !c.deleted && caso.esperado[c.id]!.cupDate === dia)
          .sort((a, b) => cmp(a.completedAt, b.completedAt) || cmp(a.id, b.id));
        const total = vivos.reduce((s, c) => s + caso.esperado[c.id]!.pointsAwarded, 0);
        expect(total, `total del ${dia}`).toBe(Math.min(vivos.length, caso.tope));
        vivos.forEach((c, i) => {
          expect(caso.esperado[c.id]!.pointsAwarded, `${dia} posición ${i + 1}`).toBe(i < caso.tope ? 1 : 0);
        });
      }
    });
  });
});

describe('batería compartida de rachas', () => {
  it('cubre todas las categorías y los nombres son únicos', () => {
    expect([...new Set(rachas.casos.map((c) => c.categoria))].sort()).toEqual([...CATEGORIAS_RACHAS].sort());
    const nombres = rachas.casos.map((c) => c.nombre);
    expect(new Set(nombres).size).toBe(nombres.length);
  });

  describe.each(rachas.casos.map((c) => [c.nombre, c] as const))('%s', (_nombre, caso) => {
    it('las metas van en orden estrictamente ascendente de fecha de efecto', () => {
      for (let i = 1; i < caso.metas.length; i++) {
        expect(cmp(caso.metas[i - 1]!.effectiveFrom, caso.metas[i]!.effectiveFrom), `meta ${i}`).toBe(-1);
      }
    });

    it('la máxima nunca es menor que la actual', () => {
      expect(caso.esperado.longest).toBeGreaterThanOrEqual(caso.esperado.current);
    });

    it('ninguna racha pasa del número de días hasta hoy con copas', () => {
      const dias = Object.entries(caso.totales).filter(([d, n]) => d <= caso.hoy && n > 0).length;
      expect(caso.esperado.longest).toBeLessThanOrEqual(dias);
    });
  });
});
