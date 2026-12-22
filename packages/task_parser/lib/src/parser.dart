import 'models.dart';

/// Interpreta [text] con la fecha de hoy y la hora actual del usuario.
///
/// [today] es `YYYY-MM-DD` y [nowMinutes] va de 0 a 1439, ambos en la zona del
/// usuario. Nunca lanza por el contenido de [text]. De momento no reconoce
/// nada: devuelve la frase entera como título (G7, regla 5).
ParsedTask parseTask(
  String text, {
  required String today,
  required int nowMinutes,
  List<ParserGroup> groups = const [],
}) {
  return ParsedTask(title: text);
}
