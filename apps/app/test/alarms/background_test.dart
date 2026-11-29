import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taskillo/alarms/alarm_service.dart';
import 'package:taskillo/alarms/background.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/features/auth/profile_cache.dart';

import '../support/fake_alarm_scheduler.dart';
import '../support/fakes.dart';

// 2027-01-10 08:00 UTC = 09:00 en Madrid (UTC+1).
final _ahora = DateTime.utc(2027, 1, 10, 8);

void main() {
  setUpAll(initTimeZones);

  late AppDatabase db;
  late FakeScheduler scheduler;
  late SharedPreferences prefs;
  late bool dbAbierta;

  Future<void> sesion({String dueno = 'u1'}) async {
    await SharedPreferencesProfileCache(prefs).write(usuarioEjemplo());
    await db
        .into(db.syncState)
        .insert(
          SyncStateCompanion.insert(
            id: const Value(1),
            ownerUserId: Value(dueno),
            schemaVersion: 2,
          ),
        );
  }

  Future<void> tarea(String id, {String fecha = '2027-01-11'}) => db
      .into(db.tasks)
      .insert(
        TasksCompanion.insert(
          id: id,
          title: 'Dentista',
          scheduledDate: Value(fecha),
          startTime: const Value(600),
          alarmOffsetMinutes: const Value(10),
        ),
      );

  Future<bool> ejecutar([String task = kAlarmRenewalTask]) => runBackgroundTask(
    task,
    openDb: () {
      dbAbierta = true;
      return db;
    },
    makeScheduler: () => scheduler,
    getPrefs: () async => prefs,
    now: () => _ahora,
    // Para poder consultar la base en memoria después.
    closeDb: false,
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = AppDatabase(NativeDatabase.memory());
    scheduler = FakeScheduler();
    dbAbierta = false;
  });

  tearDown(() async {
    await db.close();
  });

  test('programa lo que toca con el perfil de la sesión guardada', () async {
    await sesion();
    await tarea('t1');

    expect(await ejecutar(), isTrue);

    final filas = await db.select(db.scheduledAlarms).get();
    expect(filas, hasLength(1));
    // 10:00 Madrid - 10 min = 08:50 UTC.
    expect(
      filas.single.fireAt,
      DateTime.utc(2027, 1, 11, 8, 50).millisecondsSinceEpoch,
    );
    expect(scheduler.calls, ['schedule ${filas.single.notificationId}']);
  });

  test('en segundo plano no pide permisos ni siquiera la primera vez', () async {
    await sesion();
    await tarea('t1');

    await ejecutar();

    expect(scheduler.permissionRequests, 0);
    expect(prefs.getBool(kAlarmPermissionsAskedKey), isNull);
  });

  test('sin sesión guardada no programa nada', () async {
    await tarea('t1');

    expect(await ejecutar(), isTrue);

    expect(scheduler.calls, isEmpty);
    expect(await db.select(db.scheduledAlarms).get(), isEmpty);
  });

  test('base de otro usuario: no programa nada', () async {
    await sesion(dueno: 'otro');
    await tarea('t1');

    await ejecutar();

    expect(scheduler.calls, isEmpty);
  });

  test('una segunda pasada sin cambios no repite nada', () async {
    await sesion();
    await tarea('t1');
    await ejecutar();
    scheduler.calls.clear();

    await ejecutar();

    expect(scheduler.calls, isEmpty);
  });

  test('una tarea de otro nombre no abre la base ni programa', () async {
    await sesion();
    await tarea('t1');

    expect(await ejecutar('otra'), isTrue);

    expect(dbAbierta, isFalse);
    expect(scheduler.calls, isEmpty);
  });

  test('si no se puede abrir la base pide reintento', () async {
    final ok = await runBackgroundTask(
      kAlarmRenewalTask,
      openDb: () => throw StateError('base bloqueada'),
      makeScheduler: () => scheduler,
      getPrefs: () async => prefs,
      now: () => _ahora,
    );

    expect(ok, isFalse);
  });
}
