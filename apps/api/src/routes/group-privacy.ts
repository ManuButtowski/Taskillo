// PATCH /groups/{groupId}/privacy (spec 008, contracts/api.md §2; research R5). La privacidad de un
// grupo se cambia con red y nunca por el push: con "gana el último en llegar", un dispositivo
// atrasado volvería a hacer visible un grupo ocultado desde otro (excepción al principio III,
// plan.md "Complexity Tracking"). Escribe con el cerrojo de sincronización del usuario y pasa por
// sync_touch() (nueva version y server_seq): los demás dispositivos lo reciben en el pull de
// siempre, y se les avisa como tras un push. No exige lo social encendido. Como las rutas sociales
// (T006): 404 uniforme con suelo de tiempo (socialNotFound), límite socialWrite y sesión viva (R11).
import { createRoute, OpenAPIHono, z } from '@hono/zod-openapi';
import { and, eq, isNull } from 'drizzle-orm';
import type { AppContext } from '../app.js';
import { requireLiveSession } from '../auth/live-session.js';
import { requireAuth, type AuthVariables } from '../auth/middleware.js';
import { PRIVATE_SCHEDULE_MODES, taskGroups } from '../db/schema.js';
import { validationHook } from '../lib/errors.js';
import { socialRateLimit } from '../lib/rate-limit.js';
import { notFoundFloor, socialNotFound, type SocialVariables } from '../social/not-found.js';
import { getSyncEntity } from '../sync/entities.js';
import { lockUserSync } from '../sync/lock.js';
import { TaskGroupRow } from '../sync/schemas.js';
import { errorResponse, rateLimitedResponse, unauthorizedResponse } from './schemas.js';
import { notifyOthers } from './sync.js';

const security = [{ bearerAuth: [] }];
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

const GroupPrivacyRequest = z
  .object({
    isVisibleToFriends: z.boolean().optional(),
    privateScheduleMode: z.enum(PRIVATE_SCHEDULE_MODES).optional(),
  })
  .refine((v) => v.isVisibleToFriends !== undefined || v.privateScheduleMode !== undefined, {
    message: 'Indica al menos isVisibleToFriends o privateScheduleMode.',
  })
  .openapi('GroupPrivacyRequest');

const GroupPrivacyResponse = z.object({ taskGroup: TaskGroupRow }).openapi('GroupPrivacyResponse');

const privacyRoute = createRoute({
  method: 'patch',
  path: '/groups/{groupId}/privacy',
  tags: ['Grupos'],
  summary: 'Cambia qué ven los amigos de un grupo',
  description:
    'Aplica el cambio con el cerrojo de sincronización del usuario (nueva version y server_seq) y avisa a los demás dispositivos. Sin cambios, devuelve la fila tal cual. El push nunca cambia estos campos.',
  security,
  request: {
    params: z.object({ groupId: z.string().openapi({ format: 'uuid' }) }),
    body: { content: { 'application/json': { schema: GroupPrivacyRequest } }, required: true },
  },
  responses: {
    200: { description: 'Grupo con su privacidad', content: { 'application/json': { schema: GroupPrivacyResponse } } },
    401: unauthorizedResponse(),
    404: errorResponse('not_found: el grupo no existe, está borrado o es de otra cuenta (siempre el mismo cuerpo)'),
    422: errorResponse('validation_error: cuerpo vacío, modo que no es BUSY ni HIDDEN o valor que no es booleano'),
    429: rateLimitedResponse('rate_limited: más de 30 cambios sociales por minuto (socialWrite)'),
  },
});

export function groupPrivacyRoutes(ctx: AppContext) {
  const r = new OpenAPIHono<{ Variables: AuthVariables & SocialVariables }>({ defaultHook: validationHook });
  const groupDef = getSyncEntity('taskGroup')!;
  r.use('/groups/*', notFoundFloor(ctx.timing), requireAuth(ctx.jwtSecret));
  r.use('/groups/*', socialRateLimit(ctx.limiter, 'write'), requireLiveSession(ctx.db));

  r.openapi(privacyRoute, async (c) => {
    const userId = c.get('userId');
    const { groupId } = c.req.valid('param');
    const { isVisibleToFriends, privateScheduleMode } = c.req.valid('json');
    // El mismo cuerpo para "no existe", "borrado", "de otra cuenta" e id mal formado (R2).
    const notFound = () => socialNotFound(c);
    if (!UUID.test(groupId)) return notFound();

    const result = await ctx.db.transaction(async (tx) => {
      await lockUserSync(tx, userId);
      const where = and(eq(taskGroups.id, groupId), eq(taskGroups.userId, userId), isNull(taskGroups.deletedAt));
      const [current] = await tx.select().from(taskGroups).where(where);
      if (!current) return null;
      const set: { isVisibleToFriends?: boolean; privateScheduleMode?: (typeof PRIVATE_SCHEDULE_MODES)[number] } = {};
      if (isVisibleToFriends !== undefined && isVisibleToFriends !== current.isVisibleToFriends) {
        set.isVisibleToFriends = isVisibleToFriends;
      }
      if (privateScheduleMode !== undefined && privateScheduleMode !== current.privateScheduleMode) {
        set.privateScheduleMode = privateScheduleMode;
      }
      if (Object.keys(set).length === 0) return { row: current, changed: false };
      const [row] = await tx.update(taskGroups).set(set).where(where).returning();
      return { row: row!, changed: true };
    });

    if (!result) return notFound();
    if (result.changed) notifyOthers(ctx, userId, c.get('familyId'));
    return c.json({ taskGroup: groupDef.toRow(result.row) }, 200);
  });

  return r;
}
