// Invitaciones por enlace (spec 008, contracts/api.md §5; research R7, R10 y R11). Misma cadena que
// las rutas sociales (suelo del 404, requireAuth, límite y sesión viva). Vista previa y aceptación
// comparten el límite socialLookup con la búsqueda y la solicitud: revelan si un token existe.
// El token va en el cuerpo y el logger nunca escribe cuerpos (solo método, ruta y estado).
import { createRoute, OpenAPIHono, z } from '@hono/zod-openapi';
import type { AppContext } from '../app.js';
import type { AuthVariables } from '../auth/middleware.js';
import { errorBody, validationHook } from '../lib/errors.js';
import { acceptInvite, createInvite, listInvites, previewInvite, revokeInvite } from '../social/invites.js';
import { respondStrict, type SocialVariables } from '../social/not-found.js';
import {
  CreateInviteResponse,
  FriendResponse,
  InvitePreviewResponse,
  InvitesResponse,
  InviteTokenRequest,
} from '../social/schemas.js';
import { errorResponse, rateLimitedResponse, unauthorizedResponse } from './schemas.js';
import { deny, guard, SOCIAL_DISABLED_MESSAGE } from './social.js';

const security = [{ bearerAuth: [] }];
const tags = ['Social'];
const common = {
  401: unauthorizedResponse(),
  429: rateLimitedResponse('rate_limited: límite social por usuario (research R10)'),
};
const notFound404 = errorResponse(
  'not_found: el enlace no existe, ha caducado, está revocado o usado, o quien invita no es visible (siempre el mismo cuerpo)',
);
const forbidden403 = errorResponse('social_disabled: quien llama tiene lo social apagado');
const self422 = errorResponse('self: el enlace es mío; validation_error: datos no válidos');
const tokenBody = { body: { content: { 'application/json': { schema: InviteTokenRequest } }, required: true } };

export function inviteRoutes(ctx: AppContext) {
  const r = new OpenAPIHono<{ Variables: AuthVariables & SocialVariables }>({ defaultHook: validationHook });

  r.openapi(
    createRoute({
      method: 'post',
      path: '/invites',
      tags,
      summary: 'Crea un enlace de invitación (uso único, 7 días)',
      description: 'El token solo se devuelve aquí y va en el fragmento de la URL. Como mucho 5 activas.',
      security,
      middleware: guard(ctx, 'write'),
      responses: {
        201: { description: 'Invitación creada', content: { 'application/json': { schema: CreateInviteResponse } } },
        ...common,
        403: forbidden403,
        409: errorResponse('too_many_invites: ya hay 5 invitaciones activas'),
      },
    }),
    async (c) => {
      const result = await createInvite(ctx.db, c.get('userId'));
      if ('denied' in result) return c.json(errorBody('social_disabled', SOCIAL_DISABLED_MESSAGE), 403);
      if ('tooMany' in result) {
        return c.json(
          errorBody('too_many_invites', 'Ya tienes 5 invitaciones activas. Revoca alguna para crear otra.'),
          409,
        );
      }
      const { id, token, expiresAt } = result.invite;
      const url = `${ctx.publicBaseUrl.replace(/\/+$/, '')}/invitacion#${token}`;
      return c.json({ invite: { id, url, token, expiresAt } }, 201);
    },
  );

  r.openapi(
    createRoute({
      method: 'get',
      path: '/invites',
      tags,
      summary: 'Mis invitaciones activas (sin token)',
      security,
      middleware: guard(ctx, 'read'),
      responses: {
        200: { description: 'Activas', content: { 'application/json': { schema: InvitesResponse } } },
        ...common,
      },
    }),
    async (c) => c.json(await listInvites(ctx.db, c.get('userId')), 200),
  );

  r.openapi(
    createRoute({
      method: 'delete',
      path: '/invites/{inviteId}',
      tags,
      summary: 'Revoca una invitación propia (204 siempre)',
      security,
      middleware: guard(ctx, 'write'),
      request: { params: z.object({ inviteId: z.string().openapi({ format: 'uuid' }) }) },
      responses: { 204: { description: 'Hecho (siempre)' }, ...common },
    }),
    async (c) => {
      await revokeInvite(ctx.db, c.get('userId'), c.req.valid('param').inviteId);
      return c.body(null, 204);
    },
  );

  r.openapi(
    createRoute({
      method: 'post',
      path: '/invites/preview',
      tags,
      summary: 'Quién invita con un enlace y qué relación tenemos (no lo gasta)',
      security,
      middleware: guard(ctx, 'lookup'),
      request: tokenBody,
      responses: {
        200: { description: 'Vista previa', content: { 'application/json': { schema: InvitePreviewResponse } } },
        ...common,
        403: forbidden403,
        404: notFound404,
        422: self422,
      },
    }),
    async (c) => {
      const result = await previewInvite(ctx.db, c.get('userId'), c.req.valid('json').token);
      if ('denied' in result) return deny(c, result.denied);
      return respondStrict(c, ctx.logger, InvitePreviewResponse, {
        inviter: { username: result.inviter.username, displayName: result.inviter.displayName },
        relation: result.relation,
      }) as never;
    },
  );

  r.openapi(
    createRoute({
      method: 'post',
      path: '/invites/accept',
      tags,
      summary: 'Acepta una invitación: amistad directa y el enlace queda usado',
      description: 'Si ya erais amigos, 200 sin gastar el enlace. Si había una solicitud entre los dos, se convierte.',
      security,
      middleware: guard(ctx, 'lookup'),
      request: tokenBody,
      responses: {
        200: { description: 'Amistad', content: { 'application/json': { schema: FriendResponse } } },
        ...common,
        403: forbidden403,
        404: notFound404,
        409: errorResponse('blocked_by_you: has bloqueado a quien invita'),
        422: self422,
      },
    }),
    async (c) => {
      const result = await acceptInvite(ctx.db, c.get('userId'), c.req.valid('json').token);
      if ('denied' in result) return deny(c, result.denied);
      return respondStrict(c, ctx.logger, FriendResponse, { friend: result.friend }) as never;
    },
  );

  return r;
}
