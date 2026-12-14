import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/core/cross_isolate_lease.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/data/local/local_session.dart';
import 'package:taskillo/sync/outbox.dart';
import 'package:taskillo/sync/sync_engine.dart';

import '../support/fake_adapter.dart';

Map<String, Object?> _paginaVacia() => {
  'cursor': 0,
  'hasMore': false,
  'taskGroups': <Object?>[],
  'tasks': <Object?>[],
  'taskExceptions': <Object?>[],
  'taskCompletions': <Object?>[],
};

void main() {
  late AppDatabase db;
  late FakeAdapter adapter;
  late SyncEngine motor;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    adapter = FakeAdapter((o) async => json(200, _paginaVacia()));
    final dio = Dio(BaseOptions(baseUrl: 'http://x'))
      ..httpClientAdapter = adapter;
    await LocalSession(db).ensureOwner('u1');
    motor = SyncEngine(db: db, outbox: Outbox(db), dio: dio, log: (_) {}, lease: CrossIsolateLease.none);
  });
  tearDown(() => db.close());

  test('el tiempo máximo por petición es de 15 s', () {
    expect(kSyncRequestTimeout, const Duration(seconds: 15));
  });

  test('las peticiones del ciclo llevan el tiempo máximo de 15 s', () async {
    await motor.sync();
    expect(adapter.requests, isNotEmpty);
    for (final r in adapter.requests) {
      expect(r.receiveTimeout, kSyncRequestTimeout);
      expect(r.sendTimeout, kSyncRequestTimeout);
    }
  });

  test('un ciclo bueno emite started y succeeded', () async {
    final eventos = <SyncCycleEvent>[];
    final sub = motor.events.listen(eventos.add);
    await motor.sync();
    await sub.cancel();
    expect(eventos.map((e) => e.kind), [
      SyncCycleEventKind.started,
      SyncCycleEventKind.succeeded,
    ]);
  });

  test('un ciclo fallido emite started y failed con el error', () async {
    adapter.handler = (o) async => json(500, {
      'error': {'code': 'internal_error', 'message': 'x'},
    });
    final eventos = <SyncCycleEvent>[];
    final sub = motor.events.listen(eventos.add);
    await expectLater(motor.sync(), throwsA(isA<DioException>()));
    await sub.cancel();
    expect(eventos.map((e) => e.kind), [
      SyncCycleEventKind.started,
      SyncCycleEventKind.failed,
    ]);
    expect(eventos.last.error, isA<DioException>());
  });
}
