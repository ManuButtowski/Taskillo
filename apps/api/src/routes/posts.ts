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
import {
  addComment,
  COMMENT_INVALID_MESSAGE,
  decodeCommentCursor,
  deleteComment,
  listComments,
  normalizeCommentBody,
} from '../posts/comments.js';
import { hidePost, setLike } from '../posts/likes.js';
import {
  CommentRequest,
  CommentResponse,
  CommentsQuery,
  CommentsResponse,
  LikeState,
  PostResponse,
  TimelineQuery,
  TimelineResponse,
} from '../posts/schemas.js';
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
const noContent = { description: 'Hecho (siempre que pueda ver la publicación, haya o no algo que cambiar)' };
const commentParams = z.object({
  postId: z.string().openapi({ format: 'uuid' }),
  commentId: z.string().openapi({ format: 'uuid' }),
});
const validation422 = errorResponse('validation_error: datos no válidos (p. ej. un cursor mal formado)');

type Env = { Variables: AuthVariables & SocialVariables };

/** Límites de las rutas de publicaciones (research R10), por user_id. */
export type PostLimitKind = 'timelineRead' | 'postLike' | 'postComment' | 'socialWrite';
const COMMENT_LIMIT_MESSAGE = 'Has escrito muchos comentarios seguidos. Espera un momento.';
const POST_LIMITS: Record<PostLimitKind, { name: string; limit: Limit; message?: string }[]> = {
  timelineRead: [{ name: 'timelineRead', limit: LIMITS.timelineRead }],
  postLike: [{ name: 'postLike', limit: LIMITS.postLike }],
  postComment: [
    { name: 'postComment', limit: LIMITS.postComment, message: COMMENT_LIMIT_MESSAGE },
    { name: 'postCommentDay', limit: LIMITS.postCommentDay, message: COMMENT_LIMIT_MESSAGE },
  ],
  // El mismo contador que las escrituras sociales de la 008 (research R10).
  socialWrite: [{ name: 'socialWrite', limit: LIMITS.socialWrite }],
};

export function postGuard(ctx: AppContext, kind: PostLimitKind): MiddlewareHandler[] {
  return [
    notFoundFloor(ctx.timing),
    requireAuth(ctx.jwtSecret),
    rateLimit(
      ctx.limiter,
      POST_LIMITS[kind].map(({ name, limit, message }) => ({ name, limit, message, key: (c: Context) => (c.get('userId') as string | undefined) ?? null })),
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

  for (const [method, liked] of [
    ['put', true],
    ['delete', false],
  ] as const) {
    r.openapi(
      createRoute({
        method,
        path: '/posts/{postId}/like',
        tags,
        summary: liked ? 'Me gusta (idempotente)' : 'Quitar mi me gusta (idempotente)',
        description: 'Devuelve mi estado y el número de me gusta que puedo ver. Sin acceso: 404 uniforme. Límite postLike.',
        security,
        middleware: postGuard(ctx, 'postLike'),
        request: { params: postIdParam },
        responses: {
          200: { description: 'Estado', content: { 'application/json': { schema: LikeState } } },
          ...common,
          404: notFound404,
        },
      }),
      async (c) => {
        const result = await setLike(ctx.db, c.get('userId'), c.req.param('postId'), liked);
        if ('denied' in result) return deny(c, result.denied);
        return respondStrict(c, ctx.logger, LikeState, result.state) as never;
      },
    );
  }

  r.openapi(
    createRoute({
      method: 'get',
      path: '/posts/{postId}/comments',
      tags,
      summary: 'Comentarios de una publicación, en orden cronológico',
      description:
        'Solo los que puedo ver (privacidad.json → comentarios). Orden createdAt, commentId; nextCursor es null en la última página. Límite timelineRead.',
      security,
      middleware: postGuard(ctx, 'timelineRead'),
      request: { params: postIdParam, query: CommentsQuery },
      responses: {
        200: { description: 'Una página', content: { 'application/json': { schema: CommentsResponse } } },
        ...common,
        404: notFound404,
        422: validation422,
      },
    }),
    async (c) => {
      const { cursor, limit } = c.req.valid('query');
      const decoded = cursor === undefined ? null : decodeCommentCursor(cursor);
      if (cursor !== undefined && decoded === null) {
        return c.json(errorBody('validation_error', 'Datos no válidos: cursor.'), 422) as never;
      }
      const result = await listComments(ctx.db, c.get('userId'), c.req.param('postId'), decoded, limit);
      if ('denied' in result) return deny(c, result.denied);
      return respondStrict(c, ctx.logger, CommentsResponse, result) as never;
    },
  );

  r.openapi(
    createRoute({
      method: 'post',
      path: '/posts/{postId}/comments',
      tags,
      summary: 'Comentar una publicación',
      description:
        'commentId es un UUID del cliente: el mismo otra vez devuelve el mismo comentario (200) sin duplicar; si es de otro comentario, 409 id_conflict. Límites postComment (10/min) y postCommentDay (200/día).',
      security,
      middleware: postGuard(ctx, 'postComment'),
      request: { params: postIdParam, body: { content: { 'application/json': { schema: CommentRequest } }, required: true } },
      responses: {
        201: { description: 'Comentario creado', content: { 'application/json': { schema: CommentResponse } } },
        200: { description: 'Ya existía (mismo commentId)', content: { 'application/json': { schema: CommentResponse } } },
        ...common,
        404: notFound404,
        409: errorResponse('id_conflict: el commentId ya es de otro comentario'),
        422: errorResponse('validation_error: El comentario debe tener entre 1 y 500 caracteres.'),
      },
    }),
    async (c) => {
      const { commentId, body } = c.req.valid('json');
      const normalized = normalizeCommentBody(body);
      if (normalized === null) return c.json(errorBody('validation_error', COMMENT_INVALID_MESSAGE), 422) as never;
      const result = await addComment(ctx.db, c.get('userId'), c.req.param('postId'), commentId, normalized);
      if ('denied' in result) return deny(c, result.denied);
      if (result.kind === 'id_conflict') {
        return c.json(errorBody('id_conflict', 'Ese identificador ya es de otro comentario.'), 409) as never;
      }
      return respondStrict(c, ctx.logger, CommentResponse, { comment: result.comment }, result.kind === 'created' ? 201 : 200) as never;
    },
  );

  r.openapi(
    createRoute({
      method: 'delete',
      path: '/posts/{postId}/comments/{commentId}',
      tags,
      summary: 'Borrar un comentario',
      description:
        '204 siempre que pueda ver la publicación: borra si soy el autor del comentario o el dueño de la publicación; si no, no hace nada. Límite socialWrite.',
      security,
      middleware: postGuard(ctx, 'socialWrite'),
      request: { params: commentParams },
      responses: { 204: noContent, ...common, 404: notFound404 },
    }),
    async (c) => {
      const result = await deleteComment(ctx.db, c.get('userId'), c.req.param('postId'), c.req.param('commentId'));
      if ('denied' in result) return deny(c, result.denied);
      return c.body(null, 204) as never;
    },
  );

  r.openapi(
    createRoute({
      method: 'post',
      path: '/posts/{postId}/hide',
      tags,
      summary: 'Ocultar una publicación para mí',
      description: 'Idempotente. Deja de verla en el timeline y en el detalle (404 uniforme), solo yo. La propia no se puede ocultar (404). Límite socialWrite.',
      security,
      middleware: postGuard(ctx, 'socialWrite'),
      request: { params: postIdParam },
      responses: { 204: noContent, ...common, 404: notFound404 },
    }),
    async (c) => {
      const result = await hidePost(ctx.db, c.get('userId'), c.req.param('postId'));
      if ('denied' in result) return deny(c, result.denied);
      return c.body(null, 204) as never;
    },
  );

  return r;
}
