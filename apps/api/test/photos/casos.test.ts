// Forma de la batería compartida de fotos (spec 009, T001; research R3 y R11;
// contracts/casos-compartidos.md). No prueba el servidor (eso es `validateAndSanitizeWebp`, T005):
// comprueba que cada fichero existe y es el que fabrica `scripts/fotos-casos.ts`, que los veredictos y
// los trozos tras sanear son válidos y que cada `prohibido` está de verdad en el fichero de partida.
import { readdirSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { fotosCasos } from '../../scripts/fotos-casos.js';
import { CARPETA, fotos, leerFoto, trozos } from './fotos.js';

/** Los genera el compresor de la app (T014), no el script. */
const DE_LA_APP = new Set(['app-comprimida.webp']);

describe('fotos.json', () => {
  const casos = fotos.casos;

  it('nombres y ficheros únicos, con los dos veredictos', () => {
    expect(new Set(casos.map((c) => c.nombre)).size).toBe(casos.length);
    expect(new Set(casos.map((c) => c.fichero)).size).toBe(casos.length);
    expect(new Set(casos.map((c) => c.esperado))).toEqual(new Set(['valida', 'invalid_photo']));
  });

  it('cada fichero existe y cada fichero de la carpeta tiene su caso', () => {
    const enCarpeta = readdirSync(CARPETA).sort();
    expect(enCarpeta).toEqual(casos.map((c) => c.fichero).sort());
  });

  it('los ficheros son exactamente los que fabrica el script (pnpm --filter api fotos:casos)', () => {
    const fabricados = fotosCasos();
    const delScript = casos.filter((c) => !DE_LA_APP.has(c.fichero));
    expect([...fabricados.keys()].sort()).toEqual(delScript.map((c) => c.fichero).sort());
    for (const c of delScript) {
      expect(leerFoto(c).equals(fabricados.get(c.fichero)!), c.fichero).toBe(true);
    }
  });

  it('una válida dice qué trozos quedan tras sanear y una inválida no', () => {
    for (const c of casos) {
      expect(c.trozosTrasSanear !== undefined, c.nombre).toBe(c.esperado === 'valida');
      if (c.esperado === 'invalid_photo') expect(c.prohibido, c.nombre).toBeUndefined();
    }
  });

  it('en una válida, los trozos tras sanear están en el fichero y en su orden, con el flujo de imagen', () => {
    for (const c of casos.filter((x) => x.esperado === 'valida')) {
      const lista = trozos(leerFoto(c));
      expect(lista, c.nombre).not.toBeNull();
      const nombres = lista!.map((t) => t.nombre);
      expect(nombres.filter((n) => c.trozosTrasSanear!.includes(n as never)), c.nombre).toEqual(c.trozosTrasSanear);
      expect(c.trozosTrasSanear!.some((n) => n === 'VP8 ' || n === 'VP8L'), c.nombre).toBe(true);
    }
  });

  it('cada cadena prohibida está en el fichero de partida (si no, el caso no prueba nada)', () => {
    for (const c of casos.filter((x) => x.prohibido)) {
      const bytes = leerFoto(c);
      for (const p of c.prohibido!) expect(bytes.includes(Buffer.from(p, 'utf8')), `${c.fichero}: ${p}`).toBe(true);
    }
  });

  it('cubre los casos mínimos de contracts/casos-compartidos.md', () => {
    const porFichero = new Map(casos.map((c) => [c.fichero, c]));
    const veredicto = (f: string) => porFichero.get(f)?.esperado;
    expect(veredicto('simple-vp8.webp')).toBe('valida');
    expect(veredicto('simple-vp8l.webp')).toBe('valida');
    expect(veredicto('vp8x-alfa.webp')).toBe('valida');
    expect(veredicto('con-exif-gps.webp')).toBe('valida');
    expect(veredicto('con-iccp.webp')).toBe('valida');
    for (const f of [
      'animada.webp',
      'png-disfrazado.webp',
      'jpeg-disfrazado.webp',
      'riff-tamano-erroneo.webp',
      'trozo-fuera.webp',
      'cortada.webp',
      'vacia.webp',
      'vp8-sin-codigo-inicio.webp',
      'dimension-cero.webp',
      'dimension-grande.webp',
    ]) {
      expect(veredicto(f), f).toBe('invalid_photo');
    }
    // La etiqueta GPS del EXIF (0x8825, en little-endian) está en el fichero con EXIF.
    const exif = trozos(leerFoto(porFichero.get('con-exif-gps.webp')!))!.find((t) => t.nombre === 'EXIF')!;
    expect(exif.datos.includes(Buffer.from([0x25, 0x88]))).toBe(true);
  });
});
