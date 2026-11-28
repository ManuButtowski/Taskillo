// Motor de ocurrencias puro (data-model.md "Motor de ocurrencias", research R3 y R4). Misma API y
// misma salida que `apps/api/src/occurrences/engine.ts`; los dos lados pasan la batería
// `packages/contrato/casos/ocurrencias.json`. Sin E/S ni zonas horarias: fechas [LocalDate] y
// horas en minutos desde las 00:00 de reloj.
// Quien llama pasa solo filas vivas (sin `deletedAt`) del usuario.
import 'local_date.dart';

enum RecurrenceType { daily, weekly, monthly }

enum RangeMode { belongs, touches }

enum ExceptionKind { skip, move }

class EngineTask {
  const EngineTask({
    required this.id,
    this.groupId,
    this.scheduledDate,
    this.startTime,
    this.durationMinutes,
    this.recurrenceType,
    this.recurrenceDays,
    this.recurrenceStartDate,
    this.recurrenceEndDate,
  });

  final String id;
  final String? groupId;
  final LocalDate? scheduledDate;

  /// Minutos desde las 00:00.
  final int? startTime;
  final int? durationMinutes;
  final RecurrenceType? recurrenceType;

  /// Días ISO de la semana (semanal) o el día del mes en la primera posición (mensual).
  final List<int>? recurrenceDays;
  final LocalDate? recurrenceStartDate;
  final LocalDate? recurrenceEndDate;
}

class EngineException {
  const EngineException({
    required this.taskId,
    required this.occurrenceDate,
    required this.kind,
    this.newDate,
    this.newStartTime,
    this.newDurationMinutes,
  });

  final String taskId;
  final LocalDate occurrenceDate;
  final ExceptionKind kind;
  final LocalDate? newDate;

  /// Minutos desde las 00:00.
  final int? newStartTime;
  final int? newDurationMinutes;
}

class EngineCompletion {
  const EngineCompletion({required this.taskId, required this.occurrenceDate});

  final String taskId;
  final LocalDate occurrenceDate;
}

class EngineInput {
  const EngineInput({
    this.tasks = const [],
    this.exceptions = const [],
    this.completions = const [],
  });

  final List<EngineTask> tasks;
  final List<EngineException> exceptions;
  final List<EngineCompletion> completions;
}

/// Rango de fechas inclusive.
class DateRange {
  const DateRange(this.from, this.to);

  final LocalDate from;
  final LocalDate to;
}

class Occurrence {
  const Occurrence({
    required this.taskId,
    required this.occurrenceDate,
    required this.date,
    required this.startTime,
    required this.durationMinutes,
    required this.endDate,
    required this.endTime,
    required this.moved,
    required this.done,
    required this.groupId,
  });

  final String taskId;
  final LocalDate occurrenceDate;
  final LocalDate date;

  /// Minutos desde las 00:00 (`null`: sin hora).
  final int? startTime;
  final int? durationMinutes;

  /// Fin exclusivo (`null` sin duración); `endTime` en minutos desde las 00:00 de `endDate`.
  final LocalDate? endDate;
  final int? endTime;
  final bool moved;
  final bool done;
  final String? groupId;
}

class UndatedTask {
  const UndatedTask({
    required this.taskId,
    required this.groupId,
    required this.done,
  });

  final String taskId;
  final String? groupId;
  final bool done;
}

const _minutesPerDay = 1440;

bool _isOccurrenceDays(EngineTask task, int days) {
  final type = task.recurrenceType;
  final start = task.recurrenceStartDate;
  if (type == null || start == null) return false;
  if (days < start.epochDay) return false;
  final end = task.recurrenceEndDate;
  if (end != null && days > end.epochDay) return false;
  final ruleDays = task.recurrenceDays ?? const <int>[];
  switch (type) {
    case RecurrenceType.daily:
      return true;
    case RecurrenceType.weekly:
      return ruleDays.contains(LocalDate.fromEpochDay(days).isoWeekday);
    case RecurrenceType.monthly:
      if (ruleDays.isEmpty) return false;
      final date = LocalDate.fromEpochDay(days);
      final target = ruleDays.first;
      return date.day ==
          (target < date.lastDayOfMonth ? target : date.lastDayOfMonth);
  }
}

/// ¿Es [date] una ocurrencia original de la regla de [task]? (Falso si no es recurrente.)
bool isOccurrence(EngineTask task, LocalDate date) =>
    _isOccurrenceDays(task, date.epochDay);

String _key(String taskId, LocalDate occurrenceDate) =>
    '$taskId:$occurrenceDate';

Occurrence _build(
  EngineTask task,
  LocalDate occurrenceDate,
  LocalDate date,
  int? startTime,
  int? durationMinutes,
  bool moved,
  bool done,
) {
  LocalDate? endDate;
  int? endTime;
  if (startTime != null && durationMinutes != null) {
    final end = date.epochDay * _minutesPerDay + startTime + durationMinutes;
    // Divisiones con suelo, como `Math.floor` y `%` sobre valores no negativos en el TS.
    endDate = LocalDate.fromEpochDay((end / _minutesPerDay).floor());
    endTime = end % _minutesPerDay;
  }
  return Occurrence(
    taskId: task.id,
    occurrenceDate: occurrenceDate,
    date: date,
    startTime: startTime,
    durationMinutes: durationMinutes,
    endDate: endDate,
    endTime: endTime,
    moved: moved,
    done: done,
    groupId: task.groupId,
  );
}

int _compareOccurrences(Occurrence a, Occurrence b) {
  final byDate = a.date.compareTo(b.date);
  if (byDate != 0) return byDate;
  final sa = a.startTime, sb = b.startTime;
  if (sa != sb) {
    if (sa == null) return 1;
    if (sb == null) return -1;
    return sa - sb;
  }
  final byTask = a.taskId.compareTo(b.taskId);
  if (byTask != 0) return byTask;
  return a.occurrenceDate.compareTo(b.occurrenceDate);
}

/// Ocurrencias de las tareas en `[range.from, range.to]` (inclusive).
/// - `belongs`: la ocurrencia empieza en el rango.
/// - `touches`: además, las que empiezan el día anterior y acaban después de las 00:00 de `from`
///   (el fin es exclusivo).
/// Orden: fecha efectiva; hora (las "sin hora" al final); `taskId`; `occurrenceDate`.
List<Occurrence> occurrences(
  EngineInput input,
  DateRange range,
  RangeMode mode,
) {
  final from = range.from.epochDay;
  final to = range.to.epochDay;

  final exceptions = <String, EngineException>{};
  final movesByTask = <String, List<EngineException>>{};
  for (final e in input.exceptions) {
    exceptions[_key(e.taskId, e.occurrenceDate)] = e;
    if (e.kind == ExceptionKind.move) {
      (movesByTask[e.taskId] ??= []).add(e);
    }
  }
  final completed = <String>{};
  final completedTasks = <String>{};
  for (final c in input.completions) {
    completed.add(_key(c.taskId, c.occurrenceDate));
    completedTasks.add(c.taskId);
  }

  final all = <Occurrence>[];
  for (final task in input.tasks) {
    if (task.recurrenceType == null) {
      final scheduled = task.scheduledDate;
      if (scheduled == null) continue; // "Sin fecha": undated()
      all.add(
        _build(
          task,
          scheduled,
          scheduled,
          task.startTime,
          task.startTime == null ? null : task.durationMinutes,
          false,
          completedTasks.contains(task.id),
        ),
      );
      continue;
    }
    final ruleStart = task.recurrenceStartDate;
    if (ruleStart == null) continue;

    final candidates =
        <int>{}; // conserva el orden de inserción, como el `Set` del TS
    final lower = mode == RangeMode.touches ? from - 1 : from;
    final start = lower > ruleStart.epochDay ? lower : ruleStart.epochDay;
    final ruleEnd = task.recurrenceEndDate?.epochDay;
    final end = ruleEnd == null || ruleEnd > to ? to : ruleEnd;
    for (var d = start; d <= end; d++) {
      if (_isOccurrenceDays(task, d)) candidates.add(d);
    }
    for (final e in movesByTask[task.id] ?? const <EngineException>[]) {
      final d = e.occurrenceDate.epochDay;
      if (_isOccurrenceDays(task, d)) candidates.add(d);
    }

    for (final d in candidates) {
      final occurrenceDate = LocalDate.fromEpochDay(d);
      final e = exceptions[_key(task.id, occurrenceDate)];
      if (e?.kind == ExceptionKind.skip) continue;
      final date = e?.newDate ?? occurrenceDate;
      final startTime = e?.newStartTime ?? task.startTime;
      final duration = startTime == null
          ? null
          : (e?.newDurationMinutes ?? task.durationMinutes);
      all.add(
        _build(
          task,
          occurrenceDate,
          date,
          startTime,
          duration,
          e != null,
          completed.contains(_key(task.id, occurrenceDate)),
        ),
      );
    }
  }

  final fromMinute = from * _minutesPerDay;
  final kept = <(int, Occurrence)>[];
  for (final o in all) {
    final d = o.date.epochDay;
    final inRange = d >= from && d <= to;
    final endDate = o.endDate, endTime = o.endTime;
    final spills =
        mode == RangeMode.touches &&
        d == from - 1 &&
        endDate != null &&
        endTime != null &&
        endDate.epochDay * _minutesPerDay + endTime > fromMinute;
    if (inRange || spills) kept.add((kept.length, o));
  }
  // `List.sort` de Dart no es estable; el índice de entrada desempata como el `sort` estable del TS.
  kept.sort((a, b) {
    final c = _compareOccurrences(a.$2, b.$2);
    return c != 0 ? c : a.$1 - b.$1;
  });
  return [for (final (_, o) in kept) o];
}

/// Tareas de la bandeja "Sin fecha" (sin fecha ni recurrencia), ordenadas por `taskId`.
List<UndatedTask> undated(EngineInput input) {
  final completedTasks = {for (final c in input.completions) c.taskId};
  final result = [
    for (final t in input.tasks)
      if (t.recurrenceType == null && t.scheduledDate == null)
        UndatedTask(
          taskId: t.id,
          groupId: t.groupId,
          done: completedTasks.contains(t.id),
        ),
  ];
  // Orden estable por `taskId`, como el TS.
  final indexed = [for (var i = 0; i < result.length; i++) (i, result[i])];
  indexed.sort((a, b) {
    final c = a.$2.taskId.compareTo(b.$2.taskId);
    return c != 0 ? c : a.$1 - b.$1;
  });
  return [for (final (_, u) in indexed) u];
}
