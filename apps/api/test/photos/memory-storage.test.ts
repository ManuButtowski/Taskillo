// Almacenamiento de fotos en memoria (spec 009, T004; research R4): la implementación de los tests.
// Guarda los objetos, firma URLs con caducidad y sirve como R2: 200 con la foto, 403 si la URL caducó o
// está manipulada (exista o no el objeto: R2 comprueba la firma antes) y 404 si el objeto ya no existe.
// También la clave de una foto (`keys.ts`).
import { describe, expect, it } from 'vitest';
import { isPhotoKey, newPhotoKey } from '../../src/photos/keys.js';
import { MemoryPhotoStorage } from '../../src/photos/memory-storage.js';
import { PHOTO_CACHE_CONTROL, PHOTO_CONTENT_TYPE, PHOTO_URL_TTL_SECONDS, PhotoStorageError } from '../../src/photos/storage.js';

const BYTES = new Uint8Array([0x52, 0x49, 0x46, 0x46, 1, 2, 3]);

function clock(start = Date.UTC(2026, 11, 17, 10, 0, 0)) {
  let now = start;
  return { now: () => now, advance: (ms: number) => void (now += ms) };
}

describe('claves de foto', () => {
  it('p/<22 caracteres base64url de 16 bytes aleatorios>.webp, distintas cada vez', () => {
    const keys = new Set(Array.from({ length: 500 }, () => newPhotoKey()));
    expect(keys.size).toBe(500);
    for (const k of keys) {
      expect(k).toMatch(/^p\/[A-Za-z0-9_-]{22}\.webp$/);
      expect(isPhotoKey(k)).toBe(true);
    }
  });

  it('isPhotoKey rechaza lo que no tiene la forma exacta', () => {
    for (const k of ['', 'p/abc.webp', 'p/' + 'a'.repeat(23) + '.webp', 'x/' + 'a'.repeat(22) + '.webp', 'p/' + 'a'.repeat(21) + '+.webp', 'p/../' + 'a'.repeat(18) + '.webp']) {
      expect(isPhotoKey(k), k).toBe(false);
    }
  });
});

describe('MemoryPhotoStorage', () => {
  it('guarda una copia de los bytes con image/webp y private, no-store', async () => {
    const s = new MemoryPhotoStorage();
    const key = newPhotoKey();
    const bytes = new Uint8Array(BYTES);
    await s.put(key, bytes);
    bytes[0] = 0; // el llamante cambia su búfer después: lo guardado no cambia
    expect(s.has(key)).toBe(true);
    expect(s.get(key)).toEqual({ bytes: BYTES, contentType: PHOTO_CONTENT_TYPE, cacheControl: PHOTO_CACHE_CONTROL });
    expect(s.keys()).toEqual([key]);
  });

  it('firma una URL con caducidad que sirve la foto (200) hasta que caduca (403)', async () => {
    const c = clock();
    const s = new MemoryPhotoStorage({ now: c.now });
    const key = newPhotoKey();
    await s.put(key, BYTES);
    const { url, expiresAt } = s.presignGet(key, PHOTO_URL_TTL_SECONDS);
    expect(PHOTO_URL_TTL_SECONDS).toBe(300);
    expect(expiresAt.getTime()).toBe(c.now() + 300_000);
    expect(url.startsWith('https://')).toBe(true);
    expect(s.serve(url)).toEqual({ status: 200, body: BYTES, contentType: PHOTO_CONTENT_TYPE });
    c.advance(299_999);
    expect(s.serve(url).status).toBe(200);
    c.advance(1);
    expect(s.serve(url)).toEqual({ status: 403 });
  });

  it('borrada → 404 con la URL vigente; caducada → 403 exista o no', async () => {
    const c = clock();
    const s = new MemoryPhotoStorage({ now: c.now });
    const key = newPhotoKey();
    await s.put(key, BYTES);
    const { url } = s.presignGet(key, 300);
    await s.delete(key);
    expect(s.has(key)).toBe(false);
    expect(s.serve(url)).toEqual({ status: 404 });
    c.advance(300_000);
    expect(s.serve(url)).toEqual({ status: 403 });
  });

  it('una URL manipulada (otra clave, otra caducidad, otra firma) da 403', async () => {
    const s = new MemoryPhotoStorage();
    const a = newPhotoKey();
    const b = newPhotoKey();
    await s.put(a, BYTES);
    await s.put(b, BYTES);
    const { url } = s.presignGet(a, 300);
    const u = new URL(url);
    const otherKey = url.replace(a.slice(2), b.slice(2));
    const later = new URL(url);
    later.searchParams.set('expires', String(Number(u.searchParams.get('expires')) + 3600));
    const badSig = new URL(url);
    badSig.searchParams.set('sig', '0'.repeat(64));
    for (const bad of [otherKey, later.toString(), badSig.toString(), 'https://otro.invalid/x', 'no es una url']) {
      expect(s.serve(bad).status, bad).toBe(403);
    }
    // Otra instancia (otro secreto) no acepta las URLs de esta.
    const other = new MemoryPhotoStorage();
    await other.put(a, BYTES);
    expect(other.serve(url).status).toBe(403);
  });

  it('borrar es idempotente', async () => {
    const s = new MemoryPhotoStorage();
    const key = newPhotoKey();
    await s.delete(key);
    await s.put(key, BYTES);
    await s.delete(key);
    await s.delete(key);
    expect(s.keys()).toEqual([]);
    expect(s.calls).toEqual({ put: 1, delete: 3 });
  });

  it('se le puede hacer fallar al subir o al borrar (PhotoStorageError) sin cambiar nada', async () => {
    const s = new MemoryPhotoStorage();
    const key = newPhotoKey();
    s.failPuts = true;
    await expect(s.put(key, BYTES)).rejects.toBeInstanceOf(PhotoStorageError);
    expect(s.has(key)).toBe(false);
    s.failPuts = false;
    await s.put(key, BYTES);
    s.failDeletes = true;
    await expect(s.delete(key)).rejects.toBeInstanceOf(PhotoStorageError);
    expect(s.has(key)).toBe(true);
  });

  it('la caducidad va de 1 s a 7 días', () => {
    const s = new MemoryPhotoStorage();
    expect(() => s.presignGet(newPhotoKey(), 0)).toThrow(RangeError);
    expect(() => s.presignGet(newPhotoKey(), 604_801)).toThrow(RangeError);
  });
});
