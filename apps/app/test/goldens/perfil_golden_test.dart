@Tags(['golden'])
library;

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/features/today_widget/today_surface.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart' show clockProvider;

import '../support/app_harness.dart';
import '../support/fake_adapter.dart';
import '../support/fake_today_surface.dart';
import 'laminas.dart';

/// Perfil (láminas 5 y 15, T027) en compacto y en amplio. Referencias
/// generadas en Linux con `scripts/goldens.sh`.
Map<String, Object> _sesion(
  String id,
  String nombre,
  String plataforma,
  String visto, {
  bool actual = false,
}) => {
  'deviceId': id,
  'platform': plataforma,
  'name': nombre,
  'lastSeenAt': visto,
  'createdAt': '2026-11-01T10:00:00.000Z',
  'current': actual,
};

Future<void> _foto(
  WidgetTester tester,
  Size tamano,
  String nombre, {
  // Con widget y notificación, como en el móvil.
  TodaySurface superficie = TodaySurface.noop,
}) async {
  WidgetsApp.debugAllowBannerOverride = false;
  addTearDown(() => WidgetsApp.debugAllowBannerOverride = true);
  final app = await montarApp(
    tester,
    usuario: User.fromJson({
      'id': 'u1',
      'email': 'ana@ejemplo.com',
      'username': 'ana_solar',
      'displayName': 'Ana Solar Bueno',
      'timezone': 'Europe/Madrid',
      'socialEnabled': false,
      'shareSchedule': false,
      'photosEnabled': false,
    }),
    handler: rutas({
      'GET /me/sessions': (o) async => json(200, {
        'sessions': [
          _sesion(
            'd-1',
            'PC Windows',
            'windows',
            '2026-12-09T10:15:00.000Z',
            actual: true,
          ),
          _sesion(
            'd-2',
            'Móvil Android',
            'android',
            '2026-12-09T09:58:00.000Z',
          ),
          _sesion(
            'd-3',
            'Móvil Android',
            'android',
            '2026-12-02T21:40:00.000Z',
          ),
        ],
      }),
      'POST /auth/logout': (o) async => ResponseBody.fromString('', 204),
    }),
    superficie: superficie,
    overrides: [
      ...sincronizado,
      deviceTimeZoneProvider.overrideWith((ref) async => 'Europe/Madrid'),
      clockProvider.overrideWithValue(relojLamina),
    ],
  );
  await sembrarCopasLamina(app.db);
  tester.view.physicalSize = tamano;
  await tester.pumpAndSettle();
  await irAPestana(tester, 'Perfil');
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('referencias/$nombre.png'),
  );
}

void main() {
  testWidgets('Perfil en compacto (lámina 5)', (tester) async {
    await _foto(
      tester,
      const Size(400, 1580),
      'perfil_compacto',
      superficie: FakeTodaySurface(),
    );
  });

  testWidgets('Perfil en amplio, dos columnas (lámina 15)', (tester) async {
    await _foto(tester, const Size(1280, 720), 'perfil_amplio');
  });
}
