// T016: reparto puro del Cuadrante semanal (data-model.md "week_layout.dart", research R11).
// Reutiliza `sliceForDay` y `layoutColumns` de `day_layout.dart`: aquí se prueba que la
// semana los aplica día a día y que no sale del rango pedido.
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/schedule/week_layout.dart';

LocalDate _d(String s) => LocalDate.parse(s);

/// Ocurrencia con el fin calculado como lo hace el motor.
Occurrence _occ(String fecha, {int? start, int? duration, String id = 'a'}) {
  final date = _d(fecha);
  LocalDate? endDate;
  int? endTime;
  if (start != null && duration != null) {
    final end = date.epochDay * 1440 + start + duration;
    endDate = LocalDate.fromEpochDay(end ~/ 1440);
    endTime = end % 1440;
  }
  return Occurrence(
    taskId: id,
    occurrenceDate: date,
    date: date,
    startTime: start,
    durationMinutes: start == null ? null : duration,
    endDate: endDate,
    endTime: endTime,
    moved: false,
    done: false,
    groupId: null,
  );
}

void main() {
  group('weekOf', () {
    test('de lunes a domingo, siete días seguidos', () {
      final s = weekOf(_d('2026-12-09')); // miércoles
      expect(s, hasLength(7));
      expect(s.first, _d('2026-12-07'));
      expect(s.last, _d('2026-12-13'));
      expect(s.map((d) => d.isoWeekday).toList(), [1, 2, 3, 4, 5, 6, 7]);
    });

    test('un lunes y un domingo dan su misma semana', () {
      expect(weekOf(_d('2026-12-07')).first, _d('2026-12-07'));
      expect(weekOf(_d('2026-12-13')).first, _d('2026-12-07'));
    });

    test('semana que cruza mes y año empieza en lunes', () {
      final s = weekOf(_d('2027-01-01')); // viernes
      expect(s.first, _d('2026-12-28'));
      expect(s.last, _d('2027-01-03'));
      final m = weekOf(_d('2027-03-01')); // lunes
      expect(m.first, _d('2027-03-01'));
      final f = weekOf(_d('2027-02-28')); // domingo
      expect((f.first, f.last), (_d('2027-02-22'), _d('2027-02-28')));
    });
  });

  group('weekRange', () {
    test('es el lunes y el domingo de la semana: el motor no mira fuera', () {
      expect(weekRange(_d('2026-12-09')), (_d('2026-12-07'), _d('2026-12-13')));
      expect(weekRange(_d('2027-01-01')), (_d('2026-12-28'), _d('2027-01-03')));
    });
  });

  group('layoutWeek', () {
    final semana = weekOf(_d('2026-12-07'));

    test('un bloque cae en su día y los demás días quedan vacíos', () {
      final r = layoutWeek([
        _occ('2026-12-10', start: 16 * 60, duration: 60),
      ], semana);
      expect(r.keys.toList(), semana);
      expect(r[_d('2026-12-10')]!.slices.single.startMinute, 960);
      for (final d in semana) {
        if (d != _d('2026-12-10')) expect(r[d]!.slices, isEmpty);
      }
    });

    test('23:00 con 120 min el domingo: sale el domingo, no el lunes de la '
        'semana siguiente', () {
      final r = layoutWeek([
        _occ('2026-12-13', start: 1380, duration: 120),
      ], semana);
      final dom = r[_d('2026-12-13')]!.slices.single;
      expect((dom.startMinute, dom.endMinute), (1380, 1440));
      expect(dom.intoNextDay, isTrue);
      expect(r.containsKey(_d('2026-12-14')), isFalse);
      expect(r.length, 7);
    });

    test('23:00 con 120 min el sábado: sábado y domingo', () {
      final r = layoutWeek([
        _occ('2026-12-12', start: 1380, duration: 120),
      ], semana);
      final sab = r[_d('2026-12-12')]!.slices.single;
      final dom = r[_d('2026-12-13')]!.slices.single;
      expect((sab.startMinute, sab.endMinute), (1380, 1440));
      expect((dom.startMinute, dom.endMinute), (0, 60));
      expect(dom.fromPreviousDay, isTrue);
    });

    test('semana que cruza el año: 31-12 23:00 con 120 min sale jueves y '
        'viernes 1-1', () {
      final s = weekOf(_d('2027-01-01'));
      final r = layoutWeek([
        _occ('2026-12-31', start: 1380, duration: 120),
      ], s);
      final jue = r[_d('2026-12-31')]!.slices.single;
      final vie = r[_d('2027-01-01')]!.slices.single;
      expect((jue.startMinute, jue.endMinute), (1380, 1440));
      expect((vie.startMinute, vie.endMinute), (0, 60));
      expect(vie.fromPreviousDay, isTrue);
    });

    test('lo que empezó el domingo anterior sale el lunes', () {
      final r = layoutWeek([
        _occ('2026-12-06', start: 1380, duration: 120),
      ], semana);
      final lun = r[_d('2026-12-07')]!.slices.single;
      expect((lun.startMinute, lun.endMinute), (0, 60));
      expect(r.containsKey(_d('2026-12-06')), isFalse);
    });

    test('solapes por día como en day_layout; otro día no cuenta', () {
      final r = layoutWeek([
        _occ('2026-12-09', start: 600, duration: 90, id: 'a'),
        _occ('2026-12-09', start: 660, duration: 60, id: 'b'),
        _occ('2026-12-10', start: 600, duration: 90, id: 'c'),
      ], semana);
      final mie = r[_d('2026-12-09')]!.layout.placed;
      expect(mie.map((p) => p.column).toList(), [0, 1]);
      expect(mie.every((p) => p.columns == 2), isTrue);
      final jue = r[_d('2026-12-10')]!.layout.placed.single;
      expect((jue.column, jue.columns), (0, 1));
    });

    test('más solapes que maxColumns van al recuento "+N" de su día', () {
      final r = layoutWeek([
        for (var i = 0; i < 4; i++)
          _occ('2026-12-08', start: 600, duration: 60, id: 't$i'),
      ], semana, maxColumns: 2);
      final mar = r[_d('2026-12-08')]!.layout;
      expect(mar.placed.where((p) => !p.hidden), hasLength(2));
      expect(mar.overflowGroups.single.count, 2);
    });

    test('las marcas se conservan en slices y no crean columna', () {
      final r = layoutWeek([
        _occ('2026-12-09', start: 600, duration: 60, id: 'a'),
        _occ('2026-12-09', start: 615, id: 'm'),
      ], semana);
      final mie = r[_d('2026-12-09')]!;
      expect(mie.slices, hasLength(2));
      expect(mie.marks.single.occurrence.taskId, 'm');
      expect(mie.layout.placed.single.columns, 1);
    });

    test('las ocurrencias sin hora no salen en el eje', () {
      final r = layoutWeek([_occ('2026-12-09')], semana);
      expect(r[_d('2026-12-09')]!.slices, isEmpty);
    });

    test('28-3-2027 (cambio de hora): mismos minutos de reloj', () {
      final s = weekOf(_d('2027-03-28'));
      expect(s.first, _d('2027-03-22'));
      final r = layoutWeek([
        _occ('2027-03-28', start: 120, duration: 120, id: 'a'),
        _occ('2027-03-27', start: 1380, duration: 300, id: 'b'),
      ], s);
      final dom = r[_d('2027-03-28')]!.slices;
      final a = dom.firstWhere((x) => x.occurrence.taskId == 'a');
      final b = dom.firstWhere((x) => x.occurrence.taskId == 'b');
      expect((a.startMinute, a.endMinute), (120, 240));
      expect((b.startMinute, b.endMinute), (0, 240));
    });

    test('ocurrencias fuera de la semana se ignoran', () {
      final r = layoutWeek([
        _occ('2026-12-01', start: 600, duration: 60),
        _occ('2026-12-20', start: 600, duration: 60),
      ], semana);
      expect(r.values.every((d) => d.slices.isEmpty), isTrue);
    });
  });

  group('dayFromDx', () {
    test('cada columna da su índice, con los bordes en el día siguiente', () {
      expect(dayFromDx(0, 100), 0);
      expect(dayFromDx(99.9, 100), 0);
      expect(dayFromDx(100, 100), 1);
      expect(dayFromDx(350, 100), 3);
      expect(dayFromDx(699.9, 100), 6);
    });

    test('negativo y más allá del 7.º día quedan acotados a 0 y 6', () {
      expect(dayFromDx(-5, 100), 0);
      expect(dayFromDx(700, 100), 6);
      expect(dayFromDx(5000, 100), 6);
    });

    test('NaN, infinito o ancho nulo no lanzan', () {
      expect(dayFromDx(double.nan, 100), 0);
      expect(dayFromDx(double.infinity, 100), 6);
      expect(dayFromDx(double.negativeInfinity, 100), 0);
      expect(dayFromDx(50, 0), 0);
    });
  });
}
