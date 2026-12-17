// Esquemas compartidos de la API (contracts/api.md, "Esquemas"). Fuente del OpenAPI.
import { z } from '@hono/zod-openapi';
import { DEVICE_PLATFORMS } from '../db/schema.js';

export const ErrorSchema = z
  .object({ error: z.object({ code: z.string(), message: z.string() }) })
  .openapi('Error');

export const UserSchema = z
  .object({
    id: z.string().uuid(),
    email: z.string(),
    username: z.string(),
    displayName: z.string(),
    timezone: z.string(),
    // Spec 008 (research R5): solo los ve el propio usuario.
    socialEnabled: z.boolean().openapi({ description: 'Lo social encendido: los amigos pueden encontrarte y verte. Por defecto false.' }),
    shareSchedule: z.boolean().openapi({ description: 'Compartir el cuadrante con los amigos. Solo actúa con socialEnabled. Por defecto false.' }),
    // Spec 009 (research R4): del servidor, no del usuario; PATCH /me no lo cambia.
    photosEnabled: z.boolean().openapi({ description: 'El servidor tiene almacenamiento de fotos configurado. Sin él, la app esconde el botón de foto. Solo lectura.' }),
  })
  .openapi('User');

export const TokensSchema = z
  .object({
    accessToken: z.string(),
    refreshToken: z.string(),
    expiresIn: z.number().int().openapi({ example: 900 }),
  })
  .openapi('Tokens');

export const DeviceSchema = z
  .object({
    id: z.string().uuid(),
    platform: z.enum(DEVICE_PLATFORMS),
    name: z.string().trim().min(1).max(100).optional(),
  })
  .openapi('Device');

export const AuthResponseSchema = z.object({ user: UserSchema, tokens: TokensSchema }).openapi('AuthResponse');

export const RefreshResponseSchema = z.object({ tokens: TokensSchema }).openapi('RefreshResponse');

/** Correo recortado y en minúsculas (data-model.md, "Reglas de validación"). */
export const EmailSchema = z.string().trim().toLowerCase().max(254).email();

/** Respuestas de error comunes, para no repetirlas en cada ruta. */
export const errorResponse = (description: string, headers?: Record<string, { description: string; schema: { type: 'string' } }>) => ({
  description,
  content: { 'application/json': { schema: ErrorSchema } },
  ...(headers ? { headers } : {}),
});

/** 429 rate_limited: lleva siempre Retry-After (segundos). */
export const rateLimitedResponse = (description = 'Demasiados intentos') =>
  errorResponse(`${description} (cabecera Retry-After)`, {
    'Retry-After': { description: 'Segundos que hay que esperar', schema: { type: 'string' } },
  });

/** 401 unauthorized de las rutas Bearer: lleva WWW-Authenticate. */
export const unauthorizedResponse = () =>
  errorResponse('Token de acceso ausente o no válido', {
    'WWW-Authenticate': { description: 'Siempre "Bearer"', schema: { type: 'string' } },
  });
