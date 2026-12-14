// Enlaces con los que el widget y la notificación abren la app
// (contracts/widget-snapshot.md §4). La navegación se prueba con el router real
// en `test/core/router_rutas_test.dart`.
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/today_widget/widget_launch.dart';

const _id = '01930000-0000-7000-8000-000000000001';

LaunchTarget? _analizar(String uri) => parseLaunchUri(Uri.parse(uri));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('análisis de la URI', () {
    test('hoy', () {
      expect(_analizar('taskillo://today'), isA<TodayTarget>());
    });

    test('una ocurrencia', () {
      final destino = _analizar(
        'taskillo://occurrence?task=$_id&date=2027-01-09',
      );

      expect(destino, isA<OccurrenceTarget>());
      destino as OccurrenceTarget;
      expect(destino.taskId, _id);
      expect(destino.occurrenceDate, LocalDate(2027, 1, 9));
    });

    test('tarea nueva', () {
      final destino = _analizar('taskillo://new-task?date=2027-01-09');

      expect(destino, isA<NewTaskTarget>());
      expect((destino as NewTaskTarget).date, LocalDate(2027, 1, 9));
    });

    for (final uri in [
      'https://today',
      'taskillo://',
      'taskillo://perfil',
      'taskillo://today/otra',
      'taskillo://occurrence',
      'taskillo://occurrence?task=$_id',
      'taskillo://occurrence?date=2027-01-09',
      'taskillo://occurrence?task=1&date=2027-01-09',
      'taskillo://occurrence?task=../grupos&date=2027-01-09',
      'taskillo://occurrence?task=$_id&date=2027-02-30',
      'taskillo://occurrence?task=$_id&date=mañana',
      'taskillo://new-task',
      'taskillo://new-task?date=09/01/2027',
      'taskillo://new-task?date=%FF',
    ]) {
      test('se ignora $uri', () => expect(_analizar(uri), isNull));
    }
  });

  group('origen de los enlaces', () {
    tearDown(() => debugDefaultTargetPlatformOverride = null);

    WidgetLaunchSource origen(TargetPlatform plataforma) {
      debugDefaultTargetPlatformOverride = plataforma;
      final c = ProviderContainer();
      addTearDown(c.dispose);
      return c.read(widgetLaunchSourceProvider);
    }

    test('en Android, `home_widget`; en Windows, ninguno', () {
      expect(origen(TargetPlatform.android), isA<HomeWidgetLaunchSource>());
      expect(origen(TargetPlatform.windows), same(WidgetLaunchSource.noop));
    });

    test('lee la URI con la que se abrió la app y los toques', () async {
      final mensajero =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const canal = MethodChannel('home_widget');
      const eventos = EventChannel('home_widget/updates');
      mensajero.setMockMethodCallHandler(canal, (llamada) async {
        expect(llamada.method, 'initiallyLaunchedFromHomeWidget');
        return 'taskillo://today';
      });
      mensajero.setMockStreamHandler(
        eventos,
        MockStreamHandler.inline(
          onListen: (_, sink) =>
              sink.success('taskillo://new-task?date=2027-01-09'),
        ),
      );
      addTearDown(() {
        mensajero.setMockMethodCallHandler(canal, null);
        mensajero.setMockStreamHandler(eventos, null);
      });
      const fuente = HomeWidgetLaunchSource();

      expect(await fuente.initial(), Uri.parse('taskillo://today'));
      expect(
        await fuente.clicks.first,
        Uri.parse('taskillo://new-task?date=2027-01-09'),
      );
    });
  });

  // Con el enlazado profundo de Flutter (activo por defecto), la URI del widget
  // llegaría además a `go_router` como una ruta que no existe.
  test('el manifiesto de Android apaga el enlazado profundo de Flutter', () {
    final manifiesto = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();

    expect(
      manifiesto,
      matches(
        RegExp(
          r'<meta-data\s+android:name="flutter_deeplinking_enabled"\s+'
          r'android:value="false"\s*/>',
        ),
      ),
    );
  });
}
