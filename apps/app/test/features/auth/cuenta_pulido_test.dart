import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_harness.dart';
import '../../support/fake_adapter.dart';

/// Pulido de las pantallas de cuenta (PU-19, deuda 10 de la 001).

bool _soloLectura(WidgetTester tester, String clave) => tester
    .widget<TextField>(find.descendant(
        of: find.byKey(Key(clave)), matching: find.byType(TextField)))
    .readOnly;

void main() {
  group('Cambiar correo', () {
    Future<AppDePrueba> abrir(WidgetTester tester) async {
      final app = await montarApp(tester,
          handler: rutas({
            'POST /auth/register': (o) async => json(202, {}),
            'POST /auth/forgot-password': (o) async => json(202, {}),
          }));
      return app;
    }

    testWidgets('registro, paso 2: "Cambiar correo" vuelve al correo y lo conserva',
        (tester) async {
      await abrir(tester);
      await tocar(tester, find.text('Crear cuenta'));
      await escribir(tester, 'reg-correo', 'ana@ejemplo.com');
      await tocar(tester, find.byKey(const Key('reg-pedir')));
      expect(find.text('Escribe el código'), findsOneWidget);
      await tocar(tester, find.byKey(const Key('reg-cambiar-correo')));
      expect(find.text('Crear cuenta'), findsWidgets);
      expect(find.byKey(const Key('reg-pedir')), findsOneWidget);
      expect(find.text('ana@ejemplo.com'), findsOneWidget);
    });

    testWidgets('registro, paso 3: la flecha atrás lleva al código y de ahí se cambia el correo',
        (tester) async {
      await abrir(tester);
      await tocar(tester, find.text('Crear cuenta'));
      await escribir(tester, 'reg-correo', 'ana@ejemplo.com');
      await tocar(tester, find.byKey(const Key('reg-pedir')));
      await escribir(tester, 'reg-codigo', 'abcd-efgh');
      await tocar(tester, find.byKey(const Key('reg-comprobar')));
      expect(find.byKey(const Key('reg-usuario')), findsOneWidget);
      await tocar(tester, find.byKey(const Key('cuenta-atras')));
      await tocar(tester, find.byKey(const Key('reg-cambiar-correo')));
      expect(find.byKey(const Key('reg-pedir')), findsOneWidget);
      expect(find.byKey(const Key('reg-usuario')), findsNothing);
    });

    testWidgets('olvidé mi contraseña: tras enviar se puede corregir el correo',
        (tester) async {
      await abrir(tester);
      await tocar(tester, find.text('He olvidado mi contraseña'));
      await escribir(tester, 'olvide-correo', 'ana@ejemplo.com');
      await tocar(tester, find.byKey(const Key('olvide-enviar')));
      expect(find.text('Revisa tu correo'), findsOneWidget);
      await tocar(tester, find.byKey(const Key('olvide-cambiar-correo')));
      expect(find.byKey(const Key('olvide-enviar')), findsOneWidget);
      expect(find.text('ana@ejemplo.com'), findsOneWidget);
    });
  });

  group('campos no editables mientras se envía', () {
    testWidgets('login', (tester) async {
      final espera = Completer<ResponseBody>();
      await montarApp(tester,
          handler: rutas({'POST /auth/login': (o) => espera.future}));
      await escribir(tester, 'login-correo', 'ana@ejemplo.com');
      await escribir(tester, 'login-clave', 'una-clave-larga-1');
      expect(_soloLectura(tester, 'login-correo'), isFalse);
      await tester.tap(find.byKey(const Key('login-enviar')));
      await tester.pump();
      expect(_soloLectura(tester, 'login-correo'), isTrue);
      expect(_soloLectura(tester, 'login-clave'), isTrue);
      espera.complete(json(500, {'error': 'x'}));
      await tester.pumpAndSettle();
      expect(_soloLectura(tester, 'login-correo'), isFalse);
    });

    testWidgets('registro, paso 1', (tester) async {
      final espera = Completer<ResponseBody>();
      await montarApp(tester,
          handler: rutas({'POST /auth/register': (o) => espera.future}));
      await tocar(tester, find.text('Crear cuenta'));
      await escribir(tester, 'reg-correo', 'ana@ejemplo.com');
      await tester.tap(find.byKey(const Key('reg-pedir')));
      await tester.pump();
      expect(_soloLectura(tester, 'reg-correo'), isTrue);
      espera.complete(json(202, {}));
      await tester.pumpAndSettle();
    });

    testWidgets('olvidé mi contraseña', (tester) async {
      final espera = Completer<ResponseBody>();
      await montarApp(tester,
          handler: rutas({'POST /auth/forgot-password': (o) => espera.future}));
      await tocar(tester, find.text('He olvidado mi contraseña'));
      await escribir(tester, 'olvide-correo', 'ana@ejemplo.com');
      await tester.tap(find.byKey(const Key('olvide-enviar')));
      await tester.pump();
      expect(_soloLectura(tester, 'olvide-correo'), isTrue);
      espera.complete(json(202, {}));
      await tester.pumpAndSettle();
    });
  });

  testWidgets('el botón de mostrar contraseña no es parada de tabulación',
      (tester) async {
    await montarApp(tester, handler: rutas({}));
    final ojo = find.byTooltip('Mostrar contraseña');
    final boton = tester.widget<IconButton>(find.descendant(
        of: find.byKey(const Key('login-clave')),
        matching: find.byType(IconButton)));
    expect(boton.focusNode?.skipTraversal, isTrue);
    // Sigue siendo pulsable con el ratón o el dedo.
    await tocar(tester, ojo);
    expect(find.byTooltip('Ocultar contraseña'), findsOneWidget);
  });

  testWidgets('"Enviando" es la misma etiqueta en todos los botones',
      (tester) async {
    final espera = Completer<ResponseBody>();
    await montarApp(tester,
        handler: rutas({'POST /auth/forgot-password': (o) => espera.future}));
    await tocar(tester, find.text('He olvidado mi contraseña'));
    await escribir(tester, 'olvide-correo', 'ana@ejemplo.com');
    await tester.tap(find.byKey(const Key('olvide-enviar')));
    await tester.pump();
    final p = tester.widget<CircularProgressIndicator>(
        find.byType(CircularProgressIndicator));
    expect(p.semanticsLabel, 'Enviando');
    espera.complete(json(202, {}));
    await tester.pumpAndSettle();
  });
}
