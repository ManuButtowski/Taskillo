// Guardia de caracteres invisibles en el código (spec 009, corrección tras la segunda revisión del QA del
// bloque 3; principio IX). Un control bidireccional literal en el código (Trojan Source, CVE-2021-42574)
// cambia lo que se lee respecto de lo que se ejecuta, y un carácter invisible literal en un caso compartido o
// en un test no se ve al revisarlo. Ya pasó: los escapes \u de BIDI_CONTROL (src/lib/text.ts), de
// textos.json y de comment-text.test.ts acabaron como caracteres literales al escribir los ficheros. Se
// escriben siempre como escapes. Se permiten la unión de anchura cero (U+200D) y los selectores de variante
// (U+FE00-U+FE0F), que van dentro de los emojis.
import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';

const ROOT = fileURLToPath(new URL('../../../', import.meta.url));
const DIRS = ['apps/api/src', 'apps/api/test', 'apps/api/scripts', 'apps/api/drizzle', 'packages/contrato', 'apps/app/lib', 'apps/app/test', 'apps/app/android/app/src'];
const SKIP = new Set(['node_modules', 'dist', 'build', '.dart_tool', '.gradle']);
const EXTENSIONS = /\.(ts|js|json|dart|kt|kts|sql|ya?ml|arb)$/;

const cp = (...n: number[]) => String.fromCodePoint(...n);
/** Formato (Cf) salvo U+200D, espacios distintos del espacio, uso privado, separadores de línea y párrafo, rellenos y braille en blanco. */
const FORBIDDEN = new RegExp(
  `[\\p{Cf}\\p{Zs}\\p{Co}${cp(0x2028, 0x2029, 0x3164, 0xffa0, 0x115f, 0x1160, 0x2800)}]`,
  'gu',
);
const ALLOWED = new Set([' ', cp(0x200d)]);

export function invisibleChars(text: string): string[] {
  return [...text.matchAll(FORBIDDEN)]
    .map((m) => m[0])
    .filter((c) => !ALLOWED.has(c))
    .map((c) => `U+${c.codePointAt(0)!.toString(16).toUpperCase().padStart(4, '0')}`);
}

function files(dir: string): string[] {
  let entries;
  try {
    entries = readdirSync(dir, { withFileTypes: true });
  } catch {
    return [];
  }
  return entries.flatMap((e) => {
    if (SKIP.has(e.name)) return [];
    const p = join(dir, e.name);
    if (e.isDirectory()) return files(p);
    return EXTENSIONS.test(e.name) ? [p] : [];
  });
}

describe('sin caracteres invisibles ni controles bidireccionales literales en el código', () => {
  it('el detector se prueba a sí mismo', () => {
    expect(invisibleChars(`const r = /[${cp(0x202a)}-${cp(0x202e)}]/u;`)).toEqual(['U+202A', 'U+202E']);
    expect(invisibleChars(`'${cp(0x200b)}' '${cp(0x2066)}x${cp(0x2069)}' '${cp(0x3164)}' '${cp(0x2800)}' '${cp(0xa0)}' '${cp(0xfeff)}'`)).toEqual([
      'U+200B',
      'U+2066',
      'U+2069',
      'U+3164',
      'U+2800',
      'U+00A0',
      'U+FEFF',
    ]);
    // Los emojis con unión de anchura cero y selector de variante, y los escapes, valen.
    expect(invisibleChars(`'${cp(0x1f468, 0x200d, 0x1f469)}' '${cp(0x1f44d, 0xfe0f)}' '\\u202e' "\\u200b"`)).toEqual([]);
  });

  it('ningún fichero de código, test, migración o caso compartido los lleva', () => {
    const all = DIRS.flatMap((d) => files(join(ROOT, d)));
    expect(all.length).toBeGreaterThan(300);
    expect(all.some((f) => f.endsWith('textos.json'))).toBe(true);
    const found = all.flatMap((f) => {
      const chars = invisibleChars(readFileSync(f, 'utf8'));
      return chars.length ? [`${f.slice(ROOT.length)}: ${[...new Set(chars)].join(' ')}`] : [];
    });
    expect(found).toEqual([]);
  });
});
