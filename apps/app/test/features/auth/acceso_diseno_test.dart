// T024: carga, inicio de sesión y recuperación con el diseño de las láminas 1 y 2
// (FR-019). Los textos de privacidad no cambian: no se dice si un correo existe.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/features/auth/loading_screen.dart';
import 'package:taskillo/shared/marca/taskillo_logo.dart';
import 'package:taskillo/shared/ui/app_notice.dart';

import '../../support/app_harness.dart';
import '../../support/fake_adapter.dart';
import '../../support/fakes.dart';

AppNotice _aviso(WidgetTester tester) =>
    tester.widget<AppNotice>(find.byType(AppNotice));

void main() {
  testWidgets('carga: logo, "Taskillo" y "Cargando…" (lámina 1)', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(theme: temaClaro(), home: const LoadingScreen()),
    );
    expect(find.byType(TaskilloLogo), findsOneWidget);
    expect(find.text('Taskillo'), findsOneWidget);
    expect(find.text('Cargando…'), findsOneWidget);
    expect(find.bySemanticsLabel('Abriendo Taskillo'), findsOneWidget);
  });

  testWidgets('login: logo, "Inicia sesión para seguir", separador y '
      '"Crear cuenta" con borde', (tester) async {
    await montarApp(tester);
    expect(find.byType(TaskilloLogo), findsOneWidget);
    expect(find.text('Taskillo'), findsOneWidget);
    expect(find.text('Inicia sesión para seguir'), findsOneWidget);
    expect(find.text('¿Todavía no tienes cuenta?'), findsOneWidget);
    expect(
      find.ancestor(
        of: find.text('Crear cuenta'),
        matching: find.byType(OutlinedButton),
      ),
      findsOneWidget,
    );
    // El separador va entre "He olvidado mi contraseña" y "Crear cuenta".
    double y(String t) => tester.getTopLeft(find.text(t)).dy;
    expect(
      y('He olvidado mi contraseña'),
      lessThan(y('¿Todavía no tienes cuenta?')),
    );
    expect(y('¿Todavía no tienes cuenta?'), lessThan(y('Crear cuenta')));
  });

  testWidgets('login: credenciales erróneas en un aviso rojo que no dice '
      'cuál falla', (tester) async {
    await montarApp(
      tester,
      handler: rutas({
        'POST /auth/login': (o) async =>
            json(401, errorJson('invalid_credentials')),
      }),
    );
    await escribir(tester, 'login-correo', 'ana@ejemplo.com');
    await escribir(tester, 'login-clave', 'mala-clave-123');
    await tocar(tester, find.byKey(const Key('login-enviar')));
    final aviso = _aviso(tester);
    expect(aviso.kind, NoticeKind.error);
    expect(aviso.message, 'Correo o contraseña incorrectos.');
    expect(aviso.actionLabel, isNull);
  });

  testWidgets('login: la sesión caducada sale en un aviso ámbar', (
    tester,
  ) async {
    await montarApp(
      tester,
      usuario: usuarioEjemplo(),
      handler: rutas({
        'GET /me/sessions': (o) async => json(401, errorJson('unauthorized')),
        'POST /auth/refresh': (o) async =>
            json(401, errorJson('invalid_refresh_token')),
      }),
    );
    await irAPestana(tester, 'Perfil');
    await tester.pumpAndSettle();
    final aviso = _aviso(tester);
    expect(aviso.kind, NoticeKind.warning);
    expect(aviso.message, 'Tu sesión ha caducado. Inicia sesión de nuevo.');
  });

  group('recuperar la contraseña (lámina 2)', () {
    Future<AppDePrueba> abrir(WidgetTester tester) async {
      final app = await montarApp(
        tester,
        handler: rutas({
          'POST /auth/forgot-password': (o) async => json(202, {}),
        }),
      );
      await tocar(tester, find.text('He olvidado mi contraseña'));
      return app;
    }

    testWidgets('icono, "Recupera tu contraseña" y su explicación', (
      tester,
    ) async {
      await abrir(tester);
      expect(find.text('He olvidado mi contraseña'), findsOneWidget); // barra
      expect(find.text('Recupera tu contraseña'), findsOneWidget);
      expect(find.text('Enviar enlace'), findsOneWidget);
      await tocar(tester, find.byKey(const Key('cuenta-atras')));
      expect(find.byKey(const Key('login-correo')), findsOneWidget);
    });

    testWidgets('"Revisa tu correo": mismo texto exista o no la cuenta, '
        'volver a enviar, cambiar correo e iniciar sesión', (tester) async {
      final app = await abrir(tester);
      await escribir(tester, 'olvide-correo', 'ana@ejemplo.com');
      await tocar(tester, find.byKey(const Key('olvide-enviar')));
      expect(find.text('Revisa tu correo'), findsOneWidget);
      expect(find.text('Mira tu bandeja de entrada'), findsOneWidget);
      expect(
        find.text(
          'Si hay una cuenta con ana@ejemplo.com, te llegará un mensaje con '
          'un enlace para elegir una contraseña nueva. Ábrelo en el '
          'navegador; caduca en una hora.',
        ),
        findsOneWidget,
      );
      expect(find.byType(AppNotice), findsNothing);
      await tocar(tester, find.byKey(const Key('olvide-reenviar')));
      expect(app.adapter.to('/auth/forgot-password'), hasLength(2));
      expect(_aviso(tester).kind, NoticeKind.info);
      expect(_aviso(tester).message, 'Hemos vuelto a enviar el correo.');
      expect(find.text('Cambiar correo'), findsOneWidget);
      await tocar(tester, find.byKey(const Key('olvide-iniciar-sesion')));
      expect(find.byKey(const Key('login-correo')), findsOneWidget);
    });
  });
}
