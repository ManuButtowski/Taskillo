// Almacenamiento de fotos en memoria (spec 009, research R4): el de los tests (nunca tocan R2 real) y el
// de una API local sin R2. Firma URLs con caducidad y `serve(url)` responde como R2: 200 con la foto, 403
// si la URL caducó o no es válida (exista o no el objeto: R2 comprueba la firma antes) y 404 si el objeto
// ya no existe. Se le puede hacer fallar (`failPuts`, `failDeletes`) para probar los caminos de error.
import { createHmac, randomBytes, timingSafeEqual } from 'node:crypto';
import { MAX_PRESIGN_SECONDS, encodeKey } from './sigv4.js';
import { PHOTO_CACHE_CONTROL, PHOTO_CONTENT_TYPE, PhotoStorageError, type PhotoStorage, type PresignedGet } from './storage.js';

const ORIGIN = 'https://fotos.memoria.invalid';

export interface StoredPhoto {
  bytes: Uint8Array;
  contentType: string;
  cacheControl: string;
}

export type ServeResult = { status: 200; body: Uint8Array; contentType: string } | { status: 403 } | { status: 404 };

export class MemoryPhotoStorage implements PhotoStorage {
  private readonly objects = new Map<string, StoredPhoto>();
  private readonly secret = randomBytes(32);
  private readonly now: () => number;
  failPuts = false;
  failDeletes = false;
  readonly calls = { put: 0, delete: 0 };

  constructor(options: { now?: () => number } = {}) {
    this.now = options.now ?? Date.now;
  }

  async put(key: string, bytes: Uint8Array): Promise<void> {
    this.calls.put++;
    if (this.failPuts) throw new PhotoStorageError('put', 500);
    this.objects.set(key, { bytes: new Uint8Array(bytes), contentType: PHOTO_CONTENT_TYPE, cacheControl: PHOTO_CACHE_CONTROL });
  }

  async delete(key: string): Promise<void> {
    this.calls.delete++;
    if (this.failDeletes) throw new PhotoStorageError('delete', 500);
    this.objects.delete(key);
  }

  private sign(key: string, expires: number): string {
    return createHmac('sha256', this.secret).update(`${key}\n${expires}`).digest('hex');
  }

  presignGet(key: string, ttlSeconds: number): PresignedGet {
    if (!Number.isInteger(ttlSeconds) || ttlSeconds < 1 || ttlSeconds > MAX_PRESIGN_SECONDS) {
      throw new RangeError('la caducidad de una URL prefirmada va de 1 a 604800 s');
    }
    const expiresMs = this.now() + ttlSeconds * 1000;
    const url = `${ORIGIN}/${encodeKey(key)}?expires=${expiresMs}&sig=${this.sign(key, expiresMs)}`;
    return { url, expiresAt: new Date(expiresMs) };
  }

  /** Lo que respondería R2 a un GET de esa URL. */
  serve(url: string): ServeResult {
    let u: URL;
    try {
      u = new URL(url);
    } catch {
      return { status: 403 };
    }
    if (u.origin !== ORIGIN) return { status: 403 };
    const key = decodeURIComponent(u.pathname.slice(1));
    const expires = Number(u.searchParams.get('expires'));
    const sig = Buffer.from(u.searchParams.get('sig') ?? '', 'hex');
    const expected = Buffer.from(this.sign(key, expires), 'hex');
    if (!Number.isSafeInteger(expires) || sig.length !== expected.length || !timingSafeEqual(sig, expected)) return { status: 403 };
    if (this.now() >= expires) return { status: 403 };
    const obj = this.objects.get(key);
    if (!obj) return { status: 404 };
    return { status: 200, body: new Uint8Array(obj.bytes), contentType: obj.contentType };
  }

  has(key: string): boolean {
    return this.objects.has(key);
  }

  get(key: string): StoredPhoto | undefined {
    const o = this.objects.get(key);
    return o && { ...o, bytes: new Uint8Array(o.bytes) };
  }

  keys(): string[] {
    return [...this.objects.keys()];
  }
}
