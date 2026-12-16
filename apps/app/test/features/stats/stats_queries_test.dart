// Consultas de estadísticas sobre la base local (spec 007, T013; research R5, R6 y R12).
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/stats/stats_queries.dart';

LocalDate _d(String s) => LocalDate.parse(s);

void main() {
  late AppDatabase db;
  late StatsQueries q;
  var n = 0;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    q = StatsQueries(db, cap: 20, timeZone: 'Europe/Madrid');
    n = 0;
  });

  tearDown(() => db.close());

  Future<void> grupo(String id, String nombre, {String color = '#3366FF'}) => db
      .into(db.taskGroups)
      .insert(
        TaskGroupsCompanion.insert(
          id: id,
          name: nombre,
          colorHex: color,
          sortOrder: 0,
        ),
      );

  Future<void> tarea(String id, {String? groupId}) => db
      .into(db.tasks)
      .insert(
        TasksCompanion.insert(id: id, title: id, groupId: Value(groupId)),
      );

  /// Un completado del día [dia] a la hora [hora] (UTC). [points] nulo =
  /// provisional.
  Future<void> completado(
    String taskId,
    String dia, {
    int? points = 1,
    int hora = 10,
    int minuto = 0,
    bool sinCupDate = false,
  }) {
    final f = _d(dia);
    n++;
    return db
        .into(db.taskCompletions)
        .insert(
          TaskCompletionsCompanion.insert(
            id: 'c${n.toString().padLeft(5, '0')}',
            taskId: taskId,
            occurrenceDate: dia,
            completedAt: DateTime.utc(
              f.year,
              f.month,
              f.day,
              hora,
              minuto,
            ).millisecondsSinceEpoch,
            pointsAwarded: Value(points),
            cupDate: Value(sinCupDate ? null : dia),
          ),
        );
  }

  /// Grupos "A" y "B", una tarea en cada uno, otra sin grupo, otra borrada
  /// (no está en la base) y otra de un grupo borrado.
  Future<void> escenario() async {
    await grupo('ga', 'A');
    await grupo('gb', 'B');
    await tarea('ta', groupId: 'ga');
    await tarea('tb', groupId: 'gb');
    await tarea('tn');
    await tarea('tg', groupId: 'g-borrado');
    await completado('ta', '2026-12-01');
    await completado('ta', '2026-12-02');
    await completado('tb', '2026-12-02', hora: 11);
    await completado('tn', '2026-12-03');
    await completado('t-borrada', '2026-12-03', hora: 12);
    await completado('tg', '2026-12-04');
    // Un día provisional: dos de A sin confirmar y una de B confirmada.
    await completado('ta', '2026-12-05', points: null, hora: 8);
    await completado('ta', '2026-12-05', points: null, hora: 9);
    await completado('tb', '2026-12-05', hora: 10);
  }

  group('grupo efectivo (R6)', () {
    test('la suma de grupos y "Sin grupo" es el total global', () async {
      await escenario();

      final global = await q.total();
      final grupos = await q.groupTotals();

      expect(global.cups, 9);
      expect(global.completed, 9);
      expect(grupos.fold(0, (s, g) => s + g.stats.cups), global.cups);
      expect(grupos.fold(0, (s, g) => s + g.stats.completed), global.completed);
      final porId = {for (final g in grupos) g.groupId: g.stats.cups};
      expect(porId, {'ga': 4, 'gb': 2, null: 3});
    });

    test('nombre y color del grupo vivo; "Sin grupo" sin nombre', () async {
      await escenario();
      final grupos = await q.groupTotals();
      final a = grupos.firstWhere((g) => g.groupId == 'ga');
      expect((a.name, a.colorHex), ('A', '#3366FF'));
      final sin = grupos.firstWhere((g) => g.groupId == null);
      expect((sin.name, sin.colorHex), (null, null));
    });

    test('ordenado por copas, de más a menos', () async {
      await escenario();
      final grupos = await q.groupTotals();
      expect([for (final g in grupos) g.groupId], ['ga', null, 'gb']);
    });

    test('mover una tarea de grupo mueve sus copas pasadas (FR-014)', () async {
      await escenario();
      await (db.update(db.tasks)..where((t) => t.id.equals('ta'))).write(
        const TasksCompanion(groupId: Value('gb')),
      );

      final porId = {
        for (final g in await q.groupTotals()) g.groupId: g.stats.cups,
      };
      expect(porId, {'gb': 6, null: 3});
    });

    test(
      'borrar el grupo deja sus copas en "Sin grupo" sin perderlas',
      () async {
        await escenario();
        await (db.delete(db.taskGroups)..where((g) => g.id.equals('gb'))).go();

        final porId = {
          for (final g in await q.groupTotals()) g.groupId: g.stats.cups,
        };
        expect(porId, {'ga': 4, null: 5});
        expect((await q.total()).cups, 9);
      },
    );

    test(
      'borrar la tarea deja sus copas en "Sin grupo" sin perderlas',
      () async {
        await escenario();
        await (db.delete(db.tasks)..where((t) => t.id.equals('ta'))).go();

        final porId = {
          for (final g in await q.groupTotals()) g.groupId: g.stats.cups,
        };
        expect(porId, {'gb': 2, null: 7});
        expect((await q.total()).cups, 9);
      },
    );
  });

  group('filtro de grupo', () {
    test('por grupo y "Sin grupo" en todas las consultas', () async {
      await escenario();

      const a = OneGroup('ga');
      expect((await q.total(filter: a)).cups, 4);
      expect((await q.total(filter: const NoGroup())).cups, 3);
      expect(
        (await q.dailyTotals(
          from: _d('2026-12-01'),
          to: _d('2026-12-31'),
          filter: a,
        )).map((k, v) => MapEntry(k.toString(), v.cups)),
        {'2026-12-01': 1, '2026-12-02': 1, '2026-12-05': 2},
      );
      expect((await q.monthlyTotals(2026, filter: a))[11].cups, 4);
      expect(
        [for (final g in await q.groupTotals(filter: a)) g.groupId],
        ['ga'],
      );
      expect(
        (await q.monthlyTotals(2026, filter: const NoGroup()))[11].cups,
        3,
      );
    });

    test('el tope se reparte con todo el día, no solo con el grupo', () async {
      await grupo('ga', 'A');
      await tarea('ta', groupId: 'ga');
      await tarea('tn');
      // 15 sin grupo antes y 10 de A después, todo provisional: copas 20 =
      // 15 sin grupo + 5 de A.
      for (var i = 0; i < 15; i++) {
        await completado('tn', '2026-12-10', points: null, hora: 6, minuto: i);
      }
      for (var i = 0; i < 10; i++) {
        await completado('ta', '2026-12-10', points: null, hora: 9, minuto: i);
      }

      expect((await q.total(filter: const OneGroup('ga'))).cups, 5);
      expect((await q.total(filter: const NoGroup())).cups, 15);
      expect((await q.total()).cups, 20);
      expect((await q.total(filter: const OneGroup('ga'))).completed, 10);
    });
  });

  group('copas, completadas y provisionales', () {
    test(
      'por encima del tope cuentan en completadas y no en copas (FR-005)',
      () async {
        await tarea('t');
        for (var i = 0; i < 22; i++) {
          await completado(
            't',
            '2026-12-07',
            points: i < 20 ? 1 : 0,
            minuto: i,
          );
        }
        for (var i = 0; i < 22; i++) {
          await completado('t', '2026-12-08', points: null, minuto: i);
        }

        final dias = await q.dailyTotals(
          from: _d('2026-12-01'),
          to: _d('2026-12-31'),
        );
        final confirmado = dias[_d('2026-12-07')]!;
        final estimado = dias[_d('2026-12-08')]!;
        expect(
          (confirmado.cups, confirmado.completed, confirmado.provisional),
          (20, 22, false),
        );
        expect(
          (estimado.cups, estimado.completed, estimado.provisional),
          (20, 22, true),
        );
        expect(estimado.confirmedCups, 0);
        expect((await q.total()).cups, 40);
        expect((await q.total()).completed, 44);
      },
    );

    test(
      'día con provisionales: estimación, lo confirmado aparte y bandera',
      () async {
        await escenario();
        final dias = await q.dailyTotals(
          from: _d('2026-12-01'),
          to: _d('2026-12-31'),
        );
        final d5 = dias[_d('2026-12-05')]!;
        expect((d5.cups, d5.confirmedCups, d5.completed), (3, 1, 3));
        expect(d5.provisional, isTrue);
        expect(dias[_d('2026-12-04')]!.provisional, isFalse);
        expect((await q.total()).provisional, isTrue);
        expect((await q.total()).confirmedCups, 7);
      },
    );

    test(
      'un completado sin día de copas usa el de su hora en la zona',
      () async {
        await tarea('t');
        // 23:30 UTC del 14 = 00:30 del 15 en Madrid.
        await completado(
          't',
          '2026-12-14',
          points: null,
          hora: 23,
          minuto: 30,
          sinCupDate: true,
        );
        final dias = await q.dailyTotals(
          from: _d('2026-12-01'),
          to: _d('2026-12-31'),
        );
        expect(dias.keys, [_d('2026-12-15')]);
        expect(dias.values.single.provisional, isTrue);
      },
    );

    test('desmarcar completados con copa en un día en el tope: estimación y '
        'pendiente (FR-003, FR-015)', () async {
      await tarea('t');
      // 23 completados confirmados: 20 con copa y 3 sin ella.
      for (var i = 0; i < 23; i++) {
        await completado('t', '2026-12-10', points: i < 20 ? 1 : 0, minuto: i);
      }
      var d = (await q.dailyTotals())[_d('2026-12-10')]!;
      expect((d.cups, d.completed, d.provisional), (20, 23, false));
      // Sin conexión se desmarcan 4 de las que tienen copa.
      await (db.delete(db.taskCompletions)
            ..where((c) => c.id.isIn(['c00001', 'c00002', 'c00003', 'c00004'])))
          .go();
      d = (await q.dailyTotals())[_d('2026-12-10')]!;
      expect((d.cups, d.confirmedCups, d.completed), (19, 16, 19));
      expect(d.provisional, isTrue);
      expect((await q.total()).provisional, isTrue);
      expect((await q.total()).cups, 19);
      expect((await q.monthlyTotals(2026))[11].provisional, isTrue);
    });

    test('el rango deja fuera lo de otros días', () async {
      await escenario();
      final dias = await q.dailyTotals(
        from: _d('2026-12-02'),
        to: _d('2026-12-04'),
      );
      expect(dias.keys.map((d) => d.toString()).toList()..sort(), [
        '2026-12-02',
        '2026-12-03',
        '2026-12-04',
      ]);
      final del5 = await q.groupTotals(
        from: _d('2026-12-05'),
        to: _d('2026-12-05'),
      );
      expect(
        {for (final g in del5) g.groupId: g.stats.cups},
        {'ga': 2, 'gb': 1},
      );
    });

    test('sin datos: todo a cero', () async {
      expect((await q.total()).cups, 0);
      expect(await q.groupTotals(), isEmpty);
      expect((await q.monthlyTotals(2026)).every((m) => m.cups == 0), isTrue);
    });
  });

  group('periodos', () {
    test('semanas de lunes a domingo, parciales en los bordes del mes', () {
      final semanas = weeksOfMonth(2026, 12);
      expect(semanas.first.from, _d('2026-12-01'));
      expect(semanas.last.to, _d('2026-12-31'));
      for (final s in semanas) {
        expect(
          s.from == _d('2026-12-01') || s.from.isoWeekday == DateTime.monday,
          isTrue,
          reason: '${s.from}',
        );
        expect(
          s.to == _d('2026-12-31') || s.to.isoWeekday == DateTime.sunday,
          isTrue,
          reason: '${s.to}',
        );
      }
      for (var i = 1; i < semanas.length; i++) {
        expect(semanas[i].from, semanas[i - 1].to.addDays(1));
      }
      // 1-12-2026 es martes: la primera semana es parcial (1-6).
      expect(semanas.first.to, _d('2026-12-06'));
      expect(semanas.length, 5);
    });

    test('las semanas del mes suman el total del mes', () async {
      await tarea('t');
      for (final dia in [
        '2026-11-30', // lunes de la primera semana, en noviembre
        '2026-12-01',
        '2026-12-06',
        '2026-12-07',
        '2026-12-19',
        '2026-12-31',
        '2027-01-01', // misma semana que el 31, en enero
      ]) {
        await completado('t', dia);
      }
      final semanas = weeksOfMonth(2026, 12);
      final dias = await q.dailyTotals(
        from: semanas.first.from,
        to: semanas.last.to,
      );
      final porSemana = [
        for (final s in semanas)
          dias.entries
              .where(
                (e) =>
                    e.key.compareTo(s.from) >= 0 && e.key.compareTo(s.to) <= 0,
              )
              .fold(0, (t, e) => t + e.value.cups),
      ];
      expect(porSemana, [2, 1, 1, 0, 1]);
      expect(
        porSemana.fold(0, (a, b) => a + b),
        (await q.monthlyTotals(2026))[11].cups,
      );
    });

    test('año bisiesto: el 29 de febrero cuenta en febrero', () async {
      await tarea('t');
      await completado('t', '2028-02-28');
      await completado('t', '2028-02-29');
      await completado('t', '2028-03-01');

      final meses = await q.monthlyTotals(2028);
      expect(meses.length, 12);
      expect((meses[1].cups, meses[2].cups), (2, 1));
      final semanas = weeksOfMonth(2028, 2);
      expect(semanas.last.to, _d('2028-02-29'));
      final dias = await q.dailyTotals(
        from: semanas.first.from,
        to: semanas.last.to,
      );
      expect(dias.values.fold(0, (t, s) => t + s.cups), 2);
    });

    test('el año suma sus meses y deja fuera los demás años', () async {
      await tarea('t');
      await completado('t', '2025-12-31');
      await completado('t', '2026-01-01');
      await completado('t', '2026-06-15');
      await completado('t', '2026-12-31');
      await completado('t', '2027-01-01');
      final meses = await q.monthlyTotals(2026);
      expect(meses.fold(0, (t, m) => t + m.cups), 3);
      expect((meses[0].cups, meses[5].cups, meses[11].cups), (1, 1, 1));
    });

    test('periodo del ranking: semana, mes, año en curso e histórico', () {
      final hoy = _d('2026-12-17'); // jueves
      expect(periodRange(StatsPeriod.week, hoy), (
        from: _d('2026-12-14'),
        to: _d('2026-12-20'),
      ));
      expect(periodRange(StatsPeriod.month, hoy), (
        from: _d('2026-12-01'),
        to: _d('2026-12-31'),
      ));
      expect(periodRange(StatsPeriod.year, hoy), (
        from: _d('2026-01-01'),
        to: _d('2026-12-31'),
      ));
      expect(periodRange(StatsPeriod.allTime, hoy), isNull);
      // Una semana que cruza de año.
      expect(periodRange(StatsPeriod.week, _d('2027-01-01')), (
        from: _d('2026-12-28'),
        to: _d('2027-01-03'),
      ));
    });
  });
}
