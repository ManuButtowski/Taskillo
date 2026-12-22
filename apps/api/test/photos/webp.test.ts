// Validación estructural y saneado de WebP (spec 009, T005; research R3; SC-006). Test-primero, puro:
// todos los casos de `packages/contrato/casos/fotos.json` (veredicto, trozos tras sanear y ninguna cadena
// `prohibido` en el resultado) y casos generados aquí (tamaños límite, relleno de trozos impares,
// VP8X incoherente). El resultado saneado vuelve a pasar la validación, es estable y nunca crece.
import { describe, expect, it } from 'vitest';
import { PHOTO_MAX_BYTES } from '../../src/db/schema.js';
import { validateAndSanitizeWebp } from '../../src/photos/webp.js';
import { fotos, leerFoto, trozos } from './fotos.js';

const hex = (s: string) => Buffer.from(s.replace(/\s+/g, ''), 'hex');
/** Los mismos flujos mínimos que `scripts/fotos-casos.ts`. */
const VP8_1X1 = hex('300100 9d012a 0100 0100 0ec0fe25a400037000000000');
const VP8L_1X1 = hex('2f 00000010 071011118888fe07');
const ALPH_1X1 = hex('11071011fd0f4444ff030000');
const VP8_1X1_CON_ALFA = hex('140100 9d012a 0100 0100 0000fe00000dc000fee6b5000000');

function trozo(nombre: string, datos: Uint8Array, relleno = true): Buffer {
  const cab = Buffer.alloc(8);
  cab.write(nombre, 0, 'latin1');
  cab.writeUInt32LE(datos.length, 4);
  return Buffer.concat([cab, datos, relleno && datos.length % 2 === 1 ? Buffer.alloc(1) : Buffer.alloc(0)]);
}
function webp(...ts: Buffer[]): Buffer {
  const cuerpo = Buffer.concat([Buffer.from('WEBP', 'latin1'), ...ts]);
  const cab = Buffer.alloc(8);
  cab.write('RIFF', 0, 'latin1');
  cab.writeUInt32LE(cuerpo.length, 4);
  return Buffer.concat([cab, cuerpo]);
}
function vp8x(marcas: number, ancho = 1, alto = 1): Buffer {
  const d = Buffer.alloc(10);
  d.writeUInt8(marcas, 0);
  d.writeUIntLE(ancho - 1, 4, 3);
  d.writeUIntLE(alto - 1, 7, 3);
  return trozo('VP8X', d);
}
function vp8(ancho: number, alto: number): Buffer {
  const d = Buffer.from(VP8_1X1);
  d.writeUInt16LE(ancho, 6);
  d.writeUInt16LE(alto, 8);
  return d;
}
/** VP8L con dimensiones y bit de alfa. */
function vp8l(ancho: number, alto: number, alfa = false): Buffer {
  const d = Buffer.from(VP8L_1X1);
  d.writeUInt32LE((ancho - 1) | ((alto - 1) << 14) | ((alfa ? 1 : 0) << 28), 1);
  return d;
}

function expectValid(bytes: Uint8Array) {
  const r = validateAndSanitizeWebp(bytes);
  expect(r.ok).toBe(true);
  if (!r.ok) throw new Error('inválida');
  return r;
}
function expectInvalid(bytes: Uint8Array, reason: 'invalid' | 'too_large' = 'invalid') {
  expect(validateAndSanitizeWebp(bytes)).toEqual({ ok: false, reason });
}
const nombres = (b: Uint8Array) => trozos(Buffer.from(b))?.map((t) => t.nombre);

describe('casos compartidos de fotos.json', () => {
  for (const caso of fotos.casos) {
    it(`${caso.nombre} → ${caso.esperado}`, () => {
      const entrada = leerFoto(caso);
      const copia = Buffer.from(entrada);
      const r = validateAndSanitizeWebp(entrada);
      // Nunca toca la entrada.
      expect(entrada.equals(copia)).toBe(true);
      if (caso.esperado === 'invalid_photo') {
        expect(r).toEqual({ ok: false, reason: 'invalid' });
        return;
      }
      if (!r.ok) throw new Error(`${caso.fichero} rechazada`);
      // Las del script son de 1 × 1; la del compresor de la app (T014) sale de un JPEG de 1200 × 900
      // con orientación 6, ya girado.
      const [ancho, alto] = caso.fichero === 'app-comprimida.webp' ? [900, 1200] : [1, 1];
      expect(r.width).toBe(ancho);
      expect(r.height).toBe(alto);
      expect(nombres(r.bytes)).toEqual(caso.trozosTrasSanear);
      const texto = Buffer.from(r.bytes).toString('latin1');
      for (const p of caso.prohibido ?? []) expect(texto, p).not.toContain(p);
      expect(r.bytes.length).toBeLessThanOrEqual(entrada.length);
      // El resultado vuelve a pasar y sanearlo otra vez no cambia nada.
      const otra = expectValid(r.bytes);
      expect(Buffer.from(otra.bytes).equals(Buffer.from(r.bytes))).toBe(true);
    });
  }

  it('el saneado quita las marcas de ICC, EXIF y XMP del VP8X y rehace el tamaño del RIFF', () => {
    const caso = fotos.casos.find((c) => c.fichero === 'con-exif-gps.webp')!;
    const r = expectValid(leerFoto(caso));
    const b = Buffer.from(r.bytes);
    expect(b.readUInt32LE(4)).toBe(b.length - 8);
    expect(b.readUInt8(20) & 0x2c).toBe(0);
  });
});

describe('tamaño', () => {
  it(`${PHOTO_MAX_BYTES} bytes exactos con estructura válida → válida; uno más → too_large`, () => {
    const relleno = PHOTO_MAX_BYTES - 20 - VP8_1X1.length;
    const grande = webp(trozo('VP8 ', Buffer.concat([VP8_1X1, Buffer.alloc(relleno)])));
    expect(grande.length).toBe(PHOTO_MAX_BYTES);
    expectValid(grande);
    expectInvalid(Buffer.concat([grande, Buffer.alloc(1)]), 'too_large');
    expectInvalid(Buffer.alloc(PHOTO_MAX_BYTES * 2), 'too_large');
  });

  it('cero bytes y cabeceras incompletas → invalid', () => {
    for (const b of [Buffer.alloc(0), Buffer.from('RIFF'), Buffer.from('RIFF\x04\x00\x00\x00WEBP', 'latin1'), webp()]) {
      expectInvalid(b);
    }
  });
});

describe('trozos', () => {
  it('trozo de tamaño impar con relleno → válida (y el relleno se conserva); sin relleno al final → invalid', () => {
    const impar = Buffer.concat([VP8_1X1, Buffer.from([0])]);
    const con = webp(trozo('VP8 ', impar));
    const r = expectValid(con);
    expect(r.bytes.length).toBe(con.length);
    expect(r.bytes.length % 2).toBe(0);
    const sin = webp(trozo('VP8 ', impar, false));
    expectInvalid(sin);
  });

  it('un trozo impar sin relleno en medio desplaza el siguiente → invalid', () => {
    const impar = Buffer.concat([VP8_1X1, Buffer.from([0])]);
    expectInvalid(webp(vp8x(0), trozo('VP8 ', impar, false), trozo('SECR', Buffer.from('ab'))));
  });

  it('el relleno sale a cero aunque la entrada traiga otro valor', () => {
    const impar = Buffer.concat([VP8_1X1, Buffer.from([0])]);
    const con = webp(trozo('VP8 ', impar));
    con[con.length - 1] = 0x7f;
    const r = expectValid(con);
    expect(r.bytes[r.bytes.length - 1]).toBe(0);
  });

  it('un trozo de imagen duplicado, ALPH sin VP8 o después de él, ALPH con VP8L, o sin trozo de imagen → invalid', () => {
    expectInvalid(webp(vp8x(0), trozo('VP8 ', VP8_1X1), trozo('VP8 ', VP8_1X1)));
    expectInvalid(webp(vp8x(0x10), trozo('ALPH', ALPH_1X1)));
    expectInvalid(webp(vp8x(0x10), trozo('VP8 ', VP8_1X1_CON_ALFA), trozo('ALPH', ALPH_1X1)));
    expectInvalid(webp(vp8x(0x10), trozo('ALPH', ALPH_1X1), trozo('ALPH', ALPH_1X1), trozo('VP8 ', VP8_1X1_CON_ALFA)));
    expectInvalid(webp(vp8x(0x10), trozo('ALPH', ALPH_1X1), trozo('VP8L', VP8L_1X1)));
    expectInvalid(webp(vp8x(0), trozo('SECR', Buffer.from('ab'))));
    expectInvalid(webp(trozo('VP8 ', VP8_1X1), trozo('VP8L', VP8L_1X1)));
    expectInvalid(webp(trozo('VP8 ', VP8_1X1), vp8x(0)));
    expectInvalid(webp(trozo('SECR', Buffer.from('ab')), trozo('VP8 ', VP8_1X1)));
  });

  it('formato simple con trozos sobrantes de metadatos: se quitan', () => {
    const r = expectValid(webp(trozo('VP8 ', VP8_1X1), trozo('EXIF', Buffer.from('SECRETO-EXIF')), trozo('XMP ', Buffer.from('SECRETO-X'))));
    expect(nombres(r.bytes)).toEqual(['VP8 ']);
    expect(Buffer.from(r.bytes).toString('latin1')).not.toContain('SECRETO');
  });

  it('ANIM o ANMF en cualquier sitio → invalid, aunque el VP8X no marque animación', () => {
    expectInvalid(webp(vp8x(0), trozo('ANIM', hex('ffffffff0000')), trozo('VP8 ', VP8_1X1)));
    expectInvalid(webp(vp8x(0), trozo('VP8 ', VP8_1X1), trozo('ANMF', Buffer.alloc(16))));
    expectInvalid(webp(vp8x(0x02), trozo('VP8 ', VP8_1X1)));
  });
});

describe('VP8X', () => {
  it('declara alfa sin ALPH (con VP8): válida y la marca de alfa se quita', () => {
    const r = expectValid(webp(vp8x(0x10), trozo('VP8 ', VP8_1X1)));
    expect(nombres(r.bytes)).toEqual(['VP8X', 'VP8 ']);
    expect(r.bytes[20]! & 0x10).toBe(0);
  });

  it('con ALPH: la marca de alfa queda puesta aunque la entrada no la traiga', () => {
    const r = expectValid(webp(vp8x(0), trozo('ALPH', ALPH_1X1), trozo('VP8 ', VP8_1X1_CON_ALFA)));
    expect(r.bytes[20]! & 0x10).toBe(0x10);
  });

  it('con VP8L: la marca de alfa sigue al bit de alfa del flujo', () => {
    expect(expectValid(webp(vp8x(0), trozo('VP8L', vp8l(1, 1, true)))).bytes[20]! & 0x10).toBe(0x10);
    expect(expectValid(webp(vp8x(0x10), trozo('VP8L', vp8l(1, 1, false)))).bytes[20]! & 0x10).toBe(0);
  });

  it('dimensiones del VP8X distintas de las del flujo → invalid', () => {
    expectInvalid(webp(vp8x(0, 2, 1), trozo('VP8 ', VP8_1X1)));
    expectInvalid(webp(vp8x(0, 1, 2), trozo('VP8L', VP8L_1X1)));
    const r = expectValid(webp(vp8x(0, 300, 200), trozo('VP8 ', vp8(300, 200))));
    expect([r.width, r.height]).toEqual([300, 200]);
  });

  it('VP8X de tamaño distinto de 10 → invalid', () => {
    expectInvalid(webp(trozo('VP8X', Buffer.alloc(12)), trozo('VP8 ', VP8_1X1)));
  });
});

describe('flujos de bits', () => {
  it('dimensiones de 1 a 4096 en cada lado (VP8 y VP8L)', () => {
    for (const [w, h] of [[1, 1], [4096, 1], [1, 4096], [4096, 4096], [1600, 1200]] as const) {
      expect([expectValid(webp(trozo('VP8 ', vp8(w, h)))).width, w]).toEqual([w, w]);
      const l = expectValid(webp(trozo('VP8L', vp8l(w, h))));
      expect([l.width, l.height]).toEqual([w, h]);
    }
    for (const [w, h] of [[0, 1], [1, 0], [4097, 1], [1, 4097], [16383, 16383]] as const) {
      expectInvalid(webp(trozo('VP8 ', vp8(w, h))));
    }
    expectInvalid(webp(trozo('VP8L', vp8l(4097, 1))));
    expectInvalid(webp(trozo('VP8L', vp8l(1, 4097))));
  });

  it('la escala del VP8 (2 bits altos) no cuenta en las dimensiones', () => {
    const d = vp8(10, 20);
    d.writeUInt16LE(10 | 0xc000, 6);
    const r = expectValid(webp(trozo('VP8 ', d)));
    expect([r.width, r.height]).toEqual([10, 20]);
  });

  it('VP8 corto, con partición que se sale del trozo o VP8L con versión distinta de 0 → invalid', () => {
    expectInvalid(webp(trozo('VP8 ', VP8_1X1.subarray(0, 9))));
    const larga = Buffer.from(VP8_1X1);
    larga.writeUIntLE((larga.readUIntLE(0, 3) & 0x1f) | (100 << 5), 0, 3);
    expectInvalid(webp(trozo('VP8 ', larga)));
    const v = vp8l(1, 1);
    v.writeUInt32LE(v.readUInt32LE(1) | (1 << 29), 1);
    expectInvalid(webp(trozo('VP8L', v)));
    expectInvalid(webp(trozo('VP8L', VP8L_1X1.subarray(0, 4))));
    expectInvalid(webp(trozo('ALPH', Buffer.alloc(0)), trozo('VP8 ', VP8_1X1)));
  });
});
