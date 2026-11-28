// Hora de reloj (research R4): `HH:MM` en el contrato, minutos desde las 00:00 en la base local
// y en el motor de ocurrencias. Sin zonas horarias.

final _hhmm = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$');

/// `HH:MM` (patrón del contrato) a minutos del día, 0-1439. Lanza
/// [FormatException] si no cumple el patrón.
int parseClockTime(String hhmm) {
  final m = _hhmm.firstMatch(hhmm);
  if (m == null) throw FormatException('Hora no válida (HH:MM)', hhmm);
  return int.parse(m.group(1)!) * 60 + int.parse(m.group(2)!);
}

/// Minutos del día (0-1439) a `HH:MM`.
String formatClockTime(int minutes) {
  RangeError.checkValueInInterval(minutes, 0, 1439, 'minutes');
  return '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
      '${(minutes % 60).toString().padLeft(2, '0')}';
}
