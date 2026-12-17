// Validación estructural y saneado de una foto WebP (spec 009, research R3; SC-006). Puro y sin
// dependencias: no decodifica la imagen, recorre el contenedor RIFF byte a byte sin fiarse de la
// cabecera Content-Type ni de la extensión.
//
// Válida:
// - `RIFF` + tamaño (= tamaño del fichero − 8) + `WEBP`, como mucho PHOTO_MAX_BYTES;
// - trozos bien formados (tamaño dentro del fichero, relleno par) hasta el final exacto;
// - formato simple (`VP8 ` o `VP8L` como primer trozo) o extendido (`VP8X` primero) sin animación
//   (`ANIM`/`ANMF` o la marca de animación → inválida);
// - exactamente un flujo de imagen; `ALPH` como mucho uno, antes de un `VP8 ` (nunca con `VP8L`);
// - `VP8 `: fotograma clave, código de inicio 9D 01 2A y primera partición dentro del trozo; `VP8L`:
//   firma 0x2F y versión 0; dimensiones de 1 a 4096 en cada lado, iguales a las del lienzo del `VP8X`.
//
// Saneado: se quedan solo `VP8X`, `ALPH` y el flujo de imagen. `EXIF`, `XMP `, `ICCP` y cualquier trozo
// desconocido se quitan (ninguna ubicación GPS ni dato de cámara llega a guardarse); las marcas del
// `VP8X` se rehacen (solo alfa, según haya `ALPH` o el bit de alfa del `VP8L`), el relleno sale a cero y
// se rehace el tamaño del RIFF. El resultado vuelve a ser válido y nunca es más grande que la entrada.
import { PHOTO_MAX_BYTES } from '../db/schema.js';

export const PHOTO_MAX_SIDE = 4096;

export type WebpResult =
  | { ok: true; bytes: Uint8Array; width: number; height: number }
  | { ok: false; reason: 'invalid' | 'too_large' };

const INVALID = { ok: false, reason: 'invalid' } as const;
const VP8X_ALPHA = 0x10;
const VP8X_ANIMATION = 0x02;

interface Chunk {
  fourcc: string;
  data: Uint8Array;
}

function u24(b: Uint8Array, o: number): number {
  return b[o]! | (b[o + 1]! << 8) | (b[o + 2]! << 16);
}
function u32(b: Uint8Array, o: number): number {
  return (b[o]! | (b[o + 1]! << 8) | (b[o + 2]! << 16)) + b[o + 3]! * 0x1000000;
}
function fourcc(b: Uint8Array, o: number): string {
  return String.fromCharCode(b[o]!, b[o + 1]!, b[o + 2]!, b[o + 3]!);
}

/** Trozos de primer nivel, o `null` si el contenedor no está bien formado. */
function readChunks(b: Uint8Array): Chunk[] | null {
  if (b.length < 12 || fourcc(b, 0) !== 'RIFF' || fourcc(b, 8) !== 'WEBP') return null;
  if (u32(b, 4) !== b.length - 8) return null;
  const chunks: Chunk[] = [];
  let o = 12;
  while (o < b.length) {
    if (o + 8 > b.length) return null;
    const size = u32(b, o + 4);
    const end = o + 8 + size;
    const next = end + (size % 2);
    if (next > b.length) return null;
    chunks.push({ fourcc: fourcc(b, o), data: b.subarray(o + 8, end) });
    o = next;
  }
  return chunks;
}

interface Bitstream {
  width: number;
  height: number;
  alpha: boolean;
}

function validSide(n: number): boolean {
  return n >= 1 && n <= PHOTO_MAX_SIDE;
}

function readVp8(d: Uint8Array): Bitstream | null {
  if (d.length < 10) return null;
  const tag = u24(d, 0);
  if ((tag & 0x01) !== 0) return null; // 0 = fotograma clave
  const firstPartition = tag >>> 5;
  if (firstPartition > d.length - 10) return null;
  if (d[3] !== 0x9d || d[4] !== 0x01 || d[5] !== 0x2a) return null;
  const width = (d[6]! | (d[7]! << 8)) & 0x3fff;
  const height = (d[8]! | (d[9]! << 8)) & 0x3fff;
  if (!validSide(width) || !validSide(height)) return null;
  return { width, height, alpha: false };
}

function readVp8l(d: Uint8Array): Bitstream | null {
  if (d.length < 5 || d[0] !== 0x2f) return null;
  const bits = u32(d, 1);
  const width = (bits & 0x3fff) + 1;
  const height = ((bits >>> 14) & 0x3fff) + 1;
  const alpha = ((bits >>> 28) & 0x1) === 1;
  const version = (bits >>> 29) & 0x7;
  if (version !== 0 || !validSide(width) || !validSide(height)) return null;
  return { width, height, alpha };
}

function chunkBytes(c: Chunk): Uint8Array {
  const pad = c.data.length % 2;
  const out = new Uint8Array(8 + c.data.length + pad);
  for (let i = 0; i < 4; i++) out[i] = c.fourcc.charCodeAt(i);
  const n = c.data.length;
  out[4] = n & 0xff;
  out[5] = (n >>> 8) & 0xff;
  out[6] = (n >>> 16) & 0xff;
  out[7] = (n >>> 24) & 0xff;
  out.set(c.data, 8);
  return out; // el relleno queda a cero
}

function container(chunks: Chunk[]): Uint8Array {
  const parts = chunks.map(chunkBytes);
  const body = 4 + parts.reduce((s, p) => s + p.length, 0);
  const out = new Uint8Array(8 + body);
  out.set([0x52, 0x49, 0x46, 0x46], 0); // RIFF
  out[4] = body & 0xff;
  out[5] = (body >>> 8) & 0xff;
  out[6] = (body >>> 16) & 0xff;
  out[7] = (body >>> 24) & 0xff;
  out.set([0x57, 0x45, 0x42, 0x50], 8); // WEBP
  let o = 12;
  for (const p of parts) {
    out.set(p, o);
    o += p.length;
  }
  return out;
}

const IMAGE_CHUNKS = new Set(['VP8 ', 'VP8L', 'VP8X', 'ALPH', 'ANIM', 'ANMF']);

export function validateAndSanitizeWebp(input: Uint8Array): WebpResult {
  if (input.length > PHOTO_MAX_BYTES) return { ok: false, reason: 'too_large' };
  const chunks = readChunks(input);
  if (!chunks || chunks.length === 0) return INVALID;
  if (chunks.some((c) => c.fourcc === 'ANIM' || c.fourcc === 'ANMF')) return INVALID;
  const first = chunks[0]!;

  // Formato simple: el flujo de imagen es el primer trozo; no puede haber otro trozo de imagen.
  if (first.fourcc === 'VP8 ' || first.fourcc === 'VP8L') {
    if (chunks.slice(1).some((c) => IMAGE_CHUNKS.has(c.fourcc))) return INVALID;
    const bs = first.fourcc === 'VP8 ' ? readVp8(first.data) : readVp8l(first.data);
    if (!bs) return INVALID;
    return { ok: true, bytes: container([first]), width: bs.width, height: bs.height };
  }

  if (first.fourcc !== 'VP8X' || first.data.length !== 10) return INVALID;
  const flags = first.data[0]!;
  if (flags & VP8X_ANIMATION) return INVALID;
  const canvasW = u24(first.data, 4) + 1;
  const canvasH = u24(first.data, 7) + 1;

  let alph: Chunk | null = null;
  let image: Chunk | null = null;
  for (const c of chunks.slice(1)) {
    if (c.fourcc === 'VP8X') return INVALID;
    if (c.fourcc === 'ALPH') {
      if (alph || image || c.data.length < 1) return INVALID; // uno, y antes del flujo
      alph = c;
    } else if (c.fourcc === 'VP8 ' || c.fourcc === 'VP8L') {
      if (image) return INVALID;
      image = c;
    }
    // EXIF, XMP , ICCP y desconocidos: se quitan.
  }
  if (!image) return INVALID;
  if (alph && image.fourcc !== 'VP8 ') return INVALID;
  const bs = image.fourcc === 'VP8 ' ? readVp8(image.data) : readVp8l(image.data);
  if (!bs || bs.width !== canvasW || bs.height !== canvasH) return INVALID;

  const vp8x = new Uint8Array(first.data);
  vp8x[0] = alph || bs.alpha ? VP8X_ALPHA : 0;
  vp8x[1] = vp8x[2] = vp8x[3] = 0; // reservados
  const out = [{ fourcc: 'VP8X', data: vp8x }, ...(alph ? [alph] : []), image];
  return { ok: true, bytes: container(out), width: bs.width, height: bs.height };
}
