// El punto de entrada real de `workmanager` (QA 006, bloque 5, hallazgo 3): los
// demás tests llaman a `runBackgroundTask` directamente y no notarían que
// `callbackDispatcher` dejara de pasarle los datos de entrada. Aquí la tarea
// llega como la manda Android: por el canal de Pigeon del plugin, que convierte
// los datos antes de entregarlos.
//
// `Workmanager().executeTask` solo se puede llamar una vez por aislado (guarda
// su API en un `static late final`): este fichero tiene un único test.
import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/background/background_services.dart';
import 'package:taskillo/background/background_tasks.dart';
import 'package:taskillo/background/sync_queue.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/data/local/local_session.dart';
import 'package:taskillo/features/auth/profile_cache.dart';

import '../support/fake_adapter.dart';
import '../support/fake_alarm_scheduler.dart';
import '../support/fake_today_surface.dart';
import '../support/fake_workmanager.dart';
import '../support/fakes.dart';

// 2027-01-10 08:00 UTC = 09:00 en Madrid.
final _ahora = DateTime.utc(2027, 1, 10, 8);

const _tarea = '01930000-0000-7000-8000-000000000001';

/// Canal por el que el `BackgroundWorker` de Android pide ejecutar una tarea.
const _canalExecuteTask =
    'dev.flutter.pigeon.workmanager_platform_interface.WorkmanagerFlutterApi'
    '.executeTask';

/// Manda la tarea por el canal, como Kotlin, y devuelve la respuesta de Dart.
Future<Object?> _ejecutarPorElCanal(
  String task,
  Map<String, Object?> input,
) async {
  // El códec de Pigeon es un `StandardMessageCodec`: con texto, listas y mapas
  // codifica lo mismo.
  const codec = StandardMessageCodec();
  final respuesta = Completer<ByteData?>();
  await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .handlePlatformMessage(
        _canalExecuteTask,
        codec.encodeMessage(<Object?>[task, input]),
        respuesta.complete,
      );
  return codec.decodeMessage(
    await respuesta.future.timeout(const Duration(seconds: 10)),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(initTimeZones);

  test('callbackDispatcher completa desde el widget con los datos que llegan '
      'por el canal de workmanager', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final dir = await Directory.systemTemp.createTemp('taskillo_dispatcher');
    addTearDown(() => dir.delete(recursive: true));
    final fichero = File('${dir.path}${Platform.pathSeparator}taskillo.sqlite');
    AppDatabase abrir() => AppDatabase(NativeDatabase(fichero));

    final antes = abrir();
    await SharedPreferencesProfileCache(prefs).write(usuarioEjemplo());
    await LocalSession(antes).ensureOwner('u1');
    final generacion = (await antes.select(antes.syncState).getSingle())
        .generation!;
    await antes
        .into(antes.tasks)
        .insert(
          TasksCompanion.insert(
            id: _tarea,
            title: 'Dentista',
            scheduledDate: const Value('2027-01-10'),
          ),
        );
    await antes.close();

    final cola = FakeWorkmanager();
    final superficie = FakeTodaySurface();
    final original = openBackgroundServices;
    addTearDown(() => openBackgroundServices = original);
    openBackgroundServices = () => BackgroundServices.open(
      openDb: abrir,
      refreshStorage: MemoryRefreshStorage('R1'),
      getPrefs: () async => prefs,
      httpAdapter: FakeAdapter(
        (o) async => json(500, errorJson('no_esperada')),
      ),
      scheduler: FakeScheduler(),
      surface: superficie,
      syncQueue: WorkmanagerSyncQueue(cola),
      now: () => _ahora,
    );

    callbackDispatcher();
    final respuesta = await _ejecutarPorElCanal(kWidgetActionTask, {
      'action': 'complete',
      'taskId': _tarea,
      'occurrenceDate': '2027-01-10',
      'generation': generacion,
    });

    expect(respuesta, [true]);
    final despues = abrir();
    addTearDown(despues.close);
    expect([
      for (final c in await despues.select(despues.taskCompletions).get())
        '${c.taskId}|${c.occurrenceDate}',
    ], ['$_tarea|2027-01-10']);
    expect(cola.encoladas, hasLength(1), reason: 'la subida queda encolada');
    expect(superficie.ultima['state'], 'signedIn');
    expect(titulosDe(superficie.ultima), isEmpty, reason: 'ya está hecha');
  });
}
