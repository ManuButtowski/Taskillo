// Ids deterministas de excepciones y completados (T002, research R1).
import { describe, expect, it } from 'vitest';
import { completionId, exceptionId, NS_TASKILLO } from '../../src/sync/ids.js';

const T = '0193a000-0000-7000-8000-0000000000aa';
const UUID_V5 = /^[0-9a-f]{8}-[0-9a-f]{4}-5[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;

describe('ids deterministas', () => {
  it('el espacio de nombres es el fijado en el data-model', () => {
    expect(NS_TASKILLO).toBe('09e8260a-af3c-48dd-b80b-f6519273c822');
  });

  it('son UUIDv5 en minúsculas y deterministas', () => {
    const a = exceptionId(T, '2026-12-07');
    expect(a).toMatch(UUID_V5);
    expect(exceptionId(T, '2026-12-07')).toBe(a);
    expect(completionId(T, '2026-12-07')).toMatch(UUID_V5);
    expect(completionId(T, '2026-12-07')).toBe(completionId(T, '2026-12-07'));
  });

  it('el id de la tarea en mayúsculas da el mismo resultado', () => {
    expect(exceptionId(T.toUpperCase(), '2026-12-07')).toBe(exceptionId(T, '2026-12-07'));
    expect(completionId(T.toUpperCase(), '2026-12-07')).toBe(completionId(T, '2026-12-07'));
  });

  it('es distinto por tipo, por tarea y por fecha', () => {
    const ids = new Set([
      exceptionId(T, '2026-12-07'),
      completionId(T, '2026-12-07'),
      exceptionId(T, '2026-12-08'),
      completionId(T, '2026-12-08'),
      exceptionId('0193a000-0000-7000-8000-0000000000ab', '2026-12-07'),
    ]);
    expect(ids.size).toBe(5);
  });
});
