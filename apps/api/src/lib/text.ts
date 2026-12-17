// Regla del texto de los comentarios (spec 009, T028; QA bloque 3, hallazgo 3; casos en
// packages/contrato/casos/textos.json). Pura; la usan el comentario de una publicación
// (`normalizeCommentBody`, posts/comments.ts) y el del completado (`CompletionComment`, sync/schemas.ts).
// - Un texto sin ningún carácter visible al quitar los de `White_Space` y `Default_Ignorable_Code_Point`
//   (espacio de anchura cero, unión de palabras, rellenos hangul, BOM, guion blando, marcas de dirección o
//   selectores de variante solos, el patrón braille en blanco U+2800…) cuenta como vacío. Un control
//   bidireccional se comprueba antes: solo, el texto es inválido y no vacío.
// - Los controles bidireccionales de incrustación, anulación o aislamiento (U+202A–U+202E, U+2066–U+2069)
//   se rechazan: hacen que un texto se pinte invertido y suplante a otro. U+200E y U+200F (marcas de
//   dirección) se admiten: las necesitan el árabe y el hebreo y no anulan la dirección.
// El resto de caracteres de formato se guardan tal cual (la familia con ZWJ sigue valiendo).

/**
 * Un carácter que no es espacio, ni ignorable por defecto, ni U+2800 (patrón braille en blanco: un símbolo
 * que se pinta vacío, truco conocido de texto en blanco; QA de la segunda revisión del bloque 3).
 */
const VISIBLE = /[^\p{White_Space}\p{Default_Ignorable_Code_Point}\u2800]/u;

/** Controles bidireccionales de incrustación, anulación o aislamiento. */
export const BIDI_CONTROL = /[\u202a-\u202e\u2066-\u2069]/u;

/** ¿Tiene al menos un carácter visible? */
export function hasVisibleChar(text: string): boolean {
  return VISIBLE.test(text);
}
