import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/local/database.dart';
import '../core/cross_isolate_lease.dart';
import '../features/auth/auth_providers.dart';
import '../features/auth/stored_session.dart';
import '../features/tasks/tasks_providers.dart';
import '../core/router.dart';
import 'alarm_scheduler.dart';
import 'exact_alarm_dialog.dart';
import '../background/background_tasks.dart';
import 'alarm_service.dart';
import 'time_zones.dart';

/// Programador de la plataforma: Android con notificaciones programadas,
/// Windows con temporizador propio; el resto no tiene alarmas.
final alarmSchedulerProvider = Provider<AlarmScheduler>((ref) {
  switch (defaultTargetPlatform) {
    case TargetPlatform.android:
      return AndroidAlarmScheduler(FlutterLocalNotificationsPlugin());
    case TargetPlatform.windows:
      final scheduler = DesktopAlarmScheduler(
        db: ref.watch(appDatabaseProvider),
        show: windowsShowNotification(),
      );
      ref.onDispose(scheduler.stop);
      return scheduler;
    default:
      return const NoopAlarmScheduler();
  }
});

/// Renovación diaria en segundo plano (research R9-b): solo Android.
final alarmRenewalProvider = Provider<AlarmRenewal>(
  (ref) => defaultTargetPlatform == TargetPlatform.android
      ? WorkmanagerAlarmRenewal()
      : const NoopAlarmRenewal(),
);

/// Reconciliación de alarmas con la base local. Arranca y para con la sesión
/// (`SessionController`), que por eso no puede depender de ella al construirse.
final alarmServiceProvider = Provider<AlarmService>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final service = AlarmService(
    db: db,
    scheduler: ref.watch(alarmSchedulerProvider),
    prefs: () => ref.read(sharedPreferencesProvider),
    now: ref.watch(clockProvider),
    zone: () => ref.read(userTimeZoneProvider),
    sessionActive: () async =>
        await storedSessionUser(db, ref.read(profileCacheProvider)) != null,
    lease: ref.watch(crossIsolateLeaseProvider),
    explainExactAlarms: ref.read(exactAlarmExplainerProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});

/// Reprograma las alarmas al cambiar la zona del usuario (research R10). Se vigila
/// desde `TaskilloApp`: el servicio no puede escuchar la zona porque ésta depende de
/// la sesión, que arranca el servicio.
final alarmZoneWatcherProvider = Provider<void>((ref) {
  // Al volver a primer plano (p. ej. de los ajustes de alarmas exactas) se
  // reprograman las alarmas futuras que el sistema pudo perder (T018) y se
  // comprueba si ya se puede programar con exactitud.
  final observador = _ResumeObserver(() {
    // La zona del dispositivo puede haber cambiado mientras la app dormía:
    // se vuelve a leer. Si cambia el valor de `userTimeZoneProvider`, el
    // `listen` de abajo recalcula las alarmas (T025).
    ref.invalidate(deviceTimeZoneProvider);
    final servicio = ref.read(alarmServiceProvider);
    unawaited(
      servicio.reprogramarFuturas().then((_) => servicio.recheckExactAlarms()),
    );
  });
  WidgetsBinding.instance.addObserver(observador);
  ref.onDispose(() => WidgetsBinding.instance.removeObserver(observador));
  ref.listen(
    userTimeZoneProvider,
    (_, _) => ref.read(alarmServiceProvider).requestReconcile(),
  );
});

class _ResumeObserver with WidgetsBindingObserver {
  _ResumeObserver(this._alVolver);

  final void Function() _alVolver;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _alVolver();
  }
}

/// FR-022: el diálogo "Alarmas a la hora exacta" sobre la pantalla que haya, en el
/// navegador raíz de la app. Sin pantalla (aún no hay ninguna) no se abren los
/// ajustes: `false`.
final exactAlarmExplainerProvider = Provider<Future<bool> Function()>(
  (ref) => () async {
    final contexto = ref
        .read(routerProvider)
        .routerDelegate
        .navigatorKey
        .currentContext;
    if (contexto == null || !contexto.mounted) return false;
    return showExactAlarmDialog(contexto);
  },
);
