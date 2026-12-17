// Rutas sociales (spec 008, contracts/api.md §3 a §6; research R2, R10 y R11). Todo bajo `/api/v1`.
// Cadena de cada ruta (en este orden): suelo del 404 (`notFoundFloor`, empieza a contar al entrar),
// `requireAuth`, límite por user_id (`socialRateLimit`, antes de consultar nada) y sesión viva
// (`requireLiveSession`). Ninguna ruta escribe su propio 404: siempre `socialNotFound`. Toda
// respuesta 200 con datos de otra persona sale por `respondStrict` con su esquema `.strict()`.
import { createRoute, OpenAPIHono, z } from '@hono/zod-openapi';
import type { Context, MiddlewareHandler } from 'hono';
import type { AppContext } from '../app.js';
import { requireLiveSession } from '../auth/live-session.js';
import { requireAuth, type AuthVariables } from '../auth/middleware.js';
import { errorBody, validationHook } from '../lib/errors.js';
import { socialRateLimit, type SocialLimitKind } from '../lib/rate-limit.js';
import type { AccessResult } from '../social/access.js';
import {
  acceptRequest,
  blockUser,
  declineRequest,
  listBlocks,
  listFriends,
  lookupUser,
  removeFriend,
  sendRequest,
  unblockUser,
} from '../social/friendships.js';
import { friendCups, friendRanking } from '../social/ranking.js';
import { friendSchedule } from '../social/schedule.js';
import { notFoundFloor, respondStrict, socialNotFound, type SocialVariables } from '../social/not-found.js';
import {
  BlockRequest,
  BlocksResponse,
  FriendRequestResponse,
  FriendCups,
  FriendRanking,
  FriendResponse,
  FriendScheduleResponse,
  RankingPeriod,
  FriendsResponse,
  SocialUserResponse,
  UsernameRequest,
} from '../social/schemas.js';
import { DateOnly } from '../sync/schemas.js';
import { errorResponse, rateLimitedResponse, unauthorizedResponse } from './schemas.js';

const security = [{ bearerAuth: [] }];
const tags = ['Social'];
const userIdParam = z.object({ userId: z.string().openapi({ format: 'uuid' }) });

export const SOCIAL_DISABLED_MESSAGE = 'Activa lo social para usar esta función.';

const common = {
  401: unauthorizedResponse(),
  429: rateLimitedResponse('rate_limited: límite social por usuario (research R10)'),
};
const notFound404 = errorResponse(
  'not_found: no existe, no es visible o sin permiso (siempre el mismo cuerpo: {"error":{"code":"not_found","message":"No encontrado."}})',
);
const forbidden403 = errorResponse('social_disabled: quien llama tiene lo social apagado');
const self422 = errorResponse('self: el destino es quien llama; validation_error: datos no válidos');
const noContent = { description: 'Hecho (siempre, haya o no algo que cambiar: no sirve para sondear)' };

type Env = { Variables: AuthVariables & SocialVariables };

export function guard(ctx: AppContext, kind: SocialLimitKind): MiddlewareHandler[] {
  return [
    notFoundFloor(ctx.timing),
    requireAuth(ctx.jwtSecret),
    socialRateLimit(ctx.limiter, kind),
    requireLiveSession(ctx.db),
  ] as MiddlewareHandler[];
}

/** Traduce una decisión de acceso denegada a su respuesta (orden de R2). */
// eslint-disable-next-line @typescript-eslint/no-explicit-any
export async function deny(c: Context, d: Exclude<AccessResult, 'ok'>): Promise<any> {
  switch (d) {
    case 'social_disabled':
      return c.json(errorBody('social_disabled', SOCIAL_DISABLED_MESSAGE), 403);
    case 'not_found':
      return socialNotFound(c);
    case 'self':
      return c.json(errorBody('self', 'Ese nombre es el tuyo.'), 422);
    case 'blocked_by_you':
      return c.json(
        errorBody('blocked_by_you', 'Has bloqueado a esta persona. Desbloquéala para enviarle una solicitud.'),
        409,
      );
  }
}

export function socialRoutes(ctx: AppContext) {
  const r = new OpenAPIHono<Env>({ defaultHook: validationHook });

  r.openapi(
    createRoute({
      method: 'post',
      path: '/social/lookup',
      tags,
      summary: 'Busca a una persona por su nombre de usuario exacto',
      description:
        'Sin coincidencias parciales ni listas. El nombre va en el cuerpo (no acaba en los logs). Límite socialLookup compartido con la solicitud y las invitaciones.',
      security,
      middleware: guard(ctx, 'lookup'),
      request: { body: { content: { 'application/json': { schema: UsernameRequest } }, required: true } },
      responses: {
        200: { description: 'Persona encontrada', content: { 'application/json': { schema: SocialUserResponse } } },
        ...common,
        403: forbidden403,
        404: notFound404,
        422: self422,
      },
    }),
    async (c) => {
      const result = await lookupUser(ctx.db, c.get('userId'), c.req.valid('json').username);
      if ('denied' in result) return deny(c, result.denied);
      return respondStrict(c, ctx.logger, SocialUserResponse, { user: result.user }) as never;
    },
  );

  r.openapi(
    createRoute({
      method: 'get',
      path: '/friends',
      tags,
      summary: 'Mis amigos y mis solicitudes recibidas y enviadas',
      description:
        'friends: amistades con el otro con lo social encendido. incoming: solicitudes pendientes de alguien con lo social encendido. outgoing: mis solicitudes pendientes o rechazadas (indistinguibles). Responde también con lo social apagado.',
      security,
      middleware: guard(ctx, 'read'),
      responses: {
        200: { description: 'Listas', content: { 'application/json': { schema: FriendsResponse } } },
        ...common,
      },
    }),
    async (c) => respondStrict(c, ctx.logger, FriendsResponse, await listFriends(ctx.db, c.get('userId'))) as never,
  );

  r.openapi(
    createRoute({
      method: 'post',
      path: '/friends/requests',
      tags,
      summary: 'Envía una solicitud de amistad por nombre de usuario',
      description:
        'sent: nueva o ya enviada (también si la rechazaron: el emisor no lo sabe). accepted: había una solicitud suya hacia mí (cruzadas). Límite socialLookup.',
      security,
      middleware: guard(ctx, 'lookup'),
      request: { body: { content: { 'application/json': { schema: UsernameRequest } }, required: true } },
      responses: {
        200: { description: 'Solicitud', content: { 'application/json': { schema: FriendRequestResponse } } },
        ...common,
        403: forbidden403,
        404: notFound404,
        409: errorResponse('already_friends: ya sois amigos; blocked_by_you: has bloqueado a esta persona'),
        422: self422,
      },
    }),
    async (c) => {
      const result = await sendRequest(ctx.db, c.get('userId'), c.req.valid('json').username);
      if ('denied' in result) return deny(c, result.denied);
      if ('alreadyFriends' in result) return c.json(errorBody('already_friends', 'Ya sois amigos.'), 409);
      const body =
        result.result === 'sent'
          ? { result: 'sent' as const, outgoing: result.outgoing }
          : { result: 'accepted' as const, friend: result.friend };
      return respondStrict(c, ctx.logger, FriendRequestResponse, body) as never;
    },
  );

  r.openapi(
    createRoute({
      method: 'post',
      path: '/friends/requests/{userId}/accept',
      tags,
      summary: 'Acepta la solicitud de amistad de una persona',
      security,
      middleware: guard(ctx, 'write'),
      request: { params: userIdParam },
      responses: {
        200: { description: 'Amistad', content: { 'application/json': { schema: FriendResponse } } },
        ...common,
        403: forbidden403,
        404: notFound404,
      },
    }),
    async (c) => {
      const result = await acceptRequest(ctx.db, c.get('userId'), c.req.valid('param').userId);
      if ('denied' in result) return deny(c, result.denied);
      return respondStrict(c, ctx.logger, FriendResponse, { friend: result.friend }) as never;
    },
  );

  r.openapi(
    createRoute({
      method: 'post',
      path: '/friends/requests/{userId}/decline',
      tags,
      summary: 'Rechaza la solicitud de amistad de una persona (el emisor no ve ningún cambio)',
      security,
      middleware: guard(ctx, 'write'),
      request: { params: userIdParam },
      responses: { 204: noContent, ...common },
    }),
    async (c) => {
      await declineRequest(ctx.db, c.get('userId'), c.req.valid('param').userId);
      return c.body(null, 204);
    },
  );

  r.openapi(
    createRoute({
      method: 'delete',
      path: '/friends/{userId}',
      tags,
      summary: 'Elimina una amistad o cancela mi solicitud enviada (sin aviso)',
      security,
      middleware: guard(ctx, 'write'),
      request: { params: userIdParam },
      responses: { 204: noContent, ...common },
    }),
    async (c) => {
      await removeFriend(ctx.db, c.get('userId'), c.req.valid('param').userId);
      return c.body(null, 204);
    },
  );

  r.openapi(
    createRoute({
      method: 'get',
      path: '/blocks',
      tags,
      summary: 'Personas que he bloqueado',
      security,
      middleware: guard(ctx, 'read'),
      responses: {
        200: { description: 'Bloqueados', content: { 'application/json': { schema: BlocksResponse } } },
        ...common,
      },
    }),
    async (c) => respondStrict(c, ctx.logger, BlocksResponse, await listBlocks(ctx.db, c.get('userId'))) as never,
  );

  r.openapi(
    createRoute({
      method: 'post',
      path: '/blocks',
      tags,
      summary: 'Bloquea a una persona con la que tengo una amistad o una solicitud',
      description:
        'Borra la amistad o mi solicitud; su solicitud hacia mí pasa a rechazada (no ve ningún cambio). Sin relación, no hace nada. Siempre 204.',
      security,
      middleware: guard(ctx, 'write'),
      request: { body: { content: { 'application/json': { schema: BlockRequest } }, required: true } },
      responses: { 204: noContent, ...common, 422: errorResponse('validation_error: cuerpo no válido') },
    }),
    async (c) => {
      await blockUser(ctx.db, c.get('userId'), c.req.valid('json').userId);
      return c.body(null, 204);
    },
  );

  r.openapi(
    createRoute({
      method: 'delete',
      path: '/blocks/{userId}',
      tags,
      summary: 'Desbloquea a una persona (no restaura la amistad)',
      security,
      middleware: guard(ctx, 'write'),
      request: { params: userIdParam },
      responses: { 204: noContent, ...common },
    }),
    async (c) => {
      await unblockUser(ctx.db, c.get('userId'), c.req.valid('param').userId);
      return c.body(null, 204);
    },
  );

  r.openapi(
    createRoute({
      method: 'get',
      path: '/friends/{userId}/schedule',
      tags,
      summary: 'Cuadrante de un amigo para un día',
      description:
        'Exige amistad aceptada, sin bloqueos, y el amigo con lo social encendido y el cuadrante compartido; si no, el 404 uniforme. Solo ocurrencias con hora que tocan el día (hora de reloj del amigo). Grupos visibles: título, grupo y color; no visibles en Ocupado, sin grupo o con grupo borrado: OCUPADO; no visibles en Ocultas: no aparecen. Los id son aleatorios en cada petición.',
      security,
      middleware: guard(ctx, 'read'),
      request: {
        params: userIdParam,
        query: z.object({ date: DateOnly.openapi({ format: 'date', description: 'Día del amigo (YYYY-MM-DD)' }) }),
      },
      responses: {
        200: { description: 'Cuadrante del día', content: { 'application/json': { schema: FriendScheduleResponse } } },
        ...common,
        403: forbidden403,
        404: notFound404,
        422: errorResponse('validation_error: fecha que falta o no válida'),
      },
    }),
    async (c) => {
      const result = await friendSchedule(ctx.db, c.get('userId'), c.req.valid('param').userId, c.req.valid('query').date);
      if ('denied' in result) return deny(c, result.denied);
      return respondStrict(c, ctx.logger, FriendScheduleResponse, result.schedule) as never;
    },
  );

  r.openapi(
    createRoute({
      method: 'get',
      path: '/friends/ranking',
      tags,
      summary: 'Ranking de copas entre mis amigos y yo',
      description:
        'Semana (lunes a domingo), mes o año que contienen date (por defecto, hoy en mi zona). Miembros: yo y mis amigos aceptados con lo social encendido. Copas de todos los grupos; no cuentan las registradas con más de lateDays días de retraso (también en mi fila). Orden cups DESC, username ASC; posición de competición. Racha actual de cada uno con su día.',
      security,
      middleware: guard(ctx, 'read'),
      request: {
        query: z.object({
          period: RankingPeriod,
          date: DateOnly.optional().openapi({ format: 'date', description: 'Ancla del periodo (por defecto, hoy en mi zona)' }),
        }),
      },
      responses: {
        200: { description: 'Ranking', content: { 'application/json': { schema: FriendRanking } } },
        ...common,
        403: forbidden403,
        422: errorResponse('validation_error: periodo o fecha no válidos'),
      },
    }),
    async (c) => {
      const { period, date } = c.req.valid('query');
      const result = await friendRanking(ctx.db, c.get('userId'), period, date, ctx.rankingLateDays);
      if ('denied' in result) return deny(c, result.denied);
      return respondStrict(c, ctx.logger, FriendRanking, result.ranking) as never;
    },
  );

  r.openapi(
    createRoute({
      method: 'get',
      path: '/friends/{userId}/cups',
      tags,
      summary: 'Desglose de copas de un amigo por grupo',
      description:
        'Exige amistad aceptada, sin bloqueos, y el amigo con lo social encendido (no hace falta compartir el cuadrante); si no, o si soy yo, el 404 uniforme. groups: solo sus grupos vivos y visibles para amigos, por el grupo actual de la tarea, con copas, ordenados por cups DESC y name ASC. others: todo lo demás. total = cups de su fila del ranking en ese periodo.',
      security,
      middleware: guard(ctx, 'read'),
      request: {
        params: userIdParam,
        query: z.object({
          period: RankingPeriod,
          date: DateOnly.optional().openapi({ format: 'date', description: 'Ancla del periodo (por defecto, hoy en mi zona)' }),
        }),
      },
      responses: {
        200: { description: 'Desglose', content: { 'application/json': { schema: FriendCups } } },
        ...common,
        403: forbidden403,
        404: notFound404,
        422: errorResponse('validation_error: periodo o fecha no válidos'),
      },
    }),
    async (c) => {
      const { period, date } = c.req.valid('query');
      const result = await friendCups(ctx.db, c.get('userId'), c.req.valid('param').userId, period, date, ctx.rankingLateDays);
      if ('denied' in result) return deny(c, result.denied);
      return respondStrict(c, ctx.logger, FriendCups, result.cups) as never;
    },
  );

  return r;
}
