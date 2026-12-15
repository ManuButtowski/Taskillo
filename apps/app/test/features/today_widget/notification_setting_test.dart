// T024 de la 006: el ajuste "Notificación «Tareas de hoy»" de Perfil (US3-1).
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/features/today_widget/notification_setting.dart';
import 'package:taskillo/features/today_widget/today_surface.dart';

import '../../support/app_harness.dart';
import '../../support/fake_adapter.dart';
import '../../support/fake_today_surface.dart';
import '../../support/fakes.dart';

const _interruptor = Key('perfil-notificacion');

/// Abre Perfil con un widget falso; el permiso responde [concede].
Future<List<int>> _perfil(
  WidgetTester tester,
  TodaySurface superficie, {
  bool concede = true,
}) async {
  final peticiones = <int>[];
  await montarApp(
    tester,
    usuario: usuarioEjemplo(),
    superficie: superficie,
    handler: rutas({
      'GET /me/sessions': (o) async => json(200, {'sessions': []}),
    }),
    overrides: [
      notificationPermissionProvider.overrideWithValue(() async {
        peticiones.add(1);
        return concede;
      }),
    ],
  );
  await irAPestana(tester, 'Perfil');
  return peticiones;
}

bool _encendido(WidgetTester tester) =>
    tester.widget<SwitchListTile>(find.byKey(_interruptor)).value;

void main() {
  testWidgets('desactivada de inicio y sin pedir nada', (tester) async {
    final superficie = FakeTodaySurface();
    final peticiones = await _perfil(tester, superficie);
    expect(find.text('Notificación «Tareas de hoy»'), findsOneWidget);
    expect(_encendido(tester), isFalse);
    expect(peticiones, isEmpty);
  });

  testWidgets('activar con permiso guarda y publica', (tester) async {
    final superficie = FakeTodaySurface();
    final peticiones = await _perfil(tester, superficie);
    final activadaAlPublicar = <bool>[];
    superficie.alPublicar = (_) async =>
        activadaAlPublicar.add(superficie.notificacion);

    await tocar(tester, find.byKey(_interruptor));

    expect(peticiones, hasLength(1));
    expect(superficie.notificacion, isTrue);
    expect(_encendido(tester), isTrue);
    expect(activadaAlPublicar, contains(true));
    expect(find.textContaining('ajustes del sistema'), findsNothing);
  });

  testWidgets('denegado: vuelve a apagado y explica cómo concederlo', (
    tester,
  ) async {
    final superficie = FakeTodaySurface();
    await _perfil(tester, superficie, concede: false);

    await tocar(tester, find.byKey(_interruptor));

    expect(superficie.notificacion, isFalse);
    expect(superficie.cambiosDeNotificacion, isEmpty);
    expect(_encendido(tester), isFalse);
    expect(find.textContaining('ajustes del sistema'), findsOneWidget);
  });

  testWidgets('desactivar guarda y publica sin pedir permiso', (tester) async {
    final superficie = FakeTodaySurface()..notificacion = true;
    final peticiones = await _perfil(tester, superficie);
    expect(_encendido(tester), isTrue);
    final antes = superficie.publicadas.length;

    await tocar(tester, find.byKey(_interruptor));

    expect(peticiones, isEmpty);
    expect(superficie.notificacion, isFalse);
    expect(_encendido(tester), isFalse);
    expect(superficie.publicadas.length, greaterThan(antes));
  });

  testWidgets('sin widget ni notificación (Windows) no aparece', (
    tester,
  ) async {
    await _perfil(tester, TodaySurface.noop);
    expect(find.byKey(_interruptor), findsNothing);
    expect(find.text('Notificaciones'), findsNothing);
  });

  // Cableado con los plugins de verdad: qué llega al canal nativo.
  group('en Android', () {
    final llamadas = <MethodCall>[];

    void canal(String nombre, Object? Function(MethodCall) responder) {
      final mensajero =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final canal = MethodChannel(nombre);
      mensajero.setMockMethodCallHandler(canal, (llamada) async {
        llamadas.add(llamada);
        return responder(llamada);
      });
      addTearDown(() => mensajero.setMockMethodCallHandler(canal, null));
    }

    setUp(llamadas.clear);

    test('el ajuste se guarda con la clave del contrato y repinta', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      canal('home_widget', (l) => l.method == 'getWidgetData' ? null : true);
      const superficie = HomeWidgetTodaySurface();

      expect(await superficie.notificationEnabled(), isFalse);
      await superficie.setNotificationEnabled(true);

      expect(llamadas.map((l) => l.method), [
        'getWidgetData',
        'saveWidgetData',
        'updateWidget',
      ]);
      expect(llamadas[1].arguments, {
        'id': 'notification_enabled',
        'data': true,
      });
    });

    test('pide el permiso de notificaciones del sistema', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      AndroidFlutterLocalNotificationsPlugin.registerWith();
      canal('dexterous.com/flutter/local_notifications', (_) => true);
      final contenedor = ProviderContainer();
      addTearDown(contenedor.dispose);

      expect(await contenedor.read(notificationPermissionProvider)(), isTrue);
      expect(llamadas.single.method, 'requestNotificationsPermission');
    });
  });
}
