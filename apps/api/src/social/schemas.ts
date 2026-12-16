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
