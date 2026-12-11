// Registro en tres pasos (T025, FR-019, research R15; láminas 1 y 2).
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/features/auth/code_field.dart';
import 'package:taskillo/shared/widgets.dart';

import '../../support/app_harness.dart';
import '../../support/fake_adapter.dart';

Map<String, Object> _auth() => {
  'user': userJson(),
  'tokens': tokensJson('A1', 'R1'),
};

Future<AppDePrueba> _abrir(
  WidgetTester tester,
  Map<String, Handler> extra,
) async {
  final app = await montarApp(
    tester,
    handler: rutas({
      'POST /auth/register': (o) async => json(202, {}),
      ...extra,
    }),
  );
  await tocar(tester, find.text('Crear cuenta'));
  return app;
}

Future<void> _paso1(WidgetTester tester) async {
  await escribir(tester, 'reg-correo', 'ana@ejemplo.com');
  await tocar(tester, find.byKey(const Key('reg-pedir')));
}

Future<void> _irAlPaso3(
  WidgetTester tester, {
  String codigo = 'abcd-efgh',
}) async {
  await _paso1(tester);
  await escribir(tester, 'reg-codigo', codigo);
  await tocar(tester, find.byKey(const Key('reg-comprobar')));
}

Future<void> _rellenarPaso3(
  WidgetTester tester, {
  String usuario = 'ana_01',
}) async {
  await escribir(tester, 'reg-usuario', usuario);
  await escribir(tester, 'reg-nombre', 'Ana');
  await escribir(tester, 'reg-clave', 'una-clave-larga-1');
}

String _codigo(WidgetTester tester) => tester
    .widget<EditableText>(
      find.descendant(
        of: find.byKey(const Key('reg-codigo')),
        matching: find.byType(EditableText),
      ),
    )
    .controller
    .text;

/// Texto de las ocho casillas, tal como se ven (sin el guion).
String _casillas(WidgetTester tester) {
  final textos = tester
      .widgetList<Text>(
        find.descendant(
          of: find.byKey(const Key('reg-codigo')),
          matching: find.byType(Text),
        ),
      )
      .map((t) => t.data ?? '')
      .where((t) => t.length == 1 && t != '–');
  return textos.join();
}

void main() {
  group('código de ocho casillas (R15)', () {
    Future<TextEditingController> montar(WidgetTester tester) async {
      final c = TextEditingController();
      addTearDown(c.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: temaClaro(),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: CodeField(key: const Key('reg-codigo'), controller: c),
            ),
          ),
        ),
      );
      return c;
    }

    testWidgets('pegar con guion lo quita y deja ocho casillas', (
      tester,
    ) async {
      final c = await montar(tester);
      await tester.enterText(find.byKey(const Key('reg-codigo')), 'K7QM-2XPA');
      await tester.pump();
      expect(c.text, 'K7QM2XPA');
      expect(_casillas(tester), 'K7QM2XPA');
    });

    testWidgets('pegar en minúsculas y sin guion pasa a mayúsculas', (
      tester,
    ) async {
      final c = await montar(tester);
      await tester.enterText(find.byKey(const Key('reg-codigo')), 'k7qm2xpa');
      await tester.pump();
      expect(c.text, 'K7QM2XPA');
    });

    testWidgets('no admite más de ocho ni otros signos', (tester) async {
      final c = await montar(tester);
      await tester.enterText(
        find.byKey(const Key('reg-codigo')),
        ' k7 qm-2x.pa99 ',
      );
      await tester.pump();
      expect(c.text, 'K7QM2XPA');
    });

    testWidgets('borrar hacia atrás quita la última casilla', (tester) async {
      final c = await montar(tester);
      await tester.tap(find.byKey(const Key('reg-codigo')));
      await tester.enterText(find.byKey(const Key('reg-codigo')), 'K7QM2X');
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();
      expect(c.text, 'K7QM2');
      expect(_casillas(tester), 'K7QM2');
    });

    testWidgets('el lector de pantalla lee un campo "Código de 8 caracteres"', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      await montar(tester);
      await tester.enterText(find.byKey(const Key('reg-codigo')), 'K7QM');
      await tester.pump();
      expect(
        tester.getSemantics(find.byType(EditableText)),
        isSemantics(
          label: 'Código de 8 caracteres',
          value: 'K7QM',
          isTextField: true,
          isFocused: true,
        ),
      );
      // Las casillas dibujadas no se leen una a una.
      expect(find.bySemanticsLabel('K'), findsNothing);
      semantica.dispose();
    });
  });

  testWidgets('paso 1: solo pide el correo y valida en local', (tester) async {
    final app = await _abrir(tester, {});
    expect(find.text('¿Cuál es tu correo?'), findsOneWidget);
    expect(find.byKey(const Key('reg-usuario')), findsNothing);
    await tocar(tester, find.byKey(const Key('reg-pedir')));
    expect(find.text('Escribe tu correo.'), findsOneWidget);
    expect(app.adapter.requests, isEmpty);
  });

  testWidgets('progreso "Paso N de 3" con barra de tres tramos en los tres '
      'pasos', (tester) async {
    final semantica = tester.ensureSemantics();
    await _abrir(tester, {});
    Color tramo(int i) =>
        (tester.widget<Container>(find.byKey(Key('reg-tramo-$i'))).decoration!
                as BoxDecoration)
            .color!;
    final e = Theme.of(tester.element(find.byKey(const Key('reg-correo'))))
        .colorScheme;

    expect(find.text('Paso 1 de 3 · Tu correo'), findsOneWidget);
    expect(find.bySemanticsLabel('Paso 1 de 3, Tu correo'), findsOneWidget);
    expect(
      [tramo(1), tramo(2), tramo(3)],
      [e.primary, e.outlineVariant, e.outlineVariant],
    );

    await _paso1(tester);
    expect(find.text('Paso 2 de 3 · Código'), findsOneWidget);
    expect(
      [tramo(1), tramo(2), tramo(3)],
      [e.primary, e.primary, e.outlineVariant],
    );

    await escribir(tester, 'reg-codigo', 'K7QM2XPA');
    await tocar(tester, find.byKey(const Key('reg-comprobar')));
    expect(find.text('Paso 3 de 3 · Tus datos'), findsOneWidget);
    expect([tramo(1), tramo(2), tramo(3)], [e.primary, e.primary, e.primary]);
    semantica.dispose();
  });

  testWidgets('paso 2: aviso con el correo sin revelar si existe, ayuda y '
      'opciones', (tester) async {
    final app = await _abrir(tester, {});
    await _paso1(tester);
    expect(find.text('Escribe el código'), findsOneWidget);
    expect(
      find.text(
        'Si ana@ejemplo.com es correcto, recibirás en unos minutos un código '
        'de 8 caracteres.',
      ),
      findsOneWidget,
    );
    expect(
      find.text('Caduca en 30 minutos. Con o sin guion, como prefieras.'),
      findsOneWidget,
    );
    expect(find.text('Comprobar código'), findsOneWidget);
    await tocar(tester, find.byKey(const Key('reg-otro-codigo')));
    expect(app.adapter.to('/auth/register'), hasLength(2));
    expect(find.text('Te hemos enviado un código nuevo.'), findsOneWidget);
  });

  testWidgets('paso 2: "Comprobar código" con un código incompleto avisa y no '
      'avanza', (tester) async {
    await _abrir(tester, {});
    await _paso1(tester);
    await escribir(tester, 'reg-codigo', 'K7Q');
    await tocar(tester, find.byKey(const Key('reg-comprobar')));
    expect(find.text('El código tiene 8 letras o números.'), findsOneWidget);
    expect(find.byKey(const Key('reg-usuario')), findsNothing);
  });

  testWidgets('paso 1: sin red muestra el aviso y permite reintentar', (
    tester,
  ) async {
    var fallar = true;
    await _abrir(tester, {
      'POST /auth/register': (o) async {
        if (fallar) {
          throw DioException.connectionError(
            requestOptions: o,
            reason: 'sin red',
          );
        }
        return json(202, {});
      },
    });
    await _paso1(tester);
    expect(find.textContaining('No hay conexión a internet'), findsOneWidget);
    expect(find.text('Escribe el código'), findsNothing);
    fallar = false;
    await tocar(tester, find.text('Reintentar'));
    expect(find.text('Escribe el código'), findsOneWidget);
  });

  testWidgets('la flecha atrás vuelve al paso anterior y, en el 1, al login', (
    tester,
  ) async {
    await _abrir(tester, {});
    await _irAlPaso3(tester);
    expect(find.byKey(const Key('reg-usuario')), findsOneWidget);
    await tocar(tester, find.byKey(const Key('cuenta-atras')));
    expect(find.text('Escribe el código'), findsOneWidget);
    expect(_codigo(tester), 'ABCDEFGH');
    await tocar(tester, find.byKey(const Key('cuenta-atras')));
    expect(find.text('¿Cuál es tu correo?'), findsOneWidget);
    await tocar(tester, find.byKey(const Key('cuenta-atras')));
    expect(find.byKey(const Key('login-correo')), findsOneWidget);
  });

  testWidgets(
    'paso 3: completa el registro (código sin guion y en minúsculas)',
    (tester) async {
      final app = await _abrir(tester, {
        'POST /auth/register/complete': (o) async => json(201, _auth()),
      });
      await _irAlPaso3(tester, codigo: 'abcdefgh');
      expect(find.text('Completa tu cuenta'), findsOneWidget);
      expect(find.textContaining('ana@ejemplo.com'), findsOneWidget);
      await _rellenarPaso3(tester);
      await tocar(tester, find.byKey(const Key('reg-completar')));
      expect(find.byKey(const Key('pantalla-calendario')), findsOneWidget);
      final cuerpo = app.adapter.to('/auth/register/complete').single.data;
      final m = (cuerpo is String ? jsonDecode(cuerpo) : cuerpo) as Map;
      expect(m['email'], 'ana@ejemplo.com');
      expect(m['code'], 'ABCD-EFGH');
      expect(m['username'], 'ana_01');
    },
  );

  testWidgets('paso 3: el usuario lleva "@" delante', (tester) async {
    await _abrir(tester, {});
    await _irAlPaso3(tester);
    final campo = tester.widget<TextField>(
      find.descendant(
        of: find.byKey(const Key('reg-usuario')),
        matching: find.byType(TextField),
      ),
    );
    expect(campo.decoration!.prefixText, '@');
  });

  testWidgets('paso 3: validación local de cada campo', (tester) async {
    final app = await _abrir(tester, {});
    await _irAlPaso3(tester);
    await tocar(tester, find.byKey(const Key('reg-completar')));
    expect(find.text('Escribe un nombre de usuario.'), findsOneWidget);
    expect(find.text('Escribe tu nombre visible.'), findsOneWidget);
    expect(find.text('Escribe una contraseña.'), findsOneWidget);
    await _rellenarPaso3(tester, usuario: 'a!');
    await escribir(tester, 'reg-clave', 'corta');
    await tocar(tester, find.byKey(const Key('reg-completar')));
    expect(
      find.text('Usa de 3 a 30 letras, números o guion bajo.'),
      findsOneWidget,
    );
    expect(
      find.text('La contraseña debe tener al menos 10 caracteres.'),
      findsOneWidget,
    );
    expect(app.adapter.to('/auth/register/complete'), isEmpty);
  });

  testWidgets('código no válido según el servidor: vuelve al paso 2 con el '
      'error en el código y deja pedir otro', (tester) async {
    final app = await _abrir(tester, {
      'POST /auth/register/complete': (o) async =>
          json(400, errorJson('invalid_code')),
    });
    await _irAlPaso3(tester);
    await _rellenarPaso3(tester);
    await tocar(tester, find.byKey(const Key('reg-completar')));
    expect(find.text('Paso 2 de 3 · Código'), findsOneWidget);
    expect(find.text('El código no es válido o ha caducado.'), findsOneWidget);
    await tocar(tester, find.text('Pedir otro código'));
    expect(app.adapter.to('/auth/register'), hasLength(2));
    expect(find.text('Te hemos enviado un código nuevo.'), findsOneWidget);
    expect(_codigo(tester), isEmpty);
    // Los datos del paso 3 se conservan.
    await escribir(tester, 'reg-codigo', 'K7QM2XPA');
    await tocar(tester, find.byKey(const Key('reg-comprobar')));
    expect(find.text('ana_01'), findsOneWidget);
  });

  testWidgets('paso 3: nombre de usuario ocupado se marca en su campo', (
    tester,
  ) async {
    await _abrir(tester, {
      'POST /auth/register/complete': (o) async =>
          json(409, errorJson('username_taken')),
    });
    await _irAlPaso3(tester);
    await _rellenarPaso3(tester);
    await tocar(tester, find.byKey(const Key('reg-completar')));
    // Dentro del propio campo (no en el aviso general).
    expect(
      find.descendant(
        of: find.byKey(const Key('reg-usuario')),
        matching: find.text('Ese nombre de usuario ya está en uso.'),
      ),
      findsOneWidget,
    );
    expect(find.byType(AvisoDeError), findsNothing);
    // El resto de datos se conserva para probar otro nombre.
    expect(find.text('Ana'), findsOneWidget);
  });

  testWidgets('paso 3: contraseña débil según el servidor', (tester) async {
    await _abrir(tester, {
      'POST /auth/register/complete': (o) async =>
          json(422, errorJson('weak_password')),
    });
    await _irAlPaso3(tester);
    await _rellenarPaso3(tester);
    await tocar(tester, find.byKey(const Key('reg-completar')));
    expect(find.textContaining('demasiado común'), findsOneWidget);
  });

  testWidgets('Enter en la contraseña completa el registro', (tester) async {
    final app = await _abrir(tester, {
      'POST /auth/register/complete': (o) async => json(201, _auth()),
    });
    await _irAlPaso3(tester);
    await _rellenarPaso3(tester);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(app.adapter.to('/auth/register/complete'), hasLength(1));
  });
}
