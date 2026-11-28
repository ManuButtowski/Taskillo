// Esquema y carga de la batería compartida del motor (`packages/contrato/casos/ocurrencias.json`).
// Lo usan el test de forma (`casos.test.ts`) y el del motor (`engine.test.ts`).
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { z } from 'zod';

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
export const Caso = z.strictObject({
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

export const bateria = Bateria.parse(JSON.parse(readFileSync(RUTA, 'utf8')));
export type Caso = z.infer<typeof Caso>;
