import 'package:task_parser/task_parser.dart';

import '../../domain/occurrences/engine.dart' as motor;
import '../../domain/occurrences/local_date.dart';
import '../tasks/tasks_repository.dart';

/// Un dato de la tarjeta que la persona ha tocado: con valor nuevo, quitado o
/// sin tocar (manda lo que interprete el parser). Lo tocado manda siempre sobre
/// lo que se interprete después (FR-010).
class Edit<T extends Object> {
  const Edit.untouched() : touched = false, value = null;
  const Edit.set(T this.value) : touched = true;
  const Edit.removed() : touched = true, value = null;

  final bool touched;
  final T? value;

  bool get isRemoved => touched && value == null;

  /// El valor que cuenta: el cambiado a mano o, sin tocar, el del parser.
  T? or(T? interpretado) => touched ? value : interpretado;

  @override
  bool operator ==(Object other) =>
      other is Edit<T> && other.touched == touched && other.value == value;

  @override
  int get hashCode => Object.hash(touched, value);
}

/// Repetición de la tarjeta (la interpretada o, si algún día se edita, la
/// elegida a mano).
class RecurrenceChoice {
  const RecurrenceChoice({
    required this.type,
    required this.days,
    required this.start,
    this.end,
  });

  factory RecurrenceChoice.of(ParsedRecurrence r) => RecurrenceChoice(
    type: switch (r.type) {
      ParsedRecurrenceType.daily => motor.RecurrenceType.daily,
      ParsedRecurrenceType.weekly => motor.RecurrenceType.weekly,
      ParsedRecurrenceType.monthly => motor.RecurrenceType.monthly,
    },
    days: List.unmodifiable(r.days),
    start: LocalDate.parse(r.start),
    end: r.end == null ? null : LocalDate.parse(r.end!),
  );

  final motor.RecurrenceType type;
  final List<int> days;
  final LocalDate start;
  final LocalDate? end;

  @override
  bool operator ==(Object other) =>
      other is RecurrenceChoice &&
      other.type == type &&
      other.start == start &&
      other.end == end &&
      other.days.length == days.length &&
      Iterable<int>.generate(days.length)
          .every((i) => other.days[i] == days[i]);

  @override
  int get hashCode => Object.hash(type, Object.hashAll(days), start, end);
}

/// Los cambios a mano de la tarjeta, por campo. Inmutable.
class AssistantOverrides {
  const AssistantOverrides({
    this.title = const Edit.untouched(),
    this.date = const Edit.untouched(),
    this.startTime = const Edit.untouched(),
    this.duration = const Edit.untouched(),
    this.group = const Edit.untouched(),
    this.recurrence = const Edit.untouched(),
    this.alarm = const Edit.untouched(),
  });

  final Edit<String> title;
  final Edit<LocalDate> date;

  /// Minutos desde las 00:00.
  final Edit<int> startTime;
  final Edit<int> duration;
  final Edit<String> group;
  final Edit<RecurrenceChoice> recurrence;

  /// Minutos antes del inicio.
  final Edit<int> alarm;

  bool get isEmpty =>
      !title.touched &&
      !date.touched &&
      !startTime.touched &&
      !duration.touched &&
      !group.touched &&
      !recurrence.touched &&
      !alarm.touched;

  AssistantOverrides copyWith({
    Edit<String>? title,
    Edit<LocalDate>? date,
    Edit<int>? startTime,
    Edit<int>? duration,
    Edit<String>? group,
    Edit<RecurrenceChoice>? recurrence,
    Edit<int>? alarm,
  }) => AssistantOverrides(
    title: title ?? this.title,
    date: date ?? this.date,
    startTime: startTime ?? this.startTime,
    duration: duration ?? this.duration,
    group: group ?? this.group,
    recurrence: recurrence ?? this.recurrence,
    alarm: alarm ?? this.alarm,
  );

  @override
  bool operator ==(Object other) =>
      other is AssistantOverrides &&
      other.title == title &&
      other.date == date &&
      other.startTime == startTime &&
      other.duration == duration &&
      other.group == group &&
      other.recurrence == recurrence &&
      other.alarm == alarm;

  @override
  int get hashCode =>
      Object.hash(title, date, startTime, duration, group, recurrence, alarm);
}

/// Borrador del asistente (data-model.md "AssistantDraft"): lo que interpreta
/// el parser de [text], el día por defecto del widget y los cambios a mano.
/// Es un valor puro: [today] y [nowMinutes] los pone quien lo construye (los
/// de la zona del perfil), así que con los mismos datos da siempre lo mismo.
class AssistantDraft {
  AssistantDraft({
    required this.text,
    required this.parsed,
    required this.today,
    required this.nowMinutes,
    this.defaultDate,
    this.overrides = const AssistantOverrides(),
    this.knownGroupIds = const {},
  });

  /// Lo escrito o dictado, tal cual.
  final String text;
  final ParsedTask parsed;
  final LocalDate today;

  /// Minutos desde las 00:00 en la zona del perfil, al interpretar.
  final int nowMinutes;

  /// Día del enlace del widget: se aplica si no hay fecha, hora ni repetición.
  final LocalDate? defaultDate;
  final AssistantOverrides overrides;

  /// Grupos que existen ahora: uno borrado con la tarjeta abierta deja la
  /// tarea sin grupo.
  final Set<String> knownGroupIds;

  // ---- Lo que cuenta, con la coherencia del formulario ---------------------

  String get title =>
      overrides.title.touched ? (overrides.title.value ?? '') : parsed.title;

  /// La repetición: poner fecha la quita y al revés, así que como mucho hay una
  /// de las dos.
  RecurrenceChoice? get recurrence {
    final r = overrides.recurrence;
    if (r.touched) return r.value;
    if (overrides.date.touched && overrides.date.value != null) return null;
    final p = parsed.recurrence;
    if (p == null) return null;
    // Quitar la fecha (sin repetición) quita todo el «cuándo».
    if (overrides.date.isRemoved) return null;
    return RecurrenceChoice.of(p);
  }

  LocalDate? get date {
    if (recurrence != null) return null;
    final o = overrides.date;
    if (o.touched) return o.value;
    // Una repetición quitada a mano deja su primera fecha (la fija el
    // notificador al quitarla); sin repetición, la interpretada.
    final p = parsed.date;
    if (p != null) return LocalDate.parse(p);
    if (overrides.recurrence.isRemoved) return null;
    // Sin fecha, hora ni repetición dichas: la del widget.
    if (parsed.startMinute == null &&
        parsed.recurrence == null &&
        !overrides.startTime.touched) {
      return defaultDate;
    }
    return null;
  }

  bool get hasWhen => date != null || recurrence != null;

  /// Hora de inicio: exige fecha o repetición.
  int? get startTime {
    if (!hasWhen) return null;
    return overrides.startTime.or(parsed.startMinute);
  }

  /// La duración y la alarma exigen hora de inicio.
  int? get durationMinutes =>
      startTime == null ? null : overrides.duration.or(parsed.durationMinutes);

  int? get alarmOffsetMinutes =>
      startTime == null ? null : overrides.alarm.or(parsed.alarmOffsetMinutes);

  String? get groupId {
    final id = overrides.group.or(parsed.groupId);
    return id != null && knownGroupIds.contains(id) ? id : null;
  }

  /// La otra lectura de una hora ambigua, si sigue siendo la interpretada.
  int? get alternativeStartTime =>
      overrides.startTime.touched || startTime != parsed.startMinute
      ? null
      : parsed.alternativeStartMinute;

  /// Avisos que siguen valiendo con los cambios a mano.
  Set<ParseIssue> get issues => {
    for (final i in parsed.issues)
      switch (i) {
        ParseIssue.ambiguousHour => alternativeStartTime != null ? i : null,
        ParseIssue.nonexistentDate ||
        ParseIssue.weekdayMismatch => overrides.date.touched ? null : i,
        ParseIssue.alarmNeedsTime => startTime == null ? i : null,
        ParseIssue.unsupportedRecurrence => i,
      },
  }.whereType<ParseIssue>().toSet();

  /// La primera fecha de la tarea: la fecha o, en una repetición, su inicio.
  LocalDate? get firstDate => date ?? recurrence?.start;

  /// ¿Ya ha pasado? Fecha y hora efectivas anteriores a ahora; sin hora, una
  /// fecha anterior a hoy. En su minuto exacto aún no ha pasado.
  bool get isPast {
    final d = firstDate;
    if (d == null) return false;
    final c = d.compareTo(today);
    if (c != 0) return c < 0;
    final h = startTime;
    return h != null && h < nowMinutes;
  }

  /// ¿Se puede crear? Hace falta título.
  bool get canCreate => title.trim().isNotEmpty;

  /// Los valores de una tarea normal.
  TaskValues toTaskValues() {
    final r = recurrence;
    return TaskValues(
      title: title.trim(),
      groupId: groupId,
      notes: parsed.notes,
      scheduledDate: date,
      startTime: startTime,
      durationMinutes: durationMinutes,
      alarmOffsetMinutes: alarmOffsetMinutes,
      recurrenceType: r?.type,
      recurrenceDays: r == null
          ? null
          : (r.type == motor.RecurrenceType.daily ? null : [...r.days]),
      recurrenceStartDate: r?.start,
      recurrenceEndDate: r?.end,
    );
  }
}
