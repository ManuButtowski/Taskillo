import 'dart:async';
import 'dart:isolate';
import 'dart:ui' show IsolateNameServer;

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:taskillo/alarms/alarm_service.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/background/background_services.dart';
import 'package:taskillo/background/background_tasks.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/data/local/db_change_signal.dart';
import 'package:taskillo/data/local/local_session.dart';
import 'package:taskillo/features/auth/profile_cache.dart';
import 'package:taskillo/push/push_store.dart';

import '../support/fake_adapter.dart';
import '../support/fake_alarm_scheduler.dart';
import '../support/fake_today_surface.dart';
import '../support/fakes.dart';

// 2027-01-10 08:00 UTC = 09:00 en Madrid (UTC+1).
final _ahora = DateTime.utc(2027, 1, 10, 8);

/// Fila de tarea tal como la baja `/sync/pull`.
Map<String, Object?> _filaTarea(String id, {String title = 'Dentista'}) => {
  'id': id,
  'groupId': null,
  'title': title,
  'notes': null,
  'scheduledDate': '2027-01-10',
  'startTime': '10:00',
  'durationMinutes': null,
  'alarmOffsetMinutes': 10,
  'alarmTime': null,
  'recurrenceType': null,
  'recurrenceDays': null,
  'recurrenceStartDate': null,
  'recurrenceEndDate': null,
  'createdAt': '2027-01-09T09:00:00.000Z',
  'updatedAt': '2027-01-09T09:00:00.000Z',
  'deletedAt': null,
  'version': 1,
  'serverSeq': 1,
};

Map<String, Object?> _pagina({List<Map<String, Object?>> tasks = const []}) =>
    {
      'cursor': 1,
      'hasMore': false,
      'taskGroups': <Object?>[],
      'tasks': tasks,
      'taskExceptions': <Object?>[],
      'taskCompletions': <Object?>[],
    };

void main() {
  setUpAll(initTimeZones);

  late AppDatabase db;
  late FakeScheduler scheduler;
  late FakeTodaySurface superficie;
  late MemoryRefreshStorage almacen;
  late FakeAdapter red;
  late SharedPreferences prefs;
  late bool dbAbierta;

  Future<void> sesion({String dueno = 'u1'}) async {
    await SharedPreferencesProfileCache(prefs).write(usuarioEjemplo());
    await LocalSession(db).ensureOwner(dueno);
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

  Future<BackgroundServices> abrir() {
    dbAbierta = true;
    return BackgroundServices.open(
      openDb: () => db,
      refreshStorage: almacen,
      getPrefs: () async => prefs,
      httpAdapter: red,
      scheduler: scheduler,
      surface: superficie,
      now: () => _ahora,
    );
  }

  Future<bool> ejecutar(String task, {Map<String, dynamic>? input}) =>
      runBackgroundTask(
    task,
    input: input,
    open: abrir,
    // Para poder consultar la base en memoria después.
    closeDb: false,
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = AppDatabase(NativeDatabase.memory());
    scheduler = FakeScheduler();
    superficie = FakeTodaySurface();
    almacen = MemoryRefreshStorage('R1');
    red = FakeAdapter((o) async => json(500, errorJson('no_esperada')));
    dbAbierta = false;
  });

  tearDown(() async {
    await db.close();
  });

  group('renovación diaria de alarmas', () {
    test('programa lo que toca con el perfil de la sesión guardada', () async {
      await sesion();
      await tarea('t1');

      expect(await ejecutar(kAlarmRenewalTask), isTrue);

      final filas = await db.select(db.scheduledAlarms).get();
      expect(filas, hasLength(1));
      // 10:00 Madrid - 10 min = 08:50 UTC.
      expect(
        filas.single.fireAt,
        DateTime.utc(2027, 1, 11, 8, 50).millisecondsSinceEpoch,
      );
      expect(scheduler.calls, ['schedule ${filas.single.notificationId}']);
      expect(red.requests, isEmpty, reason: 'no usa la red');
    });

    test('también publica la instantánea de hoy', () async {
      await sesion();
      await tarea('t1', fecha: '2027-01-10');

      await ejecutar(kAlarmRenewalTask);

      expect(superficie.ultima['state'], 'signedIn');
      expect(titulosDe(superficie.ultima), ['Dentista']);
    });

    test('en segundo plano no pide permisos ni siquiera la primera vez', () async {
      await sesion();
      await tarea('t1');

      await ejecutar(kAlarmRenewalTask);

      expect(scheduler.permissionRequests, 0);
      expect(prefs.getBool(kAlarmPermissionsAskedKey), isNull);
    });

    test('una segunda pasada sin cambios no repite nada', () async {
      await sesion();
      await tarea('t1');
      await ejecutar(kAlarmRenewalTask);
      scheduler.calls.clear();

      await ejecutar(kAlarmRenewalTask);

      expect(scheduler.calls, isEmpty);
    });

    test('si no se puede abrir la base pide reintento', () async {
      final ok = await runBackgroundTask(
        kAlarmRenewalTask,
        open: () async => throw StateError('base bloqueada'),
      );

      expect(ok, isFalse);
    });
  });

  group('sin sesión válida no escribe nada y vacía el widget', () {
    for (final task in [kAlarmRenewalTask, kSyncTask]) {
      Future<void> comprobarSinEscribir() async {
        expect(scheduler.calls, isEmpty);
        expect(red.requests, isEmpty, reason: 'no usa la red');
        expect(await db.select(db.scheduledAlarms).get(), isEmpty);
        expect(await db.select(db.syncOutbox).get(), isEmpty);
        expect(await db.select(db.tasks).get(), hasLength(1));
        expect(superficie.ultima['state'], 'signedOut');
        expect(titulosDe(superficie.ultima), isEmpty);
      }

      test('$task sin perfil guardado', () async {
        await LocalSession(db).ensureOwner('u1');
        await tarea('t1');

        expect(await ejecutar(task), isTrue);

        await comprobarSinEscribir();
      });

      test('$task con la base de otro usuario', () async {
        await sesion(dueno: 'otro');
        await tarea('t1');

        expect(await ejecutar(task), isTrue);

        await comprobarSinEscribir();
        expect(
          (await db.select(db.syncState).getSingle()).ownerUserId,
          'otro',
        );
      });
    }
  });

  group('sincronización (taskillo.sync.task)', () {
    test('sincroniza, reconcilia las alarmas, publica y avisa a la app', () async {
      await sesion();
      final avisos = ReceivePort();
      IsolateNameServer.removePortNameMapping(kDbChangedPortName);
      IsolateNameServer.registerPortWithName(
        avisos.sendPort,
        kDbChangedPortName,
      );
      addTearDown(() {
        IsolateNameServer.removePortNameMapping(kDbChangedPortName);
        avisos.close();
      });
      red.handler = (o) async {
        if (o.path.endsWith('/auth/refresh')) {
          return json(200, {'tokens': tokensJson('A1', 'R2')});
        }
        if (o.headers['Authorization'] != 'Bearer A1') {
          return json(401, errorJson('unauthorized'));
        }
        return json(200, _pagina(tasks: [_filaTarea('t1')]));
      };

      expect(await ejecutar(kSyncTask), isTrue);

      expect(await db.select(db.tasks).get(), hasLength(1));
      // US4-3: la alarma de lo que llegó por la sincronización queda puesta.
      final alarmas = await db.select(db.scheduledAlarms).get();
      expect(alarmas, hasLength(1));
      expect(
        alarmas.single.fireAt,
        DateTime.utc(2027, 1, 10, 8, 50).millisecondsSinceEpoch,
      );
      expect(scheduler.calls, ['schedule ${alarmas.single.notificationId}']);
      expect(superficie.ultima['state'], 'signedIn');
      expect(titulosDe(superficie.ultima), ['Dentista']);
      expect(almacen.value, 'R2', reason: 'el token rotado queda guardado');
      await expectLater(
        avisos.first.timeout(const Duration(seconds: 2)),
        completion(isNull),
      );
    });

    test(
      'refresh inválido: cancela las alarmas, vacía el widget y conserva la base',
      () async {
        await sesion();
        await tarea('t1', fecha: '2027-01-10');
        await ejecutar(kAlarmRenewalTask);
        expect(await db.select(db.scheduledAlarms).get(), hasLength(1));
        scheduler.calls.clear();
        red.handler = (o) async => o.path.endsWith('/auth/refresh')
            ? json(401, errorJson('invalid_refresh_token'))
            : json(401, errorJson('unauthorized'));

        expect(await ejecutar(kSyncTask), isTrue, reason: 'no hay reintento');

        expect(scheduler.calls, contains('cancelAll'));
        expect(scheduler.scheduled, isEmpty);
        expect(await db.select(db.scheduledAlarms).get(), isEmpty);
        expect(superficie.ultima['state'], 'signedOut');
        expect(titulosDe(superficie.ultima), isEmpty);
        expect(almacen.value, isNull);
        expect(await SharedPreferencesProfileCache(prefs).read(), isNull);
        // La base no se borra: si vuelve el mismo usuario, la cola sube.
        expect(await db.select(db.tasks).get(), hasLength(1));
        expect(
          (await db.select(db.syncState).getSingle()).ownerUserId,
          'u1',
        );
      },
    );

    test('error de red: pide reintento sin cerrar la sesión', () async {
      await sesion();
      await tarea('t1', fecha: '2027-01-10');
      red.handler = (o) async => throw DioException.connectionError(
        requestOptions: o,
        reason: 'sin red',
      );

      expect(await ejecutar(kSyncTask), isFalse);

      expect(almacen.value, 'R1');
      expect(await SharedPreferencesProfileCache(prefs).read(), isNotNull);
      expect(scheduler.calls, isNot(contains('cancelAll')));
      expect(
        superficie.publicadas.where((p) => p['state'] == 'signedOut'),
        isEmpty,
      );
    });
  });

  group('registro del token FCM (taskillo.push_token.task)', () {
    /// Renueva con A1/R2 y acepta el registro.
    Future<ResponseBody> servidor(RequestOptions o) async {
      if (o.path.endsWith('/auth/refresh')) {
        return json(200, {'tokens': tokensJson('A1', 'R2')});
      }
      if (o.headers['Authorization'] != 'Bearer A1') {
        return json(401, errorJson('unauthorized'));
      }
      return ResponseBody.fromString('', 204);
    }

    Future<bool> registrar(Object? token) =>
        ejecutar(kPushTokenTask, input: {'token': token});

    List<Object?> enviados() => [
      for (final r in red.to('/me/push-token'))
        if (r.headers['Authorization'] == 'Bearer A1') r.data,
    ];

    test('registra el token recibido con la sesión guardada, una vez', () async {
      await sesion();
      red.handler = servidor;

      expect(await registrar('t1'), isTrue);
      final peticiones = red.requests.length;
      expect(await registrar('t1'), isTrue);

      expect(enviados(), [
        {'token': 't1'},
      ]);
      expect(red.requests, hasLength(peticiones), reason: 'ya lo tiene');
    });

    test('sin sesión o con la base de otro usuario no envía nada', () async {
      red.handler = servidor;
      expect(await registrar('t1'), isTrue);
      await sesion(dueno: 'otro');
      expect(await registrar('t1'), isTrue);

      expect(red.requests, isEmpty);
    });

    test('datos sin token: no hace nada', () async {
      await sesion();

      expect(await registrar(null), isTrue);
      expect(await registrar(7), isTrue);
      expect(await ejecutar(kPushTokenTask), isTrue);

      expect(red.requests, isEmpty);
    });

    test('error de red: pide reintento sin cerrar la sesión', () async {
      await sesion();
      red.handler = (o) async => throw DioException.connectionError(
        requestOptions: o,
        reason: 'sin red',
      );

      expect(await registrar('t1'), isFalse);

      expect(almacen.value, 'R1');
      expect(await SharedPreferencesProfileCache(prefs).read(), isNotNull);
    });

    test('sesión perdida: la cierra y olvida el registro', () async {
      await sesion();
      final guardado = SharedPreferencesPushStore(prefs);
      await guardado.setDeviceId('d1');
      await guardado.markRegistered((token: 'viejo', deviceId: 'd1'));
      red.handler = (o) async => o.path.endsWith('/auth/refresh')
          ? json(401, errorJson('invalid_refresh_token'))
          : json(401, errorJson('unauthorized'));

      expect(await registrar('t1'), isTrue, reason: 'no hay reintento');

      expect(almacen.value, isNull);
      expect(await SharedPreferencesProfileCache(prefs).read(), isNull);
      expect(await guardado.registered(), isNull);
      expect(await guardado.deviceId(), isEmpty);
      expect(superficie.ultima['state'], 'signedOut');
    });
  });

  // QA 006 bloque 5, hallazgo 1, caso B: la app caduca la sesión después de que
  // una tarea de segundo plano haya abierto sus servicios. La app borra el
  // perfil del almacén compartido; la caché en memoria de este motor lo conserva.
  group('sesión perdida en la app con la tarea ya abierta', () {
    late BackgroundServices s;

    setUp(() async {
      await sesion();
      await tarea('t1', fecha: '2027-01-10');
      s = await abrir();
      addTearDown(() => s.close(closeDb: false));
      await SharedPreferencesStorePlatform.instance.remove(
        'flutter.perfil_usuario',
      );
      expect(prefs.getString('perfil_usuario'), isNotNull, reason: 'caché vieja');
      await s.today.publishSignedOut();
    });

    test('no vuelve a publicar las tareas', () async {
      await s.today.publish();

      expect(superficie.ultima['state'], 'signedOut');
      expect(superficie.publicadas.expand(titulosDe), isEmpty);
    });

    test('no programa las alarmas', () async {
      await s.alarms.reconcile();

      expect(scheduler.calls, isEmpty);
      expect(await db.select(db.scheduledAlarms).get(), isEmpty);
    });
  });

  // T007 del pulido tras la 006.
  group('endLostSession', () {
    Future<bool> hayPerfil() async {
      await prefs.reload();
      return prefs.getString('perfil_usuario') != null;
    }

    test('borra el perfil antes de cancelar las alarmas y de publicar', () async {
      await sesion();
      almacen.value = null; // el cliente ya borró el token de la sesión perdida
      final alCancelar = <bool>[];
      final alPublicar = <bool>[];
      scheduler = _AlarmasVigilantes(() async => alCancelar.add(await hayPerfil()));
      superficie.alPublicar = (_) async => alPublicar.add(await hayPerfil());
      final s = await abrir();
      addTearDown(() => s.close(closeDb: false));

      await s.endLostSession();

      expect(alCancelar, [false]);
      expect(alPublicar, [false]);
      expect(superficie.ultima['state'], 'signedOut');
    });

    // Spec 009, T016: con la app viva en el mismo motor, las fotos del
    // timeline no se quedan en la caché de imágenes.
    test('vacía la caché de imágenes', () async {
      await sesion();
      almacen.value = null;
      final cache = PaintingBinding.instance.imageCache;
      cache.putIfAbsent(
        'foto-perdida',
        () => OneFrameImageStreamCompleter(Completer<ImageInfo>().future),
      );
      final s = await abrir();
      addTearDown(() => s.close(closeDb: false));

      await s.endLostSession();

      expect(cache.containsKey('foto-perdida'), isFalse);
    });

    test('si entró una sesión nueva en el hueco, no borra su token ni su perfil', () async {
      await sesion();
      final s = await abrir();
      addTearDown(() => s.close(closeDb: false));
      almacen.value = 'R2'; // la sesión perdida ya se había borrado; esta es nueva

      await s.endLostSession();

      expect(almacen.value, 'R2');
      expect(await hayPerfil(), isTrue);
      expect(prefs.getBool('session_lost_notice'), isNull);
      expect(scheduler.calls, isNot(contains('cancelAll')));
    });

    test('deja la marca para avisar de la sesión caducada al abrir la app', () async {
      await sesion();
      almacen.value = null; // el cliente ya borró el token de la sesión perdida
      final s = await abrir();
      addTearDown(() => s.close(closeDb: false));

      await s.endLostSession();

      await prefs.reload();
      expect(prefs.getBool('session_lost_notice'), isTrue);
    });

    test('borra la copia de gamificación con el perfil (spec 007)', () async {
      await sesion();
      await prefs.setString(
        'gamificacion',
        '{"dailyCupCap": 20, "streakGoals": []}',
      );
      almacen.value = null; // el cliente ya borró el token de la sesión perdida
      final s = await abrir();
      addTearDown(() => s.close(closeDb: false));

      await s.endLostSession();

      await prefs.reload();
      expect(prefs.getString('gamificacion'), isNull);
    });

    test('borra la copia social con el perfil (spec 008)', () async {
      await sesion();
      await prefs.setString(
        'social_cache',
        '{"version": 1, "ownerUserId": "u1"}',
      );
      almacen.value = null; // el cliente ya borró el token de la sesión perdida
      final s = await abrir();
      addTearDown(() => s.close(closeDb: false));

      await s.endLostSession();

      await prefs.reload();
      expect(prefs.getString('social_cache'), isNull);
    });

    test('si entró una sesión nueva en el hueco, no borra su copia social', () async {
      await sesion();
      await prefs.setString(
        'social_cache',
        '{"version": 1, "ownerUserId": "u1"}',
      );
      final s = await abrir();
      addTearDown(() => s.close(closeDb: false));
      almacen.value = 'R2';

      await s.endLostSession();

      await prefs.reload();
      expect(prefs.getString('social_cache'), isNotNull);
    });
  });

  test('una tarea desconocida termina bien sin abrir la base', () async {
    await sesion();
    await tarea('t1');

    expect(await ejecutar('otra'), isTrue);

    expect(dbAbierta, isFalse);
    expect(scheduler.calls, isEmpty);
    expect(superficie.publicadas, isEmpty);
  });
}

/// Programador que anota algo al cancelar.
class _AlarmasVigilantes extends FakeScheduler {
  _AlarmasVigilantes(this.alCancelar);
  final Future<void> Function() alCancelar;

  @override
  Future<void> cancelAll() async {
    await alCancelar();
    await super.cancelAll();
  }
}
