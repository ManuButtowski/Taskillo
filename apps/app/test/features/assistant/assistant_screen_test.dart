import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/router.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';

import '../../support/app_harness.dart';
import '../../support/fake_adapter.dart';
import '../../support/fakes.dart';

/// Martes 22 de diciembre de 2026, 10:00 en Madrid (09:00 UTC).
final ahora = DateTime.utc(2026, 12, 22, 9);

void main() {
  Future<AppDePrueba> abrir(WidgetTester tester, {Object? extra}) async {
    final a = await montarApp(
      tester,
      usuario: usuarioEjemplo(),
      handler: rutas({
        'GET /me/sessions': (o) async => json(200, {'sessions': []}),
      }),
      overrides: [clockProvider.overrideWithValue(() => ahora)],
    );
    await a.db
        .into(a.db.taskGroups)
        .insert(
          TaskGroupsCompanion.insert(
            id: 'g1',
            name: 'Gimnasio',
            colorHex: '#3B82F6',
            sortOrder: 0,
          ),
        );
    a.container.read(routerProvider).push('/asistente', extra: extra);
    await tester.pumpAndSettle();
    return a;
  }

  Finder k(String clave) => find.byKey(Key(clave));

  Future<void> escribir(WidgetTester tester, String frase) async {
    await tester.enterText(k('asistente-campo'), frase);
    await tester.pumpAndSettle();
  }

  bool crearActivo(WidgetTester tester) =>
      tester.widget<FilledButton>(k('asistente-crear')).onPressed != null;

  testWidgets(
    'vacío: el campo tiene el foco, hay ejemplos y no se puede crear',
    (tester) async {
      await abrir(tester);
      expect(k('pantalla-asistente'), findsOneWidget);
      expect(k('nav-rail'), findsNothing, reason: 'a pantalla completa');
      final campo = tester.widget<EditableText>(
        find.descendant(
          of: k('asistente-campo'),
          matching: find.byType(EditableText),
        ),
      );
      expect(campo.focusNode.hasFocus, isTrue);
      expect(k('asistente-ejemplos'), findsOneWidget);
      expect(k('asistente-tarjeta'), findsNothing);
      expect(crearActivo(tester), isFalse);
    },
  );

  testWidgets('un ejemplo rellena el campo y enseña la tarjeta', (
    tester,
  ) async {
    await abrir(tester);
    await tester.tap(
      find.descendant(
        of: k('asistente-ejemplos'),
        matching: find.text('Mañana de 9 a 9:30 dentista'),
      ),
    );
    await tester.pumpAndSettle();
    expect(k('asistente-ejemplos'), findsNothing);
    expect(find.text('Dentista'), findsOneWidget);
  });

  testWidgets('escenario 1: «mañana de 9 a 9:30 dentista» se ve y se crea, sin '
      'red', (tester) async {
    final a = await abrir(tester);
    final peticiones = a.adapter.requests.length;
    await escribir(tester, 'mañana de 9 a 9:30 dentista');
    expect(find.text('Dentista'), findsOneWidget);
    expect(find.text('Mañana, miércoles 23'), findsOneWidget);
    expect(find.text('09:00'), findsOneWidget);
    expect(find.text('30 min'), findsOneWidget);
    expect(crearActivo(tester), isTrue);

    await tester.tap(k('asistente-crear'));
    await tester.pumpAndSettle();

    expect(k('pantalla-asistente'), findsNothing);
    expect(find.text('Tarea creada'), findsOneWidget);
    final tareas = await a.db.select(a.db.tasks).get();
    expect(tareas, hasLength(1));
    expect(tareas.single.title, 'Dentista');
    expect(tareas.single.scheduledDate, '2026-12-23');
    expect(tareas.single.startTime, 540);
    expect(tareas.single.durationMinutes, 30);
    // Queda en la cola para sincronizar; el asistente no ha pedido nada a la red.
    expect(await a.db.select(a.db.syncOutbox).get(), hasLength(1));
    expect(a.adapter.requests.length, peticiones);
  });

  testWidgets('escenario 2: repetición, inicio y grupo', (tester) async {
    final a = await abrir(tester);
    await escribir(tester, 'los lunes y jueves a las 18:00 pesas en gimnasio');
    expect(find.text('Pesas'), findsOneWidget);
    expect(k('asistente-repeticion'), findsOneWidget);
    expect(k('asistente-grupo'), findsOneWidget);
    await tester.tap(k('asistente-crear'));
    await tester.pumpAndSettle();
    final t = (await a.db.select(a.db.tasks).get()).single;
    expect(t.title, 'Pesas');
    expect(t.recurrenceType, 'WEEKLY');
    expect(t.recurrenceDays, '[1,4]');
    expect(t.recurrenceStartDate, '2026-12-24');
    expect(t.startTime, 18 * 60);
    expect(t.groupId, 'g1');
    expect(t.scheduledDate, isNull);
  });

  testWidgets('escenario 3: sin nada reconocible, la frase entera y se puede '
      'crear', (tester) async {
    final a = await abrir(tester);
    await escribir(tester, 'regar las plantas del salón');
    expect(find.text('Regar las plantas del salón'), findsOneWidget);
    expect(find.text('Sin fecha'), findsOneWidget);
    expect(crearActivo(tester), isTrue);
    await tester.tap(k('asistente-crear'));
    await tester.pumpAndSettle();
    final t = (await a.db.select(a.db.tasks).get()).single;
    expect(t.title, 'Regar las plantas del salón');
    expect(t.scheduledDate, isNull);
    expect(t.startTime, isNull);
  });

  testWidgets('sin fecha: atajos «Hoy» y «Mañana»', (tester) async {
    final a = await abrir(tester);
    await escribir(tester, 'comprar pan');
    expect(k('asistente-atajo-hoy'), findsOneWidget);
    await tester.tap(k('asistente-atajo-manana'));
    await tester.pumpAndSettle();
    expect(k('asistente-atajo-hoy'), findsNothing);
    expect(find.text('Mañana, miércoles 23'), findsOneWidget);
    await tester.tap(k('asistente-crear'));
    await tester.pumpAndSettle();
    expect(
      (await a.db.select(a.db.tasks).get()).single.scheduledDate,
      '2026-12-23',
    );
  });

  testWidgets('con una fecha dicha no hay atajos', (tester) async {
    await abrir(tester);
    await escribir(tester, 'mañana comprar pan');
    expect(k('asistente-atajo-hoy'), findsNothing);
  });

  testWidgets('solo una fecha: sin título no se puede crear', (tester) async {
    await abrir(tester);
    await escribir(tester, 'mañana a las 9');
    expect(crearActivo(tester), isFalse);
    expect(k('asistente-falta-titulo'), findsOneWidget);
  });

  testWidgets('Intro crea la tarea', (tester) async {
    final a = await abrir(tester);
    await escribir(tester, 'comprar pan mañana');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(k('pantalla-asistente'), findsNothing);
    expect((await a.db.select(a.db.tasks).get()), hasLength(1));
  });

  testWidgets('dos toques en «Crear» crean una sola tarea', (tester) async {
    final a = await abrir(tester);
    await escribir(tester, 'comprar pan mañana');
    final boton = tester.getCenter(k('asistente-crear'));
    await tester.tapAt(boton);
    await tester.tapAt(boton);
    await tester.pumpAndSettle();
    expect((await a.db.select(a.db.tasks).get()), hasLength(1));
  });

  testWidgets('escenario 5: con texto, salir pregunta antes de descartarlo', (
    tester,
  ) async {
    final a = await abrir(tester);
    await escribir(tester, 'comprar pan');
    await tester.tap(k('asistente-cerrar'));
    await tester.pumpAndSettle();
    expect(find.text('¿Descartar los cambios?'), findsOneWidget);
    await tester.tap(find.text('Seguir editando'));
    await tester.pumpAndSettle();
    expect(k('pantalla-asistente'), findsOneWidget);
    expect(find.text('comprar pan'), findsOneWidget);
    await tester.tap(k('asistente-cerrar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Descartar'));
    await tester.pumpAndSettle();
    expect(k('pantalla-asistente'), findsNothing);
    expect(await a.db.select(a.db.tasks).get(), isEmpty);
  });

  testWidgets('sin texto, salir no pregunta (y Escape también sale)', (
    tester,
  ) async {
    await abrir(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(k('pantalla-asistente'), findsNothing);
  });

  testWidgets('el botón del Calendario abre el asistente, sin fecha, y crear '
      'vuelve al Calendario', (tester) async {
    final a = await montarApp(
      tester,
      usuario: usuarioEjemplo(),
      handler: rutas({
        'GET /me/sessions': (o) async => json(200, {'sessions': []}),
      }),
      overrides: [clockProvider.overrideWithValue(() => ahora)],
    );
    await tester.pumpAndSettle();
    expect(k('pantalla-calendario'), findsOneWidget);
    await tester.tap(k('abrir-asistente'));
    await tester.pumpAndSettle();
    expect(k('pantalla-asistente'), findsOneWidget);
    await escribir(tester, 'llamar al banco');
    expect(find.text('Sin fecha'), findsOneWidget);
    await tester.tap(k('asistente-crear'));
    await tester.pumpAndSettle();
    expect(k('pantalla-asistente'), findsNothing);
    expect(k('pantalla-calendario'), findsOneWidget);
    final t = (await a.db.select(a.db.tasks).get()).single;
    expect(t.title, 'Llamar al banco');
    expect(t.scheduledDate, isNull);
  });

  test('guardia: lib/features/assistant no usa print, debugPrint, dio ni el '
      'cliente de la API', () {
    final prohibido = RegExp(
      r'\b(?:print|debugPrint)\s*\(|package:dio|api_client|apiClientProvider|data/generated/api',
    );
    final fallos = <String>[];
    for (final f
        in Directory('lib/features/assistant')
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'))) {
      final codigo = f
          .readAsStringSync()
          .replaceAll(RegExp(r'/\*.*?\*/', dotAll: true), '')
          .replaceAll(RegExp(r'(^|\s)//.*$', multiLine: true), r'$1');
      if (prohibido.hasMatch(codigo)) fallos.add(f.path);
    }
    expect(fallos, isEmpty);
  });
}
