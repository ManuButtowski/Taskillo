// T003: lógica pura del calendario (data-model.md "calendar_grid.dart", §6.3).
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/schedule/calendar_grid.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';

LocalDate _d(String s) => LocalDate.parse(s);

TaskOccurrence _to(
  String id,
  String fecha, {
  String? grupo,
  int? start,
  int? duration,
}) {
  final date = _d(fecha);
  LocalDate? endDate;
  int? endTime;
  if (start != null && duration != null) {
    final end = date.epochDay * 1440 + start + duration;
    endDate = LocalDate.fromEpochDay(end ~/ 1440);
    endTime = end % 1440;
  }
  return TaskOccurrence(
    LocalTask(id: id, title: id, groupId: grupo),
    Occurrence(
      taskId: id,
      occurrenceDate: date,
      date: date,
      startTime: start,
      durationMinutes: duration,
      endDate: endDate,
      endTime: endTime,
      moved: false,
      done: false,
      groupId: grupo,
    ),
  );
}

void main() {
  _anclaDeSemana();
  group('monthGrid', () {
    test('diciembre de 2026: 42 días desde un lunes', () {
      final g = monthGrid(_d('2026-12-15'));
      expect(g, hasLength(42));
      expect(g.first, _d('2026-11-30'));
      expect(g.first.isoWeekday, 1);
      expect(g.last, _d('2027-01-10'));
    });

    test('febrero de 2028 (bisiesto) incluye el 29 y empieza en lunes', () {
      final g = monthGrid(_d('2028-02-10'));
      expect(g, hasLength(42));
      expect(g.first.isoWeekday, 1);
      expect(g.first, _d('2028-01-31'));
      expect(g, contains(_d('2028-02-29')));
    });

    test('un mes que empieza en lunes no añade una semana previa', () {
      final g = monthGrid(_d('2027-02-20')); // 1-2-2027 es lunes
      expect(g.first, _d('2027-02-01'));
      expect(g, hasLength(42));
    });

    test('días consecutivos sin saltos', () {
      final g = monthGrid(_d('2027-03-01'));
      for (var i = 1; i < g.length; i++) {
        expect(g[i].epochDay - g[i - 1].epochDay, 1);
      }
    });
  });

  group('weekDays', () {
    test('de lunes a domingo', () {
      final w = weekDays(_d('2026-12-09'));
      expect(w.first, _d('2026-12-07'));
      expect(w.last, _d('2026-12-13'));
      expect(w, hasLength(7));
    });

    test('un domingo pertenece a la semana que acaba en él', () {
      final w = weekDays(_d('2026-12-13'));
      expect(w.first, _d('2026-12-07'));
    });

    test('cruza de mes y de año', () {
      final w = weekDays(_d('2026-12-31'));
      expect(w.first, _d('2026-12-28'));
      expect(w.last, _d('2027-01-03'));
    });
  });

  group('dotsByDay', () {
    final rango = DateRange(_d('2026-12-01'), _d('2026-12-31'));

    test('dos grupos el mismo día -> dos puntos en orden de aparición', () {
      final m = dotsByDay([
        _to('a', '2026-12-10', grupo: 'g2'),
        _to('b', '2026-12-10', grupo: 'g1'),
        _to('c', '2026-12-10', grupo: 'g2'),
      ], rango);
      final d = m[_d('2026-12-10')]!;
      expect(d.groupIds, ['g2', 'g1']);
      expect(d.overflow, 0);
      expect(d.count, 3);
    });

    test('más de 4 grupos -> 4 puntos y overflow', () {
      final m = dotsByDay([
        for (var i = 0; i < 6; i++) _to('t$i', '2026-12-10', grupo: 'g$i'),
      ], rango);
      final d = m[_d('2026-12-10')]!;
      expect(d.groupIds, ['g0', 'g1', 'g2', 'g3']);
      expect(d.overflow, 2);
      expect(d.count, 6);
    });

    test('sin grupo -> un punto neutro (null), una sola vez', () {
      final m = dotsByDay([
        _to('a', '2026-12-10'),
        _to('b', '2026-12-10'),
      ], rango);
      expect(m[_d('2026-12-10')]!.groupIds, [null]);
    });

    test('un día sin tareas no aparece', () {
      expect(
        dotsByDay([_to('a', '2026-12-10')], rango)[_d('2026-12-11')],
        isNull,
      );
    });

    test('cruza la medianoche el último día del mes: punto en los dos', () {
      final m = dotsByDay([
        _to('a', '2026-12-31', grupo: 'g', start: 1380, duration: 120),
      ], DateRange(_d('2026-12-01'), _d('2027-01-10')));
      expect(m[_d('2026-12-31')]!.groupIds, ['g']);
      expect(m[_d('2027-01-01')]!.groupIds, ['g']);
      expect(m[_d('2027-01-02')], isNull);
    });

    test('acabar justo a medianoche no pone punto al día siguiente', () {
      final m = dotsByDay([
        _to('a', '2026-12-10', start: 1380, duration: 60),
      ], rango);
      expect(m[_d('2026-12-11')], isNull);
    });

    test('lo que cae fuera del rango no cuenta', () {
      final m = dotsByDay([
        _to('a', '2026-11-30', grupo: 'g', start: 1380, duration: 120),
      ], rango);
      expect(m[_d('2026-12-01')]!.groupIds, ['g']);
      expect(m[_d('2026-11-30')], isNull);
    });

    test('lunes y jueves a las 18:00 con el motor real (§6.3)', () {
      final inicio = _d('2026-12-01');
      final rangoDos = DateRange(inicio, _d('2027-01-31'));
      final lunesSaltado = _d('2026-12-14');
      final input = EngineInput(
        tasks: [
          EngineTask(
            id: 'r',
            groupId: 'g',
            startTime: 1080,
            recurrenceType: RecurrenceType.weekly,
            recurrenceDays: const [1, 4],
            recurrenceStartDate: inicio,
          ),
        ],
        exceptions: [
          EngineException(
            taskId: 'r',
            occurrenceDate: lunesSaltado,
            kind: ExceptionKind.skip,
          ),
        ],
        completions: const [],
      );
      final occs = [
        for (final o in occurrences(input, rangoDos, RangeMode.touches))
          TaskOccurrence(LocalTask(id: 'r', title: 'r', groupId: 'g'), o),
      ];
      final m = dotsByDay(occs, rangoDos);
      for (var d = rangoDos.from.epochDay; d <= rangoDos.to.epochDay; d++) {
        final dia = LocalDate.fromEpochDay(d);
        final toca =
            (dia.isoWeekday == 1 || dia.isoWeekday == 4) && dia != lunesSaltado;
        expect(m.containsKey(dia), toca, reason: '$dia');
      }
      expect(m.containsKey(lunesSaltado), isFalse);
    });
  });

  group('addMonths', () {
    test('31-3 + 1 mes es 30-4', () {
      expect(addMonths(_d('2027-03-31'), 1), _d('2027-04-30'));
    });

    test('29-2-2028 + 12 meses es 28-2-2029', () {
      expect(addMonths(_d('2028-02-29'), 12), _d('2029-02-28'));
    });

    test('31-1 + 1 mes cae en el último día de febrero', () {
      expect(addMonths(_d('2027-01-31'), 1), _d('2027-02-28'));
      expect(addMonths(_d('2028-01-31'), 1), _d('2028-02-29'));
    });

    test('cruza el año hacia delante y hacia atrás', () {
      expect(addMonths(_d('2026-12-15'), 1), _d('2027-01-15'));
      expect(addMonths(_d('2027-01-15'), -1), _d('2026-12-15'));
      expect(addMonths(_d('2027-03-31'), -13), _d('2026-02-28'));
    });
  });
}

void _anclaDeSemana() {
  group('anclaAlPasarASemana (V3)', () {
    test('la fecha seleccionada, si está en el mes visible', () {
      expect(
        anclaAlPasarASemana(
          visible: _d('2027-04-10'),
          seleccionada: _d('2027-04-21'),
          hoy: _d('2027-04-02'),
        ),
        _d('2027-04-21'),
      );
    });

    test('si la seleccionada es de otro mes, hoy si está en el mes visible', () {
      expect(
        anclaAlPasarASemana(
          visible: _d('2027-04-10'),
          seleccionada: _d('2027-03-30'),
          hoy: _d('2027-04-14'),
        ),
        _d('2027-04-14'),
      );
    });

    test('sin selección, hoy si está en el mes visible', () {
      expect(
        anclaAlPasarASemana(
          visible: _d('2027-03-25'),
          seleccionada: null,
          hoy: _d('2027-03-10'),
        ),
        _d('2027-03-10'),
      );
    });

    test('si no, la primera semana del mes (mes siguiente desde el 30-11)', () {
      final a = anclaAlPasarASemana(
        visible: _d('2027-12-30'),
        seleccionada: null,
        hoy: _d('2027-11-30'),
      );
      expect(a, _d('2027-12-01'));
      expect(weekDays(a).first, _d('2027-11-29'));
    });

    test('el mismo día de otro año no cuenta como el mes visible', () {
      expect(
        anclaAlPasarASemana(
          visible: _d('2028-03-15'),
          seleccionada: _d('2027-03-20'),
          hoy: _d('2027-03-10'),
        ),
        _d('2028-03-01'),
      );
    });
  });
}
