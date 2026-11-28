// Lectura de la batería compartida `packages/contrato/casos/ocurrencias.json` (T006). Se lee el
// fichero del contrato, no una copia: `flutter test` corre con `apps/app` como directorio actual,
// en local y en la CI.
import 'dart:convert';
import 'dart:io';

import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';

final File ficheroBateria = File(
  '${Directory.current.path}/../../packages/contrato/casos/ocurrencias.json',
);

Map<String, Object?> leerBateria() {
  if (!ficheroBateria.existsSync()) {
    throw StateError('No se encuentra la batería en ${ficheroBateria.path}');
  }
  return jsonDecode(ficheroBateria.readAsStringSync()) as Map<String, Object?>;
}

int? _minutos(Object? hora) {
  if (hora == null) return null;
  final s = hora as String;
  return int.parse(s.substring(0, 2)) * 60 + int.parse(s.substring(3, 5));
}

String? _hora(int? minutos) => minutos == null
    ? null
    : '${(minutos ~/ 60).toString().padLeft(2, '0')}:'
          '${(minutos % 60).toString().padLeft(2, '0')}';

LocalDate? _fecha(Object? s) => s == null ? null : LocalDate.parse(s as String);

EngineTask tareaDesdeJson(Map<String, Object?> j) => EngineTask(
  id: j['id'] as String,
  groupId: j['groupId'] as String?,
  scheduledDate: _fecha(j['scheduledDate']),
  startTime: _minutos(j['startTime']),
  durationMinutes: j['durationMinutes'] as int?,
  recurrenceType: switch (j['recurrenceType']) {
    null => null,
    'DAILY' => RecurrenceType.daily,
    'WEEKLY' => RecurrenceType.weekly,
    'MONTHLY' => RecurrenceType.monthly,
    final otro => throw FormatException('recurrenceType desconocido: $otro'),
  },
  recurrenceDays: (j['recurrenceDays'] as List<Object?>?)?.cast<int>(),
  recurrenceStartDate: _fecha(j['recurrenceStartDate']),
  recurrenceEndDate: _fecha(j['recurrenceEndDate']),
);

EngineException excepcionDesdeJson(Map<String, Object?> j) => EngineException(
  taskId: j['taskId'] as String,
  occurrenceDate: LocalDate.parse(j['occurrenceDate'] as String),
  kind: switch (j['kind']) {
    'SKIP' => ExceptionKind.skip,
    'MOVE' => ExceptionKind.move,
    final otro => throw FormatException('kind desconocido: $otro'),
  },
  newDate: _fecha(j['newDate']),
  newStartTime: _minutos(j['newStartTime']),
  newDurationMinutes: j['newDurationMinutes'] as int?,
);

EngineCompletion completadoDesdeJson(Map<String, Object?> j) =>
    EngineCompletion(
      taskId: j['taskId'] as String,
      occurrenceDate: LocalDate.parse(j['occurrenceDate'] as String),
    );

/// La ocurrencia en la misma forma JSON que `esperado` (y que la salida del motor TS).
Map<String, Object?> ocurrenciaAJson(Occurrence o) => {
  'taskId': o.taskId,
  'occurrenceDate': o.occurrenceDate.toString(),
  'date': o.date.toString(),
  'startTime': _hora(o.startTime),
  'durationMinutes': o.durationMinutes,
  'endDate': o.endDate?.toString(),
  'endTime': _hora(o.endTime),
  'moved': o.moved,
  'done': o.done,
  'groupId': o.groupId,
};

List<Map<String, Object?>> mapas(Object? lista) =>
    (lista as List<Object?>).cast<Map<String, Object?>>();
