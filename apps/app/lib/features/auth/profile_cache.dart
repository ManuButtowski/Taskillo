import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:taskillo/data/generated/exports.dart';

/// Copia local del perfil del usuario, para abrir la app sin red.
abstract interface class ProfileCache {
  Future<User?> read();

  /// Como [read], pero relee antes el almacén compartido: otro motor de Flutter
  /// (la app o una tarea de segundo plano) pudo borrar el perfil al perder la
  /// sesión sin que la copia en memoria de este se entere (QA 006, bloque 5).
  Future<User?> readFresh();

  Future<void> write(User user);
  Future<void> clear();
}

class SharedPreferencesProfileCache implements ProfileCache {
  SharedPreferencesProfileCache(this._prefs);

  static const _clave = 'perfil_usuario';
  final SharedPreferences _prefs;

  @override
  Future<User?> read() async {
    final texto = _prefs.getString(_clave);
    if (texto == null) return null;
    try {
      // Una copia guardada antes de la spec 008 no lleva los ajustes sociales:
      // se leen apagados (lo más privado) hasta el siguiente GET /me, en vez de
      // descartar el perfil. Igual con photosEnabled (spec 009): sin él, la foto
      // no se ofrece hasta el siguiente GET /me.
      return User.fromJson({
        'socialEnabled': false,
        'shareSchedule': false,
        'photosEnabled': false,
        ...jsonDecode(texto) as Map<String, Object?>,
      });
    } on Object {
      // Copia corrupta: se descarta en lugar de bloquear el arranque.
      await _prefs.remove(_clave);
      return null;
    }
  }

  @override
  Future<User?> readFresh() async {
    await _prefs.reload();
    return read();
  }

  @override
  Future<void> write(User user) =>
      _prefs.setString(_clave, jsonEncode(user.toJson()));

  @override
  Future<void> clear() => _prefs.remove(_clave);
}
