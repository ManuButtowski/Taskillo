import 'duration.dart';
import 'hours.dart';
import 'models.dart';
import 'text.dart';

/// Interpreta [text] con la fecha de hoy y la hora actual del usuario.
///
/// [today] es `YYYY-MM-DD` y [nowMinutes] va de 0 a 1439, ambos en la zona del
/// usuario. Nunca lanza por el contenido de [text]. De momento solo reconoce
/// la hora, el tramo y la duración (G2, G3); el título es la frase entera
/// hasta que lo construya la T006 (G7).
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
  return ParsedTask(
    title: text,
    startMinute: hour?.minute,
    alternativeStartMinute: hour?.alternativeMinute,
    durationMinutes: duration,
    issues: {if (hour != null && hour.ambiguous) ParseIssue.ambiguousHour},
  );
}
