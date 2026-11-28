// Motor de ocurrencias en Dart (T008, data-model.md "Motor de ocurrencias", research R3). La
// especificación es la batería compartida `packages/contrato/casos/ocurrencias.json`: un `test` por
// caso, igual que el motor TS (`apps/api/test/occurrences/engine.test.ts`).
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';

import 'occurrences/bateria.dart';

LocalDate _d(String s) => LocalDate.parse(s);

const _id = '00000000-0000-4000-8000-000000000001';

void main() {
  final bateria = leerBateria();
  final casos = mapas(bateria['casos']);

  group('motor de ocurrencias: batería compartida', () {
    test('la batería tiene casos de las 8 categorías', () {
      final categorias =
          casos.map((c) => c['categoria'] as int).toSet().toList()..sort();
      expect(categorias, [1, 2, 3, 4, 5, 6, 7, 8]);
    });

    for (final caso in casos) {
      test('[${caso['categoria']}] ${caso['nombre']}', () {
        final rango = caso['rango'] as Map<String, Object?>;
        final salida = occurrences(
          EngineInput(
            tasks: mapas(caso['tareas']).map(tareaDesdeJson).toList(),
            exceptions: mapas(caso['excepciones'])
                .map(excepcionDesdeJson)
                .toList(),
            completions: mapas(caso['completados'])
                .map(completadoDesdeJson)
                .toList(),
          ),
          DateRange(_d(rango['desde'] as String), _d(rango['hasta'] as String)),
          switch (caso['modo']) {
            'belongs' => RangeMode.belongs,
            'touches' => RangeMode.touches,
            final otro => throw FormatException('modo desconocido: $otro'),
          },
        );
        expect(salida.map(ocurrenciaAJson).toList(), caso['esperado']);
      });
    }
  });

  group('isOccurrence', () {
    test('una tarea no recurrente no tiene ocurrencias de regla', () {
      expect(
        isOccurrence(
          EngineTask(id: _id, scheduledDate: _d('2026-12-01')),
          _d('2026-12-01'),
        ),
        isFalse,
      );
    });

    test('respeta el inicio y el fin de la regla', () {
      final t = EngineTask(
        id: _id,
        recurrenceType: RecurrenceType.daily,
        recurrenceStartDate: _d('2026-12-01'),
        recurrenceEndDate: _d('2026-12-03'),
      );
      expect(isOccurrence(t, _d('2026-11-30')), isFalse);
      expect(isOccurrence(t, _d('2026-12-01')), isTrue);
      expect(isOccurrence(t, _d('2026-12-03')), isTrue);
      expect(isOccurrence(t, _d('2026-12-04')), isFalse);
    });

    test('semanal usa el día ISO (lunes = 1, domingo = 7)', () {
      final t = EngineTask(
        id: _id,
        recurrenceType: RecurrenceType.weekly,
        recurrenceDays: [1, 7],
        recurrenceStartDate: _d('2026-11-01'),
      );
      expect(isOccurrence(t, _d('2026-11-30')), isTrue); // lunes
      expect(isOccurrence(t, _d('2026-11-29')), isTrue); // domingo
      expect(isOccurrence(t, _d('2026-12-01')), isFalse); // martes
    });

    test('mensual el 31 cae en el último día de los meses cortos', () {
      final t = EngineTask(
        id: _id,
        recurrenceType: RecurrenceType.monthly,
        recurrenceDays: [31],
        recurrenceStartDate: _d('2027-01-01'),
      );
      expect(isOccurrence(t, _d('2027-02-28')), isTrue);
      expect(isOccurrence(t, _d('2027-04-30')), isTrue);
      expect(isOccurrence(t, _d('2027-05-30')), isFalse);
      expect(isOccurrence(t, _d('2027-05-31')), isTrue);
    });

    test('recurrente sin fecha de inicio no tiene ocurrencias', () {
      final t = EngineTask(id: _id, recurrenceType: RecurrenceType.daily);
      expect(isOccurrence(t, _d('2026-12-01')), isFalse);
      expect(
        occurrences(
          EngineInput(tasks: [t]),
          DateRange(_d('2026-12-01'), _d('2026-12-31')),
          RangeMode.belongs,
        ),
        isEmpty,
      );
    });
  });

  group('undated', () {
    test(
      'devuelve solo las tareas sin fecha ni recurrencia, con su estado',
      () {
        final sinFecha = EngineTask(
          id: '00000000-0000-4000-8000-00000000000a',
          groupId: '00000000-0000-4000-8000-0000000000f1',
        );
        final otraSinFecha = EngineTask(
          id: '00000000-0000-4000-8000-00000000000b',
        );
        final puntual = EngineTask(
          id: '00000000-0000-4000-8000-00000000000c',
          scheduledDate: _d('2026-12-01'),
        );
        final diaria = EngineTask(
          id: '00000000-0000-4000-8000-00000000000d',
          recurrenceType: RecurrenceType.daily,
          recurrenceStartDate: _d('2026-12-01'),
        );
        final r = undated(
          EngineInput(
            tasks: [otraSinFecha, puntual, sinFecha, diaria],
            completions: [
              EngineCompletion(
                taskId: sinFecha.id,
                occurrenceDate: _d('2026-11-28'),
              ),
            ],
          ),
        );
        expect(r.map((u) => (u.taskId, u.groupId, u.done)).toList(), [
          (sinFecha.id, sinFecha.groupId, true),
          (otraSinFecha.id, null, false),
        ]);
      },
    );
  });
}
