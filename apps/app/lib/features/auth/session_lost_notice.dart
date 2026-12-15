import 'package:shared_preferences/shared_preferences.dart';

/// Marca que una tarea de segundo plano perdió la sesión (`endLostSession`) y
/// la persona aún no ha visto el aviso de "sesión caducada". Vive en
/// `SharedPreferences` porque la escribe un motor de Flutter y la lee otro.
const kSessionLostNoticeKey = 'session_lost_notice';

Future<void> markSessionLost(SharedPreferences prefs) =>
    prefs.setBool(kSessionLostNoticeKey, true);

/// Lee la marca (releyendo el almacén compartido) y la borra: el aviso se da
/// una sola vez.
Future<bool> consumeSessionLost(SharedPreferences prefs) async {
  await prefs.reload();
  final marcada = prefs.getBool(kSessionLostNoticeKey) ?? false;
  if (marcada) await prefs.remove(kSessionLostNoticeKey);
  return marcada;
}
