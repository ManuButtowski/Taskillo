import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Reglas sobre los propios tests (principio IX).
void main() {
  // QA del bloque 6 de la 005, hallazgo 3: un test de widget que compara con
  // el reloj de pared falla al azar con la máquina cargada. En los tests de
  // widget se comprueban fotogramas (`pump`) y el reloj simulado; los
  // milisegundos reales van al banco de rendimiento (`benchmark/`).
  test('ningún fichero con tests de widget mide el reloj de pared', () {
    final infractores = <String>[];
    for (final f in Directory('test').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('_test.dart')) continue;
      if (f.path.endsWith('reglas_de_tests_test.dart')) continue;
      final texto = f.readAsStringSync();
      final esDeWidget =
          texto.contains('testWidgets(') || texto.contains('pruebaDeVista(');
      if (esDeWidget && texto.contains('Stopwatch')) infractores.add(f.path);
    }
    expect(infractores, isEmpty);
  });
}
