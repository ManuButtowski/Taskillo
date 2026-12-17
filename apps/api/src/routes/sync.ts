// POST /sync/push y GET /sync/pull (spec 002, contracts/api.md). Un solo camino de escritura y de
// lectura para todas las entidades sincronizables. El `user_id` sale siempre del token.
import { createRoute, OpenAPIHono } from '@hono/zod-openapi';
import { limitBody, MAX_PUSH_BYTES } from '../lib/body-limit.js';
import type { AppContext } from '../app.js';
import { requireAuth, type AuthVariables } from '../auth/middleware.js';
import { errorBody, jsonError, validationHook } from '../lib/errors.js';
import { LIMITS, rateLimit, type Limit } from '../lib/rate-limit.js';
import { pullChanges, ResyncRequiredError } from '../sync/pull.js';
import { isPushTimeout } from '../sync/push-gate.js';
import { pushChanges, type PushChangeInput } from '../sync/push.js';
import { PullQuery, PullResponse, PushRequest, PushResponse } from '../sync/schemas.js';
import { errorResponse, rateLimitedResponse, unauthorizedResponse } from './schemas.js';

const PUSH_RETRY_AFTER_SECONDS = 5;
const security = [{ bearerAuth: [] }];

const pushRoute = createRoute({
  method: 'post',
  path: '/sync/push',
  tags: ['Sincronización'],
  summary: 'Sube cambios locales (en orden)',
  description:
    'Aplica los cambios en orden en una transacción. Un cambio con datos inválidos de fila da `rejected` en su resultado y no tumba el lote.',
  security,
  request: { body: { content: { 'application/json': { schema: PushRequest } }, required: true } },
  responses: {
    200: {
      description: 'Un resultado por cambio, en el mismo orden',
      content: { 'application/json': { schema: PushResponse } },
    },
    401: unauthorizedResponse(),
    413: errorResponse('payload_too_large: cuerpo de más de 2 MiB'),
    422: errorResponse(
      'validation_error: sobre no válido (0 o más de 200 cambios, changeId repetido, campos que faltan o sobran, payload de otra entidad o en un delete, valor fuera de un enum)',
    ),
    429: rateLimitedResponse('Más de 60 peticiones por minuto del mismo usuario, o ya hay un push de ese usuario en curso'),
    503: errorResponse('service_unavailable: la transacción venció por lock_timeout o statement_timeout; el cliente reintenta (cabecera Retry-After)', {
      'Retry-After': { description: 'Segundos que hay que esperar', schema: { type: 'string' } },
    }),
  },
});

const pullRoute = createRoute({
  method: 'get',
  path: '/sync/pull',
  tags: ['Sincronización'],
  summary: 'Descarga los cambios posteriores a un cursor',
  security,
  request: { query: PullQuery },
  responses: {
    200: { description: 'Página de cambios', content: { 'application/json': { schema: PullResponse } } },
    401: unauthorizedResponse(),
    410: errorResponse('resync_required: el cursor ya no sirve; hay que descargar todo desde since=0'),
    422: errorResponse('validation_error: since o limit no válidos'),
    429: rateLimitedResponse('Más de 120 peticiones por minuto del mismo usuario'),
  },
});

/**
 * Avisa a los otros dispositivos sin esperar: un aviso que falla o tarda nunca cambia ni retrasa la
 * respuesta (FR-011). El log no lleva datos de la cuenta, solo la clase del error.
 */
export function notifyOthers(ctx: AppContext, userId: string, familyId: string): void {
  const failed = (err: unknown) =>
    ctx.logger.warn('push_notify_failed', { reason: err instanceof Error ? err.name : typeof err });
  try {
    ctx.syncNotifier.notify(userId, familyId).catch(failed);
  } catch (err) {
    failed(err);
  }
}

export function syncRoutes(ctx: AppContext) {
  const r = new OpenAPIHono<{ Variables: AuthVariables }>({ defaultHook: validationHook });
  const auth = requireAuth(ctx.jwtSecret);
  const perUser = (name: string, limit: Limit) =>
    rateLimit(ctx.limiter, [{ name, limit, key: (c) => c.get('userId') as string }]);

  r.use('/sync/push', auth);
  r.use('/sync/push', perUser('sync-push', LIMITS.syncPush));
  r.use('/sync/push', limitBody(MAX_PUSH_BYTES, ctx.logger));
  r.use('/sync/pull', auth);
  r.use('/sync/pull', perUser('sync-pull', LIMITS.syncPull));

  r.openapi(pushRoute, async (c) => {
    const { changes } = c.req.valid('json');
    // Un solo push en vuelo por usuario: el segundo espera fuera, no ocupa conexión del pool.
    const turn = ctx.pushGate.tryAcquire(c.get('userId'));
    if (!turn) {
      c.header('Retry-After', String(PUSH_RETRY_AFTER_SECONDS));
      return c.json(errorBody('rate_limited', 'Ya hay una sincronización en curso. Inténtalo de nuevo en unos segundos.'), 429);
    }
    try {
      const results = await pushChanges(ctx.db, c.get('userId'), changes as PushChangeInput[], ctx.pushTimeouts, {
        dailyCupCap: ctx.dailyCupCap,
      });
      // Ya confirmada la transacción: solo `applied` y `conflict` cambian datos (research R11).
      if (results.some((r) => r.status === 'applied' || r.status === 'conflict')) {
        notifyOthers(ctx, c.get('userId'), c.get('familyId'));
      }
      // Spec 009 (research R5): desmarcar un completado o borrar una tarea deja fotos sin referencia;
      // la pasada inmediata las borra sin esperar al barrido (y sin retrasar la respuesta).
      if (results.some((r, i) => r.status === 'applied' && changes[i]?.op === 'delete')) {
        ctx.photoCollector?.trigger();
      }
      return c.json({ results }, 200);
    } catch (err) {
      if (!isPushTimeout(err)) throw err;
      ctx.logger.warn('sync_push_timeout', {});
      c.header('Retry-After', String(PUSH_RETRY_AFTER_SECONDS));
      return c.json(errorBody('service_unavailable', 'La sincronización tardó demasiado. Inténtalo de nuevo en unos segundos.'), 503);
    } finally {
      turn.release();
    }
  });

  r.openapi(pullRoute, async (c) => {
    const { since, limit } = c.req.valid('query');
    try {
      const page = await pullChanges(ctx.db, { userId: c.get('userId'), familyId: c.get('familyId') }, { since, limit });
      return c.json(page, 200);
    } catch (err) {
      if (err instanceof ResyncRequiredError) {
        return c.json(errorBody('resync_required', 'El cursor ya no es válido: descarga todo desde el principio.'), 410);
      }
      throw err;
    }
  });

  return r;
}
