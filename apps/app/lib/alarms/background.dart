// Renovación diaria de alarmas en Android (research R9-b). La ventana de 14 días
// avanza aunque no se abra la app: una tarea periódica de `workmanager` abre la
// base local, ejecuta solo el planificador y el servicio de alarmas y termina.
// No sincroniza ni usa la red (el push FCM es de la Fase 2). En Windows no hay
// segundo plano: el temporizador de 6 h del servicio cubre la app abierta.
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../data/local/database.dart';
import '../features/auth/profile_cache.dart';
import 'alarm_scheduler.dart';
import 'alarm_service.dart';
import 'time_zones.dart';

/// Nombre único de la tarea periódica (una sola por instalación).
const kAlarmRenewalUniqueName = 'taskillo.alarm_renewal';

/// Nombre con el que `workmanager` identifica la tarea al ejecutarla.
const kAlarmRenewalTask = 'taskillo.alarm_renewal.task';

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
  Workmanager().executeTask((task, _) => runBackgroundTask(task));
}

/// Lo que hace el `callbackDispatcher` al despertar. Separada para poder
/// probarla con una base en memoria y un programador falso: los parámetros solo
/// sustituyen lo que en producción son la base real, las notificaciones del
/// sistema y las preferencias. Devuelve `false` si el sistema debe reintentar.
Future<bool> runBackgroundTask(
  String task, {
  AppDatabase Function()? openDb,
  AlarmScheduler Function()? makeScheduler,
  Future<SharedPreferences> Function()? getPrefs,
  DateTime Function()? now,
  bool closeDb = true,
}) async {
  if (task != kAlarmRenewalTask) return true;
  AppDatabase? db;
  try {
    initTimeZones();
    db = (openDb ?? AppDatabase.enSegundoPlano)();
    final prefs = await (getPrefs ?? SharedPreferences.getInstance)();
    // Otro motor de Flutter pudo escribir el perfil después de crearse la caché.
    await prefs.reload();
    final scheduler =
        (makeScheduler ?? () => AndroidAlarmScheduler(FlutterLocalNotificationsPlugin()))();
    await renewAlarms(
      db: db,
      scheduler: scheduler,
      prefs: prefs,
      now: now ?? DateTime.now,
    );
    return true;
  } on Object catch (e) {
    // Solo el tipo: nunca títulos ni datos del usuario.
    debugPrint('alarmas: renovación en segundo plano fallida (${e.runtimeType})');
    return false;
  } finally {
    if (closeDb) await db?.close();
  }
}

/// Reconcilia las alarmas con la base local, sin sincronizar. No hace nada si no
/// hay sesión guardada o la base es de otro usuario (no deben sonar tareas ajenas).
Future<void> renewAlarms({
  required AppDatabase db,
  required AlarmScheduler scheduler,
  required SharedPreferences prefs,
  required DateTime Function() now,
}) async {
  final user = await SharedPreferencesProfileCache(prefs).read();
  if (user == null) return;
  final estado = await (db.select(
    db.syncState,
  )..where((s) => s.id.equals(1))).getSingleOrNull();
  if (estado == null || estado.ownerUserId != user.id) return;

  final servicio = AlarmService(
    db: db,
    scheduler: scheduler,
    prefs: () => prefs,
    now: now,
    zone: () => user.timezone,
    askPermissions: false,
  );
  try {
    await servicio.reconcile();
  } finally {
    servicio.dispose();
  }
}
