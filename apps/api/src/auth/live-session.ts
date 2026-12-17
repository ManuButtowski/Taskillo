// Sesión viva (spec 008, research R11): además del JWT, la familia de sesión del token debe seguir
// viva en `sessions` (sin revocar ni caducar). Un token de acceso vale hasta 15 minutos tras "cerrar
// sesión en todos" (deuda S2); en las rutas con datos de otras personas esa ventana no se acepta.
// Una consulta por índice (`idx_sessions_family`) por petición. Va siempre después de requireAuth.
import { and, eq, gt, isNull, sql } from 'drizzle-orm';
import type { MiddlewareHandler } from 'hono';
import type { Database } from '../db/client.js';
import { sessions } from '../db/schema.js';
import { jsonError } from '../lib/errors.js';
import type { AuthVariables } from './middleware.js';

/** La familia tiene un token vivo: sin rotar, sin revocar y sin caducar (tras rotar, el nuevo). */
export async function isFamilyAlive(db: Database['db'], userId: string, familyId: string): Promise<boolean> {
  const rows = await db
    .select({ id: sessions.id })
    .from(sessions)
    .where(
      and(
        eq(sessions.familyId, familyId),
        eq(sessions.userId, userId),
        isNull(sessions.rotatedAt),
        isNull(sessions.revokedAt),
        gt(sessions.expiresAt, sql`now()`),
      ),
    )
    .limit(1);
  return rows.length > 0;
}

/** 401 como un token caducado si la familia del token ya no está viva. */
export function requireLiveSession(db: Database['db']): MiddlewareHandler<{ Variables: AuthVariables }> {
  return async (c, next) => {
    if (!(await isFamilyAlive(db, c.get('userId'), c.get('familyId')))) {
      c.header('WWW-Authenticate', 'Bearer');
      return jsonError(c, 401, 'unauthorized', 'Sesión no válida o caducada.');
    }
    await next();
  };
}
