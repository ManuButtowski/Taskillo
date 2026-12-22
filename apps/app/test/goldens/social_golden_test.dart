@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/core/router.dart';
import 'package:taskillo/data/generated/exports.dart' show User;
import 'package:taskillo/features/tasks/tasks_providers.dart'
    show clockProvider;

import '../support/app_harness.dart';
import '../support/fake_adapter.dart';
import '../support/fakes.dart';
import 'laminas.dart';

/// Pantallas sociales (spec 008, T025): Social apagado; ranking y solicitudes en compacto;
/// amigos con el detalle al lado en amplio; cuadrante de un amigo; y Privacidad, en claro y
/// oscuro. Datos de `rutasSocialLamina` y `gruposLamina` (miércoles 9 de diciembre de 2026).
/// Referencias generadas en Linux con `scripts/goldens.sh`.
Future<void> _foto(
  WidgetTester tester,
  Size tamano,
  String nombre, {
  Brightness brillo = Brightness.light,
  bool social = true,
  String? ruta,
  Future<void> Function(WidgetTester tester)? antes,
}) async {
  WidgetsApp.debugAllowBannerOverride = false;
  addTearDown(() => WidgetsApp.debugAllowBannerOverride = true);
  tester.platformDispatcher.platformBrightnessTestValue = brillo;
  addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
  final app = await montarApp(
    tester,
    usuario: User.fromJson({
      ...usuarioEjemplo().toJson(),
      'socialEnabled': social,
      'shareSchedule': social,
      'photosEnabled': false,
    }),
    handler: rutas({
      'GET /me/sessions': (o) async => json(200, {'sessions': []}),
      ...rutasSocialLamina(),
      ...rutasTimelineLamina(),
    }),
    overrides: [...sincronizado, clockProvider.overrideWithValue(relojLamina)],
  );
  await sembrarGruposLamina(app.db);
  tester.view.physicalSize = tamano;
  await tester.pumpAndSettle();
  if (ruta == null) {
    await irAPestana(tester, 'Social');
  } else {
    app.container.read(routerProvider).go(ruta);
    await tester.pumpAndSettle();
  }
  if (antes != null) await antes(tester);
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('referencias/$nombre.png'),
  );
}

void main() {
  setUpAll(initTimeZones);

  testWidgets('Social apagado en compacto', (tester) async {
    await _foto(
      tester,
      const Size(400, 800),
      'social_apagado_compacto_claro',
      social: false,
    );
  });

  testWidgets('Solicitudes en compacto', (tester) async {
    await _foto(
      tester,
      const Size(400, 800),
      'social_solicitudes_compacto_claro',
      ruta: '/social/solicitudes',
    );
  });

  for (final (sufijo, brillo) in [
    ('claro', Brightness.light),
    ('oscuro', Brightness.dark),
  ]) {
    testWidgets('ranking en compacto, $sufijo', (tester) async {
      await _foto(
        tester,
        const Size(400, 800),
        'social_ranking_compacto_$sufijo',
        brillo: brillo,
        // El timeline es el primer segmento desde la 009.
        antes: (tester) => tocar(tester, find.text('Ranking')),
      );
    });

    testWidgets('amigos y detalle en amplio, $sufijo', (tester) async {
      await _foto(
        tester,
        const Size(1280, 900),
        'social_amigos_amplio_$sufijo',
        brillo: brillo,
        antes: (tester) async {
          await tocar(tester, find.text('Amigos'));
          await tocar(tester, find.byKey(const Key('amigo-$amigaLamina')));
        },
      );
    });

    testWidgets('cuadrante de una amiga en compacto, $sufijo', (tester) async {
      await _foto(
        tester,
        const Size(400, 800),
        'social_cuadrante_amiga_compacto_$sufijo',
        brillo: brillo,
        ruta: '/social/amigos/$amigaLamina/cuadrante',
      );
    });

    testWidgets('Privacidad en compacto, $sufijo', (tester) async {
      await _foto(
        tester,
        const Size(400, 1000),
        'privacidad_compacto_$sufijo',
        brillo: brillo,
        ruta: '/perfil/privacidad',
      );
    });
  }
}
