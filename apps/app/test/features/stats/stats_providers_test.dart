// Providers de estadísticas (spec 007, T014; research R3, R5 y R12) con los providers reales y
// una base drift en memoria: solo se sustituyen la base, las preferencias, el reloj y la sesión.
import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/data/generated/models/user.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/auth/auth_providers.dart';
import 'package:taskillo/features/groups/groups_providers.dart';
import 'package:taskillo/features/stats/gamification_repository.dart';
import 'package:taskillo/features/stats/stats_providers.dart';
import 'package:taskillo/features/stats/stats_queries.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';

import '../../support/fakes.dart';

class _Sesion extends SessionController {
  _Sesion(this.zona);

  final String zona;

  @override
  SessionState build() => SessionActive(
    User.fromJson({...usuarioEjemplo().toJson(), 'timezone': zona}),
  );
}

/// Instante UTC de [hora]:[minuto] en Madrid (invierno, UTC+1) del día [d].
DateTime _madrid(LocalDate d, int hora, [int minuto = 0]) => DateTime.utc(
  d.year,
  d.month,
  d.day,
  hora,
  minuto,
).subtract(const Duration(hours: 1));

void main() {
  setUpAll(initTimeZones);

  final hoy = LocalDate(2026, 12, 15);
  final ayer = hoy.addDays(-1);

  late AppDatabase db;
  late SharedPreferences prefs;
  late DateTime ahora;
  var n = 0;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    ahora = _madrid(hoy, 12);
    n = 0;
  });

  ProviderContainer contenedor({String zona = 'Europe/Madrid'}) {
    final c = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        sharedPreferencesProvider.overrideWithValue(prefs),
        onLocalChangeProvider.overrideWithValue(() {}),
        clockProvider.overrideWithValue(() => ahora),
        sessionProvider.overrideWith(() => _Sesion(zona)),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  /// Escucha [p] y devuelve el siguiente valor que cumple [cumple].
  Future<T> valor<T>(
    ProviderContainer c,
    ProviderListenable<AsyncValue<T>> p, [
    bool Function(T)? cumple,
  ]) {
    final listo = Completer<T>();
    final sub = c.listen<AsyncValue<T>>(p, (_, v) {
      final x = v.value;
      if (x != null && !listo.isCompleted && (cumple?.call(x) ?? true)) {
        listo.complete(x);
      }
    }, fireImmediately: true);
    return listo.future
        .timeout(const Duration(seconds: 5))
        .whenComplete(sub.close);
  }

  /// Un completado confirmado por el servidor el día [dia].
  Future<void> confirmado(String taskId, LocalDate dia) {
    n++;
    return db
        .into(db.taskCompletions)
        .insert(
          TaskCompletionsCompanion.insert(
            id: 'c$n',
            taskId: taskId,
            occurrenceDate: dia.toString(),
            completedAt: _madrid(dia, 9).millisecondsSinceEpoch,
            pointsAwarded: const Value(1),
            cupDate: Value(dia.toString()),
          ),
        );
  }

  Future<String> tareaDeHoy(ProviderContainer c) async {
    final t = await c
        .read(tasksRepositoryProvider)
        .create(TaskValues(title: 'Leer', scheduledDate: hoy));
    return t.id;
  }

  test('completar actualiza el resumen y la racha', () async {
    final c = contenedor();
    final id = await tareaDeHoy(c);

    final vacio = await valor(c, statsSummaryProvider);
    expect((vacio.cups, vacio.completed, vacio.currentStreak), (0, 0, 0));

    await c.read(tasksRepositoryProvider).complete(id);

    final s = await valor(c, statsSummaryProvider, (s) => s.completed == 1);
    expect(s.cups, 1);
    expect((s.currentStreak, s.longestStreak), (1, 1));
    expect(s.provisional, isTrue);
  });

  test('un provisional que hace llegar hoy a la meta marca la racha; al '
      'confirmar, la marca desaparece', () async {
    final c = contenedor();
    await confirmado('vieja', ayer);
    final id = await tareaDeHoy(c);

    final antes = await valor(c, statsSummaryProvider);
    expect((antes.currentStreak, antes.streakProvisional), (1, false));

    await c.read(tasksRepositoryProvider).complete(id);
    final estimada = await valor(
      c,
      statsSummaryProvider,
      (s) => s.completed == 2,
    );
    expect((estimada.currentStreak, estimada.longestStreak), (2, 2));
    expect(estimada.streakProvisional, isTrue);

    // El servidor lo confirma (resultado del push).
    await (db.update(db.taskCompletions)
          ..where((t) => t.pointsAwarded.isNull()))
        .write(const TaskCompletionsCompanion(pointsAwarded: Value(1)));
    final confirmada = await valor(
      c,
      statsSummaryProvider,
      (s) => !s.provisional,
    );
    expect(
      (confirmada.currentStreak, confirmada.streakProvisional),
      (2, false),
    );
  });

  test('cambiar de día a medianoche cierra el día anterior', () async {
    ahora = _madrid(hoy, 23, 59);
    final c = contenedor();
    await confirmado('t', ayer);

    final a2359 = await valor(c, statsSummaryProvider);
    expect((a2359.currentStreak, a2359.longestStreak), (1, 1));

    // 00:01 del día siguiente: "hoy" (sin copas) queda cerrado y rompe.
    ahora = _madrid(hoy.addDays(1), 0, 1);
    c.invalidate(currentDayProvider);
    final a0001 = await valor(
      c,
      statsSummaryProvider,
      (s) => s.currentStreak == 0,
    );
    expect(a0001.longestStreak, 1);
    expect(c.read(statsTodayProvider), hoy.addDays(1));
  });

  test('la meta diaria de la copia de ajustes se aplica a la racha', () async {
    await prefs.setString(
      kGamificationKey,
      jsonEncode({
        'dailyCupCap': 20,
        'streakGoals': [
          {'effectiveFrom': '2026-12-01', 'goal': 2},
        ],
      }),
    );
    final c = contenedor();
    await confirmado('t', ayer);

    final s = await valor(c, statsSummaryProvider);
    expect((s.cups, s.currentStreak, s.longestStreak), (1, 0, 0));
  });

  // QA del bloque 3 de la 007, hallazgo 1. cableado: statsQueriesProvider
  group('statsQueriesProvider usa el tope y la zona vigentes', () {
    Future<void> provisional(String id, DateTime instante, {String? dia}) => db
        .into(db.taskCompletions)
        .insert(
          TaskCompletionsCompanion.insert(
            id: id,
            taskId: 't',
            occurrenceDate: '2026-12-15',
            completedAt: instante.millisecondsSinceEpoch,
            cupDate: Value(dia),
          ),
        );

    test('el tope de la copia de ajustes (2) limita la estimación', () async {
      await prefs.setString(
        kGamificationKey,
        jsonEncode({'dailyCupCap': 2, 'streakGoals': <Object?>[]}),
      );
      final c = contenedor();
      for (var i = 0; i < 3; i++) {
        await provisional('p$i', _madrid(hoy, 9, i), dia: hoy.toString());
      }

      final s = await valor(c, statsSummaryProvider);
      expect((s.cups, s.completed), (2, 3));
      expect(s.streakProvisional, isTrue);
      final mes = await valor(c, statsMonthProvider);
      expect(mes.total.cups, 2);
      // Las consultas del provider real usan el mismo tope.
      expect((await c.read(statsQueriesProvider).total()).cups, 2);
    });

    test('una fila sin día de copas toma el de la zona del perfil', () async {
      final c = contenedor(zona: 'Pacific/Pago_Pago');
      // 01:00 UTC del 15 = 14:00 del 14 en Pago Pago (UTC-11).
      await provisional('p', DateTime.utc(2026, 12, 15, 1));

      final mes = await valor(c, statsMonthProvider);
      expect(mes.days.keys, [LocalDate(2026, 12, 14)]);
      final q = c.read(statsQueriesProvider);
      final dias = await q.dailyTotals(
        from: LocalDate(2026, 12, 1),
        to: LocalDate(2026, 12, 31),
      );
      expect(dias.keys, [LocalDate(2026, 12, 14)]);
    });
  });

  // Guardia del cableado (QA del bloque 3 de la 007): "hoy" de las
  // estadísticas es el del reloj de la app en la zona del perfil. Con un
  // reloj lejos de la fecha real, un "hoy" fijo o del reloj del dispositivo
  // no pasaría. cableado: statsTodayProvider statsSummaryProvider
  // cableado: statsMonthAnchorProvider statsYearAnchorProvider
  // cableado: statsRankingProvider currentDayProvider
  test('hoy, mes, año, ranking y racha siguen el reloj de la app', () async {
    final otroHoy = LocalDate(2025, 6, 11); // miércoles
    ahora = _madrid(otroHoy, 12);
    final c = contenedor();
    await confirmado('t', otroHoy.addDays(-1)); // martes de esa semana
    await confirmado('t', otroHoy.addDays(-7)); // la semana anterior

    expect(c.read(statsTodayProvider), otroHoy);
    expect(c.read(statsMonthAnchorProvider), (year: 2025, month: 6));
    expect(c.read(statsYearAnchorProvider), 2025);
    final s = await valor(c, statsSummaryProvider);
    expect((s.currentStreak, s.longestStreak), (1, 1));
    c.read(statsRankingPeriodProvider.notifier).set(StatsPeriod.week);
    final semana = await valor(c, statsRankingProvider);
    expect(semana.single.stats.cups, 1);
    final mes = await valor(c, statsMonthProvider);
    expect((mes.year, mes.month, mes.total.cups), (2025, 6, 2));
  });

  group('mes, año, ranking y filtro', () {
    Future<void> datos() async {
      await db
          .into(db.taskGroups)
          .insert(
            TaskGroupsCompanion.insert(
              id: 'ga',
              name: 'Casa',
              colorHex: '#3366FF',
              sortOrder: 0,
            ),
          );
      await db
          .into(db.tasks)
          .insert(
            TasksCompanion.insert(
              id: 'ta',
              title: 'A',
              groupId: const Value('ga'),
            ),
          );
      await confirmado('ta', hoy);
      await confirmado('ta', LocalDate(2026, 11, 20));
      await confirmado('tn', LocalDate(2026, 12, 3));
    }

    test('el mes y el año abren en el periodo actual, con semanas', () async {
      final c = contenedor();
      await datos();

      final mes = await valor(c, statsMonthProvider);
      expect((mes.year, mes.month), (2026, 12));
      expect(mes.total.cups, 2);
      expect(mes.weeks.fold(0, (s, w) => s + w.stats.cups), 2);
      expect(mes.weeks.first.range.from, LocalDate(2026, 12, 1));

      final ano = await valor(c, statsYearProvider);
      expect(ano.year, 2026);
      expect((ano.months[10].cups, ano.months[11].cups), (1, 2));
      expect(ano.total.cups, 3);
    });

    test('mes anterior y siguiente, sin pasar del actual', () async {
      final c = contenedor();
      await datos();
      final mesNotifier = c.read(statsMonthAnchorProvider.notifier);

      mesNotifier.next();
      expect(c.read(statsMonthAnchorProvider), (year: 2026, month: 12));
      mesNotifier.previous();
      expect(c.read(statsMonthAnchorProvider), (year: 2026, month: 11));
      final nov = await valor(c, statsMonthProvider, (m) => m.month == 11);
      expect(nov.total.cups, 1);

      final anoNotifier = c.read(statsYearAnchorProvider.notifier);
      anoNotifier.next();
      expect(c.read(statsYearAnchorProvider), 2026);
      anoNotifier.previous();
      expect(c.read(statsYearAnchorProvider), 2025);
    });

    test(
      'el filtro de grupo cambia mes y año, pero no el ranking de mis grupos',
      () async {
        final c = contenedor();
        await datos();
        c.read(statsGroupFilterProvider.notifier).set(const NoGroup());

        final mes = await valor(c, statsMonthProvider);
        expect(mes.total.cups, 1);
        final ano = await valor(c, statsYearProvider);
        expect(ano.total.cups, 1);
        // Un ranking con un solo grupo no tiene sentido: sigue con todos.
        final ranking = await valor(c, statsRankingProvider);
        expect(ranking.length, greaterThan(1));
        expect(ranking.any((g) => g.groupId == null), isTrue);
      },
    );

    test('el ranking abre en "Siempre" y cambia de periodo', () async {
      final c = contenedor();
      await datos();
      expect(c.read(statsRankingPeriodProvider), StatsPeriod.allTime);

      final siempre = await valor(c, statsRankingProvider);
      expect(
        {for (final g in siempre) g.groupId: g.stats.cups},
        {'ga': 2, null: 1},
      );

      c.read(statsRankingPeriodProvider.notifier).set(StatsPeriod.week);
      final semana = await valor(c, statsRankingProvider, (l) => l.length == 1);
      expect(semana.single.groupId, 'ga');
    });

    test('el modo Mes/Año es estado y abre en Mes', () {
      final c = contenedor();
      expect(c.read(statsChartModeProvider), StatsChartMode.month);
      c.read(statsChartModeProvider.notifier).set(StatsChartMode.year);
      expect(c.read(statsChartModeProvider), StatsChartMode.year);
    });

    test('un completado nuevo actualiza el mes', () async {
      final c = contenedor();
      await datos();
      await valor(c, statsMonthProvider);
      await confirmado('ta', LocalDate(2026, 12, 10));
      final mes = await valor(c, statsMonthProvider, (m) => m.total.cups == 3);
      expect(mes.days[LocalDate(2026, 12, 10)]!.cups, 1);
    });
  });
}
