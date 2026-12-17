// Guardia (spec 009, T004; principio IX): ningún log de una petición firmada a R2 contiene la firma
// (`X-Amz-Signature`, `Signature=`), la clave secreta, el valor de `Authorization` ni la URL firmada.
// Se fuerzan los caminos que más tientan a registrar de más: errores de red cuyo mensaje y causa llevan
// la URL y las cabeceras, respuestas de error de R2 con XML que repite la firma, y la firma de lectura.
import { describe, expect, it } from 'vitest';
import { newPhotoKey } from '../../src/photos/keys.js';
import { S3PhotoStorage } from '../../src/photos/s3-storage.js';
import { createPhotoStorage, PhotoStorageError } from '../../src/photos/storage.js';
import { captureLogger, fakeFetch, R2, type FetchCall } from './r2-fake.js';

function authorizationOf(call: FetchCall): string {
  return new Headers(call.init.headers as Record<string, string>).get('authorization') ?? '';
}

/** Lo que nunca puede aparecer en el log, sacado de las peticiones de verdad que se hicieron. */
function forbidden(calls: FetchCall[], urls: string[] = []): string[] {
  const out = [R2.R2_SECRET_ACCESS_KEY, 'X-Amz-Signature', 'Signature=', 'AWS4-HMAC-SHA256'];
  for (const c of calls) {
    const auth = authorizationOf(c);
    out.push(auth, auth.slice(auth.indexOf('Signature=') + 10));
  }
  for (const u of urls) out.push(u, new URL(u).searchParams.get('X-Amz-Signature')!);
  return out.filter((s) => s.length > 0);
}

const failures: Array<[string, (c: FetchCall) => Response]> = [
  [
    'error de red con la URL y las cabeceras en el mensaje y en la causa',
    (c) => {
      const detail = `${c.url} ${JSON.stringify(c.init.headers)} ${authorizationOf(c)}`;
      throw new TypeError(`fetch failed: ${detail}`, { cause: new Error(detail) });
    },
  ],
  [
    'R2 responde 403 SignatureDoesNotMatch repitiendo la firma',
    (c) =>
      new Response(
        `<Error><Code>SignatureDoesNotMatch</Code><StringToSign>${authorizationOf(c)}</StringToSign><SignatureProvided>${authorizationOf(c)}</SignatureProvided></Error>`,
        { status: 403, headers: { 'content-type': 'application/xml' } },
      ),
  ],
  ['R2 responde 500', () => new Response('<Error><Code>InternalError</Code></Error>', { status: 500 })],
];

describe('guardia: los logs de las peticiones firmadas no llevan secretos', () => {
  for (const [name, respond] of failures) {
    it(`${name}: put y delete fallan con PhotoStorageError y el log solo dice qué y cuál fue el estado`, async () => {
      const { logger, logs } = captureLogger();
      const f = fakeFetch(respond);
      const s = createPhotoStorage(R2, logger, { fetch: f.fn }) as S3PhotoStorage;
      const errors: unknown[] = [];
      await s.put(newPhotoKey(), new Uint8Array([1, 2, 3])).catch((e) => errors.push(e));
      await s.delete(newPhotoKey()).catch((e) => errors.push(e));
      expect(errors).toHaveLength(2);
      for (const e of errors) {
        expect(e).toBeInstanceOf(PhotoStorageError);
        // El error que sube a las rutas tampoco lleva nada firmado (acabaría en unhandled_error).
        const text = `${(e as Error).message} ${String((e as Error).stack)} ${JSON.stringify(e)}`;
        for (const bad of forbidden(f.calls)) expect(text).not.toContain(bad);
        expect((e as Error & { cause?: unknown }).cause).toBeUndefined();
      }
      expect(logs.some((l) => l.includes('photo_storage_failed'))).toBe(true);
      const all = logs.join('\n');
      for (const bad of forbidden(f.calls)) expect(all, bad).not.toContain(bad);
    });
  }

  it('las operaciones correctas y la firma de lectura no escriben la URL firmada ni la firma', async () => {
    const { logger, logs } = captureLogger();
    const f = fakeFetch();
    const s = createPhotoStorage(R2, logger, { fetch: f.fn })!;
    const key = newPhotoKey();
    await s.put(key, new Uint8Array([1]));
    const { url } = s.presignGet(key, 300);
    await s.delete(key);
    const all = logs.join('\n');
    for (const bad of forbidden(f.calls, [url])) expect(all, bad).not.toContain(bad);
  });
});
