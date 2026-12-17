// Guardia de la documentación (QA de cierre de la 008, hallazgo 2): T026 dejó `docs/especificacion.md`
// con un bloque SQL cortado y §5.3 a §8 duplicadas (un `String.replace` de JavaScript interpretó el
// `$'` de una expresión regular). Cada `docs/*.md` no repite un encabezado `##` o `###` y cierra
// todos sus bloques de código.
import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';

const DOCS = join(import.meta.dirname, '../../../docs');

/** Encabezados `##` y `###` repetidos y si queda un bloque ``` sin cerrar. */
function revisarMarkdown(texto: string): { repetidos: string[]; bloqueAbierto: boolean } {
  const vistos = new Set<string>();
  const repetidos: string[] = [];
  let enBloque = false;
  for (const linea of texto.split(/\r?\n/)) {
    if (/^\s*```/.test(linea)) {
      enBloque = !enBloque;
      continue;
    }
    if (enBloque) continue;
    const m = /^(##|###) (.+?)\s*$/.exec(linea);
    if (!m) continue;
    const clave = `${m[1]} ${m[2]}`;
    if (vistos.has(clave)) repetidos.push(clave);
    vistos.add(clave);
  }
  return { repetidos, bloqueAbierto: enBloque };
}

describe('docs/*.md', () => {
  const ficheros = readdirSync(DOCS).filter((f) => f.endsWith('.md'));

  it('hay documentos que revisar', () => {
    expect(ficheros).toContain('especificacion.md');
  });

  for (const f of ficheros) {
    it(`${f}: sin encabezados repetidos ni bloques de código sin cerrar`, () => {
      expect(revisarMarkdown(readFileSync(join(DOCS, f), 'utf8'))).toEqual({ repetidos: [], bloqueAbierto: false });
    });
  }
});

describe('la guardia detecta', () => {
  it('un encabezado repetido', () => {
    expect(revisarMarkdown('## 5\n### 5.5. A\ntexto\n### 5.5. A\n').repetidos).toEqual(['### 5.5. A']);
  });

  it('un bloque de código sin cerrar', () => {
    expect(revisarMarkdown('## A\n```sql\nCREATE TABLE t (\n').bloqueAbierto).toBe(true);
  });

  it('no cuenta lo que hay dentro de un bloque de código', () => {
    expect(revisarMarkdown('## A\n```md\n## A\n```\n')).toEqual({ repetidos: [], bloqueAbierto: false });
  });
});
