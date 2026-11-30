// T002: lógica pura del cuadrante (data-model.md "day_layout.dart", SC-004).
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/schedule/day_layout.dart';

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

DaySlice _slice(String id, int start, int? end) => DaySlice(
  occurrence: _occ('2026-12-01', id: id),
  startMinute: start,
  endMinute: end,
  fromPreviousDay: false,
  intoNextDay: false,
);

void main() {
  group('sliceForDay', () {
    test('10:00 con 90 min -> 600-690', () {
      final s = sliceForDay(
        _occ('2026-12-01', start: 600, duration: 90),
        _d('2026-12-01'),
      )!;
      expect(s.startMinute, 600);
      expect(s.endMinute, 690);
      expect(s.fromPreviousDay, isFalse);
      expect(s.intoNextDay, isFalse);
    });

    test('23:00 con 120 min cruza la medianoche (SC-004)', () {
      final o = _occ('2026-12-01', start: 1380, duration: 120);
      final d1 = sliceForDay(o, _d('2026-12-01'))!;
      expect((d1.startMinute, d1.endMinute), (1380, 1440));
      expect(d1.intoNextDay, isTrue);
      expect(d1.fromPreviousDay, isFalse);
      final d2 = sliceForDay(o, _d('2026-12-02'))!;
      expect((d2.startMinute, d2.endMinute), (0, 60));
      expect(d2.fromPreviousDay, isTrue);
      expect(d2.intoNextDay, isFalse);
      expect(sliceForDay(o, _d('2026-12-03')), isNull);
      expect(sliceForDay(o, _d('2026-11-30')), isNull);
    });

    test('acabar justo a medianoche no invade el día siguiente', () {
      final o = _occ('2026-12-01', start: 1380, duration: 60);
      final d1 = sliceForDay(o, _d('2026-12-01'))!;
      expect(d1.endMinute, 1440);
      expect(d1.intoNextDay, isFalse);
      expect(sliceForDay(o, _d('2026-12-02')), isNull);
    });

    test('cruce de fin de mes y de año', () {
      final mes = _occ('2026-10-31', start: 1380, duration: 120);
      expect(sliceForDay(mes, _d('2026-11-01'))!.endMinute, 60);
      final anio = _occ('2026-12-31', start: 1380, duration: 120);
      final s = sliceForDay(anio, _d('2027-01-01'))!;
      expect((s.startMinute, s.endMinute), (0, 60));
      expect(s.fromPreviousDay, isTrue);
    });

    test('cambio de hora: mismos minutos de reloj', () {
      for (final f in ['2027-03-28', '2027-10-31']) {
        final s = sliceForDay(_occ(f, start: 120, duration: 120), _d(f))!;
        expect((s.startMinute, s.endMinute), (120, 240));
      }
      final noche = sliceForDay(
        _occ('2027-03-27', start: 1380, duration: 300),
        _d('2027-03-28'),
      )!;
      expect((noche.startMinute, noche.endMinute), (0, 240));
    });

    test('hora sin duración -> marca', () {
      final o = _occ('2026-12-01', start: 480);
      final s = sliceForDay(o, _d('2026-12-01'))!;
      expect(s.startMinute, 480);
      expect(s.endMinute, isNull);
      expect(sliceForDay(o, _d('2026-12-02')), isNull);
    });

    test('sin hora -> null', () {
      expect(sliceForDay(_occ('2026-12-01'), _d('2026-12-01')), isNull);
    });
  });

  group('layoutColumns', () {
    test('un bloque solo ocupa una columna', () {
      final r = layoutColumns([_slice('a', 600, 660)], maxColumns: 4);
      expect(r.placed.single.column, 0);
      expect(r.placed.single.columns, 1);
      expect(r.overflowGroups, isEmpty);
    });

    test('dos bloques que se solapan -> dos columnas', () {
      final r = layoutColumns([
        _slice('a', 600, 690),
        _slice('b', 660, 720),
      ], maxColumns: 4);
      expect(r.placed.map((p) => p.column).toList(), [0, 1]);
      expect(r.placed.every((p) => p.columns == 2), isTrue);
    });

    test('tres en cadena: A solapa B, B solapa C, A no solapa C', () {
      final r = layoutColumns([
        _slice('a', 600, 660),
        _slice('b', 630, 720),
        _slice('c', 700, 760),
      ], maxColumns: 4);
      final por = {for (final p in r.placed) p.slice.occurrence.taskId: p};
      expect(por['a']!.column, 0);
      expect(por['b']!.column, 1);
      expect(por['c']!.column, 0); // libre desde que acaba A
      expect(r.placed.every((p) => p.columns == 2), isTrue);
      for (final x in r.placed) {
        for (final y in r.placed) {
          if (identical(x, y)) continue;
          final pisan =
              x.slice.startMinute < y.slice.endMinute! &&
              y.slice.startMinute < x.slice.endMinute!;
          if (pisan) expect(x.column, isNot(y.column));
        }
      }
    });

    test('bloques consecutivos no se solapan', () {
      final r = layoutColumns([
        _slice('a', 600, 660),
        _slice('b', 660, 720),
      ], maxColumns: 4);
      expect(r.placed.every((p) => p.column == 0 && p.columns == 1), isTrue);
    });

    test('las marcas no crean columna', () {
      final r = layoutColumns([
        _slice('a', 600, 700),
        _slice('m', 630, null),
      ], maxColumns: 4);
      expect(r.placed, hasLength(1));
      expect(r.placed.single.columns, 1);
    });

    test(
      'más de maxColumns -> sobrantes en overflowGroups con su recuento',
      () {
        final r = layoutColumns([
          for (var i = 0; i < 6; i++) _slice('t$i', 600, 700),
        ], maxColumns: 4);
        expect(r.placed.where((p) => !p.hidden), hasLength(4));
        expect(r.placed.where((p) => p.hidden), hasLength(2));
        expect(
          r.placed.where((p) => !p.hidden).every((p) => p.columns == 4),
          isTrue,
        );
        expect(r.overflowGroups, hasLength(1));
        expect(r.overflowGroups.single.count, 2);
        expect(r.overflowGroups.single.slices, hasLength(2));
      },
    );

    test('grupos de solapamiento separados son independientes', () {
      final r = layoutColumns([
        _slice('a', 600, 660),
        _slice('b', 600, 660),
        _slice('c', 900, 960),
      ], maxColumns: 4);
      final c = r.placed.firstWhere((p) => p.slice.occurrence.taskId == 'c');
      expect((c.column, c.columns), (0, 1));
    });

    test('un grupo corto tras uno largo no se une a él', () {
      final r = layoutColumns([
        _slice('a', 600, 900),
        _slice('b', 960, 990),
        _slice('c', 975, 1000),
      ], maxColumns: 4);
      final por = {for (final p in r.placed) p.slice.occurrence.taskId: p};
      expect(por['a']!.columns, 1);
      expect(por['b']!.columns, 2);
      expect(por['c']!.columns, 2);
    });
  });

  group('overlapsWith', () {
    test('devuelve los bloques que se solapan y respeta los bordes', () {
      final slices = [_slice('a', 600, 660), _slice('b', 720, 780)];
      expect(overlapsWith(slices, 630, 60).map((s) => s.occurrence.taskId), [
        'a',
      ]);
      expect(overlapsWith(slices, 660, 60), isEmpty); // consecutivo
      expect(overlapsWith(slices, 540, 60), isEmpty);
      expect(overlapsWith(slices, 640, 100), hasLength(2));
    });

    test('una marca dentro de un bloque no cuenta', () {
      expect(overlapsWith([_slice('m', 630, null)], 600, 120), isEmpty);
    });
  });

  group('minuteFromDy', () {
    test('redondea a 15 min', () {
      const h = 56.0;
      expect(minuteFromDy(h * 10, h), 600);
      expect(minuteFromDy(h * 10 + 2, h), 600); // ~2 min
      expect(minuteFromDy(h * 10.2, h), 615); // 10:12 -> 10:15
      expect(minuteFromDy(h * 10.25, h), 615);
      expect(minuteFromDy(h * 10.4, h), 630); // 24 min -> 30
    });

    test('límites 0 y 1425', () {
      expect(minuteFromDy(-30, 56), 0);
      expect(minuteFromDy(56.0 * 24, 56), 1425);
      expect(minuteFromDy(56.0 * 24 + 500, 56), 1425);
      expect(minuteFromDy(56.0 * 23.9, 56), 1425);
    });

    test("NaN e infinito no lanzan", () {
      expect(minuteFromDy(double.nan, 56), 0);
      expect(minuteFromDy(double.infinity, 56), 1425);
      expect(minuteFromDy(double.negativeInfinity, 56), 0);
    });
  });
}
