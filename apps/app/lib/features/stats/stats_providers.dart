// Providers de estadísticas (spec 007, research R3, R5 y R12): resumen con la racha, mes, año y
// ranking de grupos, con el filtro de grupo, el modo Mes/Año y los periodos como estado. Todo se
// calcula con la base local (sin red, FR-015) y se recalcula cuando cambian los completados, las
// tareas o los grupos.
import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../alarms/time_zones.dart';
import '../../data/local/database.dart';
import '../../domain/cups/streaks.dart';
import '../../domain/occurrences/local_date.dart';
import '../tasks/cup_marks.dart' show dailyCupCapProvider;
import '../tasks/tasks_providers.dart';
import 'gamification_repository.dart';
import 'stats_queries.dart';

/// Hoy en la zona del perfil; cambia a medianoche con la app abierta, como en
/// el Calendario.
final statsTodayProvider = Provider<LocalDate>(
  (ref) => ref.watch(currentDayProvider),
);

/// Consultas con el tope y la zona vigentes.
final statsQueriesProvider = Provider<StatsQueries>(
  (ref) => StatsQueries(
    ref.watch(appDatabaseProvider),
    cap: ref.watch(dailyCupCapProvider),
    timeZone: ref.watch(userTimeZoneProvider),
  ),
);

/// Carga con [load] y se invalida con cada cambio de los completados, las
/// tareas o los grupos (vuelve a cargar conservando el valor anterior mientras
/// tanto).
///
/// La escucha de drift es propia, no un `StreamProvider`: Riverpod pausa el
/// flujo de un provider sin oyentes y un cambio hecho mientras tanto se
/// perdía (el provider seguía con el valor viejo al volver a escucharlo).
Future<T> _alCambiar<T>(Ref ref, Future<T> Function(StatsQueries q) load) {
  final q = ref.watch(statsQueriesProvider);
  final db = ref.watch(appDatabaseProvider);
  final sub = db
      .tableUpdates(TableUpdateQuery.onAllTables(q.readsFrom))
      .listen((_) => ref.invalidateSelf());
  ref.onDispose(sub.cancel);
  return load(q);
}

// ---------------------------------------------------------------------------
// Resumen (tarjeta "Tus copas" del Perfil)
// ---------------------------------------------------------------------------

/// Copas, completadas y racha de siempre, sin filtro de grupo.
@immutable
class StatsSummary {
  const StatsSummary({
    required this.cups,
    required this.completed,
    required this.currentStreak,
    required this.longestStreak,
    required this.streakProvisional,
    required this.provisional,
  });

  /// Copas totales (con la estimación de las provisionales).
  final int cups;
  final int completed;
  final int currentStreak;
  final int longestStreak;

  /// La racha con lo confirmado y con la estimación difieren: se muestra la
  /// de la estimación, pendiente de confirmar.
  final bool streakProvisional;

  /// Hay algún completado sin confirmar.
  final bool provisional;
}

final statsSummaryProvider = FutureProvider.autoDispose<StatsSummary>((ref) {
  final hoy = ref.watch(statsTodayProvider);
  final metas = ref.watch(
    gamificationSettingsProvider.select((s) => s.streakGoals),
  );
  return _alCambiar(ref, (q) async {
    final dias = await q.dailyTotals();
    var total = CupStats.zero;
    for (final s in dias.values) {
      total = total + s;
    }
    final estimada = computeStreak(
      {for (final MapEntry(:key, :value) in dias.entries) key: value.cups},
      metas,
      hoy,
    );
    final confirmada = computeStreak(
      {
        for (final MapEntry(:key, :value) in dias.entries)
          key: value.confirmedCups,
      },
      metas,
      hoy,
    );
    return StatsSummary(
      cups: total.cups,
      completed: total.completed,
      currentStreak: estimada.current,
      longestStreak: estimada.longest,
      streakProvisional: estimada != confirmada,
      provisional: total.provisional,
    );
  });
});

// ---------------------------------------------------------------------------
// Estado de la pantalla: filtro, modo, periodos
// ---------------------------------------------------------------------------

/// Filtro de grupo de la pantalla de estadísticas (Todos al abrir).
final statsGroupFilterProvider =
    NotifierProvider<StatsGroupFilter, GroupFilter>(StatsGroupFilter.new);

class StatsGroupFilter extends Notifier<GroupFilter> {
  @override
  GroupFilter build() => const AllGroups();

  void set(GroupFilter filter) => state = filter;
}

/// Vista del gráfico.
enum StatsChartMode { month, year }

final statsChartModeProvider =
    NotifierProvider<StatsChartModeNotifier, StatsChartMode>(
      StatsChartModeNotifier.new,
    );

class StatsChartModeNotifier extends Notifier<StatsChartMode> {
  @override
  StatsChartMode build() => StatsChartMode.month;

  void set(StatsChartMode mode) => state = mode;
}

/// Mes del gráfico mensual (el actual al abrir).
typedef YearMonth = ({int year, int month});

final statsMonthAnchorProvider = NotifierProvider<StatsMonthAnchor, YearMonth>(
  StatsMonthAnchor.new,
);

class StatsMonthAnchor extends Notifier<YearMonth> {
  YearMonth get _actual {
    final hoy = ref.read(statsTodayProvider);
    return (year: hoy.year, month: hoy.month);
  }

  @override
  YearMonth build() {
    final hoy = ref.watch(statsTodayProvider);
    return (year: hoy.year, month: hoy.month);
  }

  // sesión: no añade datos de cuenta (mueve el mes visible)
  void previous() => state = state.month == 1
      ? (year: state.year - 1, month: 12)
      : (year: state.year, month: state.month - 1);

  /// Sin pasar del mes actual.
  // sesión: no añade datos de cuenta (mueve el mes visible)
  void next() {
    final siguiente = state.month == 12
        ? (year: state.year + 1, month: 1)
        : (year: state.year, month: state.month + 1);
    final actual = _actual;
    if (siguiente.year * 12 + siguiente.month <=
        actual.year * 12 + actual.month) {
      state = siguiente;
    }
  }
}

/// Año del gráfico anual (el actual al abrir).
final statsYearAnchorProvider = NotifierProvider<StatsYearAnchor, int>(
  StatsYearAnchor.new,
);

class StatsYearAnchor extends Notifier<int> {
  @override
  int build() => ref.watch(statsTodayProvider).year;

  // sesión: no añade datos de cuenta (mueve el año visible)
  void previous() => state = state - 1;

  /// Sin pasar del año actual.
  // sesión: no añade datos de cuenta (mueve el año visible)
  void next() {
    if (state < ref.read(statsTodayProvider).year) state = state + 1;
  }
}

/// Periodo del ranking de grupos ("Siempre" al abrir).
final statsRankingPeriodProvider =
    NotifierProvider<StatsRankingPeriod, StatsPeriod>(StatsRankingPeriod.new);

class StatsRankingPeriod extends Notifier<StatsPeriod> {
  @override
  StatsPeriod build() => StatsPeriod.allTime;

  void set(StatsPeriod period) => state = period;
}

// ---------------------------------------------------------------------------
// Mes, año y ranking
// ---------------------------------------------------------------------------

/// Copas de una semana del mes (recortada al mes).
typedef WeekCups = ({DateRange range, CupStats stats});

@immutable
class MonthStats {
  const MonthStats({
    required this.year,
    required this.month,
    required this.days,
    required this.weeks,
    required this.total,
  });

  final int year;
  final int month;

  /// Solo los días con algún completado.
  final Map<LocalDate, CupStats> days;

  /// Semanas de lunes a domingo, parciales en los bordes; suman [total].
  final List<WeekCups> weeks;
  final CupStats total;
}

final statsMonthProvider = FutureProvider.autoDispose<MonthStats>((ref) {
  final (:year, :month) = ref.watch(statsMonthAnchorProvider);
  final filtro = ref.watch(statsGroupFilterProvider);
  final semanas = weeksOfMonth(year, month);
  return _alCambiar(ref, (q) async {
    final dias = await q.dailyTotals(
      from: semanas.first.from,
      to: semanas.last.to,
      filter: filtro,
    );
    var total = CupStats.zero;
    final porSemana = <WeekCups>[];
    for (final s in semanas) {
      var t = CupStats.zero;
      for (final MapEntry(key: dia, value: stats) in dias.entries) {
        if (dia.compareTo(s.from) >= 0 && dia.compareTo(s.to) <= 0) {
          t = t + stats;
        }
      }
      porSemana.add((range: s, stats: t));
      total = total + t;
    }
    return MonthStats(
      year: year,
      month: month,
      days: dias,
      weeks: porSemana,
      total: total,
    );
  });
});

@immutable
class YearStats {
  const YearStats({
    required this.year,
    required this.months,
    required this.total,
  });

  final int year;

  /// Doce meses, enero primero.
  final List<CupStats> months;
  final CupStats total;
}

final statsYearProvider = FutureProvider.autoDispose<YearStats>((ref) {
  final year = ref.watch(statsYearAnchorProvider);
  final filtro = ref.watch(statsGroupFilterProvider);
  return _alCambiar(ref, (q) async {
    final meses = await q.monthlyTotals(year, filter: filtro);
    return YearStats(
      year: year,
      months: meses,
      total: meses.fold(CupStats.zero, (a, b) => a + b),
    );
  });
});

/// Ranking de grupos del periodo elegido, de más a menos copas. Ignora el filtro
/// de grupo de la pantalla: un ranking con un solo grupo no tiene sentido.
final statsRankingProvider = FutureProvider.autoDispose<List<GroupCups>>((ref) {
  final periodo = ref.watch(statsRankingPeriodProvider);
  final hoy = ref.watch(statsTodayProvider);
  final rango = periodRange(periodo, hoy);
  return _alCambiar(
    ref,
    (q) => q.groupTotals(from: rango?.from, to: rango?.to),
  );
});
