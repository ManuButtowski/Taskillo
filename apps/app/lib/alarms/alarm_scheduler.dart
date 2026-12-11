// Programadores de alarmas (research R9, punto 3). El servicio (`alarm_service.dart`) decide qué
// alarmas hay y las reconcilia con la tabla local `scheduled_alarms`; aquí solo se entregan al
// sistema: Android con notificaciones programadas y Windows con un temporizador propio.
import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../data/local/database.dart';
import 'notification_identity.dart';

/// Una alarma ya registrada en `scheduled_alarms`.
class ScheduledAlarm {
  const ScheduledAlarm({
    required this.notificationId,
    required this.fireAt,
    required this.title,
    required this.body,
  });

  /// Id de la notificación del sistema (`scheduled_alarms.notification_id`).
  final int notificationId;

  /// Instante UTC en que debe sonar.
  final DateTime fireAt;
  final String title;
  final String body;
}

/// Entrega de alarmas a la plataforma. No decide qué alarmas existen.
abstract interface class AlarmScheduler {
  /// Tiempo pasado desde su hora en que una alarma aún se muestra. Cero si el
  /// sistema se encarga de dispararla (Android).
  Duration get catchUpWindow;

  /// Arranca lo que haga falta para que suenen (el temporizador en escritorio).
  Future<void> start();

  /// Para el temporizador, sin tocar lo ya programado.
  Future<void> stop();

  /// Programa la alarma; si el id ya existe, la sustituye.
  Future<void> schedule(ScheduledAlarm alarm);

  Future<void> cancel(int notificationId);

  /// Cancela todo y para el temporizador (cierre de sesión o cambio de cuenta).
  Future<void> cancelAll();

  /// Pide los permisos de avisos y de alarmas exactas. No lanza por una
  /// negativa: negar un permiso nunca impide guardar una tarea. Antes de abrir
  /// los ajustes de alarmas exactas llama a [beforeExactSettings] (el diálogo de
  /// FR-022) y solo los abre si devuelve `true`.
  Future<void> requestPermissions({
    Future<bool> Function()? beforeExactSettings,
  });

  /// El sistema entrega las alarmas a su hora exacta. Falso en Android sin el
  /// permiso de alarmas exactas (salen inexactas, hasta una hora tarde); en
  /// escritorio y sin soporte no hay modo inexacto y es siempre verdadero.
  Future<bool> canScheduleExact();
}

/// Programador de plataformas sin soporte de alarmas (no hace nada).
class NoopAlarmScheduler implements AlarmScheduler {
  const NoopAlarmScheduler();

  @override
  Duration get catchUpWindow => Duration.zero;
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> schedule(ScheduledAlarm alarm) async {}
  @override
  Future<void> cancel(int notificationId) async {}
  @override
  Future<void> cancelAll() async {}
  @override
  Future<void> requestPermissions({
    Future<bool> Function()? beforeExactSettings,
  }) async {}
  @override
  Future<bool> canScheduleExact() async => true;
}

const kAndroidChannelId = 'task_alarms';
const kAndroidChannelName = 'Alarmas de tareas';

/// Icono monocromo de las notificaciones de Android (T027, H7): recurso
/// `android/app/src/main/res/drawable/ic_stat_notificacion.xml`.
const kIconoDeNotificacionAndroid = '@drawable/ic_stat_notificacion';

/// Android: `zonedSchedule` con alarma exacta y, sin el permiso de alarmas
/// exactas, inexacta. Canal "Alarmas de tareas" de importancia alta y contenido
/// privado en la pantalla de bloqueo. El plugin reprograma tras reiniciar.
class AndroidAlarmScheduler implements AlarmScheduler {
  AndroidAlarmScheduler(this._plugin);

  final FlutterLocalNotificationsPlugin _plugin;
  Future<void>? _iniciado;

  static const _detalles = NotificationDetails(
    android: AndroidNotificationDetails(
      kAndroidChannelId,
      kAndroidChannelName,
      channelDescription: 'Avisos de las tareas con alarma',
      importance: Importance.high,
      priority: Priority.high,
      visibility: NotificationVisibility.private,
    ),
  );

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  Future<void> _asegurarInicio() => _iniciado ??= _iniciar();

  Future<void> _iniciar() async {
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings(kIconoDeNotificacionAndroid),
      ),
    );
    await _android?.createNotificationChannel(
      const AndroidNotificationChannel(
        kAndroidChannelId,
        kAndroidChannelName,
        importance: Importance.high,
      ),
    );
  }

  @override
  Duration get catchUpWindow => Duration.zero;
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}

  @override
  Future<void> schedule(ScheduledAlarm alarm) async {
    await _asegurarInicio();
    final exacta = await _android?.canScheduleExactNotifications() ?? false;
    await _plugin.zonedSchedule(
      id: alarm.notificationId,
      title: alarm.title,
      body: alarm.body,
      scheduledDate: tz.TZDateTime.from(alarm.fireAt, tz.UTC),
      notificationDetails: _detalles,
      androidScheduleMode: exacta
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  @override
  Future<void> cancel(int notificationId) async {
    await _asegurarInicio();
    await _plugin.cancel(id: notificationId);
  }

  @override
  Future<void> cancelAll() async {
    await _asegurarInicio();
    await _plugin.cancelAll();
  }

  @override
  Future<bool> canScheduleExact() async {
    await _asegurarInicio();
    return await _android?.canScheduleExactNotifications() ?? false;
  }

  @override
  Future<void> requestPermissions({
    Future<bool> Function()? beforeExactSettings,
  }) async {
    await _asegurarInicio();
    final android = _android;
    if (android == null) return;
    await android.requestNotificationsPermission();
    await requestExactAlarmsExplained(
      canScheduleExact: () async =>
          await android.canScheduleExactNotifications() ?? false,
      explain: beforeExactSettings,
      openSettings: android.requestExactAlarmsPermission,
    );
  }
}

/// Muestra una notificación inmediata.
typedef ShowNotification =
    Future<void> Function(int id, String title, String body);

/// Windows sin MSIX: `show` del plugin (las notificaciones programadas del
/// sistema no se usan; `cancel` y `getActiveNotifications` no hacen nada).
ShowNotification windowsShowNotification() {
  // El plugin se crea al mostrar la primera: antes no hace falta ni existe en tests.
  FlutterLocalNotificationsPlugin? plugin;
  Future<void>? iniciado;
  return (id, title, body) async {
    final p = plugin ??= FlutterLocalNotificationsPlugin();
    iniciado ??= p.initialize(
      settings: const InitializationSettings(
        windows: kWindowsNotificationSettings,
      ),
    );
    await iniciado;
    await p.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(
        windows: WindowsNotificationDetails(),
      ),
    );
  };
}

/// Escritorio (Windows): un `Timer.periodic` revisa `scheduled_alarms` y muestra
/// las vencidas (research R9, punto 3). Con la app cerrada no suena nada, así que
/// una tarea completada en el móvil nunca suena después en el PC. Las vencidas
/// hace más de [maxLate] se descartan sin sonar (PC suspendido).
class DesktopAlarmScheduler implements AlarmScheduler {
  DesktopAlarmScheduler({
    required this._db,
    required this._show,
    DateTime Function()? now,
    this.period = const Duration(seconds: 20),
    this.maxLate = const Duration(minutes: 15),
  }) : _now = now ?? DateTime.now;

  final AppDatabase _db;
  final ShowNotification _show;
  final DateTime Function() _now;
  final Duration period;
  final Duration maxLate;

  Timer? _timer;
  bool _revisando = false;

  /// Se llamó a [stop]: una revisión que ya estaba en marcha no muestra nada más.
  bool _parado = false;

  /// El temporizador está en marcha.
  bool get running => _timer != null;

  @override
  Duration get catchUpWindow => maxLate;

  @override
  Future<void> start() async {
    if (_timer != null) return;
    _parado = false;
    _timer = Timer.periodic(period, (_) => tick());
    unawaited(tick());
  }

  @override
  Future<void> stop() async {
    _parado = true;
    _timer?.cancel();
    _timer = null;
  }

  /// La fila de `scheduled_alarms` es la alarma: el temporizador la lee.
  @override
  Future<void> schedule(ScheduledAlarm alarm) async {}

  @override
  Future<void> cancel(int notificationId) async {}

  @override
  Future<void> cancelAll() => stop();

  @override
  Future<void> requestPermissions({
    Future<bool> Function()? beforeExactSettings,
  }) async {}

  @override
  Future<bool> canScheduleExact() async => true;

  /// Una revisión: muestra cada alarma vencida y aún sin mostrar, una sola vez.
  /// La marca de "mostrada" se escribe antes que la notificación y solo gana
  /// quien la consigue: si la fila ya no existe (cierre de sesión) no se muestra.
  Future<void> tick() async {
    if (_revisando) return;
    _revisando = true;
    try {
      final ahora = _now().millisecondsSinceEpoch;
      final vencidas =
          await (_db.select(_db.scheduledAlarms)..where(
                (a) =>
                    a.fireAt.isSmallerOrEqualValue(ahora) & a.firedAt.isNull(),
              ))
              .get();
      for (final a in vencidas) {
        if (_parado) break;
        final ganadas =
            await (_db.update(_db.scheduledAlarms)..where(
                  (r) =>
                      r.notificationId.equals(a.notificationId) &
                      r.firedAt.isNull(),
                ))
                .write(ScheduledAlarmsCompanion(firedAt: Value(ahora)));
        if (ganadas == 0) continue;
        if (ahora - a.fireAt > maxLate.inMilliseconds) continue;
        try {
          await _show(a.notificationId, a.title, a.body);
        } on Object catch (e) {
          // Solo el tipo: el texto puede llevar el título de la tarea.
          debugPrint(
            'alarmas: no se pudo mostrar una notificación (${e.runtimeType})',
          );
        }
      }
    } on Object catch (e) {
      debugPrint('alarmas: fallo del temporizador (${e.runtimeType})');
    } finally {
      _revisando = false;
    }
  }
}

/// FR-022 (lámina 10): si las alarmas aún no pueden ser exactas, primero se
/// explica por qué hace falta el permiso ([explain], el diálogo "Alarmas a la
/// hora exacta") y solo con "Ir a ajustes" se abren los ajustes del sistema
/// ([openSettings]). Sin [explain] (segundo plano) no se abren nunca. Negarlo
/// deja las alarmas inexactas.
Future<void> requestExactAlarmsExplained({
  required Future<bool> Function() canScheduleExact,
  required Future<bool> Function()? explain,
  required Future<Object?> Function() openSettings,
}) async {
  if (await canScheduleExact()) return;
  if (explain == null || !await explain()) return;
  await openSettings();
}
