import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taskillo/core/theme_mode.dart';
import 'package:taskillo/features/auth/auth_providers.dart';

import '../../support/app_harness.dart';
import '../../support/fake_adapter.dart';
import '../../support/fakes.dart';
import '../../support/se_lee_entero.dart';

Future<AppDePrueba> _perfil(WidgetTester tester) async {
  final app = await montarApp(
    tester,
    usuario: usuarioEjemplo(),
    handler: rutas({
      'GET /me/sessions': (o) async => json(200, {'sessions': []}),
    }),
  );
  await irAPestana(tester, 'Perfil');
  return app;
}

ThemeMode? _modoDeLaApp(WidgetTester tester) =>
    tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode;

Brightness _brillo(WidgetTester tester) => Theme.of(
  tester.element(find.byKey(const Key('perfil-tema'))),
).brightness;

/// Modo que se lee al arrancar con [guardado] en el almacenamiento.
Future<ThemeMode> _alArrancar(Map<String, Object> guardado) async {
  SharedPreferences.setMockInitialValues(guardado);
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(
        await SharedPreferences.getInstance(),
      ),
    ],
  );
  addTearDown(container.dispose);
  return container.read(themeModeProvider);
}

void main() {
  testWidgets('sin elegir nada, la app sigue el tema del sistema', (
    tester,
  ) async {
    await _perfil(tester);
    expect(_modoDeLaApp(tester), ThemeMode.system);
    expect(
      tester
          .widget<SegmentedButton<ThemeMode>>(
            find.byKey(const Key('perfil-tema')),
          )
          .selected,
      {ThemeMode.system},
    );
  });

  testWidgets('elegir Oscuro o Claro cambia la app al momento y se guarda', (
    tester,
  ) async {
    await _perfil(tester);
    final prefs = await SharedPreferences.getInstance();

    await tocar(tester, find.text('Oscuro'));
    expect(_modoDeLaApp(tester), ThemeMode.dark);
    expect(_brillo(tester), Brightness.dark);
    expect(prefs.getString('theme_mode'), 'dark');

    await tocar(tester, find.text('Claro'));
    expect(_modoDeLaApp(tester), ThemeMode.light);
    expect(_brillo(tester), Brightness.light);
    expect(prefs.getString('theme_mode'), 'light');

    await tocar(tester, find.text('Sistema'));
    expect(_modoDeLaApp(tester), ThemeMode.system);
    expect(prefs.getString('theme_mode'), 'system');
  });

  test('al arrancar se aplica lo guardado', () async {
    expect(await _alArrancar({'theme_mode': 'dark'}), ThemeMode.dark);
    expect(await _alArrancar({'theme_mode': 'light'}), ThemeMode.light);
    expect(await _alArrancar({}), ThemeMode.system);
    expect(await _alArrancar({'theme_mode': 'azul'}), ThemeMode.system);
  });

  testWidgets('los nombres de los temas se leen enteros con letra grande', (
    tester,
  ) async {
    await _perfil(tester);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final ancho in [320.0, 360.0, 600.0, 1100.0]) {
      for (final letra in [1.0, 1.3, 2.0]) {
        tester.view.physicalSize = Size(ancho, 1600);
        tester.platformDispatcher.textScaleFactorTestValue = letra;
        await tester.pumpAndSettle();
        final selector = find.byKey(const Key('perfil-tema'));
        await tester.ensureVisible(selector);
        await tester.pumpAndSettle();
        for (final nombre in ['Sistema', 'Claro', 'Oscuro']) {
          seLeeEntero(
            tester,
            find.descendant(of: selector, matching: find.text(nombre)),
            unaLinea: true,
          );
        }
      }
    }
  });
}
