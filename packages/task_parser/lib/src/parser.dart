import 'dates.dart';
import 'duration.dart';
import 'hours.dart';
import 'models.dart';
import 'text.dart';

/// Interpreta [text] con la fecha de hoy y la hora actual del usuario.
///
/// [today] es `YYYY-MM-DD` y [nowMinutes] va de 0 a 1439, ambos en la zona del
/// usuario. Nunca lanza por el contenido de [text]. De momento reconoce la
/// hora, el tramo, la duración y la fecha dicha (G1 a G3); la repetición y la
/// composición de fecha y hora son de la T005 y el título de la T006 (G7): hasta
/// entonces el título es la frase entera.
ParsedTask parseTask(
  String text, {
  required String today,
  required int nowMinutes,
  List<ParserGroup> groups = const [],
}) {
  final norm = normalizeText(text);
  final hour = findHour(norm, nowMinutes);
  int? duration;
  if (hour != null) {
    duration = hour.durationMinutes ?? findDuration(norm, hour.spans)?.minutes;
  }
  final fecha = pickDate(findDates(norm, today));
  return ParsedTask(
    title: text,
    date: fecha?.date,
    startMinute: hour?.minute,
    alternativeStartMinute: hour?.alternativeMinute,
    durationMinutes: duration,
    issues: {
      if (hour != null && hour.ambiguous) ParseIssue.ambiguousHour,
      if (fecha != null) ...fecha.issues,
    },
  );
}
