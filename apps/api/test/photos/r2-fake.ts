// Apoyo de los tests de almacenamiento de fotos: variables R2_* de mentira (con forma válida; nunca
// las reales) y un `fetch` falso que registra las peticiones. Ningún test toca R2 real.
import { createLogger, type Logger } from '../../src/lib/logger.js';

export const R2 = {
  R2_ACCOUNT_ID: '0123456789abcdef0123456789abcdef',
  R2_ACCESS_KEY_ID: 'fedcba9876543210fedcba9876543210',
  R2_SECRET_ACCESS_KEY: 'SECRETO'.padEnd(64, 'f'),
  R2_BUCKET: 'taskillo-assets',
};

export interface FetchCall {
  url: string;
  init: RequestInit;
}

export function fakeFetch(respond: (call: FetchCall) => Response | Promise<Response> = () => new Response(null, { status: 200 })) {
  const calls: FetchCall[] = [];
  const fn = (async (input: string | URL | Request, init: RequestInit = {}) => {
    const call = { url: String(input), init };
    calls.push(call);
    return respond(call);
  }) as typeof fetch;
  return { fn, calls };
}

export function captureLogger(): { logger: Logger; logs: string[] } {
  const logs: string[] = [];
  return { logger: createLogger({ write: (l: string) => void logs.push(l) }), logs };
}
