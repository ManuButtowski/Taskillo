// Completar desde el widget o la notificación, lado Dart (spec 006, research R6
// punto 3): se ejecuta por `runBackgroundTask`, como lo hará `workmanager`.
import 'dart:convert';
import 'dart:isolate';
import 'dart:ui' show IsolateNameServer;

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/background/background_services.dart';
import 'package:taskillo/background/background_tasks.dart';
import 'package:taskillo/background/sync_queue.dart';
import 'package:taskillo/data/generated/models/user.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/data/local/db_change_signal.dart';
import 'package:taskillo/data/local/local_session.dart';
import 'package:taskillo/features/auth/profile_cache.dart';
import 'package:workmanager/workmanager.dart';

import '../../support/fake_adapter.dart';
import '../../support/fake_alarm_scheduler.dart';
import '../../support/fake_today_surface.dart';
import '../../support/fake_workmanager.dart';
import '../../support/fakes.dart';

// 2027-01-10 08:00 UTC = 09:00 en Madrid.
final _ahora = DateTime.utc(2027, 1, 10, 8);

const _suelta = '01930000-0000-7000-8000-000000000001';
const _diaria = '01930000-0000-7000-8000-000000000002';

void main() {
  setUpAll(initTimeZones);

  late AppDatabase db;
  late FakeScheduler scheduler;
  late FakeTodaySurface superficie;
  late FakeWorkmanager cola;
  late FakeAdapter red;
  late SharedPreferences prefs;
  late String generacion;
  late ReceivePort avisos;
  late List<Object?> recibidos;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = AppDatabase(NativeDatabase.memory());
    scheduler = FakeScheduler();
    superficie = FakeTodaySurface();
    cola = FakeWorkmanager();
    red = FakeAdapter((o) async => json(500, errorJson('no_esperada')));
    await SharedPreferencesProfileCache(prefs).write(usuarioEjemplo());
    await LocalSession(db).ensureOwner('u1');
    generacion = (await db.select(db.syncState).getSingle()).generation!;

    avisos = ReceivePort();
    recibidos = [];
    avisos.listen(recibidos.add);
    IsolateNameServer.removePortNameMapping(kDbChangedPortName);
    IsolateNameServer.registerPortWithName(avisos.sendPort, kDbChangedPortName);
  });

  tearDown(() async {
    IsolateNameServer.removePortNameMapping(kDbChangedPortName);
    avisos.close();
    await db.close();
  });

  Future<void> tareaSuelta() => db
      .into(db.tasks)
      .insert(
        TasksCompanion.insert(
          id: _suelta,
          title: 'Dentista',
          scheduledDate: const Value('2027-01-10'),
          startTime: const Value(600),
          alarmOffsetMinutes: const Value(10),
        ),
      );

  Future<void> tareaDiaria() => db
      .into(db.tasks)
      .insert(
        TasksCompanion.insert(
          id: _diaria,
          title: 'Gimnasio',
          recurrenceType: const Value('DAILY'),
          recurrenceStartDate: const Value('2027-01-08'),
        ),
      );

  Map<String, dynamic> accion(
    String taskId,
    String fecha, {
    String? generation,
  }) => {
    'action': 'complete',
    'taskId': taskId,
    'occurrenceDate': fecha,
    'generation': generation ?? generacion,
  };

  Future<bool> ejecutar(String task, {Map<String, dynamic>? input}) async {
    final ok = await runBackgroundTask(
      task,
      input: input,
      closeDb: false,
      open: () => BackgroundServices.open(
        openDb: () => db,
        refreshStorage: MemoryRefreshStorage('R1'),
        getPrefs: () async => prefs,
        httpAdapter: red,
        scheduler: scheduler,
        surface: superficie,
        syncQueue: WorkmanagerSyncQueue(cola),
        now: () => _ahora,
      ),
    );
    // Deja llegar el aviso del puerto.
    await Future<void>.delayed(const Duration(milliseconds: 20));
    return ok;
  }

  Future<bool> completar(String taskId, String fecha, {String? generation}) =>
      ejecutar(
        kWidgetActionTask,
        input: accion(taskId, fecha, generation: generation),
      );

  Future<List<String>> completados() async => [
    for (final c in await db.select(db.taskCompletions).get())
      '${c.taskId}|${c.occurrenceDate}',
  ];

  Future<void> comprobarDescartada() async {
    expect(await completados(), isEmpty);
    expect(await db.select(db.syncOutbox).get(), isEmpty);
    expect(cola.encoladas, isEmpty);
    expect(recibidos, isEmpty);
  }

  test('con otra generación (otra sesión o cuenta) no escribe nada', () async {
    await tareaSuelta();

    expect(await completar(_suelta, '2027-01-10', generation: 'otra'), isTrue);

    await comprobarDescartada();
  });

  test('una tarea que ya no existe se descarta sin reintento', () async {
    expect(await completar(_suelta, '2027-01-10'), isTrue);

    await comprobarDescartada();
  });

  test('una fecha que no es ocurrencia de la recurrente se descarta', () async {
    await tareaDiaria();

    expect(await completar(_diaria, '2027-01-07'), isTrue);

    await comprobarDescartada();
  });

  test('datos incompletos o mal formados se descartan', () async {
    await tareaSuelta();
    for (final input in [
      null,
      <String, dynamic>{},
      {...accion(_suelta, '2027-01-10'), 'action': 'borrar'},
      {...accion(_suelta, '2027-01-10'), 'occurrenceDate': '10/01/2027'},
      {...accion(_suelta, '2027-01-10')}..remove('taskId'),
      {...accion(_suelta, '2027-01-10'), 'generation': 7},
    ]) {
      expect(await ejecutar(kWidgetActionTask, input: input), isTrue);
    }

    await comprobarDescartada();
  });

  test('US2-3: de una recurrente completa solo la ocurrencia de hoy', () async {
    await tareaDiaria();

    expect(await completar(_diaria, '2027-01-10'), isTrue);

    expect(await completados(), ['$_diaria|2027-01-10']);
    final pendientes = superficie.ultima['days']! as Map<String, Object?>;
    expect(pendientes['2027-01-10'], isEmpty);
    expect(pendientes['2027-01-11'], hasLength(1));
  });

  test('completa una ocurrencia movida con su fecha original', () async {
    await tareaDiaria();
    await db
        .into(db.taskExceptions)
        .insert(
          TaskExceptionsCompanion.insert(
            id: 'e1',
            taskId: _diaria,
            occurrenceDate: '2027-01-09',
            kind: 'MOVE',
            newDate: const Value('2027-01-10'),
          ),
        );

    expect(await completar(_diaria, '2027-01-09'), isTrue);

    expect(await completados(), ['$_diaria|2027-01-09']);
  });

  // Spec 007, research R10: el widget completa como la app.
  test('deja el mismo completado provisional que la app: copa pendiente y día '
      'de copas en la zona del perfil en caché', () async {
    // 08:00 UTC del 10 de enero = 21:00 del 9 en Pago Pago (UTC−11).
    await SharedPreferencesProfileCache(prefs).write(
      User.fromJson({
        ...usuarioEjemplo().toJson(),
        'timezone': 'Pacific/Pago_Pago',
      }),
    );
    await tareaSuelta();

    expect(await completar(_suelta, '2027-01-10'), isTrue);

    final c = await db.select(db.taskCompletions).getSingle();
    expect((c.pointsAwarded, c.cupDate), (null, '2027-01-09'));
    // Guardia de la spec 009 (T013): el widget y la notificación nunca
    // publican ni comentan; exactamente las tres claves de siempre.
    expect((c.comment, c.publishPending), (null, false));
    final entrada = await db.select(db.syncOutbox).getSingle();
    expect(
      (jsonDecode(entrada.payload!) as Map<String, Object?>).keys.toList()
        ..sort(),
      ['completedAt', 'occurrenceDate', 'taskId'],
    );
  });

  // QA del bloque 2 de la 007, hallazgo 2: una zona del perfil que la app no
  // conoce no hace fallar la acción (workmanager la reintentaría siempre).
  test('con una zona del perfil desconocida completa, publica y no se '
      'reintenta', () async {
    final avisos = <String>[];
    final anterior = debugPrint;
    debugPrint = (m, {wrapWidth}) => avisos.add(m ?? '');
    addTearDown(() => debugPrint = anterior);
    await SharedPreferencesProfileCache(prefs).write(
      User.fromJson({...usuarioEjemplo().toJson(), 'timezone': 'Marte/Olympus'}),
    );
    await tareaSuelta();

    expect(await completar(_suelta, '2027-01-10'), isTrue);

    // 08:00 UTC = 09:00 en Madrid, la zona por defecto.
    final c = await db.select(db.taskCompletions).getSingle();
    expect((c.pointsAwarded, c.cupDate), (null, '2027-01-10'));
    expect(await db.select(db.syncOutbox).get(), hasLength(1));
    expect(superficie.ultima['state'], 'signedIn');
    expect(cola.encoladas, hasLength(1));
    expect(avisos.where((a) => a.contains('zona')), isNotEmpty);
  });

  test('completa, publica, encola la subida y avisa a la app', () async {
    await tareaSuelta();

    expect(await completar(_suelta, '2027-01-10'), isTrue);

    expect(await completados(), ['$_suelta|2027-01-10']);
    expect(await db.select(db.syncOutbox).get(), hasLength(1));
    expect(superficie.ultima['state'], 'signedIn');
    expect(titulosDe(superficie.ultima), isEmpty);
    expect(cola.encoladas, [
      (
        uniqueName: kSyncUniqueName,
        task: kSyncTask,
        red: NetworkType.connected,
        politica: ExistingWorkPolicy.append,
        expedited: false,
      ),
    ]);
    expect(recibidos, [null]);
    expect(red.requests, isEmpty, reason: 'sube el trabajo encolado, no este');
  });

  test(
    'doble toque: un solo completado y una sola entrada en la cola',
    () async {
      await tareaSuelta();
      await tareaDiaria();

      for (var i = 0; i < 2; i++) {
        expect(await completar(_suelta, '2027-01-10'), isTrue);
        expect(await completar(_diaria, '2027-01-10'), isTrue);
      }

      expect(await completados(), hasLength(2));
      expect(await db.select(db.syncOutbox).get(), hasLength(2));
    },
  );

  test('US2-4: la alarma de la ocurrencia completada se cancela', () async {
    await tareaSuelta();
    await ejecutar(kAlarmRenewalTask);
    final alarma =
        (await db.select(db.scheduledAlarms).getSingle()).notificationId;
    scheduler.calls.clear();

    await completar(_suelta, '2027-01-10');

    expect(scheduler.calls, ['cancel $alarma']);
    expect(await db.select(db.scheduledAlarms).get(), isEmpty);
  });

  test('sin sesión no escribe y vacía el widget', () async {
    await tareaSuelta();
    await SharedPreferencesProfileCache(prefs).clear();

    expect(await completar(_suelta, '2027-01-10'), isTrue);

    await comprobarDescartada();
    expect(superficie.ultima['state'], 'signedOut');
  });
}
