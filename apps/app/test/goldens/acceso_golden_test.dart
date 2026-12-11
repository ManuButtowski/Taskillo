@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_harness.dart';
import '../support/fake_adapter.dart';

/// Acceso en compacto (láminas 1 y 2, T024). Referencias generadas en Linux con
/// `scripts/goldens.sh`.
Future<void> _compacto(WidgetTester tester) async {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1;
  await tester.pumpAndSettle();
}

Future<void> _sinFoco(WidgetTester tester) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}

void main() {
  // Sin la cinta "DEBUG" de la app completa.
  setUp(() => WidgetsApp.debugAllowBannerOverride = false);
  tearDown(() => WidgetsApp.debugAllowBannerOverride = true);

  testWidgets('inicio de sesión con error', (tester) async {
    await montarApp(
      tester,
      handler: rutas({
        'POST /auth/login': (o) async =>
            json(401, errorJson('invalid_credentials')),
      }),
    );
    await _compacto(tester);
    await escribir(tester, 'login-correo', 'manuel@ejemplo.com');
    await escribir(tester, 'login-clave', 'una-clave-mala');
    await tocar(tester, find.byKey(const Key('login-enviar')));
    await _sinFoco(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('referencias/acceso_login_error.png'),
    );
  });

  testWidgets('"Revisa tu correo" tras volver a enviar', (tester) async {
    await montarApp(
      tester,
      handler: rutas({
        'POST /auth/forgot-password': (o) async => json(202, {}),
      }),
    );
    await _compacto(tester);
    await tocar(tester, find.text('He olvidado mi contraseña'));
    await escribir(tester, 'olvide-correo', 'manuel@ejemplo.com');
    await tocar(tester, find.byKey(const Key('olvide-enviar')));
    await tocar(tester, find.byKey(const Key('olvide-reenviar')));
    await _sinFoco(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('referencias/acceso_revisa_correo.png'),
    );
  });

  testWidgets('registro, paso 2: código de ocho casillas', (tester) async {
    await montarApp(
      tester,
      handler: rutas({'POST /auth/register': (o) async => json(202, {})}),
    );
    await _compacto(tester);
    await tocar(tester, find.text('Crear cuenta'));
    await escribir(tester, 'reg-correo', 'manuel@ejemplo.com');
    await tocar(tester, find.byKey(const Key('reg-pedir')));
    await escribir(tester, 'reg-codigo', 'K7QM-2XP');
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('referencias/acceso_registro_codigo.png'),
    );
  });
}
