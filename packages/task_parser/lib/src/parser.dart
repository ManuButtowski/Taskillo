import 'compose.dart';
import 'models.dart';
import 'text.dart';

/// Interpreta [text] con la fecha de hoy y la hora actual del usuario.
///
/// [today] es `YYYY-MM-DD` y [nowMinutes] va de 0 a 1439, ambos en la zona del
/// usuario. Nunca lanza por el contenido de [text]. De momento reconoce cuándo
/// es la tarea (G1 a G4); el grupo, la alarma y el título son de la T006.
ParsedTask parseTask(
  String text, {
  required String today,
  required int nowMinutes,
  List<ParserGroup> groups = const [],
}) {
  final cuando = resolveWhen(
    normalizeText(text),
    today: today,
    nowMinutes: nowMinutes,
  );
  return ParsedTask(
    title: text,
    date: cuando.date,
    startMinute: cuando.startMinute,
    alternativeStartMinute: cuando.alternativeStartMinute,
    durationMinutes: cuando.durationMinutes,
    recurrence: cuando.recurrence,
    issues: cuando.issues,
  );
}
