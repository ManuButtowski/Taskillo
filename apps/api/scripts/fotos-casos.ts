// Ficheros de prueba de fotos (spec 009, T001; research R3 y R11; contracts/casos-compartidos.md).
//
// Fabrica byte a byte los ficheros de `packages/contrato/casos/fotos/` que describe `fotos.json`, sin
// herramientas externas (ni cwebp ni librerías de imagen): solo `node:zlib` para el PNG disfrazado.
// Así cualquiera puede ver qué lleva cada fichero y volver a generarlo:
//
//   pnpm --filter api fotos:casos
//
// `apps/api/test/photos/casos.test.ts` comprueba que los ficheros subidos son exactamente los que
// sale de aquí (si cambias el script, vuelve a generarlos y súbelos en el mismo commit).
//
// Punto de partida: tres flujos mínimos válidos de 1 × 1 píxel, los de detección de WebP que usan los
// navegadores (con pérdida `VP8 `, sin pérdida `VP8L` y el canal alfa `ALPH` con su `VP8 `). Todo lo
// demás se construye alrededor: el contenedor RIFF, el trozo `VP8X` del formato extendido, los
// metadatos (`EXIF` con una etiqueta GPS, `XMP `, `ICCP`), la animación (`ANIM` + `ANMF`) y las
// variantes rotas (tamaños que no cuadran, cortes, códigos de inicio y dimensiones fuera de rango).
// Los metadatos llevan cadenas `SECRETO-…` que `fotos.json` → `prohibido` exige que desaparezcan al
// sanear. `app-comprimida.webp` no sale de aquí: la genera el compresor de la app (T014).
import { mkdirSync, writeFileSync } from 'node:fs';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { crc32, deflateSync } from 'node:zlib';

const hex = (s: string) => Buffer.from(s.replace(/\s+/g, ''), 'hex');

/** Fotograma clave `VP8 ` de 1 × 1 (etiqueta de fotograma, código de inicio 9D 01 2A, 1 × 1, datos). */
const VP8_1X1 = hex('300100 9d012a 0100 0100 0ec0fe25a400037000000000');
/** Flujo `VP8L` de 1 × 1 (firma 0x2F, ancho−1 y alto−1 a 0, alfa, versión 0, datos). */
const VP8L_1X1 = hex('2f 00000010 071011118888fe07');
/** Canal alfa (`ALPH`) de 1 × 1 y el `VP8 ` que lo acompaña en el formato extendido. */
const ALPH_1X1 = hex('11071011fd0f4444ff030000');
const VP8_1X1_CON_ALFA = hex('140100 9d012a 0100 0100 0000fe00000dc000fee6b5000000');

/** Un trozo RIFF: nombre de 4 letras, tamaño en little-endian, datos y relleno par. */
function trozo(nombre: string, datos: Uint8Array): Buffer {
  if (nombre.length !== 4) throw new Error(`nombre de trozo de 4 letras: ${nombre}`);
  const cabecera = Buffer.alloc(8);
  cabecera.write(nombre, 0, 'latin1');
  cabecera.writeUInt32LE(datos.length, 4);
  return Buffer.concat([cabecera, datos, datos.length % 2 === 1 ? Buffer.alloc(1) : Buffer.alloc(0)]);
}

/** Contenedor `RIFF` + `WEBP` con el tamaño correcto (tamaño del fichero − 8). */
function webp(...trozos: Buffer[]): Buffer {
  const cuerpo = Buffer.concat([Buffer.from('WEBP', 'latin1'), ...trozos]);
  const cabecera = Buffer.alloc(8);
  cabecera.write('RIFF', 0, 'latin1');
  cabecera.writeUInt32LE(cuerpo.length, 4);
  return Buffer.concat([cabecera, cuerpo]);
}

/** Marcas del trozo `VP8X` (especificación del contenedor WebP). */
const VP8X_ICC = 0x20;
const VP8X_ALFA = 0x10;
const VP8X_EXIF = 0x08;
const VP8X_XMP = 0x04;
const VP8X_ANIMACION = 0x02;

/** `VP8X`: marcas, 3 bytes reservados y lienzo (ancho − 1 y alto − 1 en 24 bits cada uno). */
function vp8x(marcas: number, ancho = 1, alto = 1): Buffer {
  const d = Buffer.alloc(10);
  d.writeUInt8(marcas, 0);
  d.writeUIntLE(ancho - 1, 4, 3);
  d.writeUIntLE(alto - 1, 7, 3);
  return trozo('VP8X', d);
}

/** Copia del fotograma `VP8 ` con otras dimensiones (14 bits; la escala a 0). */
function vp8ConDimensiones(ancho: number, alto: number): Buffer {
  const d = Buffer.from(VP8_1X1);
  d.writeUInt16LE(ancho & 0x3fff, 6);
  d.writeUInt16LE(alto & 0x3fff, 8);
  return d;
}

/**
 * EXIF mínimo (TIFF little-endian, sin el prefijo `Exif\0\0`, como lo guarda libwebp): IFD0 con la
 * descripción de la imagen y el puntero al IFD de GPS (etiqueta 0x8825); el IFD de GPS con la latitud
 * (N, 40° 25' 0") y el datum. Las cadenas `SECRETO-…` no pueden sobrevivir al saneado.
 */
function exifConGps(): Buffer {
  const descripcion = Buffer.from('SECRETO-EXIF-CAMARA\0', 'latin1');
  const datum = Buffer.from('SECRETO-GPS-WGS-84\0', 'latin1');
  // Disposición: cabecera (8) | IFD0 (2 + 2×12 + 4 = 30) | IFD GPS (2 + 3×12 + 4 = 42) | latitud (24)
  // | descripción | datum.
  const ifd0 = 8;
  const ifdGps = ifd0 + 30;
  const latitud = ifdGps + 42;
  const textoDescripcion = latitud + 24;
  const textoDatum = textoDescripcion + descripcion.length;
  const b = Buffer.alloc(textoDatum + datum.length);
  b.write('II', 0, 'latin1');
  b.writeUInt16LE(42, 2);
  b.writeUInt32LE(ifd0, 4);
  const entrada = (o: number, etiqueta: number, tipo: number, n: number, valor: number) => {
    b.writeUInt16LE(etiqueta, o);
    b.writeUInt16LE(tipo, o + 2);
    b.writeUInt32LE(n, o + 4);
    b.writeUInt32LE(valor, o + 8);
  };
  // IFD0: ImageDescription (ASCII) y GPSInfo (LONG con el desplazamiento del IFD de GPS).
  b.writeUInt16LE(2, ifd0);
  entrada(ifd0 + 2, 0x010e, 2, descripcion.length, textoDescripcion);
  entrada(ifd0 + 14, 0x8825, 4, 1, ifdGps);
  b.writeUInt32LE(0, ifd0 + 26);
  // IFD de GPS: GPSLatitudeRef 'N' (cabe en el valor), GPSLatitude (3 RATIONAL) y GPSMapDatum (ASCII).
  b.writeUInt16LE(3, ifdGps);
  entrada(ifdGps + 2, 0x0001, 2, 2, 0x4e);
  entrada(ifdGps + 14, 0x0002, 5, 3, latitud);
  entrada(ifdGps + 26, 0x0012, 2, datum.length, textoDatum);
  b.writeUInt32LE(0, ifdGps + 38);
  for (const [i, [num, den]] of [
    [40, 1],
    [25, 1],
    [0, 1],
  ].entries()) {
    b.writeUInt32LE(num!, latitud + i * 8);
    b.writeUInt32LE(den!, latitud + i * 8 + 4);
  }
  descripcion.copy(b, textoDescripcion);
  datum.copy(b, textoDatum);
  return b;
}

const XMP = Buffer.from(
  '<x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">' +
    '<rdf:Description xmlns:exif="http://ns.adobe.com/exif/1.0/" exif:GPSLatitude="40,25.0N" ' +
    'exif:GPSAreaInformation="SECRETO-XMP-CASA"/></rdf:RDF></x:xmpmeta>',
  'utf8',
);

/** Perfil de color de relleno: no se interpreta (la validación es estructural), solo se quita. */
const ICC = Buffer.concat([Buffer.from('SECRETO-ICC-PERFIL', 'latin1'), Buffer.alloc(110)]);

/** PNG real de 1 × 1 (RGBA) con su CRC: no es un WebP aunque se llame `.webp`. */
function png1x1(): Buffer {
  const pngTrozo = (tipo: string, datos: Buffer) => {
    const t = Buffer.concat([Buffer.from(tipo, 'latin1'), datos]);
    const n = Buffer.alloc(4);
    n.writeUInt32BE(datos.length);
    const c = Buffer.alloc(4);
    c.writeUInt32BE(crc32(t));
    return Buffer.concat([n, t, c]);
  };
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(1, 0);
  ihdr.writeUInt32BE(1, 4);
  ihdr.writeUInt8(8, 8); // bits por canal
  ihdr.writeUInt8(6, 9); // RGBA
  return Buffer.concat([
    hex('89504e470d0a1a0a'),
    pngTrozo('IHDR', ihdr),
    pngTrozo('IDAT', deflateSync(hex('00 ff000080'))),
    pngTrozo('IEND', Buffer.alloc(0)),
  ]);
}

/** Inicio de un JPEG (SOI, APP0 JFIF) y su final (EOI): tampoco es un WebP. */
const JPEG = hex('ffd8 ffe0 0010 4a46494600 0101 00 0001 0001 0000 ffd9');

/** Copia con un entero de 32 bits cambiado (little-endian). */
function conUint32(b: Buffer, offset: number, valor: number): Buffer {
  const c = Buffer.from(b);
  c.writeUInt32LE(valor, offset);
  return c;
}

/** Todos los ficheros, por nombre. El orden no importa. */
export function fotosCasos(): Map<string, Buffer> {
  const simple = webp(trozo('VP8 ', VP8_1X1));
  const alfa = webp(vp8x(VP8X_ALFA), trozo('ALPH', ALPH_1X1), trozo('VP8 ', VP8_1X1_CON_ALFA));

  // Variantes rotas del formato simple (el fotograma empieza en el byte 20).
  const sinCodigoInicio = Buffer.from(simple);
  sinCodigoInicio[23 + 2] = 0x2b; // 9D 01 2A → 9D 01 2B
  const noClave = Buffer.from(simple);
  noClave[20] = noClave[20]! | 0x01; // bit 0 de la etiqueta = fotograma intermedio
  const vp8lSinFirma = webp(trozo('VP8L', Buffer.concat([hex('2e'), VP8L_1X1.subarray(1)])));

  return new Map<string, Buffer>([
    // Válidas.
    ['simple-vp8.webp', simple],
    ['simple-vp8l.webp', webp(trozo('VP8L', VP8L_1X1))],
    ['vp8x-alfa.webp', alfa],
    [
      'con-exif-gps.webp',
      webp(vp8x(VP8X_EXIF | VP8X_XMP), trozo('VP8 ', VP8_1X1), trozo('EXIF', exifConGps()), trozo('XMP ', XMP)),
    ],
    ['con-iccp.webp', webp(vp8x(VP8X_ICC), trozo('ICCP', ICC), trozo('VP8 ', VP8_1X1))],
    [
      'trozo-desconocido.webp',
      webp(vp8x(0), trozo('VP8 ', VP8_1X1), trozo('SECR', Buffer.from('SECRETO-TROZO-DESCONOCIDO', 'latin1'))),
    ],
    // Inválidas.
    [
      'animada.webp',
      webp(
        vp8x(VP8X_ANIMACION),
        trozo('ANIM', hex('ffffffff 0000')),
        trozo('ANMF', Buffer.concat([hex('000000 000000 000000 000000 640000 00'), trozo('VP8L', VP8L_1X1)])),
      ),
    ],
    ['png-disfrazado.webp', png1x1()],
    ['jpeg-disfrazado.webp', JPEG],
    ['sin-webp.webp', Buffer.concat([Buffer.from('RIFF', 'latin1'), hex('0c000000'), Buffer.from('WAVEfmt ', 'latin1'), hex('00000000')])],
    ['riff-tamano-erroneo.webp', conUint32(simple, 4, simple.length - 8 + 4)],
    ['trozo-fuera.webp', conUint32(simple, 16, VP8_1X1.length + 100)],
    ['cortada.webp', alfa.subarray(0, Math.floor(alfa.length / 2))],
    ['vacia.webp', Buffer.alloc(0)],
    ['vp8-sin-codigo-inicio.webp', sinCodigoInicio],
    ['vp8-no-clave.webp', noClave],
    ['vp8l-sin-firma.webp', vp8lSinFirma],
    ['dimension-cero.webp', webp(trozo('VP8 ', vp8ConDimensiones(0, 1)))],
    ['dimension-grande.webp', webp(trozo('VP8 ', vp8ConDimensiones(4097, 1)))],
  ]);
}

/** Carpeta de los ficheros en el contrato. */
export const CARPETA_FOTOS = fileURLToPath(new URL('../../../packages/contrato/casos/fotos/', import.meta.url));

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  mkdirSync(CARPETA_FOTOS, { recursive: true });
  for (const [nombre, bytes] of fotosCasos()) {
    writeFileSync(`${CARPETA_FOTOS}${nombre}`, bytes);
    console.log(`${nombre} (${bytes.length} bytes)`);
  }
}
