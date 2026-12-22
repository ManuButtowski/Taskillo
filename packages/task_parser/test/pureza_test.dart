import 'dart:io';

import 'package:test/test.dart';

/// El código de [texto] sin comentarios (los comentarios pueden nombrar
/// `DateTime.now` o `dart:io` para explicar por qué no se usan).
String sinComentarios(String texto) => texto
    .replaceAll(RegExp(r'/\*.*?\*/', dotAll: true), '')
    .replaceAll(RegExp(r'(^|\s)//.*$', multiLine: true), r'$1');

/// Lo que `lib/` no puede usar: el reloj, ficheros ni Flutter.
Set<String> violaciones(String texto) {
  final codigo = sinComentarios(texto);
  return {
    if (RegExp(r'DateTime\s*\.\s*now').hasMatch(codigo)) 'DateTime.now',
    if (RegExp(
      r'''^\s*(?:import|export)\s+['"]dart:io['"]''',
      multiLine: true,
    ).hasMatch(codigo))
      'dart:io',
    if (RegExp(
      r'''^\s*(?:import|export)\s+['"]package:flutter\b''',
      multiLine: true,
    ).hasMatch(codigo))
      'package:flutter',
  };
}

/// Guardia (principio IX): `lib/` no lee el reloj, ficheros ni Flutter.
void main() {
  test('lib/ no usa DateTime.now, dart:io ni package:flutter', () {
    final ficheros = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();
    expect(ficheros, isNotEmpty);
    final fallos = <String>[];
    for (final f in ficheros) {
      for (final v in violaciones(f.readAsStringSync())) {
        fallos.add('${f.path}: $v');
      }
    }
    expect(fallos, isEmpty);
  });

  group('la guardia mira el código, no los comentarios', () {
    test('un comentario que nombra lo prohibido no salta', () {
      expect(
        violaciones('// no usa dart:io ni DateTime.now\nvar a = 1;'),
        isEmpty,
      );
      expect(
        violaciones('/// DateTime.now() no, package:flutter tampoco'),
        isEmpty,
      );
      expect(violaciones('/* import \'dart:io\'; */ var a = 1;'), isEmpty);
      expect(violaciones('var a = 1; // DateTime.now'), isEmpty);
    });

    test('el código que lo usa sí salta', () {
      expect(violaciones('final a = DateTime.now();'), {'DateTime.now'});
      expect(violaciones('final a = DateTime\n  .now();'), {'DateTime.now'});
      expect(violaciones("import 'dart:io';"), {'dart:io'});
      expect(violaciones('export "dart:io";'), {'dart:io'});
      expect(violaciones("import 'package:flutter/material.dart';"), {
        'package:flutter',
      });
      expect(violaciones("// ok\nimport 'package:flutter/widgets.dart';"), {
        'package:flutter',
      });
    });
  });
}
