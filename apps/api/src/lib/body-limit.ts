import { bodyLimit } from 'hono/body-limit';
import type { MiddlewareHandler } from 'hono';
import { jsonError } from './errors.js';
import type { Logger } from './logger.js';

/** Tope global del cuerpo de una petición (todas las rutas salvo push). */
export const MAX_BODY_BYTES = 64 * 1024;
/** Tope propio de POST /sync/push: 200 cambios de peor caso real caben en menos de 1 MB. */
export const MAX_PUSH_BYTES = 2 * 1024 * 1024;

/** Ruta que tiene su propio tope (el global no se le aplica). */
const PUSH_PATH = '/api/v1/sync/push';

/**
 * Límite de tamaño del cuerpo con el 413 del contrato. Registra un aviso sin el cuerpo (solo
 * método, ruta y tope). Sirve también con cuerpos troceados sin Content-Length.
 */
export function limitBody(maxSize: number, logger: Logger, skipPush = false): MiddlewareHandler {
  const limit = bodyLimit({
    maxSize,
    onError: (c) => {
      logger.warn('payload_too_large', { method: c.req.method, path: c.req.path, maxSize });
      return jsonError(c, 413, 'payload_too_large', 'El cuerpo de la petición es demasiado grande.');
    },
  });
  return skipPush ? (c, next) => (c.req.path === PUSH_PATH ? next() : limit(c, next)) : limit;
}
