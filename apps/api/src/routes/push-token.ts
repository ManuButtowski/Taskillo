// PUT y DELETE /me/push-token (spec 006, contracts/api.md §2-3): token FCM del dispositivo de la
// sesión actual. El token no sale en ninguna respuesta ni en los logs.
import { createRoute, OpenAPIHono, z } from '@hono/zod-openapi';
import type { Context } from 'hono';
import type { AppContext } from '../app.js';
import { requireAuth, type AuthVariables } from '../auth/middleware.js';
import { clearPushToken, setPushToken } from '../auth/sessions.js';
import { errorBody, validationHook } from '../lib/errors.js';
import { LIMITS, rateLimit } from '../lib/rate-limit.js';
import { errorResponse, rateLimitedResponse, unauthorizedResponse } from './schemas.js';

const security = [{ bearerAuth: [] }];
const noContent = { 204: { description: 'Hecho' } } as const;
const limited = rateLimitedResponse('Más de 10 peticiones por minuto del mismo usuario');

const PushTokenRequest = z
  .strictObject({ token: z.string().regex(/^[A-Za-z0-9_:-]{1,4096}$/) })
  .openapi('PushTokenRequest');

const putRoute = createRoute({
  method: 'put',
  path: '/me/push-token',
  tags: ['Sesiones'],
  summary: 'Registra el token de avisos (FCM) del dispositivo actual',
  description: 'Idempotente. Si otro dispositivo tenía ese token, se le quita.',
  security,
  request: { body: { content: { 'application/json': { schema: PushTokenRequest } }, required: true } },
  responses: {
    ...noContent,
    401: unauthorizedResponse(),
    409: errorResponse('unsupported_platform: el dispositivo de la sesión no es Android'),
    422: errorResponse('validation_error: falta token, formato no válido o campos de más'),
    429: limited,
  },
});

const deleteRoute = createRoute({
  method: 'delete',
  path: '/me/push-token',
  tags: ['Sesiones'],
  summary: 'Quita el token de avisos del dispositivo actual',
  description: 'Idempotente: 204 también si no había token o el dispositivo no es Android.',
  security,
  responses: { ...noContent, 401: unauthorizedResponse(), 429: limited },
});

/** El token de acceso vale, pero a su familia no le queda una sesión viva. */
function noSession(c: Context) {
  c.header('WWW-Authenticate', 'Bearer');
  return c.json(errorBody('unauthorized', 'Sesión no válida o caducada.'), 401);
}

export function pushTokenRoutes(ctx: AppContext) {
  const r = new OpenAPIHono<{ Variables: AuthVariables }>({ defaultHook: validationHook });
  r.use('/me/push-token', requireAuth(ctx.jwtSecret));
  // PUT y DELETE comparten la cuenta.
  r.use(
    '/me/push-token',
    rateLimit(ctx.limiter, [{ name: 'push-token', limit: LIMITS.pushToken, key: (c) => c.get('userId') as string }]),
  );

  r.openapi(putRoute, async (c) => {
    const result = await setPushToken(ctx.db, c.get('userId'), c.get('familyId'), c.req.valid('json').token);
    if (result === 'no_session') return noSession(c);
    if (result === 'unsupported_platform') {
      return c.json(errorBody('unsupported_platform', 'Este dispositivo no admite avisos.'), 409);
    }
    return c.body(null, 204);
  });

  r.openapi(deleteRoute, async (c) => {
    const result = await clearPushToken(ctx.db, c.get('userId'), c.get('familyId'));
    return result === 'no_session' ? noSession(c) : c.body(null, 204);
  });

  return r;
}
