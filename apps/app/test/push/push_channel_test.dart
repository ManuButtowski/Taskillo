import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/push/push_channel.dart';
import 'package:taskillo/push/push_providers.dart';

import '../support/app_harness.dart';
import '../support/fakes.dart';

/// Lo que hace Kotlin al llegar un aviso con la app delante. Devuelve `true` si
/// Dart lo atendió (si no, Kotlin lo manda al segundo plano).
/// Kotlin sin Firebase: no da token (el registro no tiene nada que hacer).
void _sinToken(WidgetTester tester) {
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel(kPushChannelName),
    (call) async => null,
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel(kPushChannelName),
      null,
    ),
  );
}

Future<bool> _avisoDesdeKotlin(WidgetTester tester, String metodo) async {
  ByteData? respuesta;
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    kPushChannelName,
    const StandardMethodCodec().encodeMethodCall(MethodCall(metodo)),
    (r) => respuesta = r,
  );
  await tester.pump();
  return respuesta != null;
}

void main() {
  testWidgets('un aviso con sesión pide un ciclo de sincronización', (
    tester,
  ) async {
    _sinToken(tester);
    final app = await montarApp(
      tester,
      usuario: usuarioEjemplo(),
      avisos: const MethodPushChannel(),
    );
    final antes = app.programador.ciclos;

    expect(await _avisoDesdeKotlin(tester, kSyncRequestedMethod), isTrue);

    expect(app.programador.ciclos, antes + 1);
  });

  testWidgets('sin sesión el aviso no sincroniza nada', (tester) async {
    final app = await montarApp(tester, avisos: const MethodPushChannel());

    await _avisoDesdeKotlin(tester, kSyncRequestedMethod);

    expect(app.programador.ciclos, 0);
  });

  testWidgets('un método desconocido queda sin atender', (tester) async {
    _sinToken(tester);
    final app = await montarApp(
      tester,
      usuario: usuarioEjemplo(),
      avisos: const MethodPushChannel(),
    );
    final antes = app.programador.ciclos;

    expect(await _avisoDesdeKotlin(tester, 'otro'), isFalse);
    expect(app.programador.ciclos, antes);
  });

  testWidgets('getToken devuelve el de Kotlin, o null si no puede darlo', (
    tester,
  ) async {
    const canal = MethodChannel(kPushChannelName);
    const avisos = MethodPushChannel();

    Object? token = 'abc:123';
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (
      call,
    ) async {
      expect(call.method, kGetTokenMethod);
      final respuesta = token;
      if (respuesta is Exception) throw respuesta;
      return respuesta;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        canal,
        null,
      ),
    );
    expect(await avisos.getToken(), 'abc:123');
    for (final sinToken in [
      null,
      MissingPluginException(),
      PlatformException(code: 'error'),
    ]) {
      token = sinToken;
      expect(await avisos.getToken(), isNull);
    }
  });

  test('solo Android usa el canal', () {
    PushChannel canal(TargetPlatform plataforma) {
      debugDefaultTargetPlatformOverride = plataforma;
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final r = c.read(pushChannelProvider);
      debugDefaultTargetPlatformOverride = null;
      return r;
    }

    expect(canal(TargetPlatform.android), isA<MethodPushChannel>());
    expect(canal(TargetPlatform.windows), same(PushChannel.noop));
  });
}
