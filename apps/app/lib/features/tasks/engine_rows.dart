// Conversión de las filas locales de drift a las entradas del motor de ocurrencias
// (`domain/occurrences/engine.dart`). La usan el repositorio de tareas y el servicio de alarmas.
import 'dart:convert';

import '../../data/generated/models/exception_kind.dart' as api;
import '../../data/local/database.dart';
import '../../domain/occurrences/engine.dart';
import '../../domain/occurrences/local_date.dart';

EngineTask engineTaskOf(LocalTask t) => EngineTask(
  id: t.id,
  groupId: t.groupId,
  scheduledDate: parseLocalDate(t.scheduledDate),
  startTime: t.startTime,
  durationMinutes: t.durationMinutes,
  recurrenceType: parseRecurrenceType(t.recurrenceType),
  recurrenceDays: parseRecurrenceDays(t.recurrenceDays),
  recurrenceStartDate: parseLocalDate(t.recurrenceStartDate),
  recurrenceEndDate: parseLocalDate(t.recurrenceEndDate),
);

LocalDate? parseLocalDate(String? s) => s == null ? null : LocalDate.parse(s);

List<int>? parseRecurrenceDays(String? json) => json == null
    ? null
    : [for (final d in jsonDecode(json) as List<Object?>) d as int];

RecurrenceType? parseRecurrenceType(String? s) => switch (s) {
  null => null,
  'DAILY' => RecurrenceType.daily,
  'WEEKLY' => RecurrenceType.weekly,
  'MONTHLY' => RecurrenceType.monthly,
  _ => throw FormatException('Tipo de recurrencia desconocido', s),
};

EngineException engineExceptionOf(LocalTaskException e) => EngineException(
  taskId: e.taskId,
  occurrenceDate: LocalDate.parse(e.occurrenceDate),
  kind: e.kind == api.ExceptionKind.skip.value
      ? ExceptionKind.skip
      : ExceptionKind.move,
  newDate: parseLocalDate(e.newDate),
  newStartTime: e.newStartTime,
  newDurationMinutes: e.newDurationMinutes,
);

EngineCompletion engineCompletionOf(LocalTaskCompletion c) => EngineCompletion(
  taskId: c.taskId,
  occurrenceDate: LocalDate.parse(c.occurrenceDate),
);
