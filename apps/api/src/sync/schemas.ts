// Esquemas Zod del protocolo de sincronización (contracts/api.md, "Esquemas"). Fuente del OpenAPI.
// La 003 añade entidades: un valor en SYNC_ENTITIES, un campo opcional en PushChange y PushResult
// y un array en PullResponse (FR-012).
import { z } from '@hono/zod-openapi';
import { COMPLETION_COMMENT_MAX, PRIVATE_SCHEDULE_MODES } from '../db/schema.js';
import { BIDI_CONTROL, hasVisibleChar } from '../lib/text.js';

export const SYNC_ENTITIES = ['taskGroup', 'task', 'taskException', 'taskCompletion'] as const;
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

export const RecurrenceType = z.enum(['DAILY', 'WEEKLY', 'MONTHLY']).openapi('RecurrenceType');
export type RecurrenceTypeName = z.infer<typeof RecurrenceType>;
export const ExceptionKind = z.enum(['SKIP', 'MOVE']).openapi('ExceptionKind');
export type ExceptionKindName = z.infer<typeof ExceptionKind>;

/** Rango de fechas de calendario que acepta la API (el mismo que ofrecen los selectores de la app). */
export const MIN_DATE = '2000-01-01';
export const MAX_DATE = '2100-12-31';

/** Fecha de calendario YYYY-MM-DD existente (rechaza 2026-02-30) entre MIN_DATE y MAX_DATE. */
export const DateOnly = z.string().refine(
  (v) => {
    const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(v);
    if (!m) return false;
    const d = new Date(Date.UTC(Number(m[1]), Number(m[2]) - 1, Number(m[3])));
    return d.toISOString().slice(0, 10) === v && v >= MIN_DATE && v <= MAX_DATE;
  },
  { message: `fecha no válida (YYYY-MM-DD entre ${MIN_DATE} y ${MAX_DATE})` },
);
/** Hora de reloj HH:MM. */
const TimeOfDay = z.string().regex(/^([01]\d|2[0-3]):[0-5]\d$/);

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
    // `unknown` a propósito: se publica como booleano anulable, pero el tipo lo comprueba
    // `TaskGroupInput`, para que otro valor dé `rejected` en ese cambio y no `422` del lote.
    isVisibleInWidget: z.unknown().optional().openapi({
      type: ['boolean', 'null'],
      description:
        'Visible en el widget y la notificación de Android. Si falta o es null, se conserva el valor guardado (TRUE en un alta).',
    }),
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
  isVisibleInWidget: z.boolean().nullable().optional(),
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
    isVisibleInWidget: z.boolean(),
    // Spec 008 (research R5): solo de bajada. Los cambia PATCH /groups/{groupId}/privacy; el push
    // los ignora aunque lleguen (no están en TaskGroupInput).
    isVisibleToFriends: z.boolean().openapi({ description: 'Visible para los amigos (título, hora y grupo). Por defecto false.' }),
    privateScheduleMode: z.enum(PRIVATE_SCHEDULE_MODES).openapi({
      description: 'Si el grupo no es visible: BUSY = sus tareas salen como OCUPADO; HIDDEN = no salen. Por defecto BUSY.',
    }),
    createdAt: IsoDateTime,
    updatedAt: IsoDateTime,
    deletedAt: IsoDateTime.nullable(),
    version: z.number().int().min(1),
    serverSeq: z.number().int().min(1),
  })
  .openapi('TaskGroupRow');
export type TaskGroupRowValue = z.infer<typeof TaskGroupRow>;

// ---------------------------------------------------------------------------------------------
// Tareas, excepciones y completados (003; contracts/api.md, data-model.md, research R12)
// ---------------------------------------------------------------------------------------------

const DATE_PATTERN = '^(20\\d{2}|2100)-\\d{2}-\\d{2}$';
const TIME_PATTERN = '^([01]\\d|2[0-3]):[0-5]\\d$';

/** Forma de una tarea en el sobre del push (publicada como `TaskInput`): solo campos y tipos JSON. */
export const TaskInputBody = z
  .object({
    groupId: z.string().nullable().openapi({ format: 'uuid' }),
    title: z.string().openapi({ minLength: 1, maxLength: 200, description: 'De 1 a 200 caracteres tras recortar.' }),
    notes: z.string().nullable().openapi({ maxLength: 2000, description: 'Vacía equivale a null.' }),
    scheduledDate: z.string().nullable().openapi({ pattern: DATE_PATTERN, example: '2026-12-07' }),
    startTime: z.string().nullable().openapi({ pattern: TIME_PATTERN, example: '18:30' }),
    durationMinutes: z.number().int().nullable().openapi({ minimum: 1, maximum: 1440 }),
    alarmOffsetMinutes: z.number().int().nullable().openapi({ minimum: 0, maximum: 1440 }),
    alarmTime: z.string().nullable().openapi({ pattern: TIME_PATTERN }),
    recurrenceType: RecurrenceType.nullable(),
    recurrenceDays: z
      .array(z.number().int())
      .max(7)
      .nullable()
      .openapi({ description: 'WEEKLY: 1..7 (1 = lunes). MONTHLY: un día 1..31. DAILY: null.' }),
    recurrenceStartDate: z.string().nullable().openapi({ pattern: DATE_PATTERN }),
    recurrenceEndDate: z.string().nullable().openapi({ pattern: DATE_PATTERN }),
  })
  .openapi('TaskInput');

/** Lo que valida el servicio para una tarea (fila completa): reglas de R12 y normalización. */
export const TaskInput = z
  .object({
    groupId: Uuid.nullable(),
    title: z.string().trim().min(1).max(200),
    notes: z
      .string()
      .max(2000)
      .nullable()
      .transform((v) => (v === '' ? null : v)),
    scheduledDate: DateOnly.nullable(),
    startTime: TimeOfDay.nullable(),
    durationMinutes: z.number().int().min(1).max(1440).nullable(),
    alarmOffsetMinutes: z.number().int().min(0).max(1440).nullable(),
    alarmTime: TimeOfDay.nullable(),
    recurrenceType: RecurrenceType.nullable(),
    recurrenceDays: z
      .array(z.number().int())
      .max(7)
      .nullable()
      .transform((v) => (v === null ? null : [...new Set(v)].sort((a, b) => a - b))),
    recurrenceStartDate: DateOnly.nullable(),
    recurrenceEndDate: DateOnly.nullable(),
  })
  .superRefine((t, ctx) => {
    const bad = (path: string, message: string) => ctx.addIssue({ code: 'custom', path: [path], message });
    if (t.durationMinutes !== null && t.startTime === null) bad('durationMinutes', 'exige startTime');
    if (t.alarmOffsetMinutes !== null && t.startTime === null) bad('alarmOffsetMinutes', 'exige startTime');
    if (t.alarmTime !== null && (t.startTime !== null || t.alarmOffsetMinutes !== null)) {
      bad('alarmTime', 'no se admite con startTime ni alarmOffsetMinutes');
    }
    const hasClock = t.startTime !== null || t.alarmTime !== null || t.alarmOffsetMinutes !== null;
    if (hasClock && t.scheduledDate === null && t.recurrenceType === null) {
      bad('scheduledDate', 'la hora y la alarma exigen fecha o recurrencia');
    }
    if (t.recurrenceType === null) {
      if (t.recurrenceDays !== null) bad('recurrenceDays', 'sin recurrenceType debe ser null');
      if (t.recurrenceStartDate !== null) bad('recurrenceStartDate', 'sin recurrenceType debe ser null');
      if (t.recurrenceEndDate !== null) bad('recurrenceEndDate', 'sin recurrenceType debe ser null');
      return;
    }
    if (t.scheduledDate !== null) bad('scheduledDate', 'debe ser null con recurrencia');
    if (t.recurrenceStartDate === null) bad('recurrenceStartDate', 'obligatoria con recurrencia');
    if (t.recurrenceEndDate !== null && t.recurrenceStartDate !== null && t.recurrenceEndDate < t.recurrenceStartDate) {
      bad('recurrenceEndDate', 'no puede ser anterior a recurrenceStartDate');
    }
    const days = t.recurrenceDays;
    if (t.recurrenceType === 'DAILY') {
      if (days !== null) bad('recurrenceDays', 'DAILY no lleva días');
    } else if (days === null || days.length === 0) {
      bad('recurrenceDays', 'obligatorio con WEEKLY y MONTHLY');
    } else if (t.recurrenceType === 'WEEKLY') {
      if (days.some((d) => d < 1 || d > 7)) bad('recurrenceDays', 'WEEKLY: días entre 1 y 7');
    } else if (days.length !== 1 || days[0]! < 1 || days[0]! > 31) {
      bad('recurrenceDays', 'MONTHLY: exactamente un día entre 1 y 31');
    }
  });
export type TaskInputValue = z.infer<typeof TaskInput>;

const RowMeta = {
  createdAt: IsoDateTime,
  updatedAt: IsoDateTime,
  deletedAt: IsoDateTime.nullable(),
  version: z.number().int().min(1),
  serverSeq: z.number().int().min(1),
};

/** Lo que devuelve el servidor para una tarea. */
export const TaskRow = z
  .object({
    id: Uuid,
    groupId: Uuid.nullable(),
    title: z.string(),
    notes: z.string().nullable(),
    scheduledDate: z.string().nullable(),
    startTime: z.string().nullable(),
    durationMinutes: z.number().int().nullable(),
    alarmOffsetMinutes: z.number().int().nullable(),
    alarmTime: z.string().nullable(),
    recurrenceType: RecurrenceType.nullable(),
    recurrenceDays: z.array(z.number().int()).nullable(),
    recurrenceStartDate: z.string().nullable(),
    recurrenceEndDate: z.string().nullable(),
    ...RowMeta,
  })
  .openapi('TaskRow');
export type TaskRowValue = z.infer<typeof TaskRow>;

/** Forma de una excepción en el sobre del push (publicada como `TaskExceptionInput`). */
export const TaskExceptionInputBody = z
  .object({
    taskId: z.string().openapi({ format: 'uuid' }),
    occurrenceDate: z.string().openapi({ pattern: DATE_PATTERN }),
    kind: ExceptionKind,
    newDate: z.string().nullable().openapi({ pattern: DATE_PATTERN }),
    newStartTime: z.string().nullable().openapi({ pattern: TIME_PATTERN }),
    newDurationMinutes: z.number().int().nullable().openapi({ minimum: 1, maximum: 1440 }),
  })
  .openapi('TaskExceptionInput');

/** Lo que valida el servicio para una excepción. Las reglas con la tarea (recurrente, duración) van en `validate`. */
export const TaskExceptionInput = z
  .object({
    taskId: Uuid,
    occurrenceDate: DateOnly,
    kind: ExceptionKind,
    newDate: DateOnly.nullable(),
    newStartTime: TimeOfDay.nullable(),
    newDurationMinutes: z.number().int().min(1).max(1440).nullable(),
  })
  .superRefine((e, ctx) => {
    const anyNew = e.newDate !== null || e.newStartTime !== null || e.newDurationMinutes !== null;
    if (e.kind === 'SKIP' && anyNew) {
      ctx.addIssue({ code: 'custom', path: ['kind'], message: 'SKIP no lleva valores nuevos' });
    }
    if (e.kind === 'MOVE' && !anyNew) {
      ctx.addIssue({ code: 'custom', path: ['kind'], message: 'MOVE exige al menos un valor nuevo' });
    }
  });
export type TaskExceptionInputValue = z.infer<typeof TaskExceptionInput>;

export const TaskExceptionRow = z
  .object({
    id: Uuid,
    taskId: Uuid,
    occurrenceDate: z.string(),
    kind: ExceptionKind,
    newDate: z.string().nullable(),
    newStartTime: z.string().nullable(),
    newDurationMinutes: z.number().int().nullable(),
    ...RowMeta,
  })
  .openapi('TaskExceptionRow');
export type TaskExceptionRowValue = z.infer<typeof TaskExceptionRow>;

/** Forma de un completado en el sobre del push (publicada como `TaskCompletionInput`). */
export const TaskCompletionInputBody = z
  .object({
    taskId: z.string().openapi({ format: 'uuid' }),
    occurrenceDate: z.string().openapi({ pattern: DATE_PATTERN }),
    completedAt: z.string().openapi({ format: 'date-time' }),
    // Spec 009 (research R2): `unknown` a propósito, como isVisibleInWidget: se publican con su tipo,
    // pero los comprueba TaskCompletionInput, para que un valor mal formado dé `rejected` en ese
    // cambio y no `422` del lote.
    comment: z.unknown().optional().openapi({
      type: ['string', 'null'],
      maxLength: COMPLETION_COMMENT_MAX,
      description:
        'Comentario del completado, texto plano de 1 a 200 caracteres tras recortar (vacío o sin ningún carácter visible = null; sin caracteres de control salvo el salto de línea ni controles bidireccionales U+202A-U+202E y U+2066-U+2069. Casos en packages/contrato/casos/textos.json). Solo se aplica al dar de alta o revivir el completado.',
    }),
    publish: z.unknown().optional().openapi({
      type: 'boolean',
      description:
        'Intención de publicar en el timeline (por defecto false). Solo se aplica al dar de alta o revivir, y solo publica si la tarea tiene un grupo vivo y visible para los amigos.',
    }),
  })
  .openapi('TaskCompletionInput');

/** Caracteres de control (C0, DEL y C1) salvo el salto de línea. */
// oxlint-disable-next-line no-control-regex -- busca esos caracteres a propósito
const CONTROL_EXCEPT_NEWLINE = /[\u0000-\u0009\u000B-\u001F\u007F-\u009F]/;

/**
 * Comentario del completado (spec 009, contracts/api.md §1): texto plano, se recorta; vacío, solo
 * espacios o sin ningún carácter visible = null (T028); de 1 a 200 caracteres contados como puntos de
 * código (como char_length); sin caracteres de control salvo `\n` ni controles bidireccionales
 * (U+202A–U+202E, U+2066–U+2069; T028, `lib/text.ts`, casos en packages/contrato/casos/textos.json).
 * Lo usan el push y `PUT /me/completions/{id}/comment`.
 */
export const CompletionComment = z
  .string()
  .nullable()
  .refine((v) => v === null || !BIDI_CONTROL.test(v), {
    message: 'el comentario no admite controles de dirección del texto',
  })
  .transform((v) => (v === null ? null : hasVisibleChar(v.trim()) ? v.trim() : null))
  .refine((v) => v === null || [...v].length <= COMPLETION_COMMENT_MAX, {
    message: `el comentario no puede pasar de ${COMPLETION_COMMENT_MAX} caracteres`,
  })
  .refine((v) => v === null || !CONTROL_EXCEPT_NEWLINE.test(v), {
    message: 'el comentario no admite caracteres de control',
  });

/**
 * Lo que valida el servicio para un completado (el servidor guarda min(completedAt, now())). Spec 009:
 * `comment` y `publish` (opcionales). publishedAt, postId, photoKey y hasPhoto nunca se leen de la
 * entrada: z.object los descarta y normalize construye la entrada campo a campo.
 */
export const TaskCompletionInput = z.object({
  taskId: Uuid,
  occurrenceDate: DateOnly,
  completedAt: IsoDateTime,
  comment: CompletionComment.optional(),
  publish: z.boolean().optional(),
});
export type TaskCompletionInputValue = z.infer<typeof TaskCompletionInput>;

export const TaskCompletionRow = z
  .object({
    id: Uuid,
    taskId: Uuid,
    occurrenceDate: z.string(),
    completedAt: IsoDateTime,
    // Spec 007 (research R1 y R2): los decide el servidor; no están en TaskCompletionInput.
    pointsAwarded: z.number().int().min(0).max(1).openapi({ description: 'Copa del completado (0 o 1). La reparte el servidor: los primeros completados vivos del día por hora, hasta el tope diario.' }),
    cupDate: z.string().openapi({ pattern: DATE_PATTERN, description: 'Día de copas: fecha de completedAt en la zona del perfil al completar.', example: '2026-12-15' }),
    // Spec 009 (research R2): la parte social. La clave de la foto nunca sale del servidor.
    comment: z.string().nullable().openapi({ description: 'Comentario del completado (texto plano, hasta 200 caracteres).' }),
    publishedAt: IsoDateTime.nullable().openapi({ description: 'Momento de la publicación en el timeline; null = no publicado.' }),
    postId: Uuid.nullable().openapi({ description: 'Id aleatorio de la publicación (nuevo en cada publicación); null = no publicado.' }),
    hasPhoto: z.boolean().openapi({ description: 'El completado tiene foto.' }),
    ...RowMeta,
  })
  .openapi('TaskCompletionRow');
export type TaskCompletionRowValue = z.infer<typeof TaskCompletionRow>;

export const PushChange = z
  .object({
    changeId: Uuid,
    entity: SyncEntity,
    op: SyncOp,
    id: Uuid,
    baseVersion: z.number().int().min(1).nullable(),
    taskGroup: TaskGroupInputBody.optional(),
    task: TaskInputBody.optional(),
    taskException: TaskExceptionInputBody.optional(),
    taskCompletion: TaskCompletionInputBody.optional(),
  })
  .superRefine((change, ctx) => {
    // Exactamente el campo de su entidad con op = upsert; ninguno con op = delete.
    for (const field of ['taskGroup', 'task', 'taskException', 'taskCompletion'] as const) {
      const required = change.entity === field && change.op === 'upsert';
      const present = change[field] !== undefined;
      if (required && !present) {
        ctx.addIssue({ code: 'custom', path: [field], message: `${field} es obligatorio con op=upsert` });
      } else if (!required && present) {
        ctx.addIssue({ code: 'custom', path: [field], message: `${field} no se admite en este cambio` });
      }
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
    task: TaskRow.nullable().optional(),
    taskException: TaskExceptionRow.nullable().optional(),
    taskCompletion: TaskCompletionRow.nullable().optional(),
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
    tasks: z.array(TaskRow),
    taskExceptions: z.array(TaskExceptionRow),
    taskCompletions: z.array(TaskCompletionRow),
  })
  .openapi('PullResponse');
export type PullResponseValue = z.infer<typeof PullResponse>;
