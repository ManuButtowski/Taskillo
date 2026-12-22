// Rutas de mi completado: publicar, retirar, comentario y foto (spec 009, contracts/api.md §2; research
// R2, R3 y R5). Después del alta, la parte social del completado cambia solo por aquí, con red.
//
// Cadena: suelo del 404 (`notFoundFloor`), autenticación, límite por user_id (`completionSocial`, o
// `photoUpload` para subir la foto) y sesión viva. Un completado de otra cuenta, desmarcado, inexistente
// o con id mal formado da el 404 uniforme (`socialNotFound`). Cada cambio pasa por sync_touch (nueva
// version y server_seq) y avisa a los otros dispositivos; la fila devuelta es la del pull, sin la clave
// de la foto.
import { createRoute, OpenAPIHono, z } from '@hono/zod-openapi';
import type { Context } from 'hono';
import type { AppContext } from '../app.js';
import { requireLiveSession } from '../auth/live-session.js';
import { requireAuth, type AuthVariables } from '../auth/middleware.js';
import { PHOTO_MAX_BYTES } from '../db/schema.js';
import { limitBody } from '../lib/body-limit.js';
import { errorBody, validationHook } from '../lib/errors.js';
import { LIMITS, rateLimit } from '../lib/rate-limit.js';
import { uploadPhoto } from '../photos/upload.js';
import { PhotoUrl } from '../posts/schemas.js';
import { PHOTO_URL_TTL_SECONDS } from '../photos/storage.js';
import {
  myCompletionPhotoKey,
  publishCompletion,
  removeCompletionPhoto,
  retireCompletion,
  setCompletionComment,
  type CompletionResult,
} from '../posts/publication.js';
import { notFoundFloor, socialNotFound, type SocialVariables } from '../social/not-found.js';
import { getSyncEntity } from '../sync/entities.js';
import { CompletionComment, TaskCompletionRow } from '../sync/schemas.js';
import { errorResponse, rateLimitedResponse, unauthorizedResponse } from './schemas.js';
import { notifyOthers } from './sync.js';

const security = [{ bearerAuth: [] }];
const tags = ['Mi completado'];
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const PHOTO_UPLOAD_PATH = /\/me\/completions\/[^/]+\/photo$/;

const params = z.object({ completionId: z.string().openapi({ format: 'uuid' }) });
const CompletionResponse = z.object({ taskCompletion: TaskCompletionRow }).openapi('CompletionResponse');
// El mismo tipo que la foto de una publicación (estricto).
const PhotoUrlResponse = PhotoUrl;
const CommentRequest = z
  .object({
    comment: CompletionComment.openapi({
      description:
        'Texto plano de 1 a 200 caracteres tras recortar (vacío o sin ningún carácter visible = null; sin caracteres de control salvo el salto de línea ni controles bidireccionales U+202A-U+202E y U+2066-U+2069. Casos en packages/contrato/casos/textos.json).',
    }),
  })
  .strict()
  .openapi('CompletionCommentRequest');

const ok200 = { description: 'El completado', content: { 'application/json': { schema: CompletionResponse } } };
const unauthorized401 = unauthorizedResponse();
const notFound404 = errorResponse('not_found: el completado no es mío, está desmarcado, no existe o el id está mal formado (siempre el mismo cuerpo)');
const common = {
  401: unauthorized401,
  404: notFound404,
  429: rateLimitedResponse('rate_limited: más de 30 peticiones por minuto (completionSocial)'),
};

const publishRoute = createRoute({
  method: 'put',
  path: '/me/completions/{completionId}/publication',
  tags,
  summary: 'Publica mi completado en el timeline',
  description: 'Sin cuerpo. Ya publicado → 200 sin cambios (el mismo postId). Exige que la tarea tenga un grupo vivo y visible para los amigos.',
  security,
  request: { params },
  responses: {
    200: ok200,
    ...common,
    409: errorResponse('group_not_visible: la tarea no tiene un grupo vivo y visible para los amigos'),
  },
});

const retireRoute = createRoute({
  method: 'delete',
  path: '/me/completions/{completionId}/publication',
  tags,
  summary: 'Retira mi publicación',
  description:
    'publishedAt y postId a null; borra sus me gusta, comentarios y ocultaciones y quita la foto. El comentario se queda. No publicado → 200 sin cambios.',
  security,
  request: { params },
  responses: { 200: ok200, ...common },
});

const commentRoute = createRoute({
  method: 'put',
  path: '/me/completions/{completionId}/comment',
  tags,
  summary: 'Cambia el comentario de mi completado',
  description: 'Mismas reglas que en el push: texto plano, se recorta, vacío = null, hasta 200 caracteres, sin caracteres de control salvo el salto de línea.',
  security,
  request: { params, body: { content: { 'application/json': { schema: CommentRequest } }, required: true } },
  responses: {
    200: ok200,
    ...common,
    422: errorResponse('validation_error: comentario de más de 200 caracteres, con caracteres de control o que no es texto ni null'),
  },
});

const uploadRoute = createRoute({
  method: 'put',
  path: '/me/completions/{completionId}/photo',
  tags,
  summary: 'Sube (o sustituye) la foto de mi completado',
  description:
    'Cuerpo: los bytes del WebP (hasta 300 000). Se valida y se sanea antes de guardar nada (sin EXIF, XMP, ICC ni trozos desconocidos); el tipo declarado no decide. La foto anterior, si la había, se borra.',
  security,
  request: {
    params,
    body: { content: { 'image/webp': { schema: z.string().openapi({ format: 'binary' }) } }, required: true },
  },
  responses: {
    200: { description: 'El completado con hasPhoto: true', content: { 'application/json': { schema: CompletionResponse } } },
    401: unauthorized401,
    404: notFound404,
    413: errorResponse('payload_too_large: la foto pasa de 300 000 bytes'),
    422: errorResponse('invalid_photo: no es un WebP válido (vacío, cortado, animado, con dimensiones fuera de 1..4096 o de otro formato)'),
    429: rateLimitedResponse('photo_quota: 20 fotos en 24 horas (Retry-After: hasta que sale la más antigua); rate_limited: más de 10 subidas por minuto'),
    503: errorResponse('photos_unavailable: fotos desactivadas en el servidor o el almacenamiento no responde'),
  },
});

const removePhotoRoute = createRoute({
  method: 'delete',
  path: '/me/completions/{completionId}/photo',
  tags,
  summary: 'Quita la foto de mi completado',
  description: 'Sin foto → 200 sin cambios. El objeto se borra del almacenamiento en la recolección.',
  security,
  request: { params },
  responses: { 200: ok200, ...common },
});

const photoUrlRoute = createRoute({
  method: 'get',
  path: '/me/completions/{completionId}/photo',
  tags,
  summary: 'URL de lectura de la foto de mi completado',
  description: `URL firmada válida ${PHOTO_URL_TTL_SECONDS} s. Sin foto o con las fotos desactivadas → 404.`,
  security,
  request: { params },
  responses: {
    200: { description: 'URL de la foto', content: { 'application/json': { schema: PhotoUrlResponse } } },
    ...common,
  },
});

export function completionRoutes(ctx: AppContext) {
  const r = new OpenAPIHono<{ Variables: AuthVariables & SocialVariables }>({ defaultHook: validationHook });
  const completionDef = getSyncEntity('taskCompletion')!;
  const isUpload = (c: Context) => c.req.method === 'PUT' && PHOTO_UPLOAD_PATH.test(c.req.path);
  const userKey = (c: Context) => (c.get('userId') as string | undefined) ?? null;
  const socialLimit = rateLimit(ctx.limiter, [{ name: 'completionSocial', limit: LIMITS.completionSocial, key: userKey }]);
  const uploadLimit = rateLimit(ctx.limiter, [{ name: 'photoUpload', limit: LIMITS.photoUpload, key: userKey }]);
  const photoBody = limitBody(PHOTO_MAX_BYTES, ctx.logger, false, 'La foto es demasiado grande.');

  r.use('/me/completions/*', notFoundFloor(ctx.timing), requireAuth(ctx.jwtSecret));
  r.use('/me/completions/*', (c, next) => (isUpload(c) ? uploadLimit(c, next) : socialLimit(c, next)));
  r.use('/me/completions/*', requireLiveSession(ctx.db));
  r.use('/me/completions/*', (c, next) => (isUpload(c) ? photoBody(c, next) : next()));

  /** `collect`: el cambio puede dejar una foto sin referencia (retirar, quitar la foto). */
  const respond = async (c: Context, result: CompletionResult, familyId: string, userId: string, collect: boolean) => {
    if (result.kind === 'not_found') return socialNotFound(c);
    if (result.kind === 'group_not_visible') {
      return c.json(errorBody('group_not_visible', 'El grupo de esta tarea no es visible para tus amigos.'), 409);
    }
    if (result.changed) notifyOthers(ctx, userId, familyId);
    if (result.changed && collect) ctx.photoCollector?.trigger();
    return c.json({ taskCompletion: completionDef.toRow(result.row) }, 200);
  };

  /** Ejecuta `op` con mi completado; un id mal formado es el mismo 404. */
  const handle = async (c: Context, op: (userId: string, id: string) => Promise<CompletionResult>, collect = false) => {
    const id = c.req.param('completionId')!;
    if (!UUID.test(id)) return socialNotFound(c);
    const userId = c.get('userId') as string;
    return respond(c, await op(userId, id), c.get('familyId') as string, userId, collect);
  };

  r.openapi(publishRoute, ((c: Context) => handle(c, (u, id) => publishCompletion(ctx.db, u, id))) as never);
  r.openapi(retireRoute, ((c: Context) => handle(c, (u, id) => retireCompletion(ctx.db, u, id), true)) as never);
  r.openapi(commentRoute, ((c: Context) => {
    const { comment } = (c.req as unknown as { valid: (t: 'json') => { comment: string | null } }).valid('json');
    return handle(c, (u, id) => setCompletionComment(ctx.db, u, id, comment));
  }) as never);
  r.openapi(removePhotoRoute, ((c: Context) => handle(c, (u, id) => removeCompletionPhoto(ctx.db, u, id), true)) as never);

  r.openapi(photoUrlRoute, (async (c: Context) => {
    const id = c.req.param('completionId')!;
    if (!UUID.test(id) || !ctx.photoStorage) return socialNotFound(c);
    const key = await myCompletionPhotoKey(ctx.db, c.get('userId') as string, id);
    if (!key) return socialNotFound(c);
    const { url, expiresAt } = ctx.photoStorage.presignGet(key, PHOTO_URL_TTL_SECONDS);
    return c.json({ url, expiresAt: expiresAt.toISOString() }, 200);
  }) as never);

  r.openapi(uploadRoute, (async (c: Context) => {
    const id = c.req.param('completionId')!;
    if (!UUID.test(id)) return socialNotFound(c);
    const userId = c.get('userId') as string;
    const body = new Uint8Array(await c.req.arrayBuffer());
    const result = await uploadPhoto({ db: ctx.db, storage: ctx.photoStorage, logger: ctx.logger }, userId, id, body);
    switch (result.kind) {
      case 'ok':
        notifyOthers(ctx, userId, c.get('familyId') as string);
        // La foto anterior, si la había, quedó sin referencia.
        ctx.photoCollector?.trigger();
        return c.json({ taskCompletion: completionDef.toRow(result.row) }, 200);
      case 'not_found':
        // Subido pero sin enlazar (el completado desapareció durante el PUT): ya es basura.
        if (result.orphaned) ctx.photoCollector?.trigger();
        return socialNotFound(c);
      case 'too_large':
        return c.json(errorBody('payload_too_large', 'La foto es demasiado grande.'), 413);
      case 'invalid':
        return c.json(errorBody('invalid_photo', 'La foto no es una imagen WebP válida.'), 422);
      case 'quota':
        c.header('Retry-After', String(result.retryAfterSeconds));
        return c.json(errorBody('photo_quota', 'Has llegado al máximo de 20 fotos en 24 horas.'), 429);
      case 'unavailable':
        // Un registro upload_failed es basura en cuanto se marca.
        ctx.photoCollector?.trigger();
        return c.json(errorBody('photos_unavailable', 'Las fotos no están disponibles ahora.'), 503);
    }
  }) as never);

  return r;
}
