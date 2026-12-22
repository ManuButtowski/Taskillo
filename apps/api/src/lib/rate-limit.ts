// Limitador de frecuencia en memoria (ventana deslizante). Basta con una sola instancia (research.md).
import type { Context, MiddlewareHandler } from 'hono';
import { getConnInfo } from '@hono/node-server/conninfo';
import { jsonError } from './errors.js';

const MINUTE = 60_000;
const HOUR = 60 * MINUTE;
const DAY = 24 * HOUR;

export interface Limit {
  max: number;
  windowMs: number;
}

/** Política de research.md. */
export const LIMITS = {
  loginIp: { max: 10, windowMs: 15 * MINUTE },
  /** Solo cuentan los fallos de credenciales, por correo + IP (un anónimo no bloquea a la víctima). */
  loginFailures: { max: 5, windowMs: 15 * MINUTE },
  registerEmail: { max: 3, windowMs: HOUR },
  registerIp: { max: 10, windowMs: HOUR },
  registerCompleteIp: { max: 10, windowMs: 15 * MINUTE },
  forgotEmail: { max: 3, windowMs: HOUR },
  forgotIp: { max: 10, windowMs: HOUR },
  /** Solo cuentan los fallos de contraseña actual, por user_id. */
  changePasswordFailures: { max: 5, windowMs: 15 * MINUTE },
  /** Cambios de contraseña correctos, por user_id (una sesión robada no puede cambiarla sin parar). */
  changePasswordSuccesses: { max: 10, windowMs: HOUR },
  /** /auth/refresh: holgado (NAT con varios dispositivos), solo frena bucles y abuso. */
  refreshIp: { max: 60, windowMs: MINUTE },
  refreshFamily: { max: 30, windowMs: MINUTE },
  resetPasswordIp: { max: 20, windowMs: 15 * MINUTE },
  /** Por user_id (spec 002). */
  syncPush: { max: 60, windowMs: MINUTE },
  syncPull: { max: 120, windowMs: MINUTE },
  /** PUT y DELETE /me/push-token juntos, por user_id (spec 006). */
  pushToken: { max: 10, windowMs: MINUTE },
  /**
   * Spec 008 (research R10), por user_id. Búsqueda, solicitud por nombre y vista previa y aceptación
   * de invitaciones comparten socialLookup (por minuto y por hora): son las vías que revelan si un
   * nombre o un token existe. Cuentan todos los intentos, no solo los 404 (si no, el propio límite
   * delataría qué nombres existen).
   */
  socialLookup: { max: 10, windowMs: MINUTE },
  socialLookupHour: { max: 60, windowMs: HOUR },
  /** Aceptar, rechazar, eliminar, bloquear, desbloquear, privacidad de grupo, crear y revocar invitaciones. */
  socialWrite: { max: 30, windowMs: MINUTE },
  /** Lista, cuadrante, ranking, desglose, bloqueados e invitaciones. */
  socialRead: { max: 60, windowMs: MINUTE },
  /** Spec 009 (research R10), por user_id: publicar, retirar, comentario, quitar la foto y URL de mi foto. */
  completionSocial: { max: 30, windowMs: MINUTE },
  /** Spec 009: subir una foto (frena reintentos en bucle; la cuota de 20 en 24 h va en la base). */
  photoUpload: { max: 10, windowMs: MINUTE },
  /** Spec 009 (research R10): timeline, detalle de una publicación y sus comentarios. */
  timelineRead: { max: 120, windowMs: MINUTE },
  /** Spec 009: dar y quitar me gusta. */
  postLike: { max: 60, windowMs: MINUTE },
  /** Spec 009: escribir comentarios (por minuto y por día). */
  postComment: { max: 10, windowMs: MINUTE },
  postCommentDay: { max: 200, windowMs: DAY },
} as const satisfies Record<string, Limit>;

export type Clock = () => number;

export class SlidingWindowLimiter {
  private readonly hits = new Map<string, number[]>();

  constructor(private readonly now: Clock = Date.now) {}

  /** Registra un intento. `retryAfterSeconds` solo viene cuando se supera el límite. */
  hit(key: string, limit: Limit): { allowed: true } | { allowed: false; retryAfterSeconds: number } {
    const now = this.now();
    const recent = (this.hits.get(key) ?? []).filter((t) => t > now - limit.windowMs);
    if (recent.length >= limit.max) {
      this.hits.set(key, recent);
      const retryMs = recent[0]! + limit.windowMs - now;
      return { allowed: false, retryAfterSeconds: Math.max(1, Math.ceil(retryMs / 1000)) };
    }
    recent.push(now);
    this.hits.set(key, recent);
    return { allowed: true };
  }

  /** Consulta como `hit` pero sin registrar el intento (para límites que solo cuentan fallos). */
  peek(key: string, limit: Limit): { allowed: true } | { allowed: false; retryAfterSeconds: number } {
    const now = this.now();
    const recent = (this.hits.get(key) ?? []).filter((t) => t > now - limit.windowMs);
    if (recent.length < limit.max) return { allowed: true };
    const retryMs = recent[0]! + limit.windowMs - now;
    return { allowed: false, retryAfterSeconds: Math.max(1, Math.ceil(retryMs / 1000)) };
  }

  /**
   * Comprueba y registra a la vez (síncrono, sin await entre medias): peticiones simultáneas no pueden
   * superar el máximo. Si se permite, `release` devuelve esa reserva concreta (idempotente).
   */
  reserve(
    key: string,
    limit: Limit,
  ): { allowed: true; release: () => void } | { allowed: false; retryAfterSeconds: number } {
    const result = this.hit(key, limit);
    if (!result.allowed) return result;
    const list = this.hits.get(key)!;
    const entry = list[list.length - 1]!;
    let released = false;
    return {
      allowed: true,
      release: () => {
        if (released) return;
        released = true;
        const current = this.hits.get(key);
        const index = current?.indexOf(entry) ?? -1;
        if (current && index >= 0) current.splice(index, 1);
      },
    };
  }

  /** Borra claves sin intentos vivos (llamar de vez en cuando para no crecer sin límite). */
  prune(maxWindowMs: number): void {
    const cutoff = this.now() - maxWindowMs;
    for (const [key, times] of this.hits) {
      if (times.every((t) => t <= cutoff)) this.hits.delete(key);
    }
  }
}

/**
 * Clave de límite de una IP: IPv4 tal cual; IPv6 agrupada por /64 (cada abonado recibe un /64 entero y
 * rotar dentro de él no debe evadir el límite). IPv4 mapeada en IPv6 (::ffff:a.b.c.d) cuenta como IPv4.
 * Lo que no parece una IP se devuelve igual.
 */
export function normalizeIp(ip: string): string {
  const value = ip.split('%')[0]!.trim().toLowerCase();
  if (!value.includes(':')) return value;
  const mapped = /^::ffff:(\d{1,3}(?:\.\d{1,3}){3})$/.exec(value);
  if (mapped) return mapped[1]!;
  if (!/^[0-9a-f:]+$/.test(value) || (value.match(/::/g) ?? []).length > 1) return value;
  const [head = '', tail] = value.split('::');
  const headParts = head === '' ? [] : head.split(':');
  const tailParts = tail === undefined || tail === '' ? [] : tail.split(':');
  const missing = tail === undefined ? 0 : 8 - headParts.length - tailParts.length;
  const groups = [...headParts, ...Array<string>(Math.max(0, missing)).fill('0'), ...tailParts];
  if (groups.length !== 8 || groups.some((g) => g === '' || g.length > 4)) return value;
  return `${groups.slice(0, 4).map((g) => parseInt(g, 16).toString(16)).join(':')}::/64`;
}

/**
 * Correo para las claves de límite: minúsculas y sin `+etiqueta` en la parte local (los puntos no se
 * tocan). Solo sirve de clave; el correo guardado y al que se escribe no cambia.
 */
export function emailLimitKey(email: string): string {
  const value = email.trim().toLowerCase();
  const at = value.lastIndexOf('@');
  if (at <= 0) return value;
  const local = value.slice(0, at);
  const plus = local.indexOf('+');
  return `${plus > 0 ? local.slice(0, plus) : local}${value.slice(at)}`;
}

/** IP del cliente. Con `trustProxy` usa el primer valor de X-Forwarded-For (Caddy); si no, la conexión. */
export function clientIp(c: Context, trustProxy: boolean): string {
  if (trustProxy) {
    const forwarded = c.req.header('x-forwarded-for')?.split(',')[0]?.trim();
    if (forwarded) return normalizeIp(forwarded);
  }
  try {
    return normalizeIp(getConnInfo(c).remote.address ?? 'unknown');
  } catch {
    return 'unknown';
  }
}

export interface RateLimitRule {
  /** Prefijo de la clave: separa los contadores de cada ruta y tipo. */
  name: string;
  limit: Limit;
  /** Valor a limitar (IP, correo...). `null` = no aplica a esta petición. */
  key: (c: Context) => string | null | Promise<string | null>;
  /** Texto del 429 (por defecto, el genérico). */
  message?: string;
}

/** Middleware que aplica una o varias reglas; la primera que se supera devuelve 429 con Retry-After. */
export function rateLimit(limiter: SlidingWindowLimiter, rules: RateLimitRule[]): MiddlewareHandler {
  return async (c, next) => {
    for (const rule of rules) {
      const value = await rule.key(c);
      if (value === null) continue;
      const result = limiter.hit(`${rule.name}:${value}`, rule.limit);
      if (!result.allowed) {
        c.header('Retry-After', String(result.retryAfterSeconds));
        return jsonError(c, 429, 'rate_limited', rule.message ?? 'Demasiados intentos. Inténtalo de nuevo más tarde.');
      }
    }
    await next();
  };
}

/**
 * Middleware que solo cuenta las respuestas con `failureStatus`: reserva el intento antes (atómico, las
 * peticiones simultáneas no superan el máximo) y lo devuelve si la respuesta es otra. Bloquea con 429
 * cuando ya se han acumulado los fallos permitidos, aunque la petición actual fuera correcta.
 */
export function rateLimitFailures(
  limiter: SlidingWindowLimiter,
  rule: RateLimitRule & { failureStatus: number },
): MiddlewareHandler {
  return async (c, next) => {
    const value = await rule.key(c);
    if (value === null) return next();
    const reservation = limiter.reserve(`${rule.name}:${value}`, rule.limit);
    if (!reservation.allowed) {
      c.header('Retry-After', String(reservation.retryAfterSeconds));
      return jsonError(c, 429, 'rate_limited', 'Demasiados intentos. Inténtalo de nuevo más tarde.');
    }
    let failed = false;
    try {
      await next();
      failed = c.res.status === rule.failureStatus;
    } finally {
      if (!failed) reservation.release();
    }
  };
}

export type SocialLimitKind = 'lookup' | 'write' | 'read';

const SOCIAL_LIMITS: Record<SocialLimitKind, { name: string; limit: Limit }[]> = {
  lookup: [
    { name: 'socialLookup', limit: LIMITS.socialLookup },
    { name: 'socialLookupHour', limit: LIMITS.socialLookupHour },
  ],
  write: [{ name: 'socialWrite', limit: LIMITS.socialWrite }],
  read: [{ name: 'socialRead', limit: LIMITS.socialRead }],
};

/**
 * Límite de las rutas sociales por user_id (research R10). Va justo después de requireAuth y antes de
 * cualquier consulta: el 429 llega igual exista o no el destino. Las rutas del mismo tipo comparten
 * contador (la clave no lleva la ruta).
 */
export function socialRateLimit(limiter: SlidingWindowLimiter, kind: SocialLimitKind): MiddlewareHandler {
  return rateLimit(
    limiter,
    SOCIAL_LIMITS[kind].map(({ name, limit }) => ({
      name,
      limit,
      key: (c) => (c.get('userId') as string | undefined) ?? null,
    })),
  );
}

/** Correo del cuerpo JSON normalizado con `emailLimitKey` para limitar por correo; `null` si no hay. */
export async function emailFromBody(c: Context): Promise<string | null> {
  try {
    const body = (await c.req.json()) as { email?: unknown };
    return typeof body?.email === 'string' && body.email.trim() ? emailLimitKey(body.email.slice(0, 254)) : null;
  } catch {
    return null;
  }
}

/** Ventana mayor de la política: tras ella un intento ya no cuenta para ninguna regla. */
export const MAX_WINDOW_MS = Math.max(...Object.values(LIMITS).map((l) => l.windowMs));

/**
 * Programa la purga periódica del limitador (sin ella el mapa crece con cada IP/correo distinto).
 * El timer no impide cerrar el proceso (`unref`); el que llama puede pararlo con `clearInterval`.
 */
export function schedulePrune(
  limiter: SlidingWindowLimiter,
  options: { intervalMs?: number; maxWindowMs?: number } = {},
): NodeJS.Timeout {
  const timer = setInterval(
    () => limiter.prune(options.maxWindowMs ?? MAX_WINDOW_MS),
    options.intervalMs ?? 10 * MINUTE,
  );
  timer.unref();
  return timer;
}
