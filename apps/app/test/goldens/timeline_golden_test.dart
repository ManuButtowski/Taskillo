@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/core/router.dart';
import 'package:taskillo/data/generated/exports.dart' show User;
import 'package:taskillo/features/tasks/tasks_providers.dart'
    show clockProvider;
import 'package:taskillo/features/timeline/post_photo.dart';

import '../support/app_harness.dart';
import '../support/fake_adapter.dart';
import '../support/fakes.dart';
import 'laminas.dart';

/// Timeline y fotos (spec 009, T021): el timeline en compacto y, en amplio, con la publicación
/// al lado; el detalle de una publicación con comentarios; y el historial de completados, en
/// claro y oscuro. Datos de `rutasTimelineLamina` y `sembrarHistorialLamina` (miércoles 9 de
/// diciembre de 2026); la foto es `fotoLamina`, sin red. Referencias generadas en Linux con
/// `scripts/goldens.sh`.
Future<void> _foto(
  WidgetTester tester,
  Size tamano,
  String nombre, {
  Brightness brillo = Brightness.light,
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
      'socialEnabled': true,
      'shareSchedule': true,
      'photosEnabled': true,
    }),
    handler: rutas({
      'GET /me/sessions': (o) async => json(200, {'sessions': []}),
      ...rutasSocialLamina(),
      ...rutasTimelineLamina(),
    }),
    overrides: [
      ...sincronizado,
      clockProvider.overrideWithValue(relojLamina),
      postPhotoImageSourceProvider.overrideWithValue((_) => fotoLamina),
    ],
  );
  await sembrarGruposLamina(app.db);
  await sembrarHistorialLamina(app.db);
  tester.view.physicalSize = tamano;
  await tester.pumpAndSettle();
  // La foto se descodifica de verdad (fuera del reloj falso del test).
  await tester.runAsync(
    () => precacheImage(fotoLamina, tester.element(find.byType(MaterialApp))),
  );
  if (ruta == null) {
    await irAPestana(tester, 'Social');
  } else {
    app.container.read(routerProvider).go(ruta);
    await tester.pumpAndSettle();
  }
  if (antes != null) await antes(tester);
  await tester.pumpAndSettle();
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
    testWidgets('timeline en compacto, $sufijo', (tester) async {
      await _foto(
        tester,
        const Size(400, 900),
        'timeline_compacto_$sufijo',
        brillo: brillo,
      );
    });

    testWidgets('timeline y publicación en amplio, $sufijo', (tester) async {
      await _foto(
        tester,
        const Size(1280, 900),
        'timeline_amplio_$sufijo',
        brillo: brillo,
        antes: (tester) =>
            tocar(tester, find.byKey(const Key('post-$publicacionLamina'))),
      );
    });

    testWidgets('publicación con comentarios en compacto, $sufijo', (
      tester,
    ) async {
      await _foto(
        tester,
        const Size(400, 900),
        'publicacion_compacto_$sufijo',
        brillo: brillo,
        ruta: '/social/publicaciones/$publicacionLamina',
      );
    });

    testWidgets('historial en compacto, $sufijo', (tester) async {
      await _foto(
        tester,
        const Size(400, 800),
        'historial_compacto_$sufijo',
        brillo: brillo,
        ruta: '/perfil/historial',
      );
    });
  }
}
