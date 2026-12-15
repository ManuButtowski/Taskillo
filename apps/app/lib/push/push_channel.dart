// El canal `taskillo/push` con `MainActivity` (contracts/widget-snapshot.md de
// la spec 006). Solo existe en el aislado principal de Android.
import 'package:flutter/services.dart';

const kPushChannelName = 'taskillo/push';

/// Dart → Kotlin: el token de FCM, o `null`.
const kGetTokenMethod = 'getToken';

/// Kotlin → Dart: llegó un aviso de cambios con la app delante.
const kSyncRequestedMethod = 'syncRequested';

abstract interface class PushChannel {
  /// `null` sin Firebase configurado o sin servicios de Google.
  Future<String?> getToken();

  /// Quién atiende los avisos; `null` deja de escuchar y Kotlin los manda al
  /// segundo plano.
  void onSyncRequested(void Function()? handler);

  /// Plataformas sin avisos.
  static const PushChannel noop = _NoopPushChannel();
}

class _NoopPushChannel implements PushChannel {
  const _NoopPushChannel();

  @override
  Future<String?> getToken() async => null;

  @override
  void onSyncRequested(void Function()? handler) {}
}

/// Android.
class MethodPushChannel implements PushChannel {
  const MethodPushChannel();

  static const _canal = MethodChannel(kPushChannelName);

  @override
  Future<String?> getToken() async {
    try {
      return await _canal.invokeMethod<String>(kGetTokenMethod);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  void onSyncRequested(void Function()? handler) {
    _canal.setMethodCallHandler(
      handler == null
          ? null
          : (call) async {
              if (call.method != kSyncRequestedMethod) {
                throw MissingPluginException();
              }
              handler();
            },
    );
  }
}
