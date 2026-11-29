// Ids deterministas de excepciones y completados (T008, data-model.md "Ids deterministas"): los
// vectores `uuidV5` de la batería compartida se generaron con `apps/api/src/sync/ids.ts`.
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/domain/ids.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';

import 'occurrences/bateria.dart';

void main() {
  final vectores = mapas(leerBateria()['uuidV5']);

  test('la batería trae vectores uuidV5 de los dos tipos', () {
    expect(vectores.map((v) => v['kind']).toSet(), {'exception', 'completion'});
  });

  for (final v in vectores) {
    test('${v['kind']} ${v['taskId']} ${v['occurrenceDate']}', () {
      final taskId = v['taskId'] as String;
      final fecha = LocalDate.parse(v['occurrenceDate'] as String);
      final id = switch (v['kind']) {
        'exception' => exceptionId(taskId, fecha),
        'completion' => completionId(taskId, fecha),
        final otro => throw FormatException('kind desconocido: $otro'),
      };
      expect(id, v['id']);
    });
  }
}
