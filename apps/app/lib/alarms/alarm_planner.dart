// Planificador puro de alarmas (research R9, punto 1). Sin E/S ni reloj propio: recibe las tareas,
// las excepciones y los completados, "ahora" y la zona del usuario, y devuelve las alarmas
// deseadas. Las ocurrencias las calcula el motor (`domain/occurrences/engine.dart`) y los
// instantes `toInstant` (`time_zones.dart`).
import '../domain/clock_time.dart';
import '../domain/occurrences/engine.dart';
import '../domain/occurrences/local_date.dart';
import 'time_zones.dart';

/// Días hacia delante en los que se programan alarmas.
const kAlarmWindowDays = 14;

/// Máximo de alarmas programadas a la vez (las más próximas), en todas las plataformas.
const kMaxAlarms = 400;

/// Tarea con lo que el planificador necesita de ella además de lo que lee el motor.
class AlarmTask {
  const AlarmTask({
    required this.task,
    required this.title,
    this.alarmOffsetMinutes,
    this.alarmTime,
  });

  final EngineTask task;
  final String title;

  /// Minutos antes de la hora de inicio (exige `task.startTime`).
  final int? alarmOffsetMinutes;

  /// Hora fija en minutos desde las 00:00 (solo en tareas sin hora de inicio).
  final int? alarmTime;
}

/// Alarma deseada. Su clave es `(taskId, occurrenceDate)`.
class PlannedAlarm {
  const PlannedAlarm({
    required this.taskId,
    required this.occurrenceDate,
    required this.fireAt,
    required this.title,
    required this.body,
  });

  final String taskId;
  final LocalDate occurrenceDate;

  /// Instante UTC en que debe sonar.
  final DateTime fireAt;
  final String title;
  final String body;

  @override
  bool operator ==(Object other) =>
      other is PlannedAlarm &&
      other.taskId == taskId &&
      other.occurrenceDate == occurrenceDate &&
      other.fireAt == fireAt &&
      other.title == title &&
      other.body == body;

  @override
  int get hashCode => Object.hash(taskId, occurrenceDate, fireAt, title, body);

  @override
  String toString() => 'PlannedAlarm($taskId $occurrenceDate $fireAt)';
}

/// Único punto donde se decide la zona de una tarea (research R10): hoy todas usan la del
/// usuario. Pasar a "zona por tarea" es cambiar solo esta función.
String zoneFor(AlarmTask task, String userZone) => userZone;

/// Alarmas deseadas a partir de [now]: ocurrencias no hechas ni saltadas con alarma cuyo
/// instante cae en `(now, now + 14 días]`, las [kMaxAlarms] más próximas, ordenadas.
List<PlannedAlarm> planAlarms({
  required List<AlarmTask> tasks,
  required List<EngineException> exceptions,
  required List<EngineCompletion> completions,
  required DateTime now,
  required String userZone,
}) {
  final withAlarm = [
    for (final t in tasks)
      if (t.alarmOffsetMinutes != null || t.alarmTime != null) t,
  ];
  if (withAlarm.isEmpty) return const [];

  final today = localDateIn(userZone, now);
  // Del día anterior a hoy hasta hoy + 15: cubre las alarmas "N minutos antes" que caen el día
  // anterior a la ocurrencia, en cualquier zona de la tarea.
  final range = DateRange(
    today.addDays(-1),
    today.addDays(kAlarmWindowDays + 1),
  );
  final limit = now.add(const Duration(days: kAlarmWindowDays));
  final byTask = {for (final t in withAlarm) t.task.id: t};

  final found = occurrences(
    EngineInput(
      tasks: [for (final t in withAlarm) t.task],
      exceptions: exceptions,
      completions: completions,
    ),
    range,
    RangeMode.belongs,
  );

  final planned = <PlannedAlarm>[];
  for (final o in found) {
    if (o.done) continue;
    final t = byTask[o.taskId]!;
    final zone = zoneFor(t, userZone);
    final DateTime fireAt;
    final String body;
    final offset = t.alarmOffsetMinutes;
    final startTime = o.startTime;
    if (offset != null && startTime != null) {
      fireAt = toInstant(
        o.date,
        startTime,
        zone,
      ).subtract(Duration(minutes: offset));
      body = 'A las ${formatClockTime(startTime)}';
    } else if (t.alarmTime != null) {
      fireAt = toInstant(o.date, t.alarmTime!, zone);
      body = 'Recordatorio de tarea';
    } else {
      continue;
    }
    if (!fireAt.isAfter(now) || fireAt.isAfter(limit)) continue;
    planned.add(
      PlannedAlarm(
        taskId: o.taskId,
        occurrenceDate: o.occurrenceDate,
        fireAt: fireAt,
        title: t.title,
        body: body,
      ),
    );
  }

  planned.sort((a, b) {
    final c = a.fireAt.compareTo(b.fireAt);
    if (c != 0) return c;
    final byTaskId = a.taskId.compareTo(b.taskId);
    return byTaskId != 0
        ? byTaskId
        : a.occurrenceDate.compareTo(b.occurrenceDate);
  });
  return planned.length > kMaxAlarms ? planned.sublist(0, kMaxAlarms) : planned;
}
