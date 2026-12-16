// Tipos de salida de las rutas sociales (spec 008, contracts/api.md §3 a §6; data-model.md "Tipos de
// salida"). Son tipos PROPIOS: nunca se derivan de las filas de la base ni de los DTO del propietario,
// y todos son `.strict()` en todos los niveles (respondStrict los valida antes de enviar: un campo de
// más es un 500, nunca una fuga). Se construyen campo a campo, nunca con `...` sobre una fila.
import { z } from '@hono/zod-openapi';

const isoDateTime = z.string().openapi({ format: 'date-time' });
const userId = z.string().openapi({ format: 'uuid' });

/** Formato de nombre de usuario (el de `users_username_chk`), tras recortar y pasar a minúsculas. */
export const USERNAME_RE = /^[a-z0-9_]{3,30}$/;

export const UsernameInput = z
  .string()
  .max(100)
  .transform((v) => v.trim().toLowerCase())
  .pipe(z.string().regex(USERNAME_RE))
  .openapi({ description: 'Nombre de usuario exacto; se recorta y pasa a minúsculas', example: 'ana' });

export const UsernameRequest = z.object({ username: UsernameInput }).openapi('UsernameRequest');

export const SOCIAL_RELATIONS = ['none', 'friend', 'outgoing', 'incoming', 'blocked_by_you'] as const;
export type SocialRelation = (typeof SOCIAL_RELATIONS)[number];

export const SocialUser = z
  .strictObject({
    username: z.string(),
    displayName: z.string(),
    relation: z.enum(SOCIAL_RELATIONS),
  })
  .openapi('SocialUser');

export const SocialUserResponse = z.strictObject({ user: SocialUser }).openapi('SocialUserResponse');

export const Friend = z
  .strictObject({
    userId,
    username: z.string(),
    displayName: z.string(),
    /** El otro tiene lo social y compartir encendidos. */
    sharesSchedule: z.boolean(),
  })
  .openapi('Friend');

export const IncomingRequest = z
  .strictObject({ userId, username: z.string(), displayName: z.string(), sentAt: isoDateTime })
  .openapi('IncomingRequest');

/** Mi solicitud enviada: igual si está pendiente o rechazada (FR-003), sin nombre visible. */
export const OutgoingRequest = z
  .strictObject({ userId, username: z.string(), sentAt: isoDateTime })
  .openapi('OutgoingRequest');

export const FriendsResponse = z
  .strictObject({
    friends: z.array(Friend),
    incoming: z.array(IncomingRequest),
    outgoing: z.array(OutgoingRequest),
  })
  .openapi('FriendsResponse');

export const FriendRequestResponse = z
  .discriminatedUnion('result', [
    z.strictObject({ result: z.literal('sent'), outgoing: OutgoingRequest }),
    z.strictObject({ result: z.literal('accepted'), friend: Friend }),
  ])
  .openapi('FriendRequestResponse');

export const FriendResponse = z.strictObject({ friend: Friend }).openapi('FriendResponse');

export type FriendOut = z.infer<typeof Friend>;
export type OutgoingOut = z.infer<typeof OutgoingRequest>;
export type IncomingOut = z.infer<typeof IncomingRequest>;
export type FriendsOut = z.infer<typeof FriendsResponse>;

export const BlockRequest = z
  .object({ userId: z.string().max(100).openapi({ format: 'uuid' }) })
  .openapi('BlockRequest');

export const BlockedUser = z.strictObject({ userId, username: z.string() }).openapi('BlockedUser');

export const BlocksResponse = z.strictObject({ blocked: z.array(BlockedUser) }).openapi('BlocksResponse');

// Invitaciones (contracts/api.md §5). El token solo sale en la respuesta de crearla.
export const InviteTokenRequest = z
  .object({ token: z.string().max(200).openapi({ description: 'Token del enlace (fragmento de la URL)' }) })
  .openapi('InviteTokenRequest');

export const CreatedInvite = z
  .strictObject({
    id: z.string().openapi({ format: 'uuid' }),
    url: z.string().openapi({ description: 'Enlace con el token en el fragmento: <PUBLIC_BASE_URL>/invitacion#<token>' }),
    token: z.string(),
    expiresAt: isoDateTime,
  })
  .openapi('CreatedInvite');

export const CreateInviteResponse = z.strictObject({ invite: CreatedInvite }).openapi('CreateInviteResponse');

export const ActiveInvite = z
  .strictObject({ id: z.string().openapi({ format: 'uuid' }), createdAt: isoDateTime, expiresAt: isoDateTime })
  .openapi('ActiveInvite');

export const InvitesResponse = z.strictObject({ invites: z.array(ActiveInvite) }).openapi('InvitesResponse');

export const InvitePreviewResponse = z
  .strictObject({
    inviter: z.strictObject({ username: z.string(), displayName: z.string() }),
    relation: z.enum(SOCIAL_RELATIONS),
  })
  .openapi('InvitePreviewResponse');

// Cuadrante de un amigo (contracts/api.md §6, research R3). Lista blanca: un campo de más en
// cualquier nivel hace fallar `respondStrict` (500), nunca sale. Sin taskId, groupId, notas, hecho ni zona.
export const BUSY_TITLE = 'OCUPADO';
export const BUSY_COLOR = '#9CA3AF';

const scheduleCommon = {
  id: z.string().openapi({ format: 'uuid', description: 'Aleatorio en cada petición; no es el id de nada' }),
  date: z.string().openapi({ format: 'date', description: 'Día de inicio (hora de reloj del amigo)' }),
  startTime: z.string().openapi({ pattern: '^([01]\\d|2[0-3]):[0-5]\\d$', example: '18:00' }),
  durationMinutes: z.number().int().nullable(),
};

export const FriendScheduleVisible = z
  .strictObject({
    ...scheduleCommon,
    masked: z.literal(false),
    title: z.string(),
    groupName: z.string(),
    colorHex: z.string().openapi({ pattern: '^#[0-9A-Fa-f]{6}$' }),
  })
  .openapi('FriendScheduleVisible');

export const FriendScheduleBusy = z
  .strictObject({
    ...scheduleCommon,
    masked: z.literal(true),
    title: z.literal(BUSY_TITLE),
    colorHex: z.literal(BUSY_COLOR),
  })
  .openapi('FriendScheduleBusy');

// `z.union` y no `discriminatedUnion`: un discriminador booleano no cabe en el `mapping` de OpenAPI y
// el generador de Dart lo traduciría a nombres de esquema (siempre fallaría). Sin discriminador, el
// cliente elige la variante por su forma (son excluyentes: `groupName` y `masked`).
export const FriendScheduleItem = z
  .union([FriendScheduleVisible, FriendScheduleBusy])
  .openapi('FriendScheduleItem');

export const FriendScheduleResponse = z
  .strictObject({ date: z.string().openapi({ format: 'date' }), items: z.array(FriendScheduleItem) })
  .openapi('FriendScheduleResponse');

export type FriendScheduleItemOut = z.infer<typeof FriendScheduleItem>;
export type FriendScheduleOut = z.infer<typeof FriendScheduleResponse>;

// Ranking entre amigos (contracts/api.md §6, research R4).
export const RANKING_PERIODS = ['week', 'month', 'year'] as const;
export const RankingPeriod = z.enum(RANKING_PERIODS).openapi('RankingPeriod');

export const RankingEntry = z
  .strictObject({
    userId,
    username: z.string(),
    displayName: z.string(),
    isMe: z.boolean(),
    position: z.number().int().openapi({ minimum: 1, description: 'De competición: los empatados comparten posición (1, 1, 3)' }),
    cups: z.number().int().openapi({ minimum: 0 }),
    currentStreak: z.number().int().openapi({ minimum: 0, description: 'Racha actual con el "hoy" de su zona' }),
  })
  .openapi('RankingEntry');

export const FriendRanking = z
  .strictObject({
    period: RankingPeriod,
    from: z.string().openapi({ format: 'date' }),
    to: z.string().openapi({ format: 'date' }),
    lateDays: z.number().int().openapi({ description: 'RANKING_LATE_DAYS: las copas registradas con más retraso no cuentan aquí' }),
    entries: z.array(RankingEntry),
  })
  .openapi('FriendRanking');

export type RankingPeriodName = z.infer<typeof RankingPeriod>;
export type RankingEntryOut = z.infer<typeof RankingEntry>;
export type FriendRankingOut = z.infer<typeof FriendRanking>;

// Desglose de copas de un amigo (contracts/api.md §6, research R4; FR-016, FR-017). Sin id de grupo
// ni nada de los grupos no visibles: todo eso suma en `others`.
export const FriendCupsGroup = z
  .strictObject({
    name: z.string(),
    colorHex: z.string().openapi({ pattern: '^#[0-9A-Fa-f]{6}$' }),
    cups: z.number().int().openapi({ minimum: 1 }),
  })
  .openapi('FriendCupsGroup');

export const FriendCups = z
  .strictObject({
    period: RankingPeriod,
    from: z.string().openapi({ format: 'date' }),
    to: z.string().openapi({ format: 'date' }),
    total: z.number().int().openapi({ minimum: 0, description: 'Suma de groups y others: las cups del ranking en ese periodo' }),
    groups: z.array(FriendCupsGroup),
    others: z.number().int().openapi({ minimum: 0, description: 'Grupos no visibles, sin grupo, grupos o tareas borrados' }),
  })
  .openapi('FriendCups');

export type FriendCupsOut = z.infer<typeof FriendCups>;
