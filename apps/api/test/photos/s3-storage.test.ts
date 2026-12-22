// Almacenamiento S3 (R2) y fábrica (spec 009, T004; research R4). Sin red: `fetch` falso que registra
// las peticiones. Comprueba la forma exacta de cada petición (estilo de ruta, región `auto`, cabeceras
// del PUT y su firma), que firmar la URL de lectura no llama a nadie y que un fallo es PhotoStorageError.
import { createHash } from 'node:crypto';
import { describe, expect, it } from 'vitest';
import { newPhotoKey } from '../../src/photos/keys.js';
import { S3PhotoStorage } from '../../src/photos/s3-storage.js';
import { sha256Hex, signHeaders } from '../../src/photos/sigv4.js';
import { createPhotoStorage, PhotoStorageError } from '../../src/photos/storage.js';
import { captureLogger, fakeFetch, R2 } from './r2-fake.js';

const HOST = `${R2.R2_ACCOUNT_ID}.r2.cloudflarestorage.com`;
const NOW = new Date('2026-12-17T10:11:12.345Z');

function storage(f = fakeFetch()) {
  const { logger, logs } = captureLogger();
  const s = new S3PhotoStorage(
    { accountId: R2.R2_ACCOUNT_ID, accessKeyId: R2.R2_ACCESS_KEY_ID, secretAccessKey: R2.R2_SECRET_ACCESS_KEY, bucket: R2.R2_BUCKET },
    logger,
    { fetch: f.fn, now: () => NOW },
  );
  return { s, calls: f.calls, logs };
}

const headersOf = (init: RequestInit) => new Headers(init.headers as Record<string, string>);

describe('S3PhotoStorage.put', () => {
  it('PUT con estilo de ruta, image/webp, private, no-store, Content-MD5 y firma de la región auto', async () => {
    const { s, calls } = storage();
    const key = newPhotoKey();
    const bytes = new Uint8Array([1, 2, 3, 4, 5]);
    await s.put(key, bytes);
    expect(calls).toHaveLength(1);
    const { url, init } = calls[0]!;
    expect(url).toBe(`https://${HOST}/${R2.R2_BUCKET}/${key}`);
    expect(init.method).toBe('PUT');
    expect(new Uint8Array(init.body as Uint8Array)).toEqual(bytes);
    expect(init.signal).toBeInstanceOf(AbortSignal);
    const h = headersOf(init);
    const md5 = createHash('md5').update(bytes).digest('base64');
    expect(h.get('content-type')).toBe('image/webp');
    expect(h.get('cache-control')).toBe('private, no-store');
    expect(h.get('content-md5')).toBe(md5);
    expect(h.get('x-amz-content-sha256')).toBe(sha256Hex(bytes));
    expect(h.get('x-amz-date')).toBe('20261217T101112Z');
    expect(h.has('host')).toBe(false);
    // La firma es la de signHeaders con esas mismas cabeceras (y Content-MD5, tipo y caché firmadas).
    const expected = signHeaders({
      method: 'PUT',
      host: HOST,
      path: `/${R2.R2_BUCKET}/${key}`,
      headers: { 'content-type': 'image/webp', 'cache-control': 'private, no-store', 'content-md5': md5 },
      payloadHash: sha256Hex(bytes),
      credentials: { accessKeyId: R2.R2_ACCESS_KEY_ID, secretAccessKey: R2.R2_SECRET_ACCESS_KEY, region: 'auto', service: 's3' },
      now: NOW,
    });
    expect(h.get('authorization')).toBe(expected.headers.authorization);
    expect(h.get('authorization')).toContain(`Credential=${R2.R2_ACCESS_KEY_ID}/20261217/auto/s3/aws4_request`);
    expect(h.get('authorization')).toContain('SignedHeaders=cache-control;content-md5;content-type;host;x-amz-content-sha256;x-amz-date');
  });

  it('una respuesta que no es 2xx o un fallo de red → PhotoStorageError', async () => {
    for (const respond of [
      () => new Response('<Error/>', { status: 500 }),
      () => new Response('<Error/>', { status: 403 }),
      () => {
        throw new TypeError('fetch failed');
      },
    ]) {
      const { s } = storage(fakeFetch(respond));
      await expect(s.put(newPhotoKey(), new Uint8Array([1]))).rejects.toBeInstanceOf(PhotoStorageError);
    }
  });
});

describe('S3PhotoStorage.delete', () => {
  it('DELETE firmado; 204 y 404 cuentan como borrado (idempotente)', async () => {
    for (const status of [200, 204, 404]) {
      const { s, calls } = storage(fakeFetch(() => new Response(null, { status })));
      const key = newPhotoKey();
      await s.delete(key);
      expect(calls[0]!.url).toBe(`https://${HOST}/${R2.R2_BUCKET}/${key}`);
      expect(calls[0]!.init.method).toBe('DELETE');
      const h = headersOf(calls[0]!.init);
      expect(h.get('authorization')).toMatch(/^AWS4-HMAC-SHA256 Credential=/);
      expect(h.get('x-amz-content-sha256')).toBe(sha256Hex(''));
    }
  });

  it('un error de R2 al borrar → PhotoStorageError (la recolección lo reintenta)', async () => {
    const { s } = storage(fakeFetch(() => new Response(null, { status: 503 })));
    await expect(s.delete(newPhotoKey())).rejects.toBeInstanceOf(PhotoStorageError);
  });
});

describe('S3PhotoStorage.presignGet', () => {
  it('URL de GET con estilo de ruta, región auto y la caducidad pedida, sin llamar a la red', () => {
    const { s, calls } = storage();
    const key = newPhotoKey();
    const { url, expiresAt } = s.presignGet(key, 300);
    expect(calls).toHaveLength(0);
    const u = new URL(url);
    expect(u.origin + u.pathname).toBe(`https://${HOST}/${R2.R2_BUCKET}/${key}`);
    expect(u.searchParams.get('X-Amz-Expires')).toBe('300');
    expect(u.searchParams.get('X-Amz-Credential')).toBe(`${R2.R2_ACCESS_KEY_ID}/20261217/auto/s3/aws4_request`);
    expect(u.searchParams.get('X-Amz-SignedHeaders')).toBe('host');
    expect(u.searchParams.get('X-Amz-Signature')).toMatch(/^[0-9a-f]{64}$/);
    expect(url).not.toContain(R2.R2_SECRET_ACCESS_KEY);
    // La caducidad cuenta desde X-Amz-Date (segundo entero), como la cuenta R2.
    expect(expiresAt.toISOString()).toBe('2026-12-17T10:16:12.000Z');
  });
});

describe('createPhotoStorage', () => {
  it('sin R2_*: null y registra photos_disabled una vez', () => {
    const { logger, logs } = captureLogger();
    expect(createPhotoStorage({}, logger)).toBeNull();
    expect(logs.filter((l) => l.includes('photos_disabled'))).toHaveLength(1);
  });

  it('con las cuatro: almacenamiento S3 y ningún valor en el log', () => {
    const { logger, logs } = captureLogger();
    const s = createPhotoStorage(R2, logger);
    expect(s).toBeInstanceOf(S3PhotoStorage);
    const all = logs.join('\n');
    for (const v of Object.values(R2).filter((v) => v !== R2.R2_BUCKET)) expect(all).not.toContain(v);
  });
});
