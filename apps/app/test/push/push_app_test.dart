// El registro del token con la app montada: al arrancar, al iniciar sesión y al
// cerrarla (spec 006, research R12).
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/features/auth/auth_providers.dart';

import '../support/app_harness.dart';
import '../support/fake_adapter.dart';
import '../support/fake_push_channel.dart';
import '../support/fakes.dart';

Future<ResponseBody> _servidor(RequestOptions o) async {
  if (o.path == '/auth/login') {
    return json(200, {'user': userJson(), 'tokens': tokensJson('A1', 'R1')});
  }
  if (o.path == '/auth/logout') return ResponseBody.fromString('', 204);
  if (o.path == '/me/push-token') return ResponseBody.fromString('', 204);
  return json(500, errorJson('no_esperada'));
}

/// Las operaciones de sesión tocan la base: el reloj simulado tiene que avanzar.
Future<void> _hasta(WidgetTester tester, Future<void> operacion) async {
  await tester.pumpAndSettle();
  await operacion;
  await tester.pumpAndSettle();
}

List<Object?> _registrados(FakeAdapter red) => [
  for (final r in red.to('/me/push-token')) r.data,
];

void main() {
  testWidgets('con una sesión guardada registra el token al arrancar, una vez', (
    tester,
  ) async {
    final canal = FakePushChannel('t1');
    final app = await montarApp(
      tester,
      usuario: usuarioEjemplo(),
      handler: _servidor,
      avisos: canal,
    );
    await app.db.customSelect('SELECT 1').get();
    await tester.pumpAndSettle();

    expect(_registrados(app.adapter), [
      {'token': 't1'},
    ]);

    // Otro cambio de la sesión (nombre, zona) no vuelve a pedirlo.
    expect(canal.pedidos, 1);
  });

  testWidgets('registra tras iniciar sesión, lo olvida al cerrarla y vuelve a '
      'registrar con el dispositivo nuevo', (tester) async {
    final app = await montarApp(
      tester,
      handler: _servidor,
      avisos: FakePushChannel('t1'),
    );
    final sesion = app.container.read(sessionProvider.notifier);
    final guardado = app.container.read(pushStoreProvider);
    expect(app.adapter.requests, isEmpty, reason: 'sin sesión no hace nada');

    await _hasta(tester, sesion.iniciarSesion("ana@ejemplo.com", "x"));
    final primero = await guardado.registered();
    expect(primero?.token, 't1');
    expect(primero?.deviceId, isNotEmpty);

    // El cierre toca la base: necesita que el reloj simulado avance.
    final cierre = sesion.cerrarSesion();
    await tester.pumpAndSettle();
    await cierre;
    expect(await guardado.registered(), isNull);
    expect(await guardado.deviceId(), isEmpty);

    await _hasta(tester, sesion.iniciarSesion("ana@ejemplo.com", "x"));
    final segundo = await guardado.registered();
    expect(segundo?.deviceId, isNot(primero?.deviceId));
    expect(app.adapter.to('/me/push-token'), hasLength(2));
  });

  testWidgets('sin Firebase (token null) no llama a la API', (tester) async {
    final canal = FakePushChannel();
    final app = await montarApp(
      tester,
      usuario: usuarioEjemplo(),
      handler: _servidor,
      avisos: canal,
    );
    await tester.pumpAndSettle();

    expect(canal.pedidos, 1);
    expect(app.adapter.to('/me/push-token'), isEmpty);
  });

  testWidgets('sin sesión no pide el token', (tester) async {
    final canal = FakePushChannel('t1');
    final app = await montarApp(tester, handler: _servidor, avisos: canal);
    await tester.pumpAndSettle();

    expect(canal.pedidos, 0);
    expect(app.adapter.requests, isEmpty);
  });
}
