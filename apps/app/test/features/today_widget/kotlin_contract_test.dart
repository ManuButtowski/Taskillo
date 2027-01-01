// Los nombres que Dart y Kotlin escriben cada uno por su lado
// (contracts/widget-snapshot.md de la spec 006): si uno cambia solo, ningún
// compilador lo nota.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/background/background_tasks.dart';
import 'package:taskillo/features/today_widget/today_surface.dart';
import 'package:taskillo/push/push_channel.dart';

String _kotlin(String fichero) =>
    File('android/app/src/main/kotlin/dev/devkomp/taskillo/today/$fichero')
        .readAsStringSync();

String _push(String fichero) =>
    File('android/app/src/main/kotlin/dev/devkomp/taskillo/push/$fichero')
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
    // Anclado al inicio de línea: una llamada dejada en un comentario no cuenta.
    final filtro = RegExp(
      r'^\s*if \(!TodayStore\.acceptsTap\(context\)\) return',
      multiLine: true,
    ).firstMatch(fuente);
    final ocultar = fuente.indexOf('TodayStore.hide(');
    expect(filtro, isNotNull);
    expect(ocultar, greaterThan(filtro!.start));
    expect('TodayStore.markTap('.allMatches(fuente), hasLength(2));
  });

  // T026 de la 006: los avisos solo se prueban con un proyecto de Firebase o
  // en el emulador; esto vigila los nombres y el cableado.
  test('Kotlin encola la sincronización y el token con los nombres de Dart', () {
    final fuente = _kotlin('BackgroundWork.kt');
    expect(fuente, contains('SYNC_TASK = "$kSyncTask"'));
    expect(fuente, contains('SYNC_NAME = "$kSyncUniqueName"'));
    expect(fuente, contains('PUSH_TOKEN_TASK = "$kPushTokenTask"'));
    expect(fuente, contains('PUSH_TOKEN_NAME = "$kPushTokenUniqueName"'));
    expect(fuente, contains('ExistingWorkPolicy.APPEND_OR_REPLACE'));
    expect(
      'Build.VERSION.SDK_INT >= Build.VERSION_CODES.S'.allMatches(fuente),
      hasLength(2),
      reason: 'urgente solo desde Android 12 (R8)',
    );
    expect('setExpedited('.allMatches(fuente), hasLength(2));
  });

  test('el canal y sus métodos se llaman igual en Kotlin y en Dart', () {
    final modelo = _push('PushModel.kt');
    expect(modelo, contains('CHANNEL = "$kPushChannelName"'));
    expect(modelo, contains('GET_TOKEN = "$kGetTokenMethod"'));
    expect(modelo, contains('SYNC_REQUESTED = "$kSyncRequestedMethod"'));
    final actividad = File(
      'android/app/src/main/kotlin/dev/devkomp/taskillo/MainActivity.kt',
    ).readAsStringSync();
    expect(actividad, contains('PushModel.CHANNEL'));
    expect(actividad, contains('PushModel.GET_TOKEN'));
    expect(actividad, contains('PushModel.SYNC_REQUESTED'));
    // Primer plano: lo que decide si atiende la app o el segundo plano.
    expect(actividad, contains('isInForeground = true'));
    expect(actividad, contains('isInForeground = false'));
  });

  test('el servicio de mensajería está declarado solo con Firebase y conectado',
      () {
    final manifiesto = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    final desde = manifiesto.indexOf('.push.TaskilloMessagingService');
    expect(desde, isNonNegative);
    final servicio = manifiesto.substring(
      desde,
      manifiesto.indexOf('</service>', desde),
    );
    expect(servicio, contains(r'android:enabled="${fcmEnabled}"'));
    expect(servicio, contains('android:exported="false"'));
    expect(servicio, contains('com.google.firebase.MESSAGING_EVENT'));
    final fuente = _push('TaskilloMessagingService.kt');
    expect(fuente, contains('PushModel.route('));
    expect(fuente, contains('MainActivity.requestSync(context)'));
    expect(fuente, contains('BackgroundWork.sync(context)'));
    expect(fuente, contains('BackgroundWork.pushToken('));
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

  // Con `RemoteViewsService`, Android 15 aplaza el repintado a otro hilo y el
  // widget se quedaba atrás respecto a la notificación.
  test('desde Android 12 las filas viajan dentro del widget, sin servicio', () {
    final fuente = _kotlin('TodayRefresh.kt');
    final moderno = fuente.indexOf(
      'if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {',
    );
    final antiguo = fuente.indexOf('} else {', moderno);
    expect(moderno, isNonNegative);
    expect(antiguo, greaterThan(moderno));
    final rama = fuente.substring(moderno, antiguo);
    expect(rama, contains('TodayRows.collection('));
    expect(rama, contains('manager.updateAppWidget(id, views)'));
    expect(rama, isNot(contains('TodayListService::class')));
    expect(rama, isNot(contains('notifyAppWidgetViewDataChanged(')));
    // El camino antiguo solo se llama desde la otra rama.
    expect('paintWithService('.allMatches(fuente), hasLength(2));
    expect('TodayListService::class'.allMatches(fuente), hasLength(1));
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
