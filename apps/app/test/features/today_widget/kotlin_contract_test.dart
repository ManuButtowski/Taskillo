// Los nombres que Dart y Kotlin escriben cada uno por su lado
// (contracts/widget-snapshot.md de la spec 006): si uno cambia solo, ningún
// compilador lo nota.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/background/background_tasks.dart';
import 'package:taskillo/features/today_widget/today_surface.dart';

String _kotlin(String fichero) =>
    File('android/app/src/main/kotlin/dev/devkomp/taskillo/today/$fichero')
        .readAsStringSync();

void main() {
  test('Kotlin lee la instantánea con la clave con la que Dart la guarda', () {
    expect(_kotlin('TodayStore.kt'), contains('"$kTodaySnapshotKey"'));
  });

  test('el widget que repinta Dart es la clase que existe', () {
    final partes = kTodayWidgetProvider.split('.');
    final fuente = _kotlin('${partes.last}.kt');
    final paquete = partes.sublist(0, partes.length - 1).join('.');
    expect(fuente, contains('package $paquete'));
    expect(fuente, contains('class ${partes.last} '));
  });

  // QA del bloque 6 de la 006, hallazgo 2: `set` y `setAndAllowWhileIdle`,
  // programadas con horas de antelación, pueden llegar una hora tarde.
  test('el cambio de día se programa con una ventana de 10 minutos', () {
    final fuente = _kotlin('TodayRefresh.kt');
    expect(fuente, contains('alarms.setWindow('));
    expect(fuente, contains('10 * 60 * 1000L'));
    expect(fuente, isNot(contains('alarms.set(')));
    expect(fuente, isNot(contains('alarms.setAndAllowWhileIdle(')));
  });

  // Segunda revisión de ese QA: el JUnit prueba `acceptsTap`, no que el
  // receptor la use.
  test('el receptor filtra el doble toque antes de ocultar la tarea', () {
    final fuente = _kotlin('TodayActionReceiver.kt');
    final filtro = fuente.indexOf(
      'if (!TodayStore.acceptsTap(context)) return',
    );
    final ocultar = fuente.indexOf('TodayStore.hide(');
    expect(filtro, isNonNegative);
    expect(ocultar, greaterThan(filtro));
    expect('TodayStore.markTap('.allMatches(fuente), hasLength(2));
  });

  test('Kotlin encola la tarea que despacha el callbackDispatcher', () {
    expect(_kotlin('BackgroundWork.kt'), contains('"$kWidgetActionTask"'));
  });

  // T022 de la 006: la notificación solo se prueba en el emulador; esto vigila
  // que siga conectada y con sus ajustes.
  test('Kotlin lee el ajuste de la notificación con la clave de Dart', () {
    expect(
      _kotlin('TodayNotification.kt'),
      contains('ENABLED = "$kNotificationEnabledKey"'),
    );
  });

  test('cada repintado pinta también la notificación', () {
    expect(
      _kotlin('TodayRefresh.kt'),
      contains('TodayNotification.update(context, view)'),
    );
  });

  test('tras reiniciar o actualizar se repinta', () {
    final manifiesto = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    final receptor = manifiesto.substring(
      manifiesto.indexOf('.today.TodayRefreshReceiver'),
    );
    final filtro = receptor.substring(0, receptor.indexOf('</receiver>'));
    expect(filtro, contains('android.intent.action.BOOT_COMPLETED'));
    expect(filtro, contains('android.intent.action.MY_PACKAGE_REPLACED'));
    final fuente = _kotlin('TodayRefreshReceiver.kt');
    expect(fuente, contains('Intent.ACTION_BOOT_COMPLETED,'));
    expect(fuente, contains('-> TodayRefresh.all(context)'));
  });

  test('la notificación es fija, silenciosa y no sale bloqueado (FR-006)', () {
    final fuente = _kotlin('TodayNotification.kt');
    expect(fuente, contains('.setVisibility(Notification.VISIBILITY_SECRET)'));
    expect(
      fuente,
      contains('lockscreenVisibility = Notification.VISIBILITY_SECRET'),
    );
    expect(fuente, contains('NotificationManager.IMPORTANCE_LOW'));
    expect(fuente, contains('.setOngoing(true)'));
    expect(fuente, contains('.setOnlyAlertOnce(true)'));
    expect(fuente, contains('"taskillo_today"'));
    // Sin el ajuste o sin sesión se quita.
    expect(fuente, contains('manager.cancel(TAG, ID)'));
  });

  // T023 de la 006: las acciones de la notificación.
  test('Completar siguiente envía al receptor la primera pintada', () {
    final fuente = _kotlin('TodayNotification.kt');
    expect(fuente, contains('TodayModel.next(view)'));
    expect(
      fuente,
      contains('Intent(context, TodayActionReceiver::class.java)'),
    );
    expect(fuente, contains('TodayActionReceiver.completeExtras('));
    expect(fuente, contains('TodayModel.completeNextUri('));
    expect(fuente, contains('PendingIntent.FLAG_IMMUTABLE'));
    expect(fuente, contains('TodayTexts.COMPLETE_NEXT'));
  });

  test('Añadir y el toque en la notificación abren la app', () {
    final fuente = _kotlin('TodayNotification.kt');
    expect(
      fuente,
      contains('.setContentIntent(open(context, TodayModel.TODAY_URI))'),
    );
    expect(fuente, contains('TodayTexts.ADD'));
    expect(fuente, contains('open(context, TodayModel.newTaskUri(date))'));
    expect(fuente, contains('HomeWidgetLaunchIntent.getActivity('));
  });
}
