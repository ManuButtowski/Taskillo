// Perfil (US3): GET /me, PATCH /me y POST /me/password. Todas exigen Bearer y filtran por el user_id del token.
import { createRoute, OpenAPIHono, z } from '@hono/zod-openapi';
import { eq, sql } from 'drizzle-orm';
import type { AppContext } from '../app.js';
import { requireAuth, type AuthVariables } from '../auth/middleware.js';
import { changePassword } from '../auth/password-reset.js';
import { canonicalTimezone, publicUserColumns } from '../auth/registration.js';
import { users } from '../db/schema.js';
import { errorBody, jsonError, validationHook } from '../lib/errors.js';
import { LIMITS } from '../lib/rate-limit.js';
import { errorResponse, UserSchema, rateLimitedResponse, unauthorizedResponse } from './schemas.js';

const security = [{ bearerAuth: [] }];
const unauthorized = unauthorizedResponse();
const UserResponseSchema = z.object({ user: UserSchema }).openapi('UserResponse');

const getMeRoute = createRoute({
  method: 'get',
  path: '/me',
  tags: ['Perfil'],
  summary: 'Perfil del usuario autenticado',
  security,
  responses: {
    200: { description: 'Usuario', content: { 'application/json': { schema: UserResponseSchema } } },
    401: unauthorized,
  },
});

const patchMeRoute = createRoute({
  method: 'patch',
  path: '/me',
  tags: ['Perfil'],
  summary: 'Cambia el nombre visible, la zona horaria o los ajustes sociales',
  security,
  request: {
    body: {
      content: {
        'application/json': {
          schema: z
            .object({
              displayName: z.string().max(1000).transform((v) => v.trim()).pipe(z.string().min(1).max(100)).optional(),
              timezone: z
                .string()
                .max(1000)
                .transform((v, ctx) => {
                  const tz = canonicalTimezone(v);
                  if (!tz) ctx.addIssue({ code: 'custom', message: 'La zona horaria no es un identificador IANA válido.' });
                  return tz ?? v;
                })
                .optional(),
              // Spec 008 (research R5): independientes; compartir solo actúa con lo social encendido.
              socialEnabled: z.boolean().optional(),
              shareSchedule: z.boolean().optional(),
            })
            .refine(
              (v) =>
                v.displayName !== undefined ||
                v.timezone !== undefined ||
                v.socialEnabled !== undefined ||
                v.shareSchedule !== undefined,
              { message: 'Indica al menos displayName, timezone, socialEnabled o shareSchedule.' },
            )
            .openapi('UpdateMeRequest'),
        },
      },
    },
  },
  responses: {
    200: { description: 'Usuario actualizado', content: { 'application/json': { schema: UserResponseSchema } } },
    401: unauthorized,
    422: errorResponse(
      'validation_error: cuerpo vacío, nombre no válido (de 1 a 100 caracteres), zona que no es un identificador IANA o ajuste social que no es booleano',
    ),
  },
});

const passwordRoute = createRoute({
  method: 'post',
  path: '/me/password',
  tags: ['Perfil'],
  summary: 'Cambia la contraseña',
  description:
    'Exige la contraseña actual. Revoca las demás sesiones, conserva la actual e invalida los enlaces de recuperación pendientes.',
  security,
  request: {
    body: {
      content: {
        'application/json': {
          schema: z
            .object({ currentPassword: z.string().min(1).max(1024), newPassword: z.string().max(1024) })
            .openapi('ChangePasswordRequest'),
        },
      },
    },
  },
  responses: {
    204: { description: 'Contraseña cambiada' },
    401: unauthorized,
    403: errorResponse('invalid_credentials: la contraseña actual no coincide'),
    422: errorResponse('weak_password o validation_error'),
    429: rateLimitedResponse(
      'Demasiados intentos fallidos: con 5 fallos en curso también se rechaza un cambio con la contraseña correcta',
    ),
  },
});

export function meRoutes(ctx: AppContext) {
  const r = new OpenAPIHono<{ Variables: AuthVariables }>({ defaultHook: validationHook });
  const auth = requireAuth(ctx.jwtSecret);
  r.use('/me', auth);
  r.use('/me/password', auth);
  // Límite por usuario que solo cuenta los fallos de contraseña actual (research.md); va tras el Bearer.
  // Se reserva el intento de forma atómica ANTES de verificar (peticiones simultáneas no lo superan) y
  // se devuelve salvo que la respuesta sea 403 invalid_credentials.
  r.use('/me/password', async (c, next) => {
    const reservation = ctx.limiter.reserve(`change-password-fail:${c.get('userId')}`, LIMITS.changePasswordFailures);
    if (!reservation.allowed) {
      c.header('Retry-After', String(reservation.retryAfterSeconds));
      return jsonError(c, 429, 'rate_limited', 'Demasiados intentos. Inténtalo de nuevo más tarde.');
    }
    // Además, tope de cambios correctos por hora; también reservado antes y devuelto salvo en un 204.
    const successes = ctx.limiter.reserve(`change-password-ok:${c.get('userId')}`, LIMITS.changePasswordSuccesses);
    if (!successes.allowed) {
      reservation.release();
      c.header('Retry-After', String(successes.retryAfterSeconds));
      return jsonError(c, 429, 'rate_limited', 'Demasiados intentos. Inténtalo de nuevo más tarde.');
    }
    let failed = false;
    let changed = false;
    try {
      await next();
      failed = c.res.status === 403;
      changed = c.res.status === 204;
    } finally {
      if (!failed) reservation.release();
      if (!changed) successes.release();
    }
  });

  const columns = publicUserColumns;

  r.openapi(getMeRoute, async (c) => {
    const [user] = await ctx.db.select(columns).from(users).where(eq(users.id, c.get('userId')));
    // Cuenta borrada con un token aún vivo: tratamos el token como no válido.
    if (!user) return c.json(errorBody('unauthorized', 'Sesión no válida o caducada.'), 401);
    return c.json({ user: { ...user, photosEnabled: ctx.photoStorage !== null } }, 200);
  });

  r.openapi(patchMeRoute, async (c) => {
    const { displayName, timezone, socialEnabled, shareSchedule } = c.req.valid('json');
    const [user] = await ctx.db
      .update(users)
      .set({
        ...(displayName !== undefined ? { displayName } : {}),
        ...(timezone !== undefined ? { timezone } : {}),
        ...(socialEnabled !== undefined ? { socialEnabled } : {}),
        ...(shareSchedule !== undefined ? { shareSchedule } : {}),
        updatedAt: sql`now()`,
      })
      .where(eq(users.id, c.get('userId')))
      .returning(columns);
    if (!user) return c.json(errorBody('unauthorized', 'Sesión no válida o caducada.'), 401);
    return c.json({ user: { ...user, photosEnabled: ctx.photoStorage !== null } }, 200);
  });

  r.openapi(passwordRoute, async (c) => {
    const { currentPassword, newPassword } = c.req.valid('json');
    const result = await changePassword(ctx.db, {
      userId: c.get('userId'),
      familyId: c.get('familyId'),
      currentPassword,
      newPassword,
    });
    switch (result.kind) {
      case 'ok':
        return c.body(null, 204);
      case 'invalid_credentials':
        return c.json(errorBody('invalid_credentials', 'La contraseña actual no es correcta.'), 403);
      case 'weak_password':
        return c.json(errorBody('weak_password', result.message), 422);
    }
  });

  return r;
}
