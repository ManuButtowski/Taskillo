// Rutas de las publicaciones (spec 009, contracts/api.md §3 y §4; research R6 a R8 y R10). Todo bajo
// `/api/v1`. Cadena de cada ruta (en este orden): suelo del 404 (`notFoundFloor`), `requireAuth`, límite
// por user_id (antes de consultar nada) y sesión viva (`requireLiveSession`). Ninguna ruta escribe su
// propio 404: siempre `socialNotFound` (vía `deny`). Toda respuesta 200/201 sale por `respondStrict` con
// su esquema `.strict()`.
import { createRoute, OpenAPIHono, z } from '@hono/zod-openapi';
import type { Context, MiddlewareHandler } from 'hono';
import type { AppContext } from '../app.js';
import { requireLiveSession } from '../auth/live-session.js';
import { requireAuth, type AuthVariables } from '../auth/middleware.js';
import { errorBody, validationHook } from '../lib/errors.js';
import { LIMITS, rateLimit, type Limit } from '../lib/rate-limit.js';
import { PostResponse, TimelineQuery, TimelineResponse } from '../posts/schemas.js';
import { decodeCursor, readPost, readTimeline } from '../posts/timeline.js';
import { notFoundFloor, respondStrict, type SocialVariables } from '../social/not-found.js';
import { deny } from './social.js';
import { errorResponse, rateLimitedResponse, unauthorizedResponse } from './schemas.js';

const security = [{ bearerAuth: [] }];
const tags = ['Publicaciones'];
const postIdParam = z.object({ postId: z.string().openapi({ format: 'uuid' }) });

const common = {
  401: unauthorizedResponse(),
  403: errorResponse('social_disabled: quien llama tiene lo social apagado'),
  429: rateLimitedResponse('rate_limited: límite por usuario (research R10)'),
};
const notFound404 = errorResponse(
  'not_found: no existe, no es visible o sin permiso (siempre el mismo cuerpo: {"error":{"code":"not_found","message":"No encontrado."}})',
);
const validation422 = errorResponse('validation_error: datos no válidos (p. ej. un cursor mal formado)');

type Env = { Variables: AuthVariables & SocialVariables };

/** Límites de las rutas de publicaciones (research R10), por user_id. */
export type PostLimitKind = 'timelineRead';
const POST_LIMITS: Record<PostLimitKind, { name: string; limit: Limit }[]> = {
  timelineRead: [{ name: 'timelineRead', limit: LIMITS.timelineRead }],
};

export function postGuard(ctx: AppContext, kind: PostLimitKind): MiddlewareHandler[] {
  return [
    notFoundFloor(ctx.timing),
    requireAuth(ctx.jwtSecret),
    rateLimit(
      ctx.limiter,
      POST_LIMITS[kind].map(({ name, limit }) => ({ name, limit, key: (c: Context) => (c.get('userId') as string | undefined) ?? null })),
    ),
    requireLiveSession(ctx.db),
  ] as MiddlewareHandler[];
}

export function postRoutes(ctx: AppContext) {
  const r = new OpenAPIHono<Env>({ defaultHook: validationHook });

  r.openapi(
    createRoute({
      method: 'get',
      path: '/timeline',
      tags,
      summary: 'Publicaciones de mis amigos, de la más reciente a la más antigua',
      description:
        'Solo de amigos aceptados con lo social encendido y sin bloqueos, publicadas, vivas, de tareas vivas con grupo vivo y visible, no ocultas por mí. Las mías no salen. Orden publishedAt DESC, postId DESC; nextCursor es null en la última página. Límite timelineRead.',
      security,
      middleware: postGuard(ctx, 'timelineRead'),
      request: { query: TimelineQuery },
      responses: {
        200: { description: 'Una página', content: { 'application/json': { schema: TimelineResponse } } },
        ...common,
        422: validation422,
      },
    }),
    async (c) => {
      const { cursor, limit } = c.req.valid('query');
      const decoded = cursor === undefined ? null : decodeCursor(cursor);
      if (cursor !== undefined && decoded === null) {
        return c.json(errorBody('validation_error', 'Datos no válidos: cursor.'), 422) as never;
      }
      const result = await readTimeline(ctx.db, ctx.photoStorage, c.get('userId'), decoded, limit);
      if ('denied' in result) return deny(c, result.denied);
      return respondStrict(c, ctx.logger, TimelineResponse, result) as never;
    },
  );

  r.openapi(
    createRoute({
      method: 'get',
      path: '/posts/{postId}',
      tags,
      summary: 'Una publicación (detalle y renovación de la URL de su foto)',
      description:
        'Mi propia publicación también (isMine), aunque su grupo ya no sea visible. Sin acceso: 404 uniforme. Límite timelineRead.',
      security,
      middleware: postGuard(ctx, 'timelineRead'),
      request: { params: postIdParam },
      responses: {
        200: { description: 'La publicación', content: { 'application/json': { schema: PostResponse } } },
        ...common,
        404: notFound404,
      },
    }),
    async (c) => {
      const result = await readPost(ctx.db, ctx.photoStorage, c.get('userId'), c.req.param('postId'));
      if ('denied' in result) return deny(c, result.denied);
      return respondStrict(c, ctx.logger, PostResponse, result) as never;
    },
  );

  return r;
}
