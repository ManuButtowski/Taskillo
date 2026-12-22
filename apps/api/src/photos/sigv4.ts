// Signature Version 4 de AWS, escrita en el proyecto (spec 009, research R4): HMAC-SHA256 encadenado con
// `node:crypto`, para las tres operaciones de R2 (PUT, DELETE y URL prefirmada de GET). Probada con los
// vectores oficiales de la documentación de S3 (test/photos/sigv4.test.ts). Sin red ni estado.
//
// Nada de lo que devuelve (firma, cabecera Authorization, URL firmada) se escribe en un log: lo vigila
// test/photos/logs.test.ts.
import { createHash, createHmac } from 'node:crypto';

export interface SigV4Credentials {
  accessKeyId: string;
  secretAccessKey: string;
  /** `auto` en R2. */
  region: string;
  service: string;
}

const ALGORITHM = 'AWS4-HMAC-SHA256';
export const UNSIGNED_PAYLOAD = 'UNSIGNED-PAYLOAD';
/** Caducidad máxima de una URL prefirmada de SigV4 (7 días). */
export const MAX_PRESIGN_SECONDS = 604_800;

export function sha256Hex(data: string | Uint8Array): string {
  return createHash('sha256').update(data).digest('hex');
}

function hmac(key: string | Buffer, data: string): Buffer {
  return createHmac('sha256', key).update(data, 'utf8').digest();
}

/** RFC 3986: todo salvo `A-Z a-z 0-9 - _ . ~` va como %XX en mayúsculas (UTF-8). */
function uriEncode(value: string): string {
  return encodeURIComponent(value).replace(/[!'()*]/g, (ch) => `%${ch.charCodeAt(0).toString(16).toUpperCase()}`);
}

/**
 * Ruta canónica de una clave de objeto de S3: cada segmento codificado una sola vez (S3 no codifica dos
 * veces) y `/` como separador.
 */
export function encodeKey(key: string): string {
  return key.split('/').map(uriEncode).join('/');
}

/** `20130524T000000Z`. */
function amzDate(now: Date): string {
  return now.toISOString().replace(/[-:]/g, '').replace(/\.\d{3}/, '');
}

function scopeOf(now: Date, c: SigV4Credentials): { date: string; dateStamp: string; scope: string } {
  const date = amzDate(now);
  const dateStamp = date.slice(0, 8);
  return { date, dateStamp, scope: `${dateStamp}/${c.region}/${c.service}/aws4_request` };
}

function signingKey(c: SigV4Credentials, dateStamp: string): Buffer {
  const kDate = hmac(`AWS4${c.secretAccessKey}`, dateStamp);
  const kRegion = hmac(kDate, c.region);
  const kService = hmac(kRegion, c.service);
  return hmac(kService, 'aws4_request');
}

function canonicalQuery(params: Array<[string, string]>): string {
  return params
    .map(([k, v]) => [uriEncode(k), uriEncode(v)] as const)
    .sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0))
    .map(([k, v]) => `${k}=${v}`)
    .join('&');
}

/** Nombres en minúsculas, valores recortados y espacios internos colapsados; ordenadas por nombre. */
function canonicalHeaders(headers: Record<string, string>): { block: string; signed: string } {
  const entries = Object.entries(headers)
    .map(([k, v]) => [k.toLowerCase(), v.trim().replace(/\s+/g, ' ')] as const)
    .sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0));
  return {
    block: entries.map(([k, v]) => `${k}:${v}\n`).join(''),
    signed: entries.map(([k]) => k).join(';'),
  };
}

interface Signed {
  canonicalRequest: string;
  stringToSign: string;
  signature: string;
}

function sign(
  c: SigV4Credentials,
  now: Date,
  method: string,
  path: string,
  query: string,
  headers: Record<string, string>,
  payloadHash: string,
): Signed & { signedHeaders: string; scope: string } {
  const { dateStamp, date, scope } = scopeOf(now, c);
  const { block, signed } = canonicalHeaders(headers);
  const canonicalRequest = [method, path, query, block, signed, payloadHash].join('\n');
  const stringToSign = [ALGORITHM, date, scope, sha256Hex(canonicalRequest)].join('\n');
  const signature = createHmac('sha256', signingKey(c, dateStamp)).update(stringToSign, 'utf8').digest('hex');
  return { canonicalRequest, stringToSign, signature, signedHeaders: signed, scope };
}

export interface SignHeadersInput {
  method: string;
  host: string;
  /** Ruta ya codificada (`/<bucket>/${encodeKey(key)}`). */
  path: string;
  /** Cabeceras que se firman y se envían (además de host, x-amz-date y x-amz-content-sha256). */
  headers: Record<string, string>;
  /** SHA-256 en hexadecimal del cuerpo. */
  payloadHash: string;
  credentials: SigV4Credentials;
  now: Date;
}

/**
 * Firma con la cabecera Authorization. Devuelve las cabeceras que hay que enviar (las dadas, en
 * minúsculas, más `x-amz-date`, `x-amz-content-sha256` y `authorization`); `host` se firma pero no se
 * devuelve: la pone `fetch` desde la URL.
 */
export function signHeaders(input: SignHeadersInput): Signed & { headers: Record<string, string> } {
  const date = amzDate(input.now);
  const toSign: Record<string, string> = {};
  for (const [k, v] of Object.entries(input.headers)) toSign[k.toLowerCase()] = v;
  toSign.host = input.host;
  toSign['x-amz-date'] = date;
  toSign['x-amz-content-sha256'] = input.payloadHash;
  const s = sign(input.credentials, input.now, input.method, input.path, '', toSign, input.payloadHash);
  const { host: _host, ...headers } = toSign;
  headers.authorization = `${ALGORITHM} Credential=${input.credentials.accessKeyId}/${s.scope},SignedHeaders=${s.signedHeaders},Signature=${s.signature}`;
  return { canonicalRequest: s.canonicalRequest, stringToSign: s.stringToSign, signature: s.signature, headers };
}

export interface PresignInput {
  method: 'GET';
  host: string;
  /** Ruta ya codificada. */
  path: string;
  credentials: SigV4Credentials;
  now: Date;
  /** De 1 a 604 800 s. */
  expiresSeconds: number;
}

/** URL prefirmada (parámetros de consulta, cuerpo sin firmar, solo `host` firmada). */
export function presignUrl(input: PresignInput): Signed & { url: string } {
  const { expiresSeconds: ttl } = input;
  if (!Number.isInteger(ttl) || ttl < 1 || ttl > MAX_PRESIGN_SECONDS) {
    throw new RangeError('la caducidad de una URL prefirmada va de 1 a 604800 s');
  }
  const { date, scope } = scopeOf(input.now, input.credentials);
  const query = canonicalQuery([
    ['X-Amz-Algorithm', ALGORITHM],
    ['X-Amz-Credential', `${input.credentials.accessKeyId}/${scope}`],
    ['X-Amz-Date', date],
    ['X-Amz-Expires', String(ttl)],
    ['X-Amz-SignedHeaders', 'host'],
  ]);
  const s = sign(input.credentials, input.now, input.method, input.path, query, { host: input.host }, UNSIGNED_PAYLOAD);
  return {
    canonicalRequest: s.canonicalRequest,
    stringToSign: s.stringToSign,
    signature: s.signature,
    url: `https://${input.host}${input.path}?${query}&X-Amz-Signature=${s.signature}`,
  };
}
