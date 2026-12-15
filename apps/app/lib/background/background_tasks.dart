// Tareas de segundo plano de Android con `workmanager` (research R8 de la spec
// 006 y R9-b de la 003). Cada tarea abre su propio motor de Flutter, compone los
// servicios con `BackgroundServices` y termina. En Windows no hay segundo plano:
// el temporizador de 6 h del servicio de alarmas cubre la app abierta.
import 'package:flutter/foundation.dart';
import 'package:workmanager/workmanager.dart';

import '../alarms/time_zones.dart';
import '../data/local/db_change_signal.dart';
import '../features/today_widget/widget_actions.dart';
import 'background_services.dart';
import 'sync_queue.dart';

export 'sync_queue.dart' show kSyncTask, kSyncUniqueName;

/// Nombre único de la renovación diaria de alarmas (una sola por instalación).
const kAlarmRenewalUniqueName = 'taskillo.alarm_renewal';

/// Renovación diaria: reconcilia las alarmas y publica la instantánea.
const kAlarmRenewalTask = 'taskillo.alarm_renewal.task';

/// Completar desde el widget o la notificación (la encola Kotlin).
const kWidgetActionTask = 'taskillo.widget_action.task';

/// Nombre único del registro del token FCM (`REPLACE`, red conectada).
const kPushTokenUniqueName = 'taskillo.push_token';

/// Registrar el token FCM en el servidor (la encola Kotlin; T027).
const kPushTokenTask = 'taskillo.push_token.task';

const _kTasks = {kAlarmRenewalTask, kSyncTask, kWidgetActionTask, kPushTokenTask};

/// Registro y cancelación de la renovación diaria. Solo Android la registra.
abstract interface class AlarmRenewal {
  /// Registra la tarea periódica de 24 h (idempotente: mantiene la existente).
  Future<void> register();

  /// Cancela la tarea (cierre de sesión).
  Future<void> cancel();
}

/// Escritorio y pruebas: no hay segundo plano.
class NoopAlarmRenewal implements AlarmRenewal {
  const NoopAlarmRenewal();

  @override
  Future<void> register() async {}

  @override
  Future<void> cancel() async {}
}

/// Android: `workmanager`.
class WorkmanagerAlarmRenewal implements AlarmRenewal {
  WorkmanagerAlarmRenewal([Workmanager? workmanager])
    : _wm = workmanager ?? Workmanager();

  final Workmanager _wm;
  Future<void>? _iniciado;

  Future<void> _asegurarInicio() =>
      _iniciado ??= _wm.initialize(callbackDispatcher);

  @override
  Future<void> register() async {
    await _asegurarInicio();
    await _wm.registerPeriodicTask(
      kAlarmRenewalUniqueName,
      kAlarmRenewalTask,
      frequency: const Duration(hours: 24),
      // Sin red ni condiciones: solo lee la base local.
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
    );
  }

  @override
  Future<void> cancel() async {
    await _asegurarInicio();
    await _wm.cancelByUniqueName(kAlarmRenewalUniqueName);
  }
}

/// Punto de entrada del aislado de segundo plano: `workmanager` lo invoca por su
/// nombre, de ahí `entry-point`.
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask(
    (task, input) =>
        runBackgroundTask(task, input: input, open: openBackgroundServices),
  );
}

/// Cómo abre los servicios la tarea que llega por [callbackDispatcher]. Solo
/// lo cambian los tests (servicios con falsos), para pasar por el mismo camino
/// que `workmanager`, datos de entrada incluidos (QA 006, bloque 5, hallazgo 3).
@visibleForTesting
Future<BackgroundServices> Function() openBackgroundServices =
    BackgroundServices.open;

/// Lo que hace el `callbackDispatcher` al despertar. [open] y [closeDb] solo
/// los cambian los tests (servicios con falsos y base en memoria). Devuelve
/// `false` si el sistema debe reintentar.
Future<bool> runBackgroundTask(
  String task, {
  Map<String, dynamic>? input,
  Future<BackgroundServices> Function()? open,
  bool closeDb = true,
}) async {
  // Una tarea que no es nuestra no se reintenta ni abre la base.
  if (!_kTasks.contains(task)) return true;
  BackgroundServices? s;
  try {
    initTimeZones();
    s = await (open ?? BackgroundServices.open)();
    // Sin sesión o con la base de otro usuario: nada que hacer, salvo que el
    // widget deje de enseñar tareas.
    if (s.user == null) {
      await s.today.publishSignedOut();
      return true;
    }
    return switch (task) {
      kAlarmRenewalTask => await _renewAlarms(s),
      kSyncTask => await _sync(s),
      kWidgetActionTask => await runWidgetAction(s, input),
      kPushTokenTask => await _registerPushToken(s, input),
      _ => true,
    };
  } on Object catch (e) {
    // Solo el tipo: nunca títulos ni datos del usuario.
    debugPrint('segundo plano: $task fallida (${e.runtimeType})');
    return false;
  } finally {
    await s?.close(closeDb: closeDb);
  }
}

/// El token nuevo que dio FCM (`onNewToken`). `false` = reintentar.
Future<bool> _registerPushToken(
  BackgroundServices s,
  Map<String, dynamic>? input,
) async {
  final token = input?['token'];
  if (token is! String) return true;
  final hecho = await s.push.register(() async => token);
  if (s.sessionLost) {
    await s.endLostSession();
    return true;
  }
  return hecho;
}

/// La ventana de 14 días avanza aunque no se abra la app; sin red.
Future<bool> _renewAlarms(BackgroundServices s) async {
  await s.alarms.reconcile();
  await s.today.publish();
  return true;
}

Future<bool> _sync(BackgroundServices s) async {
  try {
    await s.sync.sync();
  } on Object catch (e) {
    if (s.sessionLost) {
      await s.endLostSession();
      return true;
    }
    // Sin red, servidor caído o arrendamiento ocupado: la sesión sigue.
    debugPrint('segundo plano: sincronización fallida (${e.runtimeType})');
    return false;
  }
  await s.alarms.reconcile();
  await s.today.publish();
  notifyDbChanged();
  return true;
}
