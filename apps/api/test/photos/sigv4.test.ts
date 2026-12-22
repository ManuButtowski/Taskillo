// Firma Signature Version 4 propia (spec 009, T004; research R4). Test-primero contra los vectores
// oficiales de la documentación de Amazon S3 ("Authenticating Requests (AWS Signature Version 4)"):
// - "Signature Calculations for the Authorization Header: Transferring Payload in a Single Chunk",
//   ejemplos "GET Object" y "PUT Object";
// - "Authenticating Requests: Using Query Parameters (AWS Signature Version 4)", ejemplo de URL
//   prefirmada.
// Credenciales, fecha, región y firmas esperadas copiadas de esos ejemplos (son públicos y de
// ejemplo: AKIAIOSFODNN7EXAMPLE). Sin red.
import { describe, expect, it } from 'vitest';
import { encodeKey, presignUrl, sha256Hex, signHeaders, type SigV4Credentials } from '../../src/photos/sigv4.js';

const AWS: SigV4Credentials = {
  accessKeyId: 'AKIAIOSFODNN7EXAMPLE',
  secretAccessKey: 'wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY',
  region: 'us-east-1',
  service: 's3',
};
const HOST = 'examplebucket.s3.amazonaws.com';
const NOW = new Date('2013-05-24T00:00:00Z');
const EMPTY_SHA256 = 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855';

describe('vectores oficiales de AWS (cabecera Authorization)', () => {
  it('GET Object con Range', () => {
    const s = signHeaders({
      method: 'GET',
      host: HOST,
      path: '/test.txt',
      headers: { Range: 'bytes=0-9' },
      payloadHash: EMPTY_SHA256,
      credentials: AWS,
      now: NOW,
    });
    expect(s.canonicalRequest).toBe(
      [
        'GET',
        '/test.txt',
        '',
        'host:examplebucket.s3.amazonaws.com',
        'range:bytes=0-9',
        `x-amz-content-sha256:${EMPTY_SHA256}`,
        'x-amz-date:20130524T000000Z',
        '',
        'host;range;x-amz-content-sha256;x-amz-date',
        EMPTY_SHA256,
      ].join('\n'),
    );
    expect(s.signature).toBe('f0e8bdb87c964420e857bd35b5d6ed310bd44f0170aba48dd91039c6036bdb41');
    expect(s.headers.authorization).toBe(
      'AWS4-HMAC-SHA256 Credential=AKIAIOSFODNN7EXAMPLE/20130524/us-east-1/s3/aws4_request,' +
        'SignedHeaders=host;range;x-amz-content-sha256;x-amz-date,' +
        'Signature=f0e8bdb87c964420e857bd35b5d6ed310bd44f0170aba48dd91039c6036bdb41',
    );
    expect(s.headers['x-amz-date']).toBe('20130524T000000Z');
    expect(s.headers['x-amz-content-sha256']).toBe(EMPTY_SHA256);
    // `host` se firma, pero no se devuelve para enviarla (fetch la pone desde la URL).
    expect(s.headers).not.toHaveProperty('host');
  });

  it('PUT Object con una clave que lleva $ y cabeceras Date y x-amz-storage-class', () => {
    const body = 'Welcome to Amazon S3.';
    const payloadHash = sha256Hex(body);
    expect(payloadHash).toBe('44ce7dd67c959e0d3524ffac1771dfbba87d2b6b4b4e99e42034a8b803f8b072');
    const s = signHeaders({
      method: 'PUT',
      host: HOST,
      path: `/${encodeKey('test$file.text')}`,
      headers: { Date: 'Fri, 24 May 2013 00:00:00 GMT', 'x-amz-storage-class': 'REDUCED_REDUNDANCY' },
      payloadHash,
      credentials: AWS,
      now: NOW,
    });
    expect(s.canonicalRequest.split('\n').slice(0, 2)).toEqual(['PUT', '/test%24file.text']);
    expect(s.canonicalRequest.split('\n').at(-2)).toBe('date;host;x-amz-content-sha256;x-amz-date;x-amz-storage-class');
    expect(s.signature).toBe('98ad721746da40c64f1a55b78f14c238d841ea1380cd77a1b5971af0ece108bd');
  });
});

describe('vector oficial de AWS (URL prefirmada)', () => {
  it('GET /test.txt válida 86400 s', () => {
    const p = presignUrl({ method: 'GET', host: HOST, path: '/test.txt', credentials: AWS, now: NOW, expiresSeconds: 86_400 });
    expect(p.canonicalRequest).toBe(
      [
        'GET',
        '/test.txt',
        'X-Amz-Algorithm=AWS4-HMAC-SHA256&X-Amz-Credential=AKIAIOSFODNN7EXAMPLE%2F20130524%2Fus-east-1%2Fs3%2Faws4_request&X-Amz-Date=20130524T000000Z&X-Amz-Expires=86400&X-Amz-SignedHeaders=host',
        'host:examplebucket.s3.amazonaws.com',
        '',
        'host',
        'UNSIGNED-PAYLOAD',
      ].join('\n'),
    );
    expect(p.stringToSign).toBe(
      [
        'AWS4-HMAC-SHA256',
        '20130524T000000Z',
        '20130524/us-east-1/s3/aws4_request',
        '3bfa292879f6447bbcda7001decf97f4a54dc650c8942174ae0a9121cf58ad04',
      ].join('\n'),
    );
    expect(p.signature).toBe('aeeed9bbccd4d02ee5c0109b86d86835f995330da4c265957d157751f604d404');
    expect(p.url).toBe(
      'https://examplebucket.s3.amazonaws.com/test.txt?X-Amz-Algorithm=AWS4-HMAC-SHA256' +
        '&X-Amz-Credential=AKIAIOSFODNN7EXAMPLE%2F20130524%2Fus-east-1%2Fs3%2Faws4_request' +
        '&X-Amz-Date=20130524T000000Z&X-Amz-Expires=86400&X-Amz-SignedHeaders=host' +
        '&X-Amz-Signature=aeeed9bbccd4d02ee5c0109b86d86835f995330da4c265957d157751f604d404',
    );
  });

  it('la caducidad va de 1 s a 7 días', () => {
    const base = { method: 'GET' as const, host: HOST, path: '/a', credentials: AWS, now: NOW };
    expect(() => presignUrl({ ...base, expiresSeconds: 0 })).toThrow(RangeError);
    expect(() => presignUrl({ ...base, expiresSeconds: 604_801 })).toThrow(RangeError);
    expect(() => presignUrl({ ...base, expiresSeconds: 1.5 })).toThrow(RangeError);
    expect(presignUrl({ ...base, expiresSeconds: 604_800 }).url).toContain('X-Amz-Expires=604800');
  });
});

describe('codificación de la clave (ruta canónica de S3: sin doble codificación)', () => {
  it('conserva / y ~, y codifica espacios y reservados en cada segmento', () => {
    expect(encodeKey('p/abc.webp')).toBe('p/abc.webp');
    expect(encodeKey('a~b/c-d_e.f')).toBe('a~b/c-d_e.f');
    expect(encodeKey('con espacio/y+más')).toBe('con%20espacio/y%2Bm%C3%A1s');
    expect(encodeKey("!'()*$&=,;:@")).toBe('%21%27%28%29%2A%24%26%3D%2C%3B%3A%40');
    expect(encodeKey('p/Ab-_9.webp')).toBe('p/Ab-_9.webp');
  });

  it('una clave con espacio y ~ firma la ruta codificada', () => {
    const s = signHeaders({
      method: 'DELETE',
      host: HOST,
      path: `/bucket/${encodeKey('dir/a b~c.webp')}`,
      headers: {},
      payloadHash: EMPTY_SHA256,
      credentials: AWS,
      now: NOW,
    });
    expect(s.canonicalRequest.split('\n')[1]).toBe('/bucket/dir/a%20b~c.webp');
  });
});

describe('cabeceras', () => {
  it('nombres en minúsculas, valores recortados y espacios internos colapsados, ordenadas', () => {
    const s = signHeaders({
      method: 'PUT',
      host: 'h.example',
      path: '/x',
      headers: { 'Content-Type': '  image/webp ', 'Cache-Control': 'private,   no-store' },
      payloadHash: EMPTY_SHA256,
      credentials: AWS,
      now: NOW,
    });
    expect(s.canonicalRequest).toContain('cache-control:private, no-store\ncontent-type:image/webp\nhost:h.example\n');
    expect(s.canonicalRequest).toContain('\ncache-control;content-type;host;x-amz-content-sha256;x-amz-date\n');
  });
});
