/// Avisos del parser (`specs/010-asistente/contracts/gramatica.md`).
enum ParseIssue {
  ambiguousHour('ambiguous_hour'),
  nonexistentDate('nonexistent_date'),
  weekdayMismatch('weekday_mismatch'),
  unsupportedRecurrence('unsupported_recurrence'),
  alarmNeedsTime('alarm_needs_time');

  const ParseIssue(this.code);

  /// Código estable, el de `asistente.json`.
  final String code;
}

enum ParsedRecurrenceType { daily, weekly, monthly }

/// Grupo conocido por la app: solo id y nombre.
class ParserGroup {
  const ParserGroup({required this.id, required this.name});

  final String id;
  final String name;
}

class ParsedRecurrence {
  const ParsedRecurrence({
    required this.type,
    required this.days,
    required this.start,
    this.end,
  });

  final ParsedRecurrenceType type;

  /// Weekly: 1 (lunes) a 7 (domingo). Monthly: día del mes. Daily: vacío.
  final List<int> days;

  /// `YYYY-MM-DD`: primera fecha que cumple la regla.
  final String start;

  /// `YYYY-MM-DD`, opcional.
  final String? end;
}

class ParsedTask {
  const ParsedTask({
    required this.title,
    this.notes,
    this.date,
    this.startMinute,
    this.durationMinutes,
    this.alternativeStartMinute,
    this.recurrence,
    this.groupId,
    this.alarmOffsetMinutes,
    this.issues = const {},
  });

  final String title;
  final String? notes;
  final String? date;
  final int? startMinute;
  final int? durationMinutes;
  final int? alternativeStartMinute;
  final ParsedRecurrence? recurrence;
  final String? groupId;
  final int? alarmOffsetMinutes;
  final Set<ParseIssue> issues;
}
