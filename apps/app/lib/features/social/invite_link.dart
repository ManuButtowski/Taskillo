// Enlace de invitación (spec 008, research R7; data-model.md "Token de invitación pendiente").
//
// El enlace es `${PUBLIC_BASE_URL}/invitacion#<token>`: el token va en el fragmento, que el
// navegador no envía al servidor. La app lo recibe pegado (Windows y Android) o abriendo el
// enlace (Android, ruta `/invitacion`). Sin sesión se guarda **solo en memoria**
// ([PendingInvite]) y se retoma una vez tras iniciar sesión. El token nunca se escribe en disco
// ni en un log.
import 'dart:async';

import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskillo/core/config.dart';

final _token = RegExp(r'^[A-Za-z0-9_-]{43}$');

/// El token de [text]: el token suelto o el enlace completo de [origin]
/// (mismo esquema, host y puerto; ruta `/invitacion`; token en el fragmento).
/// `null` con cualquier otra cosa.
String? parseInviteToken(String text, {required Uri origin}) {
  final t = text.trim();
  if (_token.hasMatch(t)) return t;
  final Uri u;
  try {
    u = Uri.parse(t);
  } on FormatException {
    return null;
  }
  final ruta = u.path.endsWith('/')
      ? u.path.substring(0, u.path.length - 1)
      : u.path;
  final esDeAqui =
      u.scheme == origin.scheme &&
      u.host.toLowerCase() == origin.host.toLowerCase() &&
      u.port == origin.port &&
      u.userInfo.isEmpty &&
      !u.hasQuery &&
      ruta == '/invitacion';
  if (!esDeAqui || !u.hasFragment) return null;
  return _token.hasMatch(u.fragment) ? u.fragment : null;
}

/// Origen de los enlaces de invitación: el servidor de la API.
Uri get inviteOrigin => Uri.parse(apiBaseUrl);

/// Token de una invitación abierta que aún no se ha enseñado (p. ej. sin
/// sesión). Solo en memoria.
class PendingInvite extends ChangeNotifier {
  String? _token;

  bool get hasToken => _token != null;

  /// Guarda [token] y avisa en la siguiente vuelta (puede llamarse mientras
  /// el router decide la ruta).
  void hold(String token) {
    _token = token;
    scheduleMicrotask(() {
      if (_alive) notifyListeners();
    });
  }

  /// Devuelve el token y lo olvida: se enseña una sola vez.
  String? take() {
    final t = _token;
    _token = null;
    return t;
  }

  void clear() => _token = null;

  var _alive = true;

  @override
  void dispose() {
    _alive = false;
    super.dispose();
  }
}

final pendingInviteProvider = Provider<PendingInvite>((ref) {
  final p = PendingInvite();
  ref.onDispose(p.dispose);
  return p;
});
