@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart'
    show clockProvider;

import '../support/app_harness.dart';
import '../support/fake_adapter.dart';
import '../support/fakes.dart';
import 'laminas.dart';

/// Estadísticas (spec 007, T019): la vista mensual en los tres anchos, en claro y oscuro; la
/// anual, el estado vacío y el diálogo de la meta en compacto. Los datos son las láminas
/// (`sembrarCopasLamina`): tres años de copas hasta el 9 de diciembre de 2026, con 20 copas el 3
/// de diciembre, la copa provisional de hoy y febrero de 2024 vacío. Referencias generadas en
/// Linux con `scripts/goldens.sh`.
Future<void> _foto(
  WidgetTester tester,
  Size tamano,
  String nombre, {
  Brightness brillo = Brightness.light,
  bool conDatos = true,
  Future<void> Function(WidgetTester tester)? antes,
}) async {
  WidgetsApp.debugAllowBannerOverride = false;
  addTearDown(() => WidgetsApp.debugAllowBannerOverride = true);
  tester.platformDispatcher.platformBrightnessTestValue = brillo;
  addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
  final app = await montarApp(
    tester,
    usuario: usuarioEjemplo(),
    handler: rutas({
      'GET /me/sessions': (o) async => json(200, {'sessions': []}),
    }),
    overrides: [...sincronizado, clockProvider.overrideWithValue(relojLamina)],
  );
  if (conDatos) await sembrarCopasLamina(app.db);
  tester.view.physicalSize = tamano;
  await tester.pumpAndSettle();
  await irAPestana(tester, 'Perfil');
  await tocar(tester, find.byKey(const Key('ver-estadisticas')));
  if (antes != null) await antes(tester);
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('referencias/$nombre.png'),
  );
}

void main() {
  setUpAll(initTimeZones);

  for (final (sufijo, brillo) in [
    ('claro', Brightness.light),
    ('oscuro', Brightness.dark),
  ]) {
    testWidgets('mes en compacto, $sufijo', (tester) async {
      await _foto(
        tester,
        const Size(400, 1900),
        'estadisticas_mes_compacto_$sufijo',
        brillo: brillo,
      );
    });

    testWidgets('mes en medio, $sufijo', (tester) async {
      await _foto(
        tester,
        const Size(800, 1700),
        'estadisticas_mes_medio_$sufijo',
        brillo: brillo,
      );
    });

    testWidgets('mes en amplio, dos columnas, $sufijo', (tester) async {
      await _foto(
        tester,
        const Size(1280, 900),
        'estadisticas_mes_amplio_$sufijo',
        brillo: brillo,
      );
    });
  }

  testWidgets('año en compacto, claro', (tester) async {
    await _foto(
      tester,
      const Size(400, 1500),
      'estadisticas_anio_compacto_claro',
      antes: (t) async {
        await tocar(
          t,
          find.descendant(
            of: find.byKey(const Key('selector-mes-anio')),
            matching: find.text('Año'),
          ),
        );
      },
    );
  });

  testWidgets('filtrado por un grupo, año en amplio, oscuro', (tester) async {
    await _foto(
      tester,
      const Size(1280, 900),
      'estadisticas_anio_amplio_oscuro',
      brillo: Brightness.dark,
      antes: (t) async {
        await tocar(t, find.byKey(const Key('filtro-grupo-casa')));
        await tocar(
          t,
          find.descendant(
            of: find.byKey(const Key('selector-mes-anio')),
            matching: find.text('Año'),
          ),
        );
      },
    );
  });

  testWidgets('sin copas, compacto, claro', (tester) async {
    await _foto(
      tester,
      const Size(400, 800),
      'estadisticas_vacio_compacto_claro',
      conDatos: false,
    );
  });

  testWidgets('meta diaria, compacto, oscuro', (tester) async {
    await _foto(
      tester,
      const Size(400, 860),
      'estadisticas_meta_compacto_oscuro',
      brillo: Brightness.dark,
      antes: (t) async {
        await t.scrollUntilVisible(
          find.byKey(const Key('cambiar-meta')),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tocar(t, find.byKey(const Key('cambiar-meta')));
        await tocar(t, find.byKey(const Key('meta-mas')));
      },
    );
  });
}
