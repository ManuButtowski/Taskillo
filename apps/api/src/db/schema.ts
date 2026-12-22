// Esquema de la spec 001 (data-model.md, "Migración 0000"). El SQL de data-model.md es la
// referencia: este fichero debe generar una migración equivalente con `pnpm db:generate`.
// - Ninguna columna `id` tiene DEFAULT en la base de datos (PostgreSQL 16 no tiene uuidv7());
//   la API los genera con `$defaultFn` y `v7` de `uuid`. `devices.id` lo envía el cliente.
// - Todas las fechas son TIMESTAMPTZ (`withTimezone: true`).
// - Los nombres de restricciones e índices son explícitos para poder comprobarlos en los tests.
import { sql } from 'drizzle-orm';
import {
  bigint,
  boolean,
  char,
  check,
  customType,
  date,
  foreignKey,
  index,
  integer,
  pgSequence,
  pgTable,
  primaryKey,
  smallint,
  text,
  time,
  timestamp,
  unique,
  uniqueIndex,
  uuid,
  varchar,
} from 'drizzle-orm/pg-core';
import { v7 as uuidv7 } from 'uuid';

/** CITEXT (extensión `citext`, creada al principio de la migración 0000). */
const citext = customType<{ data: string }>({
  dataType: () => 'citext',
});

const timestamptz = (name: string) => timestamp(name, { withTimezone: true });

export const DEVICE_PLATFORMS = ['android', 'windows', 'linux', 'macos'] as const;
export type DevicePlatform = (typeof DEVICE_PLATFORMS)[number];

export const EMAIL_TOKEN_TYPES = ['register', 'reset_password'] as const;
export type EmailTokenType = (typeof EMAIL_TOKEN_TYPES)[number];

// 1. USUARIOS
export const users = pgTable(
  'users',
  {
    id: uuid('id').primaryKey().$defaultFn(() => uuidv7()),
    email: citext('email').notNull(),
    emailVerifiedAt: timestamptz('email_verified_at'),
    passwordHash: text('password_hash').notNull(),
    username: citext('username').notNull(),
    displayName: varchar('display_name', { length: 100 }).notNull(),
    timezone: varchar('timezone', { length: 64 }).notNull().default('Europe/Madrid'),
    // Spec 008 (research R5): lo social y compartir el cuadrante, apagados por defecto. Compartir
    // solo actúa con lo social encendido. Solo los ve el propio usuario (GET/PATCH /me).
    socialEnabled: boolean('social_enabled').notNull().default(false),
    shareSchedule: boolean('share_schedule').notNull().default(false),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
    updatedAt: timestamptz('updated_at').notNull().defaultNow(),
  },
  (t) => [
    unique('users_email_key').on(t.email),
    unique('users_username_key').on(t.username),
    check(
      'users_email_chk',
      sql`char_length(email::text) <= 254 AND email::text = lower(email::text) AND strpos(email::text, '@') > 1`,
    ),
    check('users_username_chk', sql`username::text ~ '^[a-z0-9_]{3,30}$'`),
    check(
      'users_display_name_chk',
      sql`char_length(display_name) BETWEEN 1 AND 100 AND display_name = btrim(display_name)`,
    ),
    check('users_password_hash_chk', sql`password_hash LIKE '$argon2id$%'`),
  ],
);

// 2. DISPOSITIVOS
export const devices = pgTable(
  'devices',
  {
    id: uuid('id').primaryKey(), // generado en el cliente
    userId: uuid('user_id').notNull(),
    platform: varchar('platform', { length: 10 }).$type<DevicePlatform>().notNull(),
    name: varchar('name', { length: 100 }),
    // Spec 006: destino de los avisos FCM. Nunca sale en ninguna respuesta.
    fcmToken: text('fcm_token'),
    lastSyncSeq: bigint('last_sync_seq', { mode: 'number' }).notNull().default(0), // spec 002
    lastSeenAt: timestamptz('last_seen_at').notNull().defaultNow(),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
  },
  (t) => [
    foreignKey({ name: 'devices_user_id_fkey', columns: [t.userId], foreignColumns: [users.id] }).onDelete(
      'cascade',
    ),
    check('devices_platform_chk', sql`platform IN ('android','windows','linux','macos')`),
    check('devices_last_sync_seq_chk', sql`last_sync_seq >= 0`),
    unique('devices_fcm_token_key').on(t.fcmToken),
    // El máximo va con char_length: una repetición {1,4096} supera el límite (255) de las
    // expresiones regulares de PostgreSQL y el CHECK fallaría al evaluarse.
    check(
      'devices_fcm_token_chk',
      sql`fcm_token IS NULL OR (platform = 'android' AND fcm_token ~ '^[A-Za-z0-9_:-]+$' AND char_length(fcm_token) <= 4096)`,
    ),
    unique('devices_id_user_key').on(t.id, t.userId), // destino de la FK compuesta
    index('idx_devices_user').on(t.userId),
  ],
);

// 3. SESIONES (una fila por refresh token emitido)
export const sessions = pgTable(
  'sessions',
  {
    id: uuid('id').primaryKey().$defaultFn(() => uuidv7()),
    userId: uuid('user_id').notNull(),
    deviceId: uuid('device_id').notNull(),
    familyId: uuid('family_id').notNull(), // cadena de rotación (UUIDv7, API)
    refreshTokenHash: text('refresh_token_hash').notNull(), // SHA-256 hex, nunca el token
    expiresAt: timestamptz('expires_at').notNull(),
    rotatedAt: timestamptz('rotated_at'),
    revokedAt: timestamptz('revoked_at'),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
  },
  (t) => [
    foreignKey({ name: 'sessions_user_id_fkey', columns: [t.userId], foreignColumns: [users.id] }).onDelete(
      'cascade',
    ),
    unique('sessions_refresh_token_hash_key').on(t.refreshTokenHash),
    foreignKey({
      name: 'sessions_device_fk',
      columns: [t.deviceId, t.userId],
      foreignColumns: [devices.id, devices.userId],
    }).onDelete('cascade'),
    check('sessions_refresh_token_hash_chk', sql`refresh_token_hash ~ '^[0-9a-f]{64}$'`),
    check('sessions_expires_chk', sql`expires_at > created_at`),
    // Como mucho UN token vivo por familia (impone la rotación atómica).
    uniqueIndex('uq_sessions_family_live')
      .on(t.familyId)
      .where(sql`rotated_at IS NULL AND revoked_at IS NULL`),
    index('idx_sessions_user_live')
      .on(t.userId)
      .where(sql`rotated_at IS NULL AND revoked_at IS NULL`),
    index('idx_sessions_family').on(t.familyId),
    index('idx_sessions_device').on(t.deviceId),
  ],
);

// 4. TOKENS DE CORREO
//    register: código del paso 1 del registro (aún no hay usuario; user_id NULL).
//    reset_password: enlace de recuperación de una cuenta existente.
export const emailTokens = pgTable(
  'email_tokens',
  {
    id: uuid('id').primaryKey().$defaultFn(() => uuidv7()),
    userId: uuid('user_id'), // NULL solo en 'register'
    email: citext('email').notNull(),
    type: varchar('type', { length: 20 }).$type<EmailTokenType>().notNull(),
    tokenHash: text('token_hash').notNull(),
    attempts: smallint('attempts').notNull().default(0),
    expiresAt: timestamptz('expires_at').notNull(),
    usedAt: timestamptz('used_at'),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
  },
  (t) => [
    foreignKey({ name: 'email_tokens_user_id_fkey', columns: [t.userId], foreignColumns: [users.id] }).onDelete(
      'cascade',
    ),
    unique('email_tokens_token_hash_key').on(t.tokenHash),
    check('email_tokens_type_chk', sql`type IN ('register','reset_password')`),
    check('email_tokens_user_type_chk', sql`(type = 'register') = (user_id IS NULL)`),
    check('email_tokens_email_chk', sql`email::text = lower(email::text)`),
    check('email_tokens_token_hash_chk', sql`token_hash ~ '^[0-9a-f]{64}$'`),
    check('email_tokens_attempts_chk', sql`attempts BETWEEN 0 AND 5`),
    check('email_tokens_expires_chk', sql`expires_at > created_at`),
    // Índice completo (no parcial) para que también lo use la cascada desde users.
    index('idx_email_tokens_user_type').on(t.userId, t.type),
    // Como mucho UN código de registro pendiente por correo.
    uniqueIndex('uq_email_tokens_register_pending')
      .on(t.email)
      .where(sql`type = 'register' AND used_at IS NULL`),
  ],
);

// ---------------------------------------------------------------------------------------------
// Spec 002 (data-model.md, "Migración 0001"). Las columnas version, server_seq, created_at y
// updated_at de las tablas sincronizables las impone el disparador sync_touch() (migración 0002):
// ninguna consulta de la API las escribe. Toda tabla con server_seq necesita su disparador
// trg_<tabla>_sync (lo comprueba test/db/sync-schema.test.ts).

/** Spec 008 (research R3 y R5): cómo ven los amigos las tareas de un grupo no visible. */
export const PRIVATE_SCHEDULE_MODES = ['BUSY', 'HIDDEN'] as const;
export type PrivateScheduleMode = (typeof PRIVATE_SCHEDULE_MODES)[number];

/** Secuencia global de cambios sincronizables: cursor del `pull`. */
export const syncSeq = pgSequence('sync_seq', { startWith: 1 });

const serverSeq = () =>
  bigint('server_seq', { mode: 'number' })
    .notNull()
    .default(sql`nextval('sync_seq')`);

// 5. GRUPOS DE TAREAS
//    Spec 008 (research R5): is_visible_to_friends y private_schedule_mode solo los cambia
//    PATCH /groups/{id}/privacy; el push los ignora aunque lleguen.
export const taskGroups = pgTable(
  'task_groups',
  {
    id: uuid('id').primaryKey(), // UUIDv7 del cliente, sin DEFAULT
    userId: uuid('user_id').notNull(),
    name: varchar('name', { length: 80 }).notNull(),
    colorHex: char('color_hex', { length: 7 }).notNull().default('#3B82F6'),
    icon: varchar('icon', { length: 50 }),
    sortOrder: integer('sort_order').notNull().default(0),
    // Spec 006: visible en el widget y la notificación de Android.
    isVisibleInWidget: boolean('is_visible_in_widget').notNull().default(true),
    // Spec 008: lo más privado por defecto (no visible y, si no lo es, OCUPADO).
    isVisibleToFriends: boolean('is_visible_to_friends').notNull().default(false),
    privateScheduleMode: varchar('private_schedule_mode', { length: 6 })
      .$type<PrivateScheduleMode>()
      .notNull()
      .default('BUSY'),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
    updatedAt: timestamptz('updated_at').notNull().defaultNow(),
    deletedAt: timestamptz('deleted_at'),
    version: integer('version').notNull().default(1),
    serverSeq: serverSeq(),
  },
  (t) => [
    foreignKey({ name: 'task_groups_user_id_fkey', columns: [t.userId], foreignColumns: [users.id] }).onDelete(
      'cascade',
    ),
    check('task_groups_name_chk', sql`char_length(name) BETWEEN 1 AND 80 AND name = btrim(name)`),
    check('task_groups_color_hex_chk', sql`color_hex ~ '^#[0-9A-F]{6}$'`),
    check('task_groups_icon_chk', sql`icon IS NULL OR icon ~ '^[a-z0-9_]{1,50}$'`),
    check('task_groups_sort_order_chk', sql`sort_order >= 0`),
    check('task_groups_version_chk', sql`version >= 1`),
    check('task_groups_private_mode_chk', sql`private_schedule_mode IN ('BUSY','HIDDEN')`),
    unique('task_groups_id_user_id_key').on(t.id, t.userId), // destino de tasks_group_fkey (spec 003)
    index('idx_task_groups_sync').on(t.userId, t.serverSeq),
    index('idx_task_groups_purge').on(t.deletedAt).where(sql`deleted_at IS NOT NULL`),
  ],
);

// 6. IDEMPOTENCIA DEL PUSH (research R6; se purga a los 90 días)
export const syncChanges = pgTable(
  'sync_changes',
  {
    changeId: uuid('change_id').primaryKey(),
    userId: uuid('user_id').notNull(),
    entity: varchar('entity', { length: 40 }).notNull(),
    rowId: uuid('row_id').notNull(),
    receivedAt: timestamptz('received_at').notNull().defaultNow(),
  },
  (t) => [
    foreignKey({ name: 'sync_changes_user_id_fkey', columns: [t.userId], foreignColumns: [users.id] }).onDelete(
      'cascade',
    ),
    index('idx_sync_changes_user').on(t.userId),
    index('idx_sync_changes_received').on(t.receivedAt),
  ],
);

// 7. MARCA DE PURGA POR USUARIO (research R8)
export const syncPurgeMarks = pgTable(
  'sync_purge_marks',
  {
    userId: uuid('user_id').primaryKey(),
    purgedSeq: bigint('purged_seq', { mode: 'number' }).notNull(),
    purgedAt: timestamptz('purged_at').notNull().defaultNow(),
  },
  (t) => [
    foreignKey({
      name: 'sync_purge_marks_user_id_fkey',
      columns: [t.userId],
      foreignColumns: [users.id],
    }).onDelete('cascade'),
    check('sync_purge_marks_seq_chk', sql`purged_seq > 0`),
  ],
);

// ---------------------------------------------------------------------------------------------
// Spec 003 (data-model.md, "Migración 0003"). Hora de reloj: DATE + TIME en la zona del usuario
// (users.timezone); TIMESTAMPTZ solo en las columnas de servidor y en completed_at.
// points_awarded llega con la spec 007 (migración 0006); la parte social del completado (comment,
// published_at, post_id, photo_key), con la spec 009 (migración 0008).

export const RECURRENCE_TYPES = ['DAILY', 'WEEKLY', 'MONTHLY'] as const;
export type RecurrenceType = (typeof RECURRENCE_TYPES)[number];

export const EXCEPTION_KINDS = ['SKIP', 'MOVE'] as const;
export type ExceptionKind = (typeof EXCEPTION_KINDS)[number];

// 8. TAREAS
// La FK (group_id, user_id) → task_groups(id, user_id) ON DELETE SET NULL (group_id) NO se
// declara aquí: Drizzle no sabe expresar SET NULL de una sola columna. Va en la migración
// personalizada 0004_tasks_sync.sql con el nombre tasks_group_fkey.
export const tasks = pgTable(
  'tasks',
  {
    id: uuid('id').primaryKey(), // UUIDv7 del cliente, sin DEFAULT
    userId: uuid('user_id').notNull(),
    groupId: uuid('group_id'), // FK compuesta en la migración 0004 (tasks_group_fkey)
    title: varchar('title', { length: 200 }).notNull(),
    notes: text('notes'),
    startTime: time('start_time'), // hora de reloj, zona = users.timezone
    durationMinutes: integer('duration_minutes'),
    alarmOffsetMinutes: integer('alarm_offset_minutes'),
    alarmTime: time('alarm_time'),
    scheduledDate: date('scheduled_date', { mode: 'string' }), // puntual; NULL sin recurrencia = "Sin fecha"
    recurrenceType: varchar('recurrence_type', { length: 7 }).$type<RecurrenceType>(),
    recurrenceDays: smallint('recurrence_days').array(),
    recurrenceStartDate: date('recurrence_start_date', { mode: 'string' }),
    recurrenceEndDate: date('recurrence_end_date', { mode: 'string' }),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
    updatedAt: timestamptz('updated_at').notNull().defaultNow(),
    deletedAt: timestamptz('deleted_at'),
    version: integer('version').notNull().default(1),
    serverSeq: serverSeq(),
  },
  (t) => [
    foreignKey({ name: 'tasks_user_id_fkey', columns: [t.userId], foreignColumns: [users.id] }).onDelete(
      'cascade',
    ),
    unique('tasks_id_user_id_key').on(t.id, t.userId), // destino de las FK de excepciones y completados
    check('tasks_title_chk', sql`char_length(title) BETWEEN 1 AND 200 AND title = btrim(title)`),
    check('tasks_notes_chk', sql`notes IS NULL OR char_length(notes) BETWEEN 1 AND 2000`),
    check('tasks_start_time_chk', sql`start_time IS NULL OR extract(second FROM start_time) = 0`),
    check('tasks_alarm_time_chk', sql`alarm_time IS NULL OR extract(second FROM alarm_time) = 0`),
    check(
      'tasks_duration_chk',
      sql`duration_minutes IS NULL OR (duration_minutes BETWEEN 1 AND 1440 AND start_time IS NOT NULL)`,
    ),
    check(
      'tasks_alarm_offset_chk',
      sql`alarm_offset_minutes IS NULL OR (alarm_offset_minutes BETWEEN 0 AND 1440 AND start_time IS NOT NULL)`,
    ),
    check('tasks_alarm_one_chk', sql`alarm_time IS NULL OR (alarm_offset_minutes IS NULL AND start_time IS NULL)`),
    check(
      'tasks_when_chk',
      sql`(start_time IS NULL AND alarm_time IS NULL AND alarm_offset_minutes IS NULL) OR scheduled_date IS NOT NULL OR recurrence_type IS NOT NULL`,
    ),
    check(
      'tasks_recurrence_chk',
      sql`(recurrence_type IS NULL AND recurrence_days IS NULL AND recurrence_start_date IS NULL AND recurrence_end_date IS NULL) OR (recurrence_type IS NOT NULL AND scheduled_date IS NULL AND recurrence_start_date IS NOT NULL AND (recurrence_end_date IS NULL OR recurrence_end_date >= recurrence_start_date))`,
    ),
    check('tasks_recurrence_type_chk', sql`recurrence_type IN ('DAILY','WEEKLY','MONTHLY')`),
    check(
      'tasks_recurrence_days_chk',
      sql`COALESCE((recurrence_type IS NULL) OR (recurrence_type = 'DAILY' AND recurrence_days IS NULL) OR (recurrence_type IN ('WEEKLY','MONTHLY') AND recurrence_days IS NOT NULL AND array_ndims(recurrence_days) = 1 AND array_lower(recurrence_days, 1) = 1 AND array_position(recurrence_days, NULL) IS NULL AND ((recurrence_type = 'WEEKLY' AND cardinality(recurrence_days) BETWEEN 1 AND 7 AND recurrence_days <@ ARRAY[1,2,3,4,5,6,7]::smallint[]) OR (recurrence_type = 'MONTHLY' AND cardinality(recurrence_days) = 1 AND recurrence_days[1] BETWEEN 1 AND 31))), false)`,
    ),
    check('tasks_version_chk', sql`version >= 1`),
    index('idx_tasks_sync').on(t.userId, t.serverSeq),
    index('idx_tasks_purge').on(t.deletedAt).where(sql`deleted_at IS NOT NULL`),
    index('idx_tasks_group').on(t.groupId).where(sql`group_id IS NOT NULL AND deleted_at IS NULL`),
  ],
);

// 9. EXCEPCIONES DE OCURRENCIA (id = UUIDv5 derivado, research R1)
export const taskExceptions = pgTable(
  'task_exceptions',
  {
    id: uuid('id').primaryKey(),
    taskId: uuid('task_id').notNull(),
    userId: uuid('user_id').notNull(),
    occurrenceDate: date('occurrence_date', { mode: 'string' }).notNull(), // fecha original
    kind: varchar('kind', { length: 4 }).$type<ExceptionKind>().notNull(),
    newDate: date('new_date', { mode: 'string' }),
    newStartTime: time('new_start_time'),
    newDurationMinutes: integer('new_duration_minutes'),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
    updatedAt: timestamptz('updated_at').notNull().defaultNow(),
    deletedAt: timestamptz('deleted_at'),
    version: integer('version').notNull().default(1),
    serverSeq: serverSeq(),
  },
  (t) => [
    foreignKey({
      name: 'task_exceptions_user_id_fkey',
      columns: [t.userId],
      foreignColumns: [users.id],
    }).onDelete('cascade'),
    foreignKey({
      name: 'task_exceptions_task_fkey',
      columns: [t.taskId, t.userId],
      foreignColumns: [tasks.id, tasks.userId],
    }).onDelete('cascade'),
    unique('task_exceptions_task_date_key').on(t.taskId, t.occurrenceDate),
    check(
      'task_exceptions_kind_chk',
      sql`(kind = 'SKIP' AND new_date IS NULL AND new_start_time IS NULL AND new_duration_minutes IS NULL) OR (kind = 'MOVE' AND (new_date IS NOT NULL OR new_start_time IS NOT NULL OR new_duration_minutes IS NOT NULL))`,
    ),
    check('task_exceptions_time_chk', sql`new_start_time IS NULL OR extract(second FROM new_start_time) = 0`),
    check('task_exceptions_duration_chk', sql`new_duration_minutes IS NULL OR new_duration_minutes BETWEEN 1 AND 1440`),
    check('task_exceptions_version_chk', sql`version >= 1`),
    index('idx_task_exceptions_sync').on(t.userId, t.serverSeq),
    index('idx_task_exceptions_purge').on(t.deletedAt).where(sql`deleted_at IS NOT NULL`),
  ],
);

// 10. COMPLETADOS (id = UUIDv5 derivado; desmarcar = borrado lógico)
export const taskCompletions = pgTable(
  'task_completions',
  {
    id: uuid('id').primaryKey(),
    taskId: uuid('task_id').notNull(),
    userId: uuid('user_id').notNull(),
    occurrenceDate: date('occurrence_date', { mode: 'string' }).notNull(), // fecha original
    completedAt: timestamptz('completed_at').notNull(), // del cliente, nunca posterior a now() (R2)
    // Spec 007 (research R1 y R2): la copa (0 o 1) solo la escribe cups_recompute_day; el día de
    // copas lo fija el servidor con users.timezone al dar de alta o revivir. Ninguno viene del cliente.
    pointsAwarded: smallint('points_awarded').notNull().default(0),
    cupDate: date('cup_date', { mode: 'string' }).notNull(),
    // Spec 008 (research R4, FR-019): día, en la zona del perfil, en que el servidor aplicó el alta o
    // el revivir. Lo escribe solo normalize; nunca viene del cliente ni sale en el pull.
    receivedOn: date('received_on', { mode: 'string' }).notNull(),
    // Spec 009 (data-model.md, research R1 y R2). comment y la intención de publicar llegan del push
    // solo al dar de alta o revivir; después, por /me/completions/{id}/…. published_at (truncado a ms)
    // y post_id (aleatorio, nuevo en cada publicación) los fija el servidor; photo_key solo la ruta de
    // la foto, y nunca sale del servidor (ni al dueño: hasPhoto). Desmarcar los vacía
    // (trg_task_completions_social, migración 0008).
    comment: text('comment'),
    publishedAt: timestamptz('published_at'),
    postId: uuid('post_id'),
    photoKey: text('photo_key'),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
    updatedAt: timestamptz('updated_at').notNull().defaultNow(),
    deletedAt: timestamptz('deleted_at'),
    version: integer('version').notNull().default(1),
    serverSeq: serverSeq(),
  },
  (t) => [
    foreignKey({
      name: 'task_completions_user_id_fkey',
      columns: [t.userId],
      foreignColumns: [users.id],
    }).onDelete('cascade'),
    foreignKey({
      name: 'task_completions_task_fkey',
      columns: [t.taskId, t.userId],
      foreignColumns: [tasks.id, tasks.userId],
    }).onDelete('cascade'),
    // photoObjects se declara más abajo (spec 009); este callback se evalúa después de cargar el módulo.
    foreignKey({
      name: 'task_completions_photo_fkey',
      columns: [t.photoKey],
      foreignColumns: [photoObjects.key],
    }).onDelete('restrict'),
    unique('task_completions_task_date_key').on(t.taskId, t.occurrenceDate),
    unique('task_completions_post_id_key').on(t.postId), // destino de las FK de me gusta, comentarios y ocultaciones
    check('task_completions_version_chk', sql`version >= 1`),
    check('task_completions_points_chk', sql`points_awarded IN (0, 1)`),
    check(
      'task_completions_comment_chk',
      sql`comment IS NULL OR (char_length(comment) BETWEEN 1 AND 200 AND comment = btrim(comment))`,
    ),
    check('task_completions_post_chk', sql`(published_at IS NULL) = (post_id IS NULL)`),
    check(
      'task_completions_tombstone_social_chk',
      sql`deleted_at IS NULL OR (published_at IS NULL AND post_id IS NULL AND comment IS NULL AND photo_key IS NULL)`,
    ),
    index('idx_task_completions_sync').on(t.userId, t.serverSeq),
    index('idx_task_completions_purge').on(t.deletedAt).where(sql`deleted_at IS NOT NULL`),
    index('idx_task_completions_cup_day').on(t.userId, t.cupDate).where(sql`deleted_at IS NULL`),
    index('idx_task_completions_published')
      .on(t.userId, t.publishedAt.desc().nullsFirst(), t.postId.desc().nullsFirst())
      .where(sql`published_at IS NOT NULL`),
    index('idx_task_completions_photo').on(t.photoKey).where(sql`photo_key IS NOT NULL`),
  ],
);

// ---------------------------------------------------------------------------------------------
// Spec 007 (data-model.md, servidor; research R4).

// 11. HISTORIAL DE LA META DIARIA DE RACHA (no sincronizable: viaja por /me/gamification)
// Meta de un día d = la fila con mayor effective_from <= d; sin filas, 1.
export const streakGoals = pgTable(
  'streak_goals',
  {
    userId: uuid('user_id').notNull(),
    effectiveFrom: date('effective_from', { mode: 'string' }).notNull(), // hoy + 1 en users.timezone
    goal: smallint('goal').notNull(),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
  },
  (t) => [
    primaryKey({ name: 'streak_goals_pkey', columns: [t.userId, t.effectiveFrom] }),
    foreignKey({ name: 'streak_goals_user_id_fkey', columns: [t.userId], foreignColumns: [users.id] }).onDelete(
      'cascade',
    ),
    check('streak_goals_goal_chk', sql`goal BETWEEN 1 AND 1000`),
  ],
);

// ---------------------------------------------------------------------------------------------
// Spec 008 (data-model.md, "Servidor: migración 0007_social"; research R1 y R7). Tablas no
// sincronizables (sin server_seq ni borrado lógico): todo lo social va por rutas REST directas.

export const FRIENDSHIP_STATUSES = ['pending', 'accepted', 'declined'] as const;
export type FriendshipStatus = (typeof FRIENDSHIP_STATUSES)[number];

// 12. AMISTADES (una fila por pareja; las transiciones, bajo pg_advisory_xact_lock(2008, pareja))
//     `declined` hace que el emisor no note el rechazo (FR-003): ve lo mismo que con `pending`.
export const friendships = pgTable(
  'friendships',
  {
    id: uuid('id').primaryKey().$defaultFn(() => uuidv7()),
    requesterId: uuid('requester_id').notNull(),
    addresseeId: uuid('addressee_id').notNull(),
    status: varchar('status', { length: 10 }).$type<FriendshipStatus>().notNull(),
    createdAt: timestamptz('created_at').notNull().defaultNow(), // fecha de la solicitud (sentAt)
    updatedAt: timestamptz('updated_at').notNull().defaultNow(), // última transición
    acceptedAt: timestamptz('accepted_at'),
  },
  (t) => [
    foreignKey({ name: 'friendships_requester_fkey', columns: [t.requesterId], foreignColumns: [users.id] }).onDelete(
      'cascade',
    ),
    foreignKey({ name: 'friendships_addressee_fkey', columns: [t.addresseeId], foreignColumns: [users.id] }).onDelete(
      'cascade',
    ),
    check('friendships_status_chk', sql`status IN ('pending','accepted','declined')`),
    check('friendships_accepted_chk', sql`(status = 'accepted') = (accepted_at IS NOT NULL)`),
    check('friendships_not_self_chk', sql`requester_id <> addressee_id`),
    uniqueIndex('uq_friendships_pair').on(
      sql`LEAST(${t.requesterId}, ${t.addresseeId})`,
      sql`GREATEST(${t.requesterId}, ${t.addresseeId})`,
    ),
    index('idx_friendships_requester').on(t.requesterId, t.status),
    index('idx_friendships_addressee').on(t.addresseeId, t.status),
  ],
);

// 13. BLOQUEOS (dirigidos y unilaterales; dos personas pueden bloquearse a la vez)
export const userBlocks = pgTable(
  'user_blocks',
  {
    blockerId: uuid('blocker_id').notNull(),
    blockedId: uuid('blocked_id').notNull(),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
  },
  (t) => [
    primaryKey({ name: 'user_blocks_pkey', columns: [t.blockerId, t.blockedId] }),
    foreignKey({ name: 'user_blocks_blocker_fkey', columns: [t.blockerId], foreignColumns: [users.id] }).onDelete(
      'cascade',
    ),
    foreignKey({ name: 'user_blocks_blocked_fkey', columns: [t.blockedId], foreignColumns: [users.id] }).onDelete(
      'cascade',
    ),
    check('user_blocks_not_self_chk', sql`blocker_id <> blocked_id`),
    index('idx_user_blocks_blocked').on(t.blockedId),
  ],
);

// 14. INVITACIONES POR ENLACE (uso único, 7 días, como mucho 5 activas; solo el hash del token)
//     Activa = revoked_at IS NULL AND used_at IS NULL AND expires_at > now().
export const friendInvites = pgTable(
  'friend_invites',
  {
    id: uuid('id').primaryKey().$defaultFn(() => uuidv7()),
    inviterId: uuid('inviter_id').notNull(),
    tokenHash: text('token_hash').notNull(), // SHA-256 hex, nunca el token
    expiresAt: timestamptz('expires_at').notNull(),
    revokedAt: timestamptz('revoked_at'),
    usedAt: timestamptz('used_at'),
    usedBy: uuid('used_by'),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
  },
  (t) => [
    foreignKey({ name: 'friend_invites_inviter_fkey', columns: [t.inviterId], foreignColumns: [users.id] }).onDelete(
      'cascade',
    ),
    foreignKey({ name: 'friend_invites_used_by_fkey', columns: [t.usedBy], foreignColumns: [users.id] }).onDelete(
      'set null',
    ),
    unique('friend_invites_token_hash_key').on(t.tokenHash),
    check('friend_invites_token_hash_chk', sql`token_hash ~ '^[0-9a-f]{64}$'`),
    check('friend_invites_expires_chk', sql`expires_at > created_at`),
    check('friend_invites_used_chk', sql`used_by IS NULL OR used_at IS NOT NULL`),
    index('idx_friend_invites_inviter').on(t.inviterId).where(sql`revoked_at IS NULL AND used_at IS NULL`),
  ],
);

// ---------------------------------------------------------------------------------------------
// Spec 009 (data-model.md, "Servidor: migración 0008_timeline"; research R1, R5 y R8). Tablas no
// sincronizables (sin server_seq ni borrado lógico): me gusta, comentarios y ocultaciones van por
// rutas REST directas; photo_objects es el registro de lo subido al almacenamiento.

/** Comentario del completado (task_completions.comment), en caracteres. */
export const COMPLETION_COMMENT_MAX = 200;
/** Comentario de una publicación (post_comments.body), en caracteres. */
export const POST_COMMENT_MAX = 500;
/** Foto ya saneada (photo_objects.byte_size). */
export const PHOTO_MAX_BYTES = 300_000;

// 15. OBJETOS DE FOTO (uno por objeto subido; R5). owner_id pasa a NULL al borrar la cuenta para que
//     la recolección pueda borrar el objeto. Basura = ningún completado lo referencia y (enlazado
//     alguna vez, subida fallida o más de 1 hora); task_completions_photo_fkey (RESTRICT) impide
//     borrar el registro de una foto enlazada.
export const photoObjects = pgTable(
  'photo_objects',
  {
    key: text('key').primaryKey(),
    ownerId: uuid('owner_id'),
    byteSize: integer('byte_size').notNull(),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
    linkedAt: timestamptz('linked_at'),
    uploadFailed: boolean('upload_failed').notNull().default(false),
  },
  (t) => [
    foreignKey({ name: 'photo_objects_owner_fkey', columns: [t.ownerId], foreignColumns: [users.id] }).onDelete(
      'set null',
    ),
    check('photo_objects_key_chk', sql`key ~ '^p/[A-Za-z0-9_-]{22}\\.webp$'`),
    check('photo_objects_size_chk', sql`byte_size BETWEEN 1 AND 300000`),
    // idx_photo_objects_owner_created (la cuota antigua) lo quitó la 0009: la cuota va en photo_uploads.
    index('idx_photo_objects_created').on(t.createdAt),
  ],
);

// 15 bis. SUBIDAS DE FOTOS (migración 0009, T025; research R5 "Cuotas"). Una fila por cada subida que
//     llega a intentarse contra el almacenamiento (validada y reservada), acabe bien, falle o se quede
//     sin enlazar: la cuota de 20 en 24 h se cuenta aquí y no en photo_objects, cuyas filas borra la
//     recolección. No guarda la clave de la foto. La recolección purga lo de más de 24 h.
export const photoUploads = pgTable(
  'photo_uploads',
  {
    id: bigint('id', { mode: 'number' }).primaryKey().generatedAlwaysAsIdentity(),
    userId: uuid('user_id').notNull(),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
  },
  (t) => [
    foreignKey({ name: 'photo_uploads_user_fkey', columns: [t.userId], foreignColumns: [users.id] }).onDelete('cascade'),
    index('idx_photo_uploads_user_created').on(t.userId, t.createdAt),
  ],
);

// 16. ME GUSTA (uno por persona y publicación; se borran con la publicación, R8)
export const postLikes = pgTable(
  'post_likes',
  {
    postId: uuid('post_id').notNull(),
    userId: uuid('user_id').notNull(),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
  },
  (t) => [
    primaryKey({ name: 'post_likes_pkey', columns: [t.postId, t.userId] }),
    foreignKey({
      name: 'post_likes_post_fkey',
      columns: [t.postId],
      foreignColumns: [taskCompletions.postId],
    }).onDelete('cascade'),
    foreignKey({ name: 'post_likes_user_fkey', columns: [t.userId], foreignColumns: [users.id] }).onDelete('cascade'),
    index('idx_post_likes_user').on(t.userId),
  ],
);

// 17. COMENTARIOS DE UNA PUBLICACIÓN (borrar = DELETE, R8). Desde la 0010 (T026) el id público lo genera
//     el servidor y la idempotencia del cliente va por client_id con ámbito (post_id, user_id, client_id):
//     un id del cliente con ámbito global era un oráculo de existencia (QA bloque 3, hallazgo 1).
export const postComments = pgTable(
  'post_comments',
  {
    id: uuid('id').primaryKey().default(sql`gen_random_uuid()`),
    clientId: uuid('client_id').notNull(),
    postId: uuid('post_id').notNull(),
    userId: uuid('user_id').notNull(),
    body: text('body').notNull(),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
  },
  (t) => [
    foreignKey({
      name: 'post_comments_post_fkey',
      columns: [t.postId],
      foreignColumns: [taskCompletions.postId],
    }).onDelete('cascade'),
    foreignKey({ name: 'post_comments_user_fkey', columns: [t.userId], foreignColumns: [users.id] }).onDelete(
      'cascade',
    ),
    check('post_comments_body_chk', sql`char_length(body) BETWEEN 1 AND 500 AND body = btrim(body)`),
    index('idx_post_comments_post').on(t.postId, t.createdAt, t.id),
    unique('post_comments_client_key').on(t.postId, t.userId, t.clientId),
    index('idx_post_comments_user').on(t.userId),
  ],
);

// 18. PUBLICACIONES OCULTAS (por quien mira; sin deshacer, R8)
export const hiddenPosts = pgTable(
  'hidden_posts',
  {
    userId: uuid('user_id').notNull(),
    postId: uuid('post_id').notNull(),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
  },
  (t) => [
    primaryKey({ name: 'hidden_posts_pkey', columns: [t.userId, t.postId] }),
    foreignKey({ name: 'hidden_posts_user_fkey', columns: [t.userId], foreignColumns: [users.id] }).onDelete(
      'cascade',
    ),
    foreignKey({
      name: 'hidden_posts_post_fkey',
      columns: [t.postId],
      foreignColumns: [taskCompletions.postId],
    }).onDelete('cascade'),
  ],
);
