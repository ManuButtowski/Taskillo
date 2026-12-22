// Almacenamiento de fotos en Cloudflare R2 por su API compatible con S3 (spec 009, research R4): firma
// SigV4 propia (`sigv4.ts`), región `auto` y estilo de ruta
// (`https://<cuenta>.r2.cloudflarestorage.com/<bucket>/<clave>`). Tres operaciones: PUT, DELETE y URL
// prefirmada de GET (cálculo local).
//
// Logs: solo la operación y el estado HTTP (`photo_storage_failed`). Nunca la URL, las cabeceras, la
// clave, el cuerpo de la respuesta ni el error de `fetch` (su mensaje y su causa pueden llevar la URL).
import { createHash } from 'node:crypto';
import type { Logger } from '../lib/logger.js';
import { encodeKey, presignUrl, sha256Hex, signHeaders, type SigV4Credentials } from './sigv4.js';
import { PHOTO_CACHE_CONTROL, PHOTO_CONTENT_TYPE, PhotoStorageError, type PhotoStorage, type PresignedGet } from './storage.js';

export interface S3StorageOptions {
  accountId: string;
  accessKeyId: string;
  secretAccessKey: string;
  bucket: string;
}

export interface S3StorageDeps {
  /** Los tests inyectan uno falso; nunca tocan R2 real. */
  fetch?: typeof fetch;
  now?: () => Date;
  /** Espera máxima de cada petición (por defecto 15 s). */
  timeoutMs?: number;
}

const EMPTY_SHA256 = sha256Hex('');

export class S3PhotoStorage implements PhotoStorage {
  private readonly host: string;
  private readonly credentials: SigV4Credentials;
  private readonly fetchFn: typeof fetch;
  private readonly now: () => Date;
  private readonly timeoutMs: number;

  constructor(
    private readonly options: S3StorageOptions,
    private readonly logger: Logger,
    deps: S3StorageDeps = {},
  ) {
    this.host = `${options.accountId}.r2.cloudflarestorage.com`;
    this.credentials = {
      accessKeyId: options.accessKeyId,
      secretAccessKey: options.secretAccessKey,
      region: 'auto',
      service: 's3',
    };
    this.fetchFn = deps.fetch ?? fetch;
    this.now = deps.now ?? (() => new Date());
    this.timeoutMs = deps.timeoutMs ?? 15_000;
  }

  private path(key: string): string {
    return `/${encodeKey(this.options.bucket)}/${encodeKey(key)}`;
  }

  private async send(op: 'put' | 'delete', method: string, key: string, headers: Record<string, string>, body?: Uint8Array): Promise<number> {
    const path = this.path(key);
    const signed = signHeaders({
      method,
      host: this.host,
      path,
      headers,
      payloadHash: body ? sha256Hex(body) : EMPTY_SHA256,
      credentials: this.credentials,
      now: this.now(),
    });
    let res: Response;
    try {
      res = await this.fetchFn(`https://${this.host}${path}`, {
        method,
        headers: signed.headers,
        ...(body ? { body } : {}),
        signal: AbortSignal.timeout(this.timeoutMs),
      });
    } catch {
      // El error de fetch puede llevar la URL o las cabeceras: no se registra ni se propaga.
      this.logger.warn('photo_storage_failed', { op, status: null });
      throw new PhotoStorageError(op, null);
    }
    // El cuerpo (XML de error) puede repetir la firma: se descarta sin leerlo.
    await res.body?.cancel().catch(() => undefined);
    return res.status;
  }

  async put(key: string, bytes: Uint8Array): Promise<void> {
    const status = await this.send(
      'put',
      'PUT',
      key,
      {
        'content-type': PHOTO_CONTENT_TYPE,
        'cache-control': PHOTO_CACHE_CONTROL,
        // R2 comprueba la integridad del cuerpo con él.
        'content-md5': createHash('md5').update(bytes).digest('base64'),
      },
      bytes,
    );
    if (status < 200 || status > 299) {
      this.logger.warn('photo_storage_failed', { op: 'put', status });
      throw new PhotoStorageError('put', status);
    }
  }

  async delete(key: string): Promise<void> {
    const status = await this.send('delete', 'DELETE', key, {});
    // 404: ya no estaba. Borrar es idempotente.
    if (status === 404 || (status >= 200 && status <= 299)) return;
    this.logger.warn('photo_storage_failed', { op: 'delete', status });
    throw new PhotoStorageError('delete', status);
  }

  presignGet(key: string, ttlSeconds: number): PresignedGet {
    // La caducidad cuenta desde X-Amz-Date, que va en segundos enteros.
    const now = new Date(Math.floor(this.now().getTime() / 1000) * 1000);
    const { url } = presignUrl({
      method: 'GET',
      host: this.host,
      path: this.path(key),
      credentials: this.credentials,
      now,
      expiresSeconds: ttlSeconds,
    });
    return { url, expiresAt: new Date(now.getTime() + ttlSeconds * 1000) };
  }
}
