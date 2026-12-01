/** Códigos de Node y de postgres.js que indican que no hay conexión con la base. */
const CONNECTION_CODES = new Set([
  'CONNECTION_ENDED',
  'CONNECTION_CLOSED',
  'CONNECTION_DESTROYED',
  'CONNECT_TIMEOUT',
  'ECONNREFUSED',
  'ECONNRESET',
  'ETIMEDOUT',
  'ENOTFOUND',
  'EAI_AGAIN',
  'EPIPE',
]);

/**
 * `true` si el error (o su causa, p. ej. dentro de un DrizzleQueryError) es que PostgreSQL no está
 * disponible: sin conexión, cerrada, o clases 08 (conexión), 53 (recursos) y 57P (apagado).
 */
export function isDbUnavailable(err: unknown): boolean {
  let current: unknown = err;
  for (let depth = 0; depth < 5 && current && typeof current === 'object'; depth++) {
    const code = (current as { code?: unknown }).code;
    if (typeof code === 'string') {
      if (CONNECTION_CODES.has(code)) return true;
      if (/^(08|53|57P)/.test(code)) return true;
    }
    if (current instanceof AggregateError && current.errors.some(isDbUnavailable)) return true;
    current = (current as { cause?: unknown }).cause;
  }
  return false;
}

/** Se lanza desde una ruta cuando la base no está disponible; `onError` la convierte en 503. */
export class ServiceUnavailableError extends Error {
  constructor() {
    super('service_unavailable');
    this.name = 'ServiceUnavailableError';
  }
}
