// T023: diálogo del permiso de alarmas exactas (FR-022; lámina 10).
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:taskillo/alarms/alarm_providers.dart';
import 'package:taskillo/alarms/alarm_scheduler.dart';
import 'package:taskillo/alarms/exact_alarm_dialog.dart';
import 'package:taskillo/core/router.dart';
import 'package:taskillo/core/theme.dart';

Future<Future<bool> Function()> _abrir(WidgetTester tester) async {
  Future<bool>? resultado;
  await tester.pumpWidget(
    MaterialApp(
      theme: temaClaro(),
      locale: const Locale('es'),
      supportedLocales: const [Locale('es')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => resultado = showExactAlarmDialog(context),
            child: const Text('abrir'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
  return () => resultado!;
}

void main() {
  group('diálogo', () {
    testWidgets('textos de la lámina 10', (tester) async {
      await _abrir(tester);
      expect(find.text('Alarmas a la hora exacta'), findsOneWidget);
      expect(
        find.textContaining('Alarmas y recordatorios', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.text(
          'Si no lo activas, pueden sonar con unos minutos de retraso.',
        ),
        findsOneWidget,
      );
      expect(find.text('Ahora no'), findsOneWidget);
      expect(find.text('Ir a ajustes'), findsOneWidget);
      await expectLater(tester, meetsGuideline(textContrastGuideline));
    });

    testWidgets('"Ahora no" devuelve false y "Ir a ajustes", true', (
      tester,
    ) async {
      var r = await _abrir(tester);
      await tester.tap(find.text('Ahora no'));
      await tester.pumpAndSettle();
      expect(await r(), isFalse);

      r = await _abrir(tester);
      await tester.tap(find.text('Ir a ajustes'));
      await tester.pumpAndSettle();
      expect(await r(), isTrue);
    });

    testWidgets('cerrarlo sin elegir cuenta como "Ahora no"', (tester) async {
      final r = await _abrir(tester);
      await tester.tapAt(const Offset(5, 5)); // fuera del diálogo
      await tester.pumpAndSettle();
      expect(await r(), isFalse);
    });
  });

  group('requestExactAlarmsExplained (FR-022)', () {
    late List<String> pasos;
    late bool exacta;
    late bool respuesta;

    Future<void> pedir({bool conDialogo = true}) => requestExactAlarmsExplained(
      canScheduleExact: () async => exacta,
      explain: conDialogo
          ? () async {
              pasos.add('dialogo');
              return respuesta;
            }
          : null,
      openSettings: () async => pasos.add('ajustes'),
    );

    setUp(() {
      pasos = [];
      exacta = false;
      respuesta = true;
    });

    test('se muestra antes de abrir los ajustes', () async {
      await pedir();
      expect(pasos, ['dialogo', 'ajustes']);
    });

    test('"Ahora no" no abre los ajustes', () async {
      respuesta = false;
      await pedir();
      expect(pasos, ['dialogo']);
    });

    test('con el permiso ya concedido no se muestra nada', () async {
      exacta = true;
      await pedir();
      expect(pasos, isEmpty);
    });

    test('sin diálogo (segundo plano) nunca se abren los ajustes', () async {
      await pedir(conDialogo: false);
      expect(pasos, isEmpty);
    });
  });

  // Hallazgo 3 del QA del bloque 5: sin la app montada (el router aún no tiene
  // contexto) el explicador no puede enseñar el diálogo; devuelve `false` (no se abren
  // los ajustes) sin lanzar.
  test(
    'el explicador sin contexto del router devuelve false sin excepción',
    () async {
      final router = GoRouter(
        routes: [GoRoute(path: '/', builder: (_, _) => const SizedBox())],
      );
      addTearDown(router.dispose);
      final container = ProviderContainer(
        overrides: [routerProvider.overrideWithValue(router)],
      );
      addTearDown(container.dispose);
      final explicar = container.read(exactAlarmExplainerProvider);
      expect(router.routerDelegate.navigatorKey.currentContext, isNull);
      expect(await explicar(), isFalse);
    },
  );
}
