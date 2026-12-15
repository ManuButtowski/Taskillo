// Lo que el registro de avisos guarda en las preferencias (spec 006, research
// R12). Lo comparten la app y las tareas de segundo plano: cada lectura relee
// el almacén.
import 'package:shared_preferences/shared_preferences.dart';

/// El par que ya tiene el servidor.
typedef PushPair = ({String token, String deviceId});

abstract interface class PushStore {
  /// El dispositivo de la sesión abierta: cada inicio de sesión crea uno nuevo.
  Future<void> setDeviceId(String id);

  /// Vacío en una sesión abierta antes de que se guardara.
  Future<String> deviceId();

  Future<PushPair?> registered();
  Future<void> markRegistered(PushPair par);

  /// Fin de sesión.
  Future<void> clear();
}

class SharedPreferencesPushStore implements PushStore {
  SharedPreferencesPushStore(this._prefs);

  static const _device = 'push_device_id';
  static const _token = 'push_token';
  static const _tokenDevice = 'push_token_device_id';

  final SharedPreferences _prefs;

  @override
  Future<void> setDeviceId(String id) => _prefs.setString(_device, id);

  @override
  Future<String> deviceId() async {
    await _prefs.reload();
    return _prefs.getString(_device) ?? '';
  }

  @override
  Future<PushPair?> registered() async {
    await _prefs.reload();
    final token = _prefs.getString(_token);
    final deviceId = _prefs.getString(_tokenDevice);
    if (token == null || deviceId == null) return null;
    return (token: token, deviceId: deviceId);
  }

  @override
  Future<void> markRegistered(PushPair par) async {
    await _prefs.setString(_token, par.token);
    await _prefs.setString(_tokenDevice, par.deviceId);
  }

  @override
  Future<void> clear() async {
    await _prefs.remove(_device);
    await _prefs.remove(_token);
    await _prefs.remove(_tokenDevice);
  }
}
