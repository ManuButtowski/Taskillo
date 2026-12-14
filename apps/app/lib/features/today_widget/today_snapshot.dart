// La instantánea que pintan el widget y la notificación de Android
// (contracts/widget-snapshot.md §1, research R2 y R3 de la spec 006). Dart puro:
// recibe las filas y la hora, no lee nada. Si cambia el formato, sube
// [kTodaySnapshotVersion] y cambia también el lado Kotlin.
import 'dart:convert';

import '../../alarms/time_zones.dart';
import '../../data/local/database.dart';
import '../../domain/clock_time.dart';
import '../../domain/occurrences/engine.dart';
import '../tasks/engine_rows.dart';

const kTodaySnapshotVersion = 1;

/// Días que lleva la instantánea: hoy y los 6 siguientes. Así Kotlin cambia de
/// día sin arrancar Dart.
const kTodaySnapshotDays = 7;

/// Una ocurrencia pendiente.
class TodayItem {
  const TodayItem({
    required this.taskId,
    required this.occurrenceDate,
    required this.title,
    required this.startTime,
    required this.colorHex,
  });

  final String taskId;

  /// Fecha **original** de la ocurrencia (la clave del completado); puede no ser
  /// la del día si se movió.
  final String occurrenceDate;
  final String title;

  /// `HH:MM` efectiva, o `null` sin hora.
  final String? startTime;

  /// Color del grupo, o `null` sin grupo.
  final String? colorHex;

  Map<String, Object?> toJson() => {
    'taskId': taskId,
    'occurrenceDate': occurrenceDate,
    'title': title,
    'startTime': startTime,
    'colorHex': colorHex,
  };
}

class TodaySnapshot {
  const TodaySnapshot._({
    required this.generation,
    required this.timezone,
    required this.generatedAt,
    required this.days,
  });

  /// Sin sesión: ninguna tarea, ni generación ni zona.
  TodaySnapshot.signedOut({required DateTime now})
    : this._(
        generation: null,
        timezone: null,
        generatedAt: now.millisecondsSinceEpoch,
        days: const {},
      );

  /// `sync_state.generation`; `null` = sin sesión.
  final String? generation;
  final String? timezone;
  final int generatedAt;

  /// `YYYY-MM-DD` → pendientes de ese día, ya ordenadas.
  final Map<String, List<TodayItem>> days;

  bool get signedIn => generation != null;

  Map<String, Object?> toJson() => {
    'v': kTodaySnapshotVersion,
    'state': signedIn ? 'signedIn' : 'signedOut',
    'generation': ?generation,
    'timezone': ?timezone,
    'generatedAt': generatedAt,
    'days': {
      for (final d in days.entries)
        d.key: [for (final i in d.value) i.toJson()],
    },
  };

  String encode() => jsonEncode(toJson());
}

/// Las ocurrencias pendientes que **empiezan** cada día, de hoy (en [timezone]) a
/// dentro de 6. Las borradas no están en la base local; [hiddenTaskIds] son las
/// que esperan su borrado con "Deshacer". Las tareas de un grupo oculto en el
/// widget no entran; las sin grupo, siempre. El orden es el del motor.
TodaySnapshot buildTodaySnapshot({
  required List<LocalTask> tasks,
  required List<LocalTaskException> exceptions,
  required List<LocalTaskCompletion> completions,
  required List<LocalTaskGroup> groups,
  required String timezone,
  required String generation,
  required DateTime now,
  Set<String> hiddenTaskIds = const {},
}) {
  final grupos = {for (final g in groups) g.id: g};
  final visibles = {
    for (final t in tasks)
      if (!hiddenTaskIds.contains(t.id) &&
          (grupos[t.groupId]?.isVisibleInWidget ?? true))
        t.id: t,
  };
  final hoy = localDateIn(timezone, now);
  final dias = <String, List<TodayItem>>{
    for (var i = 0; i < kTodaySnapshotDays; i++) '${hoy.addDays(i)}': [],
  };

  final ocurrencias = occurrences(
    EngineInput(
      tasks: [for (final t in visibles.values) engineTaskOf(t)],
      exceptions: [for (final e in exceptions) engineExceptionOf(e)],
      completions: [for (final c in completions) engineCompletionOf(c)],
    ),
    DateRange(hoy, hoy.addDays(kTodaySnapshotDays - 1)),
    RangeMode.belongs,
  );
  for (final o in ocurrencias) {
    if (o.done) continue;
    final tarea = visibles[o.taskId]!;
    final inicio = o.startTime;
    dias['${o.date}']!.add(
      TodayItem(
        taskId: o.taskId,
        occurrenceDate: '${o.occurrenceDate}',
        title: tarea.title,
        startTime: inicio == null ? null : formatClockTime(inicio),
        colorHex: grupos[tarea.groupId]?.colorHex,
      ),
    );
  }

  return TodaySnapshot._(
    generation: generation,
    timezone: timezone,
    generatedAt: now.millisecondsSinceEpoch,
    days: dias,
  );
}
