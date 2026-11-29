import 'package:taskillo/alarms/alarm_scheduler.dart';

/// Programador falso: apunta lo que le piden.
class FakeScheduler implements AlarmScheduler {
  FakeScheduler({this.catchUp = Duration.zero});

  final Duration catchUp;
  final calls = <String>[];
  final scheduled = <int, ScheduledAlarm>{};
  int permissionRequests = 0;
  bool started = false;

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
  }

  @override
  Future<void> cancel(int id) async {
    calls.add('cancel $id');
    scheduled.remove(id);
  }

  @override
  Future<void> cancelAll() async {
    calls.add('cancelAll');
    scheduled.clear();
    started = false;
  }

  @override
  Future<void> requestPermissions() async => permissionRequests++;
}
