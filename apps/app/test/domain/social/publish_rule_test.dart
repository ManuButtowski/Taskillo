// Regla de publicar (spec 009, T013; research R2) contra **todos** los casos compartidos de
// `packages/contrato/casos/privacidad.json` → `publicar` (principio VIII). Se lee el fichero del
// contrato, no una copia: la regla del servidor (`apps/api/src/posts/publish-rule.ts`) lee los mismos.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/domain/social/publish_rule.dart';

final File _fichero = File(
  '${Directory.current.path}/../../packages/contrato/casos/privacidad.json',
);

void main() {
  final datos = jsonDecode(_fichero.readAsStringSync()) as Map<String, Object?>;
  final casos = (datos['publicar']! as List).cast<Map<String, Object?>>();

  test('el fichero tiene casos de los dos resultados', () {
    expect(casos.length, greaterThanOrEqualTo(7));
    expect(casos.map((c) => c['esperado']).toSet(), {true, false});
  });

  // T035: la regla no recibe lo social del autor (decisión 11): con lo social
  // apagado se publica igual. Los casos con `autorSocial: false` lo fijan.
  test('hay casos con lo social del autor apagado, de los dos resultados', () {
    final apagados = casos.where((c) => c['autorSocial'] == false);
    expect(apagados.map((c) => c['esperado']).toSet(), {true, false});
  });

  for (final caso in casos) {
    test(caso['nombre']! as String, () {
      final tarea = caso['tarea']! as Map<String, Object?>;
      final g = caso['grupo'] as Map<String, Object?>?;
      final facts = PublishFacts(
        taskAlive: tarea['viva']! as bool,
        group: g == null
            ? null
            : PublishGroup(
                alive: g['vivo']! as bool,
                visible: g['visible']! as bool,
              ),
      );
      expect(canOfferPublish(facts), caso['esperado']);
    });
  }
}
