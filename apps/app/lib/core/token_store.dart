import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:taskillo/data/generated/exports.dart';

/// Almacén persistente y seguro del refresh token.
abstract interface class RefreshTokenStorage {
  Future<String?> read();
  Future<void> write(String token);
  Future<void> delete();
}

/// Implementación real sobre `flutter_secure_storage` (Credential Locker en
/// Windows, Keystore en Android).
class SecureRefreshTokenStorage implements RefreshTokenStorage {
  SecureRefreshTokenStorage([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  static const _clave = 'refresh_token';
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

  Future<T> _serializar<T>(Future<T> Function() accion) {
    final resultado = _cola.then((_) => accion());
    _cola = resultado.then((_) {}, onError: (_) {});
    return resultado;
  }

  Future<String?> refreshToken() => _serializar(_storage.read);

  Future<void> save(Tokens tokens) => _serializar(() => _guardar(tokens));

  Future<void> _guardar(Tokens tokens) async {
    accessToken = tokens.accessToken;
    await _storage.write(tokens.refreshToken);
  }

  Future<void> clear() => _serializar(_borrar);

  Future<void> _borrar() async {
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
