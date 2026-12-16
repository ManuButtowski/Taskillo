// Copa de cada completado y copas de cada día en la base local (spec 007, research R5 y R12;
// data-model.md, "Estado de una copa"). Lo confirmado es lo que dijo el servidor; en un día con
// algún completado provisional (`pointsAwarded` nulo) se estima con `allocateCups`, la misma
// regla que el servidor, y el día y esas filas se marcan como pendientes de confirmar.
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../alarms/time_zones.dart';
import '../../data/local/database.dart';
import '../../domain/cups/cups.dart';
import '../../domain/occurrences/engine.dart';
import '../../domain/occurrences/local_date.dart';
import '../stats/gamification_repository.dart';

export '../stats/gamification_repository.dart' show kDefaultDailyCupCap;

/// Copa de un completado: si vale copa y si está pendiente de confirmar.
///
/// - `(cup: true, provisional: false)`: confirmada.
/// - `(cup: false, provisional: false)`: sin copa por el tope diario.
/// - `provisional: true`: el servidor aún no la ha visto; `cup` es la
///   estimación de `allocateCups` para su día.
typedef CupMark = ({bool cup, bool provisional});

/// Copas ganadas en un día de copas; `provisional` si alguna está sin
/// confirmar.
typedef DayCups = ({int cups, bool provisional});

/// Copas de todos los completados locales, por completado y por día.
class CupMarks {
  CupMarks._(this._byId, this._byTask, this._byDay);

  static final empty = CupMarks._(const {}, const {}, const {});

  /// Reparte [rows] con el tope [cap]. Un completado sin `cupDate` (base
  /// migrada a la versión 5 antes del `pull`) toma el día de su `completedAt`
  /// en [timeZone].
  factory CupMarks.from(
    Iterable<LocalTaskCompletion> rows, {
    required int cap,
    required String timeZone,
  }) {
    final zona = knownTimeZone(timeZone);
    final porDia = <String, List<LocalTaskCompletion>>{};
    for (final c in rows) {
      final dia =
          c.cupDate ??
          localCupDate(
            DateTime.fromMillisecondsSinceEpoch(c.completedAt, isUtc: true),
            zona,
          ).toString();
      porDia.putIfAbsent(dia, () => []).add(c);
    }

    final byId = <String, CupMark>{};
    final byTask = <String, List<LocalTaskCompletion>>{};
    final byDay = <String, DayCups>{};
    for (final MapEntry(key: dia, value: filas) in porDia.entries) {
      // Un día es provisional si alguna fila no tiene copa del servidor o si, sin
      // conexión, se desmarcó algo y lo confirmado queda por debajo de lo que da
      // la regla (min(completados, tope)); con el servidor al día no ocurre.
      final confirmadas = filas.where((c) => c.pointsAwarded == 1).length;
      final conProvisional =
          filas.any((c) => c.pointsAwarded == null) ||
          confirmadas < math.min(filas.length, cap);
      if (!conProvisional) {
        var total = 0;
        for (final c in filas) {
          final cup = c.pointsAwarded == 1;
          if (cup) total++;
          byId[c.id] = (cup: cup, provisional: false);
        }
        byDay[dia] = (cups: total, provisional: false);
        continue;
      }
      final estimacion = allocateCups([
        for (final c in filas) CupRow(id: c.id, completedAtMs: c.completedAt),
      ], cap);
      var total = 0;
      for (final c in filas) {
        final estimada = estimacion[c.id] == 1;
        if (estimada) total++;
        // Una fila con 0 que la regla hoy premia (se liberó un hueco) es
        // provisional como las nuevas.
        byId[c.id] =
            c.pointsAwarded == null || (c.pointsAwarded == 0 && estimada)
            ? (cup: estimada, provisional: true)
            : (cup: c.pointsAwarded == 1, provisional: false);
      }
      byDay[dia] = (cups: total, provisional: true);
    }
    for (final c in rows) {
      byTask.putIfAbsent(c.taskId, () => []).add(c);
    }
    return CupMarks._(byId, byTask, byDay);
  }

  final Map<String, CupMark> _byId;
  final Map<String, List<LocalTaskCompletion>> _byTask;
  final Map<String, DayCups> _byDay;

  /// Copa de la ocurrencia [occurrence] de [task]; `null` si no está
  /// completada. En una tarea no recurrente cuenta su completado, sea del día
  /// que sea (como el motor); en una recurrente, el de su fecha original.
  CupMark? forOccurrence(LocalTask task, Occurrence? occurrence) {
    final filas = _byTask[task.id];
    if (filas == null || filas.isEmpty) return null;
    if (task.recurrenceType == null) {
      final primera = filas.reduce(
        (a, b) => a.completedAt <= b.completedAt ? a : b,
      );
      return _byId[primera.id];
    }
    if (occurrence == null) return null;
    final fecha = occurrence.occurrenceDate.toString();
    for (final c in filas) {
      if (c.occurrenceDate == fecha) return _byId[c.id];
    }
    return null;
  }

  /// Copas ganadas en [day] (por su día de copas, no por el de la tarea).
  DayCups dayTotal(LocalDate day) =>
      _byDay[day.toString()] ?? (cups: 0, provisional: false);
}

/// Tope diario de copas: el de la copia de `GET /me/gamification` (o 20 sin
/// ella, [kDefaultDailyCupCap]).
final dailyCupCapProvider = Provider<int>(
  (ref) => ref.watch(gamificationSettingsProvider.select((s) => s.dailyCupCap)),
);

/// Copas de la base local; se recalculan con cada cambio de los completados.
final cupMarksProvider = StreamProvider.autoDispose<CupMarks>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final cap = ref.watch(dailyCupCapProvider);
  final zona = ref.watch(userTimeZoneProvider);
  return db
      .select(db.taskCompletions)
      .watch()
      .map((rows) => CupMarks.from(rows, cap: cap, timeZone: zona));
});
