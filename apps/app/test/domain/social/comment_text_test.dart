// Texto de un comentario antes de enviarlo (spec 009, T015; QA del bloque 1, leve 2, y del bloque 3,
// hallazgo 3) contra **todos** los casos de `packages/contrato/casos/textos.json`: lo que el cliente
// envía tras normalizar es lo que el servidor acepta. Columna `completado`: un texto → el cliente envía
// ese mismo texto; `null` → envía null; `invalido` → envía null o un texto que cumple la regla del
// servidor (se reproduce aquí: sin controles salvo `\n`, sin controles bidireccionales, recortado y con
// algún carácter visible).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/domain/social/comment_text.dart';

final File _fichero = File(
  '${Directory.current.path}/../../packages/contrato/casos/textos.json',
);

String _c(int code) => String.fromCharCode(code);

/// Regla del servidor para un comentario ya recortado (`CompletionComment`,
/// `normalizeCommentBody`).
bool _serverAccepts(String text, int max) =>
    text == text.trim() &&
    text.runes.length <= max &&
    hasVisibleChar(text) &&
    !bidiControl.hasMatch(text) &&
    !text.runes.any((r) => (r < 32 && r != 10) || (r >= 0x7f && r <= 0x9f));

void main() {
  final datos = jsonDecode(_fichero.readAsStringSync()) as Map<String, Object?>;
  final casos = (datos['casos']! as List).cast<Map<String, Object?>>();

  test('el fichero tiene casos de las tres respuestas del completado', () {
    expect(casos.length, greaterThanOrEqualTo(10));
    final tipos = casos.map((c) {
      final v = c['completado'];
      return v == null ? 'null' : (v == 'invalido' ? 'invalido' : 'texto');
    }).toSet();
    expect(tipos, {'null', 'invalido', 'texto'});
  });

  for (final caso in casos) {
    test('textos.json: ${caso['nombre']}', () {
      final entrada = caso['entrada']! as String;
      final esperado = caso['completado'];
      final enviado = normalizeOutgoingComment(
        entrada,
        maxLength: kCompletionCommentMax,
      );
      if (esperado == 'invalido') {
        if (enviado != null) {
          expect(
            _serverAccepts(enviado, kCompletionCommentMax),
            isTrue,
            reason: jsonEncode(enviado),
          );
        }
      } else {
        expect(enviado, esperado);
      }
      // El de la publicación sigue la misma regla.
      final enPublicacion = normalizeOutgoingComment(
        entrada,
        maxLength: kPostCommentMax,
      );
      if (enPublicacion != null) {
        expect(_serverAccepts(enPublicacion, kPostCommentMax), isTrue);
      }
    });
  }

  test('un comentario pegado con CRLF sale con saltos \\n', () {
    expect(
      normalizeOutgoingComment(
        'Primera línea\r\nSegunda\rTercera\r\n',
        maxLength: kCompletionCommentMax,
      ),
      'Primera línea\nSegunda\nTercera',
    );
  });

  test('quita los controles bidireccionales y el resto de controles', () {
    final texto = 'ab${_c(0x202e)}cd${_c(0x2066)}e${_c(0x2069)}\tf${_c(7)}g';
    expect(
      normalizeOutgoingComment(texto, maxLength: kCompletionCommentMax),
      'abcde fg',
    );
    expect(
      normalizeOutgoingComment(_c(0x202e), maxLength: kCompletionCommentMax),
      isNull,
    );
  });

  test('sin ningún carácter visible es null; null sigue null', () {
    for (final t in [
      '',
      '   ',
      _c(0x200b),
      '${_c(0x2800)} ${_c(0x3164)}',
      '\r\n\t',
    ]) {
      expect(
        normalizeOutgoingComment(t, maxLength: kCompletionCommentMax),
        isNull,
        reason: jsonEncode(t),
      );
    }
    expect(normalizeOutgoingComment(null, maxLength: 200), isNull);
  });

  test('recorta a la longitud máxima en puntos de código', () {
    final largo = '${'a' * 199}😀😀';
    final r = normalizeOutgoingComment(largo, maxLength: kCompletionCommentMax)!;
    expect(r.runes.length, 200);
    expect(r.endsWith('😀'), isTrue);
  });

  test('las mismas reglas de visibilidad que el servidor', () {
    expect(hasVisibleChar('a'), isTrue);
    expect(hasVisibleChar('${_c(0x200b)}${_c(0xfeff)}${_c(0x00ad)}'), isFalse);
    expect(hasVisibleChar('👨‍👩‍👧'), isTrue);
  });
}
