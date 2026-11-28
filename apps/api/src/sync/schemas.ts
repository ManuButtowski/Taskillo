// Esquemas Zod del protocolo de sincronización (contracts/api.md, "Esquemas"). Fuente del OpenAPI.
// La 003 añade entidades: un valor en SYNC_ENTITIES, un campo opcional en PushChange y PushResult
// y un array en PullResponse (FR-012).
import { z } from '@hono/zod-openapi';

export const SYNC_ENTITIES = ['taskGroup'] as const;
export const SyncEntity = z.enum(SYNC_ENTITIES).openapi('SyncEntity');
export type SyncEntityName = z.infer<typeof SyncEntity>;

export const SyncOp = z.enum(['upsert', 'delete']).openapi('SyncOp');
export type SyncOpName = z.infer<typeof SyncOp>;

export const PUSH_STATUSES = ['applied', 'conflict', 'unchanged', 'duplicate', 'gone', 'rejected'] as const;
export const PushStatus = z.enum(PUSH_STATUSES).openapi('PushStatus');
export type PushStatusName = z.infer<typeof PushStatus>;

export const MAX_PUSH_CHANGES = 200;
export const DEFAULT_PULL_LIMIT = 500;
export const MAX_PULL_LIMIT = 1000;

const Uuid = z.string().uuid();
const IsoDateTime = z.string().datetime();

/**
 * Forma de un grupo en el sobre del push (contracts/api.md, "Dos niveles de validación del push"):
 * solo campos y tipos JSON. Es lo que se publica en el OpenAPI como `TaskGroupInput`. Las reglas
 * van como metadatos que no validan: las aplica el servicio con `TaskGroupInput`, para que una
 * fila inválida dé `rejected` y no `422` del lote.
 */
export const TaskGroupInputBody = z
  .object({
    name: z.string().openapi({ minLength: 1, maxLength: 80, description: 'De 1 a 80 caracteres tras recortar.' }),
    colorHex: z.string().openapi({ pattern: '^#[0-9A-Fa-f]{6}$', example: '#22C55E' }),
    icon: z.string().nullable().openapi({ pattern: '^[a-z0-9_]{1,50}$', example: 'fitness_center' }),
    sortOrder: z.number().int().openapi({ minimum: 0 }),
  })
  .openapi('TaskGroupInput');

/** Lo que valida el servicio para un grupo (fila completa). Normaliza nombre y color. */
export const TaskGroupInput = z.object({
  name: z.string().trim().min(1).max(80),
  colorHex: z
    .string()
    .regex(/^#[0-9A-Fa-f]{6}$/)
    .transform((v) => v.toUpperCase()),
  icon: z
    .string()
    .regex(/^[a-z0-9_]{1,50}$/)
    .nullable(),
  sortOrder: z.number().int().min(0),
});
export type TaskGroupInputValue = z.infer<typeof TaskGroupInput>;

/** Lo que devuelve el servidor para un grupo. */
export const TaskGroupRow = z
  .object({
    id: Uuid,
    name: z.string(),
    colorHex: z.string(),
    icon: z.string().nullable(),
    sortOrder: z.number().int(),
    createdAt: IsoDateTime,
    updatedAt: IsoDateTime,
    deletedAt: IsoDateTime.nullable(),
    version: z.number().int().min(1),
    serverSeq: z.number().int().min(1),
  })
  .openapi('TaskGroupRow');
export type TaskGroupRowValue = z.infer<typeof TaskGroupRow>;

export const PushChange = z
  .object({
    changeId: Uuid,
    entity: SyncEntity,
    op: SyncOp,
    id: Uuid,
    baseVersion: z.number().int().min(1).nullable(),
    taskGroup: TaskGroupInputBody.optional(),
  })
  .superRefine((change, ctx) => {
    // El campo de la entidad es obligatorio solo con entity = taskGroup y op = upsert,
    // y está prohibido en cualquier otro caso.
    const required = change.entity === 'taskGroup' && change.op === 'upsert';
    const present = change.taskGroup !== undefined;
    if (required && !present) {
      ctx.addIssue({ code: 'custom', path: ['taskGroup'], message: 'taskGroup es obligatorio con op=upsert' });
    } else if (!required && present) {
      ctx.addIssue({ code: 'custom', path: ['taskGroup'], message: 'taskGroup no se admite en este cambio' });
    }
  })
  .openapi('PushChange');
export type PushChangeValue = z.infer<typeof PushChange>;

export const PushRequest = z
  .object({
    changes: z
      .array(PushChange)
      .min(1)
      .max(MAX_PUSH_CHANGES)
      .refine((list) => new Set(list.map((c) => c.changeId)).size === list.length, {
        message: 'changeId repetido dentro de la petición',
      }),
  })
  .openapi('PushRequest');
export type PushRequestValue = z.infer<typeof PushRequest>;

export const PushResult = z
  .object({
    changeId: Uuid,
    status: PushStatus,
    taskGroup: TaskGroupRow.nullable().optional(),
    error: z.object({ code: z.string(), message: z.string() }).optional(),
  })
  .openapi('PushResult');
export type PushResultValue = z.infer<typeof PushResult>;

export const PushResponse = z.object({ results: z.array(PushResult) }).openapi('PushResponse');

/** Query de GET /sync/pull. `since` vacío cuenta como 0. */
export const PullQuery = z.object({
  since: z.coerce
    .number()
    .int()
    .min(0)
    .max(Number.MAX_SAFE_INTEGER)
    .default(0)
    .openapi({ description: 'Cursor: solo filas con serverSeq mayor. Por defecto 0.' }),
  limit: z.coerce
    .number()
    .int()
    .min(1)
    .max(MAX_PULL_LIMIT)
    .default(DEFAULT_PULL_LIMIT)
    .openapi({ description: 'Filas por página (1..1000). Por defecto 500.' }),
});

export const PullResponse = z
  .object({
    cursor: z.number().int().min(0),
    hasMore: z.boolean(),
    taskGroups: z.array(TaskGroupRow),
  })
  .openapi('PullResponse');
export type PullResponseValue = z.infer<typeof PullResponse>;
