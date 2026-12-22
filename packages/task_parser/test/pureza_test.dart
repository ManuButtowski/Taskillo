import 'dart:io';

import 'package:test/test.dart';

/// Guardia (principio IX): `lib/` no lee el reloj, ficheros ni Flutter.
void main() {
  test('lib/ no usa DateTime.now, dart:io ni package:flutter', () {
    final prohibidos = {
      'DateTime.now': RegExp(r'DateTime\s*\.\s*now'),
      'dart:io': RegExp(r'''dart:io'''),
      'package:flutter': RegExp(r'package:flutter'),
    };
    final ficheros = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();
    expect(ficheros, isNotEmpty);
    final fallos = <String>[];
    for (final f in ficheros) {
      final texto = f.readAsStringSync();
      prohibidos.forEach((nombre, re) {
        if (re.hasMatch(texto)) fallos.add('${f.path}: $nombre');
      });
    }
    expect(fallos, isEmpty);
  });
}
