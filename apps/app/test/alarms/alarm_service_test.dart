import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:taskillo/alarms/alarm_scheduler.dart';
import 'package:taskillo/alarms/alarm_service.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/core/cross_isolate_lease.dart';
import 'package:taskillo/data/local/database.dart';

import '../support/fake_alarm_scheduler.dart';

class _Roto extends FakeScheduler {
  bool falla = true;

  @override
  Future<void> schedule(ScheduledAlarm a) async {
    if (falla) throw StateError('sin permiso');
    await super.schedule(a);
  }
}

/// Arrendamiento que apunta qué se hizo dentro de él.
class _ArrendamientoAnotado implements CrossIsolateLease {
  final tomados = <String>[];
  var dentro = false;

  /// Si es cierto, no llega a tomarse nunca.
  bool ocupado = false;

  @override
  Future<T> run<T>(String name, Future<T> Function() body) async {
    if (ocupado) throw LeaseTimeoutException(name);
    tomados.add(name);
    dentro = true;
    try {
      return await body();
    } finally {
      dentro = false;
    }
  }
}

// 2027-01-10 08:00 UTC = 09:00 en Madrid (UTC+1).
final _ahora = DateTime.utc(2027, 1, 10, 8);

Future<void> _tarea(
  AppDatabase db,
  String id, {
  String? fecha = '2027-01-11',
  int? inicio = 600,
  int? antes = 10,
  String title = 'Dentista',
}) => db
    .into(db.tasks)
    .insert(
      TasksCompanion.insert(
        id: id,
        title: title,
        scheduledDate: Value(fecha),
        startTime: Value(inicio),
        alarmOffsetMinutes: Value(antes),
      ),
    );

void main() {
  setUpAll(initTimeZones);

  late AppDatabase db;
  late FakeScheduler scheduler;
  late AlarmService service;
  late SharedPreferences prefs;
  late String zone;
  late DateTime now;
  late bool sesionActiva;
  late _ArrendamientoAnotado arrendamiento;

  AlarmService crear(FakeScheduler s) {
    scheduler = s;
    return AlarmService(
      db: db,
      scheduler: s,
      prefs: () => prefs,
      now: () => now,
      zone: () => zone,
      sessionActive: () async => sesionActiva,
      lease: arrendamiento,
      debounce: const Duration(milliseconds: 10),
    );
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = AppDatabase(NativeDatabase.memory());
    zone = 'Europe/Madrid';
    now = _ahora;
    sesionActiva = true;
    arrendamiento = _ArrendamientoAnotado();
    service = crear(FakeScheduler());
  });

  tearDown(() async {
    service.dispose();
    await db.close();
  });

  Future<List<LocalScheduledAlarm>> filas() =>
      db.select(db.scheduledAlarms).get();

  test('programa la alarma de una tarea y la guarda en scheduled_alarms', () async {
    await _tarea(db, 't1');
    await service.reconcile();

    final f = await filas();
    expect(f, hasLength(1));
    expect(f.single.taskId, 't1');
    expect(f.single.occurrenceDate, '2027-01-11');
    // 10:00 Madrid - 10 min = 09:50 Madrid = 08:50 UTC.
    expect(
      f.single.fireAt,
      DateTime.utc(2027, 1, 11, 8, 50).millisecondsSinceEpoch,
    );
    expect(scheduler.calls, ['schedule ${f.single.notificationId}']);
  });

  test('la segunda pasada sin cambios no cancela ni programa nada', () async {
    await _tarea(db, 't1');
    await _tarea(db, 't2', fecha: '2027-01-12');
    await service.reconcile();
    scheduler.calls.clear();

    await service.reconcile();

    expect(scheduler.calls, isEmpty);
    expect(await filas(), hasLength(2));
  });

  test('completar una ocurrencia cancela solo su alarma (FR-012)', () async {
    await _tarea(db, 't1');
    await _tarea(db, 't2', fecha: '2027-01-12');
    await service.reconcile();
    final id1 = (await filas())
        .firstWhere((f) => f.taskId == 't1')
        .notificationId;
    scheduler.calls.clear();

    await db
        .into(db.taskCompletions)
        .insert(
          TaskCompletionsCompanion.insert(
            id: 'c1',
            taskId: 't1',
            occurrenceDate: '2027-01-11',
            completedAt: _ahora.millisecondsSinceEpoch,
          ),
        );
    await service.reconcile();

    expect(scheduler.calls, ['cancel $id1']);
    expect((await filas()).map((f) => f.taskId), ['t2']);
  });

  test('editar la hora reprograma con el mismo id', () async {
    await _tarea(db, 't1');
    await service.reconcile();
    final antes = (await filas()).single;
    scheduler.calls.clear();

    await (db.update(db.tasks)..where((t) => t.id.equals('t1'))).write(
      const TasksCompanion(startTime: Value(660)),
    );
    await service.reconcile();

    final despues = (await filas()).single;
    expect(despues.notificationId, antes.notificationId);
    expect(despues.fireAt, antes.fireAt + 3600000);
    expect(scheduler.calls, ['schedule ${antes.notificationId}']);
    expect(
      scheduler.scheduled[antes.notificationId]!.fireAt,
      DateTime.utc(2027, 1, 11, 9, 50),
    );
  });

  test('una fila que llega por pull programa su alarma (US5-6)', () async {
    await service.start();
    await service.reconcile();
    expect(scheduler.calls, isEmpty);

    // El pull escribe en la base como cualquier otra escritura.
    await _tarea(db, 'de-otro-dispositivo');
    await Future<void>.delayed(const Duration(milliseconds: 200));

    expect(scheduler.calls, hasLength(1));
    expect((await filas()).single.taskId, 'de-otro-dispositivo');
  });

  test('borrar la tarea cancela su alarma', () async {
    await _tarea(db, 't1');
    await service.reconcile();
    final id = (await filas()).single.notificationId;
    scheduler.calls.clear();

    await (db.delete(db.tasks)..where((t) => t.id.equals('t1'))).go();
    await service.reconcile();

    expect(scheduler.calls, ['cancel $id']);
    expect(await filas(), isEmpty);
  });

  test('cambiar la zona reprograma con la misma hora de reloj', () async {
    await _tarea(db, 't1');
    await service.reconcile();
    final antes = (await filas()).single;
    scheduler.calls.clear();

    zone = 'America/Bogota'; // UTC-5, sin cambios de hora
    await service.reconcile();

    final despues = (await filas()).single;
    expect(despues.notificationId, antes.notificationId);
    // 09:50 en Bogotá = 14:50 UTC.
    expect(
      despues.fireAt,
      DateTime.utc(2027, 1, 11, 14, 50).millisecondsSinceEpoch,
    );
    expect(scheduler.calls, ['schedule ${antes.notificationId}']);
  });

  test('cancelAll cancela todo y vacía scheduled_alarms', () async {
    await _tarea(db, 't1');
    await _tarea(db, 't2', fecha: '2027-01-12');
    await service.reconcile();
    expect(scheduler.scheduled, hasLength(2));

    await service.cancelAll();

    expect(scheduler.calls.last, 'cancelAll');
    expect(scheduler.scheduled, isEmpty);
    expect(await filas(), isEmpty);
  });

  test(
    'tras cancelAll el servicio queda parado: no reconcilia hasta start',
    () async {
      await service.start();
      await service.cancelAll();
      expect(scheduler.started, isFalse);

      // Entre cancelAll y el cambio de dueño de la base (ensureOwner) llegan
      // cambios de la base y de zona: no deben programar nada.
      await _tarea(db, 't-vieja');
      service.requestReconcile();
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(await filas(), isEmpty);
      expect(scheduler.scheduled, isEmpty);

      await service.start();
      await service.reconcile();
      expect(await filas(), hasLength(1));
      expect(scheduler.started, isTrue);
    },
  );

  test('un requestReconcile sin arrancar el servicio no hace nada', () async {
    await _tarea(db, 't1');
    service.requestReconcile();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(await filas(), isEmpty);
  });

  test('los permisos se piden una sola vez y solo si hay alarmas', () async {
    await service.reconcile();
    expect(scheduler.permissionRequests, 0);

    await _tarea(db, 't1');
    await service.reconcile();
    await _tarea(db, 't2', fecha: '2027-01-12');
    await service.reconcile();
    await Future<void>.delayed(Duration.zero);

    expect(scheduler.permissionRequests, 1);
    expect(prefs.getBool(kAlarmPermissionsAskedKey), isTrue);
  });

  test('FR-022: la petición lleva el diálogo explicativo del servicio (T023)',
      () async {
    Future<bool> explicar() async => false;
    final s = FakeScheduler();
    final servicio = AlarmService(
      db: db,
      scheduler: s,
      prefs: () => prefs,
      now: () => now,
      zone: () => zone,
      sessionActive: () async => sesionActiva,
      lease: arrendamiento,
      debounce: const Duration(milliseconds: 10),
      explainExactAlarms: explicar,
    );
    await _tarea(db, 't1');
    await servicio.reconcile();
    await Future<void>.delayed(Duration.zero);
    expect(s.permissionRequests, 1);
    expect(s.lastExplainer, same(explicar));
    servicio.dispose();
  });

  test('si ya se pidieron en una sesión anterior, no se vuelven a pedir', () async {
    await prefs.setBool(kAlarmPermissionsAskedKey, true);
    await _tarea(db, 't1');
    await service.reconcile();
    expect(scheduler.permissionRequests, 0);
  });

  group('alarmas exactas tras pedir el permiso (T024 H2)', () {
    test('concedido tras la primera programación: se reprograman en modo exacto',
        () async {
      final f = FakeScheduler()
        ..exactAllowed = false
        ..grantExactOnRequest = true;
      service = crear(f);
      await service.start();
      await _tarea(db, 't1');
      await _tarea(db, 't2', fecha: '2027-01-12');
      await service.reconcile();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(f.scheduledExact.length, 2);
      expect(f.scheduledExact.values, everyElement(isTrue));
      expect(f.calls.where((c) => c.startsWith('schedule')).length, 4);
      expect(prefs.getBool(kAlarmInexactPendingKey), isFalse);
      expect(await filas(), hasLength(2));
    });

    test('denegado: no se reprograma nada y no falla', () async {
      final f = FakeScheduler()..exactAllowed = false;
      service = crear(f);
      await service.start();
      await _tarea(db, 't1');
      await service.reconcile();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(f.calls.where((c) => c.startsWith('schedule')).length, 1);
      expect(f.scheduledExact.values, everyElement(isFalse));
      expect(prefs.getBool(kAlarmInexactPendingKey), isTrue);
    });

    test('concedido después en los ajustes: se reprograma al volver a comprobar',
        () async {
      final f = FakeScheduler()..exactAllowed = false;
      service = crear(f);
      await service.start();
      await _tarea(db, 't1');
      await service.reconcile();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await service.recheckExactAlarms(); // aún sin permiso: nada
      expect(f.calls.where((c) => c.startsWith('schedule')).length, 1);

      f.exactAllowed = true;
      await service.recheckExactAlarms();
      expect(f.calls.where((c) => c.startsWith('schedule')).length, 2);
      expect(f.scheduledExact.values, everyElement(isTrue));

      await service.recheckExactAlarms(); // ya hecho: no se repite
      expect(f.calls.where((c) => c.startsWith('schedule')).length, 2);
    });

    test('marca escrita por otro isolate (sin pasar por la caché): se reprograma',
        () async {
      final f = FakeScheduler(); // permiso exacto concedido
      service = crear(f);
      await service.start();
      await _tarea(db, 't1');
      await service.reconcile();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(f.calls.where((c) => c.startsWith('schedule')).length, 1);

      // El isolate de segundo plano escribe en el almacén de la plataforma;
      // la instancia en caché de este isolate sigue sin verlo.
      await SharedPreferencesStorePlatform.instance
          .setValue('Bool', 'flutter.$kAlarmInexactPendingKey', true);
      expect(prefs.getBool(kAlarmInexactPendingKey), isNull);

      await service.recheckExactAlarms();
      expect(f.calls.where((c) => c.startsWith('schedule')).length, 2);
      expect(f.scheduledExact.values, everyElement(isTrue));
    });

    test('ya concedido de antes: no hay reprogramación extra', () async {
      final f = FakeScheduler(); // exactAllowed = true
      service = crear(f);
      await service.start();
      await _tarea(db, 't1');
      await service.reconcile();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await service.recheckExactAlarms();

      expect(f.calls.where((c) => c.startsWith('schedule')).length, 1);
      expect(prefs.getBool(kAlarmInexactPendingKey), isNull);
    });
  });

  test('un fallo del sistema al programar no deja la alarma por hecha', () async {
    final roto = _Roto();
    service = crear(roto);
    await _tarea(db, 't1');
    await service.reconcile();
    expect(await filas(), isEmpty);

    roto.falla = false;
    await service.reconcile();
    expect(await filas(), hasLength(1));
    expect(roto.scheduled, hasLength(1));
  });

  test('en escritorio las vencidas hace poco siguen deseadas; las de hace mucho no', () async {
    service = crear(FakeScheduler(catchUp: const Duration(minutes: 15)));
    // Ahora: 09:55 Madrid. "reciente" suena 09:50 (hace 5 min); "vieja", 08:40.
    now = DateTime.utc(2027, 1, 10, 8, 55);
    await _tarea(db, 'reciente', fecha: '2027-01-10', inicio: 600);
    await _tarea(db, 'vieja', fecha: '2027-01-10', inicio: 530);

    await service.reconcile();

    expect((await filas()).map((f) => f.taskId), ['reciente']);
  });

  group('reprogramar las filas futuras (T018)', () {
    // Fila vigente en scheduled_alarms pero el sistema se quedó sin la alarma
    // (reinicio, permiso revocado, datos de la app limpiados).
    Future<FakeScheduler> conFilasYSistemaVacio() async {
      final f = FakeScheduler();
      service = crear(f);
      await _tarea(db, 't1');
      await _tarea(db, 't2', fecha: '2027-01-12');
      await service.reconcile();
      expect(await filas(), hasLength(2));
      f.scheduled.clear();
      f.calls.clear();
      return f;
    }

    test('al arrancar el servicio programa las futuras aunque la fila no haya cambiado', () async {
      final f = await conFilasYSistemaVacio();

      await service.start();
      await service.reconcile();

      expect(f.scheduled.length, 2);
      expect(await filas(), hasLength(2));
    });

    test('sin reprogramar, una reconciliación normal no toca lo que ya está en la tabla', () async {
      final f = await conFilasYSistemaVacio();

      await service.reconcile();

      expect(f.scheduled, isEmpty);
    });

    test('al volver a primer plano también y es idempotente', () async {
      final f = await conFilasYSistemaVacio();
      await service.start();
      await service.reconcile();
      final ids = f.scheduled.keys.toSet();

      f.scheduled.clear();
      await service.reprogramarFuturas();
      await service.reprogramarFuturas();

      expect(f.scheduled.keys.toSet(), ids);
      expect(await filas(), hasLength(2));
    });

    test('las vencidas no se reprograman', () async {
      final f = await conFilasYSistemaVacio();
      // Pasa el momento de la alarma de t1 (2027-01-11 09:50 Madrid).
      now = DateTime.utc(2027, 1, 11, 9);

      await service.start();
      await service.reconcile();

      expect(f.scheduled.length, 1);
      expect((await filas()).map((r) => r.taskId), ['t2']);
    });

    test('las tareas completadas o borradas mientras tanto no se reprograman', () async {
      final f = FakeScheduler();
      service = crear(f);
      await _tarea(db, 't1');
      await _tarea(db, 't2', fecha: '2027-01-12');
      await _tarea(db, 't3', fecha: '2027-01-13');
      await service.reconcile();
      expect(await filas(), hasLength(3));
      f.scheduled.clear();
      f.calls.clear();
      // Sin servicio en marcha: t1 se completa y t2 se borra (en local, sin lápidas, la fila desaparece).
      await db
          .into(db.taskCompletions)
          .insert(
            TaskCompletionsCompanion.insert(
              id: 'c1',
              taskId: 't1',
              occurrenceDate: '2027-01-11',
              completedAt: _ahora.millisecondsSinceEpoch,
            ),
          );
      await (db.delete(db.tasks)..where((t) => t.id.equals('t2'))).go();

      await service.start();
      await service.reconcile();

      expect(f.scheduled.length, 1);
      expect((await filas()).map((r) => r.taskId), ['t3']);
    });

    test('con el servicio parado no programa nada', () async {
      final f = await conFilasYSistemaVacio();

      await service.reprogramarFuturas();

      expect(f.scheduled, isEmpty);
    });
  });

  // QA 006 bloque 5, hallazgo 1: otro motor de Flutter pudo perder o cerrar la
  // sesión y cancelar las alarmas; este no debe volver a programarlas.
  group('sesión guardada y arrendamiento `alarms`', () {
    test('sin la sesión guardada no programa ni reprograma nada', () async {
      await _tarea(db, 't1');
      await service.start();
      await service.reconcile();
      expect(scheduler.scheduled, hasLength(1));
      // Otro motor cancela todo y borra el perfil.
      scheduler.scheduled.clear();
      scheduler.calls.clear();
      await db.delete(db.scheduledAlarms).go();
      sesionActiva = false;

      await _tarea(db, 't2', fecha: '2027-01-12');
      await service.reconcile();
      await service.reprogramarFuturas();
      await service.recheckExactAlarms();

      expect(scheduler.calls, isEmpty);
      expect(await db.select(db.scheduledAlarms).get(), isEmpty);
    });

    test('mira la sesión y reconcilia dentro del arrendamiento', () async {
      await _tarea(db, 't1');
      var sesionDentro = false;
      var programaDentro = false;
      final s = _Anotador(() => programaDentro = arrendamiento.dentro);
      service.dispose();
      service = AlarmService(
        db: db,
        scheduler: s,
        prefs: () => prefs,
        now: () => now,
        zone: () => zone,
        sessionActive: () async {
          sesionDentro = arrendamiento.dentro;
          return true;
        },
        lease: arrendamiento,
      );

      await service.reconcile();

      expect(arrendamiento.tomados, [kAlarmsLease]);
      expect(sesionDentro, isTrue);
      expect(programaDentro, isTrue);
    });

    test('si el arrendamiento no llega, reintenta solo cuando pasa el plazo', () async {
      await _tarea(db, 't1');
      service.dispose();
      service = AlarmService(
        db: db,
        scheduler: scheduler = FakeScheduler(),
        prefs: () => prefs,
        now: () => now,
        zone: () => zone,
        sessionActive: () async => true,
        lease: arrendamiento,
        leaseRetry: const Duration(milliseconds: 40),
      );
      await service.start();
      arrendamiento.ocupado = true;
      await service.reconcile();
      expect(await filas(), isEmpty);

      arrendamiento.ocupado = false;
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(await filas(), hasLength(1));
      expect(scheduler.calls.where((c) => c.startsWith('schedule')), hasLength(1));
    });

    test('con una fila huérfana de otro motor, reconcile acaba programando sin intervención',
        () async {
      var reloj = 1000000;
      final lease = SqliteCrossIsolateLease(
        db,
        nowMs: () => reloj,
        maxWait: (_) => const Duration(milliseconds: 30),
        pollInterval: const Duration(milliseconds: 5),
      );
      await db.customStatement(
        'INSERT INTO cross_isolate_leases (name, holder, expires_at) VALUES (?, ?, ?)',
        [kAlarmsLease, 'motor-muerto', reloj + 60000],
      );
      await _tarea(db, 't1');
      service.dispose();
      service = AlarmService(
        db: db,
        scheduler: scheduler = FakeScheduler(),
        prefs: () => prefs,
        now: () => now,
        zone: () => zone,
        sessionActive: () async => true,
        lease: lease,
        leaseRetry: const Duration(milliseconds: 40),
      );
      await service.start();
      await service.reconcile();
      expect(await filas(), isEmpty, reason: 'el dueño aún no ha caducado');

      reloj += 61000; // caduca la fila
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(await filas(), hasLength(1));
    });

    test('parar el servicio cancela el reintento pendiente', () async {
      await _tarea(db, 't1');
      service.dispose();
      service = AlarmService(
        db: db,
        scheduler: scheduler = FakeScheduler(),
        prefs: () => prefs,
        now: () => now,
        zone: () => zone,
        sessionActive: () async => true,
        lease: arrendamiento,
        leaseRetry: const Duration(milliseconds: 40),
      );
      await service.start();
      arrendamiento.ocupado = true;
      await service.reconcile();
      await service.stop();
      arrendamiento.ocupado = false;
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(await filas(), isEmpty);
    });

    test('cancelAll no espera a un arrendamiento cuyo dueño ya expiró', () async {
      var reloj = 5000000;
      final lease = SqliteCrossIsolateLease(db, nowMs: () => reloj);
      await db.customStatement(
        'INSERT INTO cross_isolate_leases (name, holder, expires_at) VALUES (?, ?, ?)',
        [kAlarmsLease, 'motor-muerto', reloj - 1],
      );
      service.dispose();
      service = AlarmService(
        db: db,
        scheduler: scheduler = FakeScheduler(),
        prefs: () => prefs,
        now: () => now,
        zone: () => zone,
        sessionActive: () async => true,
        lease: lease,
      );
      final reloj2 = Stopwatch()..start();
      await service.cancelAll();
      expect(reloj2.elapsed, lessThan(const Duration(seconds: 2)));
      expect(scheduler.calls, ['cancelAll']);
    });

    test('cancelAll cancela dentro del arrendamiento y, si no llega, igual',
        () async {
      await service.cancelAll();
      expect(arrendamiento.tomados, [kAlarmsLease]);
      expect(scheduler.calls, ['cancelAll']);

      arrendamiento.ocupado = true;
      scheduler.calls.clear();
      await service.cancelAll();
      expect(scheduler.calls, ['cancelAll']);
    });
  });
}

/// Programador que avisa al programar.
class _Anotador extends FakeScheduler {
  _Anotador(this._alProgramar);

  final void Function() _alProgramar;

  @override
  Future<void> schedule(ScheduledAlarm a) async {
    _alProgramar();
    await super.schedule(a);
  }
}
