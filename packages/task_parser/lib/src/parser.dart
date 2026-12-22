import 'alarm.dart';
import 'compose.dart';
import 'groups.dart';
import 'models.dart';
import 'text.dart';
import 'title.dart';

/// Interpreta [text] con la fecha de hoy y la hora actual del usuario, según
/// `specs/010-asistente/contracts/gramatica.md`.
///
/// [today] es `YYYY-MM-DD` y [nowMinutes] va de 0 a 1439, ambos en la zona del
/// usuario. Nunca lanza por el contenido de [text].
ParsedTask parseTask(
  String text, {
  required String today,
  required int nowMinutes,
  List<ParserGroup> groups = const [],
}) => analyzeTask(
  text,
  today: today,
  nowMinutes: nowMinutes,
  groups: groups,
).task;

/// Lo mismo que [parseTask], con el texto ya compuesto y los tramos de ese
/// texto que han acabado en un campo (para los tests de «nada se pierde»).
({ParsedTask task, String text, List<Span> used}) analyzeTask(
  String text, {
  required String today,
  required int nowMinutes,
  List<ParserGroup> groups = const [],
}) {
  final original = composeAccents(text);
  final norm = normalizeText(original);

  final alarma = findAlarm(norm);
  final nombrados = findGroups(original, norm, groups);
  GroupMatch? grupo;
  var buscable = norm;
  if (nombrados.isNotEmpty && nombrados.first.explicit) {
    grupo = nombrados.first;
    // «grupo mañana» no es una fecha.
    final s = grupo.span;
    buscable = norm.replaceRange(s.start, s.end, '\u0000' * s.length);
  }
  final cuando = resolveWhen(
    buscable,
    today: today,
    nowMinutes: nowMinutes,
    ocupados: [if (alarma != null && alarma.withOffset) alarma.span],
  );
  if (grupo == null) {
    for (final g in nombrados) {
      if (cuando.used.any(g.span.overlaps)) continue;
      grupo = g;
      break;
    }
  }

  final conHora = cuando.startMinute != null;
  final alarmaUsada = conHora && alarma?.minutes != null ? alarma : null;
  final usados = [
    ...cuando.used,
    if (grupo != null) grupo.span,
    if (alarmaUsada != null) alarmaUsada.span,
  ];
  final titulo = buildTitle(
    original,
    norm,
    usados,
    alarmStart: alarmaUsada?.span.start,
    keepOrder: alarmaUsada == null && (alarma?.withOffset ?? false),
  );
  return (
    task: ParsedTask(
      title: titulo.title,
      notes: titulo.notes,
      date: cuando.date,
      startMinute: cuando.startMinute,
      alternativeStartMinute: cuando.alternativeStartMinute,
      durationMinutes: cuando.durationMinutes,
      recurrence: cuando.recurrence,
      groupId: grupo?.id,
      alarmOffsetMinutes: alarmaUsada?.minutes,
      issues: {
        ...cuando.issues,
        if (alarma != null && !conHora) ParseIssue.alarmNeedsTime,
      },
    ),
    text: original,
    used: usados,
  );
}
