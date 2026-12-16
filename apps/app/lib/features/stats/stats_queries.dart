// Consultas de estadísticas sobre la base local (spec 007, research R5, R6 y R12). Todo sale de
// drift, sin red (FR-015).
//
// - Copas: en un día sin provisionales, los `points_awarded` del servidor; en un día con alguno
//   (`points_awarded` nulo), la estimación de `allocateCups` con **todas** las filas del día (el
//   tope es por día y usuario, no por grupo), y el día se marca como provisional.
// - Completadas: los completados vivos (en la base local solo están los vivos), con o sin copa.
// - Grupo efectivo (R6): el de la tarea si la tarea y su grupo siguen en la base; si no, "Sin
//   grupo" (`groupId` nulo). Mover una tarea de grupo se lleva sus copas pasadas.
//
// Los días con copas confirmadas se agregan en SQLite (`GROUP BY cup_date`, con el índice de
// `cup_date`); los días con provisionales, que son pocos, se reparten en Dart.
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show immutable;

import '../../alarms/time_zones.dart';
import '../../data/local/database.dart';
import '../../domain/cups/cups.dart';
import '../../domain/occurrences/local_date.dart';

/// Filtro de grupo de las estadísticas.
@immutable
sealed class GroupFilter {
  const GroupFilter();
}

/// Todos los completados.
class AllGroups extends GroupFilter {
  const AllGroups();

  @override
  bool operator ==(Object other) => other is AllGroups;

  @override
  int get hashCode => (AllGroups).hashCode;
}

/// Solo los de "Sin grupo" (sin grupo, tarea borrada o grupo borrado).
class NoGroup extends GroupFilter {
  const NoGroup();

  @override
  bool operator ==(Object other) => other is NoGroup;

  @override
  int get hashCode => (NoGroup).hashCode;
}

/// Solo los del grupo [groupId].
class OneGroup extends GroupFilter {
  const OneGroup(this.groupId);

  final String groupId;

  @override
  bool operator ==(Object other) =>
      other is OneGroup && other.groupId == groupId;

  @override
  int get hashCode => Object.hash(OneGroup, groupId);
}

/// Copas y completadas de un día, un mes, un grupo o el total.
@immutable
class CupStats {
  const CupStats({
    required this.cups,
    required this.confirmedCups,
    required this.completed,
    required this.provisional,
  });

  static const zero = CupStats(
    cups: 0,
    confirmedCups: 0,
    completed: 0,
    provisional: false,
  );

  /// Copas con la estimación de los días con provisionales.
  final int cups;

  /// Copas que ya ha confirmado el servidor (las provisionales valen 0).
  final int confirmedCups;

  /// Completados vivos, con copa o sin ella.
  final int completed;

  /// Algún día de lo sumado tiene completados sin confirmar.
  final bool provisional;

  CupStats operator +(CupStats o) => CupStats(
    cups: cups + o.cups,
    confirmedCups: confirmedCups + o.confirmedCups,
    completed: completed + o.completed,
    provisional: provisional || o.provisional,
  );

  @override
  bool operator ==(Object other) =>
      other is CupStats &&
      other.cups == cups &&
      other.confirmedCups == confirmedCups &&
      other.completed == completed &&
      other.provisional == provisional;

  @override
  int get hashCode => Object.hash(cups, confirmedCups, completed, provisional);

  @override
  String toString() =>
      'CupStats($cups copas, $confirmedCups confirmadas, $completed completadas'
      '${provisional ? ', provisional' : ''})';
}

/// Copas de un grupo efectivo; [groupId] nulo = "Sin grupo" (sin nombre ni
/// color).
@immutable
class GroupCups {
  const GroupCups({
    required this.groupId,
    required this.name,
    required this.colorHex,
    required this.stats,
  });

  final String? groupId;
  final String? name;
  final String? colorHex;
  final CupStats stats;
}

/// Rango de días, ambos incluidos.
typedef DateRange = ({LocalDate from, LocalDate to});

/// Periodos del ranking de grupos.
enum StatsPeriod { week, month, year, allTime }

/// Días del periodo que contiene [today]: semana de lunes a domingo, mes o
/// año naturales; `null` en el histórico (sin límites).
DateRange? periodRange(StatsPeriod period, LocalDate today) => switch (period) {
  StatsPeriod.week => (
    from: today.addDays(1 - today.isoWeekday),
    to: today.addDays(7 - today.isoWeekday),
  ),
  StatsPeriod.month => (
    from: LocalDate(today.year, today.month, 1),
    to: LocalDate(today.year, today.month, today.lastDayOfMonth),
  ),
  StatsPeriod.year => (
    from: LocalDate(today.year, 1, 1),
    to: LocalDate(today.year, 12, 31),
  ),
  StatsPeriod.allTime => null,
};

/// Semanas (lunes a domingo) del mes, recortadas a sus días: la primera y la
/// última pueden ser parciales, así suman el total del mes (research R12).
List<DateRange> weeksOfMonth(int year, int month) {
  final primero = LocalDate(year, month, 1);
  final ultimo = LocalDate(year, month, primero.lastDayOfMonth);
  final semanas = <DateRange>[];
  var desde = primero;
  while (desde.compareTo(ultimo) <= 0) {
    final domingo = desde.addDays(7 - desde.isoWeekday);
    final hasta = domingo.compareTo(ultimo) > 0 ? ultimo : domingo;
    semanas.add((from: desde, to: hasta));
    desde = hasta.addDays(1);
  }
  return semanas;
}

/// Consultas de estadísticas con el tope [cap] (para estimar las
/// provisionales) y la zona del perfil [timeZone] (día de copas de las filas
/// que aún no lo tienen).
class StatsQueries {
  StatsQueries(this._db, {required this._cap, required String timeZone})
    : _zona = knownTimeZone(timeZone);

  final AppDatabase _db;
  final int _cap;
  final String _zona;

  /// Tablas que leen las consultas (para vigilar cambios).
  Set<ResultSetImplementation> get readsFrom => {
    _db.taskCompletions,
    _db.tasks,
    _db.taskGroups,
  };

  /// Copas y completadas por día entre [from] y [to] (incluidos; sin límite
  /// si faltan). Solo salen los días con algún completado.
  Future<Map<LocalDate, CupStats>> dailyTotals({
    LocalDate? from,
    LocalDate? to,
    GroupFilter filter = const AllGroups(),
  }) async {
    final porDia = <LocalDate, CupStats>{};
    for (final f in await _porDiaYGrupo(from, to, filter)) {
      porDia[f.dia] = (porDia[f.dia] ?? CupStats.zero) + f.stats;
    }
    return porDia;
  }

  /// Copas y completadas de cada mes de [year] (12 elementos, enero primero).
  Future<List<CupStats>> monthlyTotals(
    int year, {
    GroupFilter filter = const AllGroups(),
  }) async {
    final meses = List.filled(12, CupStats.zero);
    for (final f in await _porDiaYGrupo(
      LocalDate(year, 1, 1),
      LocalDate(year, 12, 31),
      filter,
    )) {
      meses[f.dia.month - 1] = meses[f.dia.month - 1] + f.stats;
    }
    return meses;
  }

  /// Copas por grupo efectivo entre [from] y [to] (sin límite si faltan),
  /// de más a menos copas (y, a igualdad, más completadas y por nombre, con
  /// "Sin grupo" al final). Solo salen los grupos con algún completado.
  Future<List<GroupCups>> groupTotals({
    LocalDate? from,
    LocalDate? to,
    GroupFilter filter = const AllGroups(),
  }) async {
    final porGrupo = <String?, CupStats>{};
    for (final f in await _porDiaYGrupo(from, to, filter)) {
      porGrupo[f.grupo] = (porGrupo[f.grupo] ?? CupStats.zero) + f.stats;
    }
    final grupos = {
      for (final g in await _db.select(_db.taskGroups).get()) g.id: g,
    };
    final lista = [
      for (final MapEntry(key: id, value: stats) in porGrupo.entries)
        GroupCups(
          groupId: id,
          name: grupos[id]?.name,
          colorHex: grupos[id]?.colorHex,
          stats: stats,
        ),
    ];
    lista.sort((a, b) {
      var c = b.stats.cups.compareTo(a.stats.cups);
      if (c != 0) return c;
      c = b.stats.completed.compareTo(a.stats.completed);
      if (c != 0) return c;
      if (a.groupId == null) return 1;
      if (b.groupId == null) return -1;
      c = a.name!.toLowerCase().compareTo(b.name!.toLowerCase());
      return c != 0 ? c : a.groupId!.compareTo(b.groupId!);
    });
    return lista;
  }

  /// Total de siempre.
  Future<CupStats> total({GroupFilter filter = const AllGroups()}) async {
    var t = CupStats.zero;
    for (final f in await _porDiaYGrupo(null, null, filter)) {
      t = t + f.stats;
    }
    return t;
  }

  /// Copas y completadas por día y grupo efectivo.
  Future<List<_Fila>> _porDiaYGrupo(
    LocalDate? from,
    LocalDate? to,
    GroupFilter filter,
  ) async {
    final desde = from?.toString() ?? '0000-01-01';
    final hasta = to?.toString() ?? '9999-12-31';
    bool enRango(String dia) =>
        dia.compareTo(desde) >= 0 && dia.compareTo(hasta) <= 0;

    // 1. Días con algún completado provisional (o sin día de copas, de una
    //    base anterior a la v5 que aún no ha bajado el `pull`).
    final provisionales = await _db
        .customSelect(
          'SELECT completed_at, cup_date FROM task_completions '
          'WHERE points_awarded IS NULL OR cup_date IS NULL',
          readsFrom: {_db.taskCompletions},
        )
        .get();
    final diasP = <String>{};
    // Y los días cuyas copas confirmadas quedan por debajo de la regla,
    // min(completados, tope): se desmarcó sin conexión algo con copa y el
    // servidor aún no ha repartido el hueco (con el servidor al día no ocurre).
    final incompletos = await _db
        .customSelect(
          'SELECT cup_date FROM task_completions WHERE cup_date IS NOT NULL '
          'GROUP BY cup_date '
          'HAVING SUM(COALESCE(points_awarded, 0)) < MIN(COUNT(*), ?)',
          variables: [Variable<int>(_cap)],
          readsFrom: {_db.taskCompletions},
        )
        .get();
    for (final r in incompletos) {
      final dia = r.read<String>('cup_date');
      if (enRango(dia)) diasP.add(dia);
    }
    for (final r in provisionales) {
      final dia = _dia(
        r.read<String?>('cup_date'),
        r.read<int>('completed_at'),
      );
      if (enRango(dia)) diasP.add(dia);
    }

    final (filtroSql, filtroVars) = switch (filter) {
      AllGroups() => ('', const <Variable<Object>>[]),
      NoGroup() => (' AND g.id IS NULL', const <Variable<Object>>[]),
      OneGroup(:final groupId) => (
        ' AND g.id = ?',
        [Variable<String>(groupId)],
      ),
    };
    const desdeJoin =
        'FROM task_completions c '
        'LEFT JOIN tasks t ON t.id = c.task_id '
        'LEFT JOIN task_groups g ON g.id = t.group_id ';

    // 2. Días confirmados: agregados en SQLite.
    final filas = <_Fila>[];
    final confirmados = await _db
        .customSelect(
          'SELECT c.cup_date AS dia, g.id AS gid, '
          'SUM(c.points_awarded) AS copas, COUNT(*) AS n '
          '$desdeJoin'
          'WHERE c.cup_date >= ? AND c.cup_date <= ? '
          'AND c.cup_date NOT IN (SELECT value FROM json_each(?))'
          '$filtroSql '
          'GROUP BY c.cup_date, g.id',
          variables: [
            Variable<String>(desde),
            Variable<String>(hasta),
            Variable<String>(jsonEncode(diasP.toList())),
            ...filtroVars,
          ],
          readsFrom: readsFrom,
        )
        .get();
    for (final r in confirmados) {
      final copas = r.read<int>('copas');
      filas.add(
        _Fila(
          LocalDate.parse(r.read<String>('dia')),
          r.read<String?>('gid'),
          CupStats(
            cups: copas,
            confirmedCups: copas,
            completed: r.read<int>('n'),
            provisional: false,
          ),
        ),
      );
    }
    if (diasP.isEmpty) return filas;

    // 3. Días con provisionales: todas sus filas, repartidas en Dart con el
    //    tope del día entero y filtradas después por grupo.
    final detalle = await _db
        .customSelect(
          'SELECT c.id, c.completed_at, c.cup_date, c.points_awarded, '
          'g.id AS gid '
          '$desdeJoin'
          'WHERE c.cup_date IN (SELECT value FROM json_each(?)) '
          'OR c.cup_date IS NULL',
          variables: [Variable<String>(jsonEncode(diasP.toList()))],
          readsFrom: readsFrom,
        )
        .get();
    final porDia = <String, List<_Detalle>>{};
    for (final r in detalle) {
      final dia = _dia(
        r.read<String?>('cup_date'),
        r.read<int>('completed_at'),
      );
      if (!diasP.contains(dia)) continue;
      porDia
          .putIfAbsent(dia, () => [])
          .add(
            _Detalle(
              id: r.read<String>('id'),
              completedAt: r.read<int>('completed_at'),
              points: r.read<int?>('points_awarded'),
              grupo: r.read<String?>('gid'),
            ),
          );
    }
    for (final MapEntry(key: dia, value: lista) in porDia.entries) {
      final copas = allocateCups([
        for (final d in lista) CupRow(id: d.id, completedAtMs: d.completedAt),
      ], _cap);
      final porGrupo = <String?, CupStats>{};
      for (final d in lista) {
        if (!_pasa(filter, d.grupo)) continue;
        final s = CupStats(
          cups: copas[d.id]!,
          confirmedCups: d.points ?? 0,
          completed: 1,
          provisional: true,
        );
        porGrupo[d.grupo] = (porGrupo[d.grupo] ?? CupStats.zero) + s;
      }
      final fecha = LocalDate.parse(dia);
      for (final MapEntry(key: grupo, value: s) in porGrupo.entries) {
        filas.add(_Fila(fecha, grupo, s));
      }
    }
    return filas;
  }

  /// Día de copas de una fila: el suyo o, sin él, el de su hora en la zona.
  String _dia(String? cupDate, int completedAt) =>
      cupDate ??
      localCupDate(
        DateTime.fromMillisecondsSinceEpoch(completedAt, isUtc: true),
        _zona,
      ).toString();

  static bool _pasa(GroupFilter filter, String? grupo) => switch (filter) {
    AllGroups() => true,
    NoGroup() => grupo == null,
    OneGroup(:final groupId) => grupo == groupId,
  };
}

class _Fila {
  const _Fila(this.dia, this.grupo, this.stats);

  final LocalDate dia;
  final String? grupo;
  final CupStats stats;
}

class _Detalle {
  const _Detalle({
    required this.id,
    required this.completedAt,
    required this.points,
    required this.grupo,
  });

  final String id;
  final int completedAt;
  final int? points;
  final String? grupo;
}
