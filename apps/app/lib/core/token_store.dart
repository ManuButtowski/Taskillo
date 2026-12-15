import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:taskillo/data/generated/exports.dart';

/// Almacén persistente y seguro del refresh token.
abstract interface class RefreshTokenStorage {
  Future<String?> read();
  Future<void> write(String token);
  Future<void> delete();
}

/// Implementación real sobre `flutter_secure_storage`. En Windows (11.2.0) usa un
/// fichero protegido con DPAPI, no Credential Locker; en Android, Keystore.
///
/// Varios motores de Flutter (la app y los de `workmanager`) leen y rotan este
/// token bajo el arrendamiento `refresh` (spec 006, research R4). Que lo que
/// escribe uno lo lea el otro al instante depende de que **compartan proceso**:
/// en Android se guarda en `SharedPreferences`, una sola instancia en memoria
/// por proceso. Si algún componente pasa a otro proceso (`android:process`),
/// esto deja de valer y dos renovaciones podrían presentar el mismo token.
class SecureRefreshTokenStorage implements RefreshTokenStorage {
  SecureRefreshTokenStorage([
    FlutterSecureStorage? storage,
    this._clave = 'refresh_token',
  ]) : _storage = storage ?? const FlutterSecureStorage();

  /// Clave del refresh token de la sesión.
  static const claveSesion = 'refresh_token';

  /// Clave del refresh token de un cierre de sesión que no llegó al servidor
  /// (pulido tras la 006, T006). Vive solo hasta que se revoca.
  static const clavePendiente = 'pending_logout_refresh_token';

  final String _clave;
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() => _storage.read(key: _clave);

  @override
  Future<void> write(String token) => _storage.write(key: _clave, value: token);

  @override
  Future<void> delete() => _storage.delete(key: _clave);
}

/// Tokens de la sesión: el de acceso vive solo en memoria; el de renovación,
/// en el almacenamiento seguro. Las escrituras se serializan (una a la vez, en
/// orden) para que las condicionales de la renovación no se crucen con un login.
class TokenStore {
  TokenStore(this._storage);

  final RefreshTokenStorage _storage;
  String? accessToken;
  Future<void> _cola = Future<void>.value();
  int _sesion = 0;

  /// Identifica la sesión vigente: cambia al iniciar y al cerrar sesión, no al
  /// rotar los tokens en una renovación.
  int get sesion => _sesion;

  /// Las peticiones autenticadas lo llevan; se cancela al cerrar la sesión.
  CancelToken cancelToken = CancelToken();

  Future<T> _serializar<T>(Future<T> Function() accion) {
    final resultado = _cola.then((_) => accion());
    _cola = resultado.then((_) {}, onError: (_) {});
    return resultado;
  }

  Future<String?> refreshToken() => _serializar(_storage.read);

  /// Inicio de sesión (login o registro): empieza una sesión nueva.
  Future<void> save(Tokens tokens) => _serializar(() async {
        _sesion++;
        await _guardar(tokens);
      });

  Future<void> _guardar(Tokens tokens) async {
    accessToken = tokens.accessToken;
    await _storage.write(tokens.refreshToken);
  }

  Future<void> clear() => _serializar(_borrar);

  Future<void> _borrar() async {
    // Fin de sesión: lo que siga en vuelo deja de ser de nadie y se cancela.
    _sesion++;
    final viejo = cancelToken;
    cancelToken = CancelToken();
    viejo.cancel('sesión cerrada');
    accessToken = null;
    await _storage.delete();
  }

  /// Guarda [tokens] solo si el refresh token guardado sigue siendo [usado]
  /// (nadie inició otra sesión mientras la renovación estaba en vuelo).
  /// Devuelve si guardó.
  Future<bool> saveIfRefresh(String usado, Tokens tokens) =>
      _serializar(() async {
        if (await _storage.read() != usado) return false;
        await _guardar(tokens);
        return true;
      });

  /// Borra la sesión solo si el refresh token guardado sigue siendo [usado].
  Future<bool> clearIfRefresh(String usado) => _serializar(() async {
        if (await _storage.read() != usado) return false;
        await _borrar();
        return true;
      });
}
