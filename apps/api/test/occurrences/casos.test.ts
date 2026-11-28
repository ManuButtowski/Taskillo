// Forma y coherencia interna de la batería compartida del motor (T006, data-model.md
// "Casos compartidos"). No prueba el motor (eso es T007): comprueba que el fichero es válido,
// que las entradas pasan las reglas de la API y que cada `esperado` es coherente consigo mismo
// (orden fijado, fin = inicio + duración en aritmética de reloj, rango, grupo).
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';
import { z } from 'zod';
import { completionId, exceptionId } from '../../src/sync/ids.js';
import { TaskExceptionInput, TaskInput } from '../../src/sync/schemas.js';

const RUTA = fileURLToPath(new URL('../../../../packages/contrato/casos/ocurrencias.json', import.meta.url));

const Fecha = z.string().regex(/^\d{4}-\d{2}-\d{2}$/);
const Hora = z.string().regex(/^([01]\d|2[0-3]):[0-5]\d$/);
const Id = z.string().regex(/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/);

const Tarea = z.strictObject({
  id: Id,
  groupId: Id.nullable(),
  scheduledDate: Fecha.nullable(),
  startTime: Hora.nullable(),
  durationMinutes: z.number().int().nullable(),
  recurrenceType: z.enum(['DAILY', 'WEEKLY', 'MONTHLY']).nullable(),
  recurrenceDays: z.array(z.number().int()).nullable(),
  recurrenceStartDate: Fecha.nullable(),
  recurrenceEndDate: Fecha.nullable(),
});
const Excepcion = z.strictObject({
  taskId: Id,
  occurrenceDate: Fecha,
  kind: z.enum(['SKIP', 'MOVE']),
  newDate: Fecha.nullable(),
  newStartTime: Hora.nullable(),
  newDurationMinutes: z.number().int().nullable(),
});
const Completado = z.strictObject({ taskId: Id, occurrenceDate: Fecha });
const Ocurrencia = z.strictObject({
  taskId: Id,
  occurrenceDate: Fecha,
  date: Fecha,
  startTime: Hora.nullable(),
  durationMinutes: z.number().int().nullable(),
  endDate: Fecha.nullable(),
  endTime: Hora.nullable(),
  moved: z.boolean(),
  done: z.boolean(),
  groupId: Id.nullable(),
});
const Caso = z.strictObject({
  nombre: z.string().min(1),
  categoria: z.number().int().min(1).max(8),
  modo: z.enum(['belongs', 'touches']),
  rango: z.strictObject({ desde: Fecha, hasta: Fecha }),
  tareas: z.array(Tarea),
  excepciones: z.array(Excepcion),
  completados: z.array(Completado),
  esperado: z.array(Ocurrencia),
});
const Bateria = z.strictObject({
  version: z.literal(1),
  uuidV5: z.array(
    z.strictObject({
      kind: z.enum(['exception', 'completion']),
      taskId: z.string(),
      occurrenceDate: Fecha,
      id: Id,
    }),
  ),
  casos: z.array(Caso),
});

const bateria = Bateria.parse(JSON.parse(readFileSync(RUTA, 'utf8')));

/** Días desde 1970-01-01 de una fecha `YYYY-MM-DD` válida del calendario (o error). */
function dias(fecha: string): number {
  const [y, m, d] = fecha.split('-').map(Number) as [number, number, number];
  const t = Date.UTC(y, m - 1, d);
  const back = new Date(t).toISOString().slice(0, 10);
  if (back !== fecha) throw new Error(`fecha que no existe: ${fecha}`);
  return t / 86_400_000;
}
const fechaDe = (n: number) => new Date(n * 86_400_000).toISOString().slice(0, 10);
const minutos = (h: string) => Number(h.slice(0, 2)) * 60 + Number(h.slice(3, 5));
const horaDe = (m: number) => `${String(Math.floor(m / 60)).padStart(2, '0')}:${String(m % 60).padStart(2, '0')}`;
const cmp = (a: string, b: string) => (a < b ? -1 : a > b ? 1 : 0);

describe('batería compartida del motor de ocurrencias', () => {
  it('tiene casos de las 8 categorías y nombres únicos', () => {
    const categorias = new Set(bateria.casos.map((c) => c.categoria));
    expect([...categorias].sort()).toEqual([1, 2, 3, 4, 5, 6, 7, 8]);
    const nombres = bateria.casos.map((c) => c.nombre);
    expect(new Set(nombres).size).toBe(nombres.length);
  });

  it('los vectores uuidV5 (al menos 4) coinciden con ids.ts', () => {
    expect(bateria.uuidV5.length).toBeGreaterThanOrEqual(4);
    expect(new Set(bateria.uuidV5.map((v) => v.kind))).toEqual(new Set(['exception', 'completion']));
    for (const v of bateria.uuidV5) {
      const id = v.kind === 'exception' ? exceptionId(v.taskId, v.occurrenceDate) : completionId(v.taskId, v.occurrenceDate);
      expect(id, `${v.kind} ${v.taskId} ${v.occurrenceDate}`).toBe(v.id);
    }
  });

  describe.each(bateria.casos.map((c) => [c.nombre, c] as const))('%s', (_nombre, caso) => {
    it('las fechas existen y el rango está ordenado', () => {
      expect(dias(caso.rango.desde)).toBeLessThanOrEqual(dias(caso.rango.hasta));
      const fechas = [
        ...caso.tareas.flatMap((t) => [t.scheduledDate, t.recurrenceStartDate, t.recurrenceEndDate]),
        ...caso.excepciones.flatMap((e) => [e.occurrenceDate, e.newDate]),
        ...caso.completados.map((c) => c.occurrenceDate),
        ...caso.esperado.flatMap((o) => [o.occurrenceDate, o.date, o.endDate]),
      ];
      for (const f of fechas) if (f !== null) expect(() => dias(f)).not.toThrow();
    });

    it('las entradas cumplen las reglas de la API y ya están en forma canónica', () => {
      const ids = caso.tareas.map((t) => t.id);
      expect(new Set(ids).size).toBe(ids.length);
      for (const t of caso.tareas) {
        const { id: _id, ...campos } = t;
        const entrada = { ...campos, title: 'x', notes: null, alarmOffsetMinutes: null, alarmTime: null };
        const r = TaskInput.safeParse(entrada);
        expect(r.success, `tarea ${t.id}: ${JSON.stringify(r.error?.issues)}`).toBe(true);
        expect(r.data?.recurrenceDays).toEqual(t.recurrenceDays);
      }
      const claves = new Set<string>();
      for (const e of caso.excepciones) {
        expect(TaskExceptionInput.safeParse(e).success, `excepción ${e.occurrenceDate}`).toBe(true);
        const tarea = caso.tareas.find((t) => t.id === e.taskId);
        expect(tarea?.recurrenceType, `excepción de una tarea recurrente del caso`).toBeTruthy();
        const efectivaHora = e.newStartTime ?? tarea?.startTime ?? null;
        if (e.newDurationMinutes !== null) expect(efectivaHora).not.toBeNull();
        claves.add(`${e.taskId}:${e.occurrenceDate}`);
      }
      expect(claves.size).toBe(caso.excepciones.length);
      const comp = new Set(caso.completados.map((c) => `${c.taskId}:${c.occurrenceDate}`));
      expect(comp.size).toBe(caso.completados.length);
      for (const c of caso.completados) expect(ids).toContain(c.taskId);
    });

    it('el esperado es coherente: fin, rango, grupo, orden y sin repetidos', () => {
      const desde = dias(caso.rango.desde);
      const hasta = dias(caso.rango.hasta);
      for (const o of caso.esperado) {
        const tarea = caso.tareas.find((t) => t.id === o.taskId);
        expect(tarea, `tarea ${o.taskId}`).toBeDefined();
        expect(o.groupId).toBe(tarea!.groupId);
        if (o.startTime === null) expect(o.durationMinutes).toBeNull();
        if (o.durationMinutes === null) {
          expect(o.endDate).toBeNull();
          expect(o.endTime).toBeNull();
        } else {
          const fin = dias(o.date) * 1440 + minutos(o.startTime!) + o.durationMinutes;
          expect(o.endDate).toBe(fechaDe(Math.floor(fin / 1440)));
          expect(o.endTime).toBe(horaDe(fin % 1440));
        }
        const d = dias(o.date);
        if (caso.modo === 'belongs' || d >= desde) {
          expect(d).toBeGreaterThanOrEqual(desde);
          expect(d).toBeLessThanOrEqual(hasta);
        } else {
          // touches: solo puede venir del día anterior y acabar después de las 00:00 de `desde`.
          expect(d).toBe(desde - 1);
          expect(dias(o.endDate!) * 1440 + minutos(o.endTime!)).toBeGreaterThan(desde * 1440);
        }
        const movida = caso.excepciones.find(
          (e) => e.taskId === o.taskId && e.occurrenceDate === o.occurrenceDate && e.kind === 'MOVE',
        );
        expect(o.moved).toBe(movida !== undefined);
        if (tarea!.recurrenceType !== null) {
          expect(o.done).toBe(caso.completados.some((c) => c.taskId === o.taskId && c.occurrenceDate === o.occurrenceDate));
          expect(o.date).toBe(movida?.newDate ?? o.occurrenceDate);
        } else {
          expect(o.occurrenceDate).toBe(tarea!.scheduledDate);
          expect(o.done).toBe(caso.completados.some((c) => c.taskId === o.taskId));
        }
      }
      const claves = caso.esperado.map((o) => `${o.taskId}:${o.occurrenceDate}`);
      expect(new Set(claves).size).toBe(claves.length);
      const ordenado = [...caso.esperado].sort(
        (a, b) =>
          cmp(a.date, b.date) ||
          (a.startTime === b.startTime ? 0 : a.startTime === null ? 1 : b.startTime === null ? -1 : cmp(a.startTime, b.startTime)) ||
          cmp(a.taskId, b.taskId) ||
          cmp(a.occurrenceDate, b.occurrenceDate),
      );
      expect(caso.esperado).toEqual(ordenado);
    });
  });
});
