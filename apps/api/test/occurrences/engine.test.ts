// Motor de ocurrencias (T007, data-model.md "Motor de ocurrencias", research R3). La especificación
// es la batería compartida `packages/contrato/casos/ocurrencias.json`: un `it` por caso. La forma
// del fichero la comprueba `casos.test.ts`; aquí solo se compara la salida del motor.
import { describe, expect, it } from 'vitest';
import { isOccurrence, occurrences, undated, type EngineTask } from '../../src/occurrences/engine.js';
import { completionId, exceptionId } from '../../src/sync/ids.js';
import { bateria } from './bateria.js';

describe('motor de ocurrencias: batería compartida', () => {
  it('la batería tiene casos de las 8 categorías', () => {
    expect([...new Set(bateria.casos.map((c) => c.categoria))].sort()).toEqual([1, 2, 3, 4, 5, 6, 7, 8]);
  });

  it('los vectores uuidV5 coinciden con ids.ts', () => {
    expect(bateria.uuidV5.length).toBeGreaterThan(0);
    for (const v of bateria.uuidV5) {
      const id = v.kind === 'exception' ? exceptionId(v.taskId, v.occurrenceDate) : completionId(v.taskId, v.occurrenceDate);
      expect(id, `${v.kind} ${v.taskId} ${v.occurrenceDate}`).toBe(v.id);
    }
  });

  it.each(bateria.casos.map((c) => [`[${c.categoria}] ${c.nombre}`, c] as const))('%s', (_nombre, caso) => {
    const salida = occurrences(
      { tasks: caso.tareas, exceptions: caso.excepciones, completions: caso.completados },
      { from: caso.rango.desde, to: caso.rango.hasta },
      caso.modo,
    );
    expect(salida).toEqual(caso.esperado);
  });
});

const base: EngineTask = {
  id: '00000000-0000-4000-8000-000000000001',
  groupId: null,
  scheduledDate: null,
  startTime: null,
  durationMinutes: null,
  recurrenceType: null,
  recurrenceDays: null,
  recurrenceStartDate: null,
  recurrenceEndDate: null,
};

describe('isOccurrence', () => {
  it('una tarea no recurrente no tiene ocurrencias de regla', () => {
    expect(isOccurrence({ ...base, scheduledDate: '2026-12-01' }, '2026-12-01')).toBe(false);
  });

  it('respeta el inicio y el fin de la regla', () => {
    const t = { ...base, recurrenceType: 'DAILY' as const, recurrenceStartDate: '2026-12-01', recurrenceEndDate: '2026-12-03' };
    expect(isOccurrence(t, '2026-11-30')).toBe(false);
    expect(isOccurrence(t, '2026-12-01')).toBe(true);
    expect(isOccurrence(t, '2026-12-03')).toBe(true);
    expect(isOccurrence(t, '2026-12-04')).toBe(false);
  });

  it('semanal usa el día ISO (lunes = 1, domingo = 7)', () => {
    const t = { ...base, recurrenceType: 'WEEKLY' as const, recurrenceDays: [1, 7], recurrenceStartDate: '2026-11-01' };
    expect(isOccurrence(t, '2026-11-30')).toBe(true); // lunes
    expect(isOccurrence(t, '2026-11-29')).toBe(true); // domingo
    expect(isOccurrence(t, '2026-12-01')).toBe(false); // martes
  });

  it('mensual el 31 cae en el último día de los meses cortos', () => {
    const t = { ...base, recurrenceType: 'MONTHLY' as const, recurrenceDays: [31], recurrenceStartDate: '2027-01-01' };
    expect(isOccurrence(t, '2027-02-28')).toBe(true);
    expect(isOccurrence(t, '2027-04-30')).toBe(true);
    expect(isOccurrence(t, '2027-05-30')).toBe(false);
    expect(isOccurrence(t, '2027-05-31')).toBe(true);
  });
});

describe('undated', () => {
  it('devuelve solo las tareas sin fecha ni recurrencia, con su estado', () => {
    const sinFecha = { ...base, id: '00000000-0000-4000-8000-00000000000a', groupId: '00000000-0000-4000-8000-0000000000f1' };
    const otraSinFecha = { ...base, id: '00000000-0000-4000-8000-00000000000b' };
    const puntual = { ...base, id: '00000000-0000-4000-8000-00000000000c', scheduledDate: '2026-12-01' };
    const diaria = { ...base, id: '00000000-0000-4000-8000-00000000000d', recurrenceType: 'DAILY' as const, recurrenceStartDate: '2026-12-01' };
    const r = undated({
      tasks: [otraSinFecha, puntual, sinFecha, diaria],
      exceptions: [],
      completions: [{ taskId: sinFecha.id, occurrenceDate: '2026-11-28' }],
    });
    expect(r).toEqual([
      { taskId: sinFecha.id, groupId: sinFecha.groupId, done: true },
      { taskId: otraSinFecha.id, groupId: null, done: false },
    ]);
  });
});
