// Texto de un comentario antes de enviarlo (spec 009, T015 y T020; QA del bloque 1, leve 2, y del
// bloque 3, hallazgo 3). Dart puro. El servidor rechaza los caracteres de control salvo `\n` y los
// controles bidireccionales, y trata como vacío un texto sin ningún carácter visible (regla y casos en
// `apps/api/src/lib/text.ts` y `packages/contrato/casos/textos.json`). Un comentario rechazado en el
// `push` haría rechazar el completado entero, así que el cliente envía siempre un texto que el servidor
// acepta: lo que se pega de otra aplicación (`\r\n`, tabuladores, controles de dirección) se limpia aquí.

/// Máximo del comentario de un completado (`COMPLETION_COMMENT_MAX`).
const int kCompletionCommentMax = 200;

/// Máximo del comentario de una publicación (`COMMENT_MAX_CHARS`).
const int kPostCommentMax = 500;

/// Controles bidireccionales de incrustación, anulación o aislamiento
/// (U+202A–U+202E, U+2066–U+2069).
final RegExp bidiControl = RegExp('[\u202a-\u202e\u2066-\u2069]');

/// Caracteres de control salvo el salto de línea (C0, DEL y C1).
final RegExp _controlExceptNewline = RegExp(
  '[\u0000-\u0009\u000b-\u001f\u007f-\u009f]',
);

/// `White_Space` de Unicode.
const List<(int, int)> _whiteSpace = [
  (0x0009, 0x000d),
  (0x0020, 0x0020),
  (0x0085, 0x0085),
  (0x00a0, 0x00a0),
  (0x1680, 0x1680),
  (0x2000, 0x200a),
  (0x2028, 0x2029),
  (0x202f, 0x202f),
  (0x205f, 0x205f),
  (0x3000, 0x3000),
];

/// `Default_Ignorable_Code_Point` de Unicode, más U+2800 (patrón braille en
/// blanco), como `VISIBLE` en el servidor.
const List<(int, int)> _ignorable = [
  (0x00ad, 0x00ad),
  (0x034f, 0x034f),
  (0x061c, 0x061c),
  (0x115f, 0x1160),
  (0x17b4, 0x17b5),
  (0x180b, 0x180f),
  (0x200b, 0x200f),
  (0x202a, 0x202e),
  (0x2060, 0x206f),
  (0x2800, 0x2800),
  (0x3164, 0x3164),
  (0xfe00, 0xfe0f),
  (0xfeff, 0xfeff),
  (0xffa0, 0xffa0),
  (0xfff0, 0xfff8),
  (0x1bca0, 0x1bca3),
  (0x1d173, 0x1d17a),
  (0xe0000, 0xe0fff),
];

bool _inRanges(int c, List<(int, int)> ranges) =>
    ranges.any((r) => c >= r.$1 && c <= r.$2);

/// ¿Tiene al menos un carácter visible? Misma regla que `hasVisibleChar` del
/// servidor.
bool hasVisibleChar(String text) => text.runes.any(
  (c) => !_inRanges(c, _whiteSpace) && !_inRanges(c, _ignorable),
);

/// Texto que se envía para [input]: saltos `\r\n` y `\r` a `\n`, tabuladores a
/// espacio, sin el resto de caracteres de control ni controles
/// bidireccionales, recortado y con [maxLength] caracteres (puntos de código)
/// como mucho. `null` si queda sin ningún carácter visible.
String? normalizeOutgoingComment(String? input, {required int maxLength}) {
  if (input == null) return null;
  var text = input
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .replaceAll('\t', ' ')
      .replaceAll(_controlExceptNewline, '')
      .replaceAll(bidiControl, '')
      .trim();
  if (!hasVisibleChar(text)) return null;
  final runes = text.runes.toList();
  if (runes.length > maxLength) {
    text = String.fromCharCodes(runes.take(maxLength)).trim();
  }
  return text;
}
