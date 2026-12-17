// Respuestas de las rutas sociales (spec 008, research R2 y R3; contracts/api.md §0).
// - `socialNotFound`: el ÚNICO 404 de las rutas sobre otro usuario o recurso ajeno. Mismo estado,
//   cabeceras y bytes para "no existe" y "sin permiso", y nunca antes del suelo de tiempo
//   (`notFoundFloor`, el mismo mecanismo que el registro). Ninguna ruta escribe su propio 404.
// - `respondStrict`: toda respuesta 200 con datos de otra persona se valida con su esquema
//   `.strict()` antes de enviarse; un campo de más es un 500 (fallo cerrado), nunca una fuga.
import type { Context, MiddlewareHandler, TypedResponse } from 'hono';
import type { z } from 'zod';
import { errorBody } from '../lib/errors.js';
import type { Logger } from '../lib/logger.js';
import { startMinDuration, type Timing } from '../lib/min-duration.js';

/** Cuerpo constante del 404 uniforme (contracts/api.md §0). */
export const NOT_FOUND_BODY = '{"error":{"code":"not_found","message":"No encontrado."}}';

/** Tipo del 404 para las rutas OpenAPI (el cuerpo es el de `errorResponse`). */
export type NotFoundResponse = Response &
  TypedResponse<{ error: { code: string; message: string } }, 404, 'json'>;

export type SocialVariables = { notFoundFloor: () => Promise<void> };

/** Anota el inicio de la petición; va el primero de la cadena (antes de la autenticación). */
export function notFoundFloor(timing: Timing): MiddlewareHandler<{ Variables: SocialVariables }> {
  return async (c, next) => {
    c.set('notFoundFloor', startMinDuration(timing));
    await next();
  };
}

/**
 * 404 uniforme. Sin el middleware del suelo lanza (500): mejor un error que un 404 que salga antes
 * por un camino y después por otro.
 */
export async function socialNotFound(c: Context): Promise<NotFoundResponse> {
  const floor = c.get('notFoundFloor') as (() => Promise<void>) | undefined;
  if (typeof floor !== 'function') throw new Error('socialNotFound sin notFoundFloor en la cadena');
  await floor();
  return c.body(NOT_FOUND_BODY, 404, { 'content-type': 'application/json' }) as unknown as NotFoundResponse;
}

/**
 * Valida `body` con `schema` (estricto en todos los niveles) y lo envía. Si no cumple, 500 sin datos;
 * el log lleva solo el código y la ruta de cada fallo, nunca valores ni mensajes (un mensaje de Zod
 * puede citar el valor recibido).
 */
export function respondStrict<S extends z.ZodType>(
  c: Context,
  logger: Logger,
  schema: S,
  body: unknown,
  status: 200 | 201 = 200,
): Response {
  const parsed = schema.safeParse(body);
  if (!parsed.success) {
    logger.error('strict_response_violation', {
      route: c.req.routePath,
      issues: parsed.error.issues.map((i) => ({ code: i.code, path: i.path.map(String).join('.') })),
    });
    return c.json(errorBody('internal_error', 'Error interno del servidor.'), 500);
  }
  return c.json(parsed.data as object, status);
}
