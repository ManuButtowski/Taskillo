// Registro del token de FCM en el servidor (spec 006, research R12). Lo usan la
// app abierta y la tarea `taskillo.push_token.task` de segundo plano.
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../core/cross_isolate_lease.dart';
import '../data/generated/exports.dart' show PushTokenRequest;
import 'push_store.dart';

class PushRegistration {
  PushRegistration({
    required this.dio,
    required this.store,
    required this.lease,
    required this.sessionActive,
  });

  /// El cliente con la sesión: el token va al dispositivo de su familia.
  final Dio dio;
  final PushStore store;

  /// Arrendamiento `push`: ordena la app y el segundo plano, para que un token
  /// viejo no pise a uno nuevo. Dentro puede tomarse `refresh`.
  final CrossIsolateLease lease;

  /// Si la sesión guardada sigue abierta, preguntado justo antes de enviar.
  final Future<bool> Function() sessionActive;

  /// Registra lo que dé [token] si no lo tiene ya el servidor para este
  /// dispositivo. `false` = no se pudo por algo pasajero (se reintenta más
  /// tarde); nunca lanza ni avisa al usuario.
  Future<bool> register(Future<String?> Function() token) async {
    try {
      return await lease.run('push', () => _register(token));
    } on Object catch (e) {
      // Solo el tipo: nunca el token ni datos de la cuenta.
      debugPrint('avisos: no se pudo registrar el token (${e.runtimeType})');
      return false;
    }
  }

  Future<bool> _register(Future<String?> Function() leerToken) async {
    if (!await sessionActive()) return true;
    final token = await leerToken();
    // Sin Firebase o sin servicios de Google no hay nada que registrar.
    if (token == null || token.isEmpty) return true;
    final PushPair par = (token: token, deviceId: await store.deviceId());
    if (await store.registered() == par) return true;
    try {
      await dio.put<Object?>(
        '/me/push-token',
        data: PushTokenRequest(token: token).toJson(),
      );
    } on DioException catch (e) {
      switch (e.response?.statusCode) {
        // El dispositivo no es Android: repetir no cambia nada.
        case 409:
          break;
        // Formato que el servidor no admite: no se insiste hasta otro arranque.
        case 422:
          return true;
        default:
          rethrow;
      }
    }
    await store.markRegistered(par);
    return true;
  }
}
