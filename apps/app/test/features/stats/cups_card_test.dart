// Tarjeta "Tus copas" del Perfil (spec 007, T015; research R12): copas, rachas y completadas con la
// app real y una base en memoria; el provisional, el estado sin copas y el singular.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';

import '../../support/app_harness.dart';
import '../../support/copas.dart';
import '../../support/fakes.dart';

/// Martes 15 de diciembre de 2026 a las 12:00 en Madrid.
DateTime _reloj() => DateTime.utc(2026, 12, 15, 11);

Future<AppDePrueba> _perfil(WidgetTester tester) async {
  final app = await montarApp(
    tester,
    usuario: usuarioEjemplo(),
    overrides: [clockProvider.overrideWithValue(_reloj)],
  );
  await irAPestana(tester, 'Perfil');
  return app;
}

String _texto(WidgetTester tester, String clave) =>
    tester.widget<Text>(find.byKey(Key(clave))).data!;

void main() {
  setUpAll(initTimeZones);


  testWidgets('muestra copas, racha actual, máxima y completadas', (
    tester,
  ) async {
    final app = await _perfil(tester);
    // Racha de 3 días hasta hoy y otra más larga, de 4, en noviembre.
    for (final d in ['2026-12-13', '2026-12-14', '2026-12-15']) {
      await sembrarCompletado(app.db, d);
    }
    for (final d in ['2026-11-01', '2026-11-02', '2026-11-03', '2026-11-04']) {
      await sembrarCompletado(app.db, d);
    }
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('tarjeta-tus-copas')), findsOneWidget);
    expect(find.text('Tus copas'), findsOneWidget);
    expect(_texto(tester, 'copas-totales'), '7');
    expect(_texto(tester, 'copas-racha-actual'), '3 días');
    expect(_texto(tester, 'copas-racha-maxima'), '4 días');
    expect(_texto(tester, 'copas-completadas'), '7');
    expect(find.byKey(const Key('copas-pendientes')), findsNothing);
    expect(find.byKey(const Key('copas-sin-copas')), findsNothing);
    expect(find.byKey(const Key('ver-estadisticas')), findsOneWidget);
  });

  testWidgets('un completado sin confirmar muestra "Pendiente de confirmar"', (
    tester,
  ) async {
    final app = await _perfil(tester);
    await sembrarCompletado(app.db, '2026-12-14');
    await sembrarCompletado(app.db, '2026-12-15', confirmado: false);
    await tester.pumpAndSettle();

    expect(find.text('Pendiente de confirmar'), findsOneWidget);
    // La estimación cuenta la copa provisional y la racha de dos días.
    expect(_texto(tester, 'copas-totales'), '2');
    expect(_texto(tester, 'copas-racha-actual'), '2 días');
  });

  testWidgets('sin copas muestra ceros y la invitación a completar tareas', (
    tester,
  ) async {
    await _perfil(tester);

    expect(_texto(tester, 'copas-totales'), '0');
    expect(_texto(tester, 'copas-racha-actual'), '0 días');
    expect(_texto(tester, 'copas-racha-maxima'), '0 días');
    expect(_texto(tester, 'copas-completadas'), '0');
    expect(find.byKey(const Key('copas-sin-copas')), findsOneWidget);
    expect(find.byKey(const Key('copas-pendientes')), findsNothing);
    // Aun sin copas, se puede abrir la pantalla de estadísticas.
    expect(find.byKey(const Key('ver-estadisticas')), findsOneWidget);
  });

  testWidgets('"1 copa" y "1 día" van en singular', (tester) async {
    final app = await _perfil(tester);
    await sembrarCompletado(app.db, '2026-12-15');
    await tester.pumpAndSettle();

    expect(_texto(tester, 'copas-racha-actual'), '1 día');
    expect(find.text('copa'), findsOneWidget);
  });
}
