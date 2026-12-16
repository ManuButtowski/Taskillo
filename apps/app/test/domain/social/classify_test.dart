// Clase de una tarea para quien mira el cuadrante (spec 008, T019; research R3, R12) contra
// **todos** los casos compartidos de `packages/contrato/casos/privacidad.json` → `clasificacion`
// (principio VIII). Se lee el fichero del contrato, no una copia: el motor de la API lee los mismos.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/domain/social/classify.dart';

final File _fichero = File(
  '${Directory.current.path}/../../packages/contrato/casos/privacidad.json',
);

void main() {
  final datos = jsonDecode(_fichero.readAsStringSync()) as Map<String, Object?>;
  final casos = (datos['clasificacion']! as List).cast<Map<String, Object?>>();

  test('el fichero tiene casos de las tres clases', () {
    expect(casos.map((c) => c['esperado']).toSet(), {
      'visible',
      'busy',
      'hidden',
    });
  });

  for (final caso in casos) {
    test(caso['nombre']! as String, () {
      final g = caso['grupo'] as Map<String, Object?>?;
      final grupo = g == null
          ? null
          : ClassifyGroup(
              alive: g['vivo']! as bool,
              visible: g['visible']! as bool,
              mode: PrivateScheduleMode.fromJson(g['modo']! as String),
            );
      expect(classifyTask(grupo).name, caso['esperado']);
    });
  }

  test('un modo desconocido no se lee', () {
    expect(() => PrivateScheduleMode.fromJson('OTRO'), throwsFormatException);
  });
}
