// Esquema y carga de la batería compartida de fotos (`packages/contrato/casos/fotos.json` y los ficheros
// de `casos/fotos/`; specs/009-timeline-y-fotos/contracts/casos-compartidos.md; research R3 y R11). La
// usan el test de forma (`casos.test.ts`) y, desde la T005, el de `validateAndSanitizeWebp`.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { z } from 'zod';

export const CARPETA = fileURLToPath(new URL('../../../../packages/contrato/casos/fotos/', import.meta.url));
const RUTA = fileURLToPath(new URL('../../../../packages/contrato/casos/fotos.json', import.meta.url));

export const VEREDICTOS = ['valida', 'invalid_photo'] as const;
/** Los únicos trozos que pueden quedar tras sanear (research R3: se quitan EXIF, XMP, ICCP y los desconocidos). */
export const TROZOS_SANEADOS = ['VP8 ', 'VP8L', 'VP8X', 'ALPH'] as const;

const CasoFoto = z.strictObject({
  nombre: z.string().min(1),
  fichero: z.string().regex(/^[a-z0-9-]+\.webp$/),
  esperado: z.enum(VEREDICTOS),
  trozosTrasSanear: z.array(z.enum(TROZOS_SANEADOS)).min(1).optional(),
  prohibido: z.array(z.string().min(1)).min(1).optional(),
});

const BateriaFotos = z.strictObject({
  version: z.literal(1),
  casos: z.array(CasoFoto).min(1),
});

export const fotos = BateriaFotos.parse(JSON.parse(readFileSync(RUTA, 'utf8')));
export type CasoFoto = z.infer<typeof CasoFoto>;

/** Bytes del fichero de un caso. */
export function leerFoto(caso: CasoFoto): Buffer {
  return readFileSync(`${CARPETA}${caso.fichero}`);
}

/**
 * Trozos de primer nivel de un WebP bien formado (nombre y datos), para comprobar los casos; no valida
 * nada (eso es `apps/api/src/photos/webp.ts`, T005). Devuelve `null` si no es un RIFF/WEBP recorrible.
 */
export function trozos(b: Buffer): { nombre: string; datos: Buffer }[] | null {
  if (b.length < 12 || b.toString('latin1', 0, 4) !== 'RIFF' || b.toString('latin1', 8, 12) !== 'WEBP') return null;
  const lista: { nombre: string; datos: Buffer }[] = [];
  let o = 12;
  while (o + 8 <= b.length) {
    const n = b.readUInt32LE(o + 4);
    if (o + 8 + n > b.length) return null;
    lista.push({ nombre: b.toString('latin1', o, o + 4), datos: b.subarray(o + 8, o + 8 + n) });
    o += 8 + n + (n % 2);
  }
  return o === b.length ? lista : null;
}
