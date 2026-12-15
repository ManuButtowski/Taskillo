import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../domain/occurrences/local_date.dart';
import '../features/auth/auth_providers.dart';

/// Zona de último recurso si no se conoce ni la del perfil ni la del
/// dispositivo (coincide con la de `SystemDeviceInfoProvider`).
const kZonaPorDefecto = 'Europe/Madrid';

var _iniciada = false;
final _avisadas = <String>{};

/// Carga la base de datos de zonas IANA **completa**, con los enlaces
/// (`latest_all`): la reducida no trae zonas que el servidor acepta, como
/// `Europe/Amsterdam` o `UTC` (guardia: `test/alarms/zonas_del_servidor_test.dart`).
/// Idempotente; hay que llamarla antes
/// de usar [toInstant] o [localDateIn] (en `main` y en el aislado de segundo
/// plano de Android).
void initTimeZones() {
  if (_iniciada) return;
  tzdata.initializeTimeZones();
  _iniciada = true;
}

/// [zona] si la base de zonas la conoce; si no, [kZonaPorDefecto] con un aviso
/// en el log (sin el nombre de la zona, que es un dato del perfil). Red de
/// seguridad para que completar, el Calendario, las alarmas o el widget nunca
/// fallen por una zona desconocida (QA del bloque 2 de la 007, hallazgo 2).
String knownTimeZone(String zona) {
  initTimeZones();
  if (tz.timeZoneDatabase.locations.containsKey(zona)) return zona;
  // Una vez por zona: el Calendario la pide en cada fotograma.
  if (_avisadas.add(zona)) {
    debugPrint('zona horaria desconocida; se usa $kZonaPorDefecto');
  }
  return kZonaPorDefecto;
}

/// Instante UTC en que el reloj de [zona] marca [minutos] desde medianoche del
/// día [fecha] (research R10, hora de reloj de la constitución).
///
/// - Hora inexistente (salto de primavera): se adelanta el salto, así 02:30 del
///   28-3-2027 en `Europe/Madrid` es 03:30 CEST.
/// - Hora ambigua (retroceso de otoño): el primer instante (el de verano).
DateTime toInstant(LocalDate fecha, int minutos, String zona) {
  initTimeZones();
  final loc = tz.getLocation(knownTimeZone(zona));
  const dia = 86400000;
  // Hora de reloj expresada como si fuera UTC.
  final reloj = fecha.epochDay * dia + minutos * 60000;
  final antes = loc.timeZone(reloj - dia).offset.inMilliseconds;
  final despues = loc.timeZone(reloj + dia).offset.inMilliseconds;
  final candidatos = <int>{reloj - antes, reloj - despues}.toList()..sort();
  for (final t in candidatos) {
    if (t + loc.timeZone(t).offset.inMilliseconds == reloj) {
      return DateTime.fromMillisecondsSinceEpoch(t, isUtc: true);
    }
  }
  // Hueco: el instante en que el reloj de antes del salto marcaría esa hora.
  return DateTime.fromMillisecondsSinceEpoch(reloj - antes, isUtc: true);
}

/// Fecha de calendario en [zona] para el instante [instante].
LocalDate localDateIn(String zona, DateTime instante) {
  initTimeZones();
  final t = tz.TZDateTime.from(instante, tz.getLocation(knownTimeZone(zona)));
  return LocalDate(t.year, t.month, t.day);
}

/// Minutos desde las 00:00 de reloj en [zona] para el instante [instante].
int localMinuteIn(String zona, DateTime instante) {
  initTimeZones();
  final t = tz.TZDateTime.from(instante, tz.getLocation(knownTimeZone(zona)));
  return t.hour * 60 + t.minute;
}

/// Zona del dispositivo; si no se puede leer, [kZonaPorDefecto].
final deviceTimeZoneProvider = FutureProvider<String>((ref) async {
  try {
    return (await FlutterTimezone.getLocalTimezone()).identifier;
  } on Object {
    return kZonaPorDefecto;
  }
});

/// Zona horaria del usuario (research R10): la del perfil guardado y, si no hay
/// sesión, la del dispositivo.
final userTimeZoneProvider = Provider<String>((ref) {
  final sesion = ref.watch(sessionProvider);
  if (sesion is SessionActive) return sesion.user.timezone;
  return ref.watch(deviceTimeZoneProvider).value ?? kZonaPorDefecto;
});
