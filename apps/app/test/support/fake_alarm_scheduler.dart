import 'package:taskillo/alarms/alarm_scheduler.dart';

/// Programador falso: apunta lo que le piden.
class FakeScheduler implements AlarmScheduler {
  FakeScheduler({this.catchUp = Duration.zero});

  final Duration catchUp;
  final calls = <String>[];
  final scheduled = <int, ScheduledAlarm>{};
  int permissionRequests = 0;
  bool started = false;

  /// Si es cierto, `cancelAll` lanza (el sistema no deja cancelar).
  bool cancelAllFalla = false;

  /// Si el sistema permite alarmas exactas ahora.
  bool exactAllowed = true;

  /// Al pedir permisos el usuario concede las alarmas exactas.
  bool grantExactOnRequest = false;

  /// Modo con que se programó cada alarma (true = exacta).
  final scheduledExact = <int, bool>{};

  @override
  Duration get catchUpWindow => catchUp;
  @override
  Future<void> start() async => started = true;
  @override
  Future<void> stop() async => started = false;
  @override
  Future<void> schedule(ScheduledAlarm a) async {
    calls.add('schedule ${a.notificationId}');
    scheduled[a.notificationId] = a;
    scheduledExact[a.notificationId] = exactAllowed;
  }

  @override
  Future<void> cancel(int id) async {
    calls.add('cancel $id');
    scheduled.remove(id);
  }

  @override
  Future<void> cancelAll() async {
    calls.add('cancelAll');
    if (cancelAllFalla) throw StateError('sin permiso para cancelar');
    scheduled.clear();
    started = false;
  }

  /// Lo que se pasó como `beforeExactSettings` en la última petición.
  Future<bool> Function()? lastExplainer;

  @override
  Future<void> requestPermissions({
    Future<bool> Function()? beforeExactSettings,
  }) async {
    permissionRequests++;
    lastExplainer = beforeExactSettings;
    if (grantExactOnRequest) exactAllowed = true;
  }

  @override
  Future<bool> canScheduleExact() async => exactAllowed;
}
