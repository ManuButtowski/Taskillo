// Gamificación (spec 007, contracts/api.md §2-3, research R4): GET /me/gamification y
// PUT /me/gamification/streak-goal. Exigen Bearer y filtran por el user_id del token (principio II):
// nunca sale nada de otra cuenta.
//
// La meta diaria de racha es un historial: cada cambio rige desde MAÑANA en la zona del perfil
// (reloj del servidor) y los días ya empezados no se reevalúan. Varios cambios el mismo día dejan
// solo el último. Cambiarla exige conexión (no es una entidad sincronizable).
import { createRoute, OpenAPIHono, z } from '@hono/zod-openapi';
import { sql } from 'drizzle-orm';
import type { AppContext } from '../app.js';
import { requireAuth, type AuthVariables } from '../auth/middleware.js';
import { errorBody, validationHook } from '../lib/errors.js';
import { errorResponse, unauthorizedResponse } from './schemas.js';

const security = [{ bearerAuth: [] }];
/** Máximo que admite la base (`streak_goals_goal_chk`); la API exige además `goal <= dailyCupCap`. */
const MAX_GOAL = 1000;

export const StreakGoalPeriod = z
  .object({
    effectiveFrom: z.string().openapi({ pattern: '^\\d{4}-\\d{2}-\\d{2}$', example: '2026-12-16' }),
    goal: z.number().int().min(1).max(MAX_GOAL).openapi({ example: 3 }),
  })
  .openapi('StreakGoalPeriod', {
    description: 'Meta diaria desde `effectiveFrom` (día en la zona del perfil) hasta el siguiente cambio.',
  });

export const Gamification = z
  .object({
    dailyCupCap: z.number().int().min(1).max(MAX_GOAL).openapi({ example: 20, description: 'Copas máximas por día.' }),
    streakGoals: z.array(StreakGoalPeriod).openapi({
      description:
        'Historial de la meta diaria, en orden ascendente de `effectiveFrom`. La meta de un día es la del periodo con mayor `effectiveFrom` <= ese día; vacío o antes del primero, 1.',
    }),
  })
  .openapi('Gamification');

export const UpdateStreakGoalRequest = z
  .strictObject({
    goal: z.number().int().min(1).max(MAX_GOAL).openapi({ description: 'Entre 1 y `dailyCupCap`.', example: 3 }),
  })
  .openapi('UpdateStreakGoalRequest');

const getRoute = createRoute({
  method: 'get',
  path: '/me/gamification',
  tags: ['Gamificación'],
  summary: 'Tope diario de copas e historial de la meta de racha',
  security,
  responses: {
    200: { description: 'Ajustes de gamificación', content: { 'application/json': { schema: Gamification } } },
    401: unauthorizedResponse(),
  },
});

const putRoute = createRoute({
  method: 'put',
  path: '/me/gamification/streak-goal',
  tags: ['Gamificación'],
  summary: 'Cambia la meta diaria de racha desde mañana',
  description:
    'Guarda la meta con `effectiveFrom` = mañana en la zona del perfil (reloj del servidor). Varios cambios el mismo día dejan solo el último. No cambia la meta de hoy ni de días pasados.',
  security,
  request: { body: { content: { 'application/json': { schema: UpdateStreakGoalRequest } }, required: true } },
  responses: {
    200: {
      description: 'Ajustes tras el cambio (historial completo)',
      content: { 'application/json': { schema: Gamification } },
    },
    401: unauthorizedResponse(),
    422: errorResponse('validation_error: goal no es un entero entre 1 y dailyCupCap, o hay campos de más'),
  },
});

const unauthorized = () => errorBody('unauthorized', 'Sesión no válida o caducada.');

export function gamificationRoutes(ctx: AppContext) {
  const r = new OpenAPIHono<{ Variables: AuthVariables }>({ defaultHook: validationHook });
  const auth = requireAuth(ctx.jwtSecret);
  r.use('/me/gamification', auth);
  r.use('/me/gamification/*', auth);

  /** Ajustes del usuario, o `null` si la cuenta ya no existe (token aún vivo de una cuenta borrada). */
  async function settings(userId: string): Promise<z.infer<typeof Gamification> | null> {
    const rows = (await ctx.db.execute(sql`
      SELECT to_char(g.effective_from, 'YYYY-MM-DD') AS effective_from, g.goal
      FROM users u LEFT JOIN streak_goals g ON g.user_id = u.id
      WHERE u.id = ${userId}
      ORDER BY g.effective_from`)) as unknown as { effective_from: string | null; goal: number | null }[];
    if (rows.length === 0) return null;
    return {
      dailyCupCap: ctx.dailyCupCap,
      streakGoals: rows
        .filter((row) => row.effective_from !== null)
        .map((row) => ({ effectiveFrom: row.effective_from!, goal: Number(row.goal) })),
    };
  }

  r.openapi(getRoute, async (c) => {
    const body = await settings(c.get('userId'));
    if (!body) return c.json(unauthorized(), 401);
    return c.json(body, 200);
  });

  r.openapi(putRoute, async (c) => {
    const { goal } = c.req.valid('json');
    if (goal > ctx.dailyCupCap) {
      return c.json(errorBody('validation_error', 'Datos no válidos: goal.'), 422);
    }
    const userId = c.get('userId');
    await ctx.db.execute(sql`
      INSERT INTO streak_goals (user_id, effective_from, goal)
      SELECT u.id, (now() AT TIME ZONE u.timezone)::date + 1, ${goal}
      FROM users u WHERE u.id = ${userId}
      ON CONFLICT (user_id, effective_from) DO UPDATE SET goal = EXCLUDED.goal`);
    const body = await settings(userId);
    if (!body) return c.json(unauthorized(), 401);
    return c.json(body, 200);
  });

  return r;
}
