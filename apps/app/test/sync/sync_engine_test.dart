import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpDate;

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/core/cross_isolate_lease.dart';
import 'package:taskillo/data/generated/models/sync_entity.dart';
import 'package:taskillo/data/generated/models/task_group_row.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/data/local/local_session.dart';
import 'package:taskillo/features/groups/groups_repository.dart';
import 'package:taskillo/sync/outbox.dart';
import 'package:taskillo/sync/retry_after.dart';
import 'package:taskillo/sync/sync_engine.dart';
import 'package:taskillo/sync/sync_entities.dart';
import 'package:taskillo/sync/sync_rejections.dart';

import '../support/fake_adapter.dart';

typedef PushHandler = Future<ResponseBody> Function(
  Map<String, Object?> body,
  RequestOptions options,
);
typedef PullHandler = Future<ResponseBody> Function(
  int since,
  RequestOptions options,
);

/// Servidor falso de `/sync/push` y `/sync/pull` sobre el adaptador de dio.
class _Servidor {
  _Servidor() {
    onPush = (body, _) async => json(200, aplicarTodo(body));
    onPull = (since, _) async => json(200, pagina([], cursor: since));
  }

  final List<Map<String, Object?>> pushBodies = [];
  final List<int> pullSince = [];
  late PushHandler onPush;
  late PullHandler onPull;
  int _seq = 100;

  late final FakeAdapter adapter = FakeAdapter(_atender);

  Future<ResponseBody> _atender(RequestOptions o) async {
    if (o.path.endsWith('/sync/push') && o.method == 'POST') {
      final body = Map<String, Object?>.from(o.data as Map);
      pushBodies.add(body);
      return onPush(body, o);
    }
    if (o.path.endsWith('/sync/pull') && o.method == 'GET') {
      final since = int.parse('${o.queryParameters['since']}');
      pullSince.add(since);
      return onPull(since, o);
    }
    throw StateError('Ruta inesperada ${o.method} ${o.path}');
  }

  int nextSeq() => ++_seq;

  /// Responde `applied` a cada cambio con la fila que resultaría.
  Map<String, Object?> aplicarTodo(Map<String, Object?> body) => {
    'results': [
      for (final c in cambios(body))
        {
          'changeId': c['changeId'],
          'status': 'applied',
          'taskGroup': c['op'] == 'delete'
              ? fila(
                  c['id'] as String,
                  version: ((c['baseVersion'] as int?) ?? 0) + 1,
                  seq: nextSeq(),
                  deleted: true,
                )
              : fila(
                  c['id'] as String,
                  name:
                      (c['taskGroup'] as Map<String, Object?>)['name']
                          as String,
                  sortOrder:
                      (c['taskGroup'] as Map<String, Object?>)['sortOrder']
                          as int,
                  isVisibleInWidget:
                      (c['taskGroup']
                              as Map<String, Object?>)['isVisibleInWidget']
                          as bool? ??
                      true,
                  version: ((c['baseVersion'] as int?) ?? 0) + 1,
                  seq: nextSeq(),
                ),
        },
    ],
  };
}

List<Map<String, Object?>> cambios(Map<String, Object?> body) => [
  for (final c in body['changes'] as List) Map<String, Object?>.from(c as Map),
];

Map<String, Object?> fila(
  String id, {
  String name = 'Servidor',
  int version = 1,
  int seq = 1,
  bool deleted = false,
  int sortOrder = 0,
  String colorHex = '#3B82F6',
  String? icon,
  bool isVisibleInWidget = true,
  bool isVisibleToFriends = false,
  String privateScheduleMode = 'BUSY',
  String updatedAt = '2026-11-27T10:00:00.000Z',
}) => {
  'id': id,
  'name': name,
  'colorHex': colorHex,
  'icon': icon,
  'sortOrder': sortOrder,
  'isVisibleInWidget': isVisibleInWidget,
  'isVisibleToFriends': isVisibleToFriends,
  'privateScheduleMode': privateScheduleMode,
  'createdAt': '2026-11-27T09:00:00.000Z',
  'updatedAt': updatedAt,
  'deletedAt': deleted ? '2026-11-27T11:00:00.000Z' : null,
  'version': version,
  'serverSeq': seq,
};

Map<String, Object?> pagina(
  List<Map<String, Object?>> rows, {
  required int cursor,
  bool hasMore = false,
}) => {
  'cursor': cursor,
  'hasMore': hasMore,
  'taskGroups': rows,
  'tasks': <Object?>[],
  'taskExceptions': <Object?>[],
  'taskCompletions': <Object?>[],
};

Map<String, Object?> resultado(
  String changeId,
  String status, {
  Map<String, Object?>? row,
  bool conFila = true,
  String? errorCode,
}) => {
  'changeId': changeId,
  'status': status,
  if (conFila) 'taskGroup': row,
  if (errorCode != null) 'error': {'code': errorCode, 'message': 'msg'},
};

// --- filas de tareas, excepciones y completados (T010) ---------------------

Map<String, Object?> filaTarea(
  String id, {
  String title = 'Tarea',
  int version = 1,
  int seq = 1,
  bool deleted = false,
  String? groupId,
  String? scheduledDate,
  String? startTime,
  int? durationMinutes,
  int? alarmOffsetMinutes,
  String? alarmTime,
  String? recurrenceType,
  List<int>? recurrenceDays,
  String? recurrenceStartDate,
  String? recurrenceEndDate,
  String? notes,
  String updatedAt = '2026-11-27T10:00:00.000Z',
}) => {
  'id': id,
  'groupId': groupId,
  'title': title,
  'notes': notes,
  'scheduledDate': scheduledDate,
  'startTime': startTime,
  'durationMinutes': durationMinutes,
  'alarmOffsetMinutes': alarmOffsetMinutes,
  'alarmTime': alarmTime,
  'recurrenceType': recurrenceType,
  'recurrenceDays': recurrenceDays,
  'recurrenceStartDate': recurrenceStartDate,
  'recurrenceEndDate': recurrenceEndDate,
  'createdAt': '2026-11-27T09:00:00.000Z',
  'updatedAt': updatedAt,
  'deletedAt': deleted ? '2026-11-27T11:00:00.000Z' : null,
  'version': version,
  'serverSeq': seq,
};

Map<String, Object?> filaExcepcion(
  String id, {
  String taskId = 't1',
  String occurrenceDate = '2026-12-10',
  String kind = 'MOVE',
  String? newDate,
  String? newStartTime,
  int? newDurationMinutes,
  int version = 1,
  int seq = 1,
  bool deleted = false,
}) => {
  'id': id,
  'taskId': taskId,
  'occurrenceDate': occurrenceDate,
  'kind': kind,
  'newDate': newDate,
  'newStartTime': newStartTime,
  'newDurationMinutes': newDurationMinutes,
  'createdAt': '2026-11-27T09:00:00.000Z',
  'updatedAt': '2026-11-27T10:00:00.000Z',
  'deletedAt': deleted ? '2026-11-27T11:00:00.000Z' : null,
  'version': version,
  'serverSeq': seq,
};

Map<String, Object?> filaCompletado(
  String id, {
  String taskId = 't1',
  String occurrenceDate = '2026-12-07',
  String completedAt = '2026-12-07T17:10:00.000Z',
  int pointsAwarded = 1,
  String cupDate = '2026-12-07',
  int version = 1,
  int seq = 1,
  bool deleted = false,
  String? comment,
  String? publishedAt,
  String? postId,
  bool hasPhoto = false,
}) => {
  'id': id,
  'taskId': taskId,
  'occurrenceDate': occurrenceDate,
  'completedAt': completedAt,
  'pointsAwarded': pointsAwarded,
  'cupDate': cupDate,
  // Spec 009: la parte social que el pull siempre trae.
  'comment': comment,
  'publishedAt': publishedAt,
  'postId': postId,
  'hasPhoto': hasPhoto,
  'createdAt': '2026-11-27T09:00:00.000Z',
  'updatedAt': '2026-11-27T10:00:00.000Z',
  'deletedAt': deleted ? '2026-11-27T11:00:00.000Z' : null,
  'version': version,
  'serverSeq': seq,
};

Map<String, Object?> paginaDe({
  required int cursor,
  List<Map<String, Object?>> groups = const [],
  List<Map<String, Object?>> tasks = const [],
  List<Map<String, Object?>> exceptions = const [],
  List<Map<String, Object?>> completions = const [],
  bool hasMore = false,
}) => {
  'cursor': cursor,
  'hasMore': hasMore,
  'taskGroups': groups,
  'tasks': tasks,
  'taskExceptions': exceptions,
  'taskCompletions': completions,
};

const _entradaTarea = <String, Object?>{
  'groupId': null,
  'title': 'Local',
  'notes': null,
  'scheduledDate': '2026-12-01',
  'startTime': '09:30',
  'durationMinutes': 30,
  'alarmOffsetMinutes': 10,
  'alarmTime': null,
  'recurrenceType': null,
  'recurrenceDays': null,
  'recurrenceStartDate': null,
  'recurrenceEndDate': null,
};

DioException sinRed(RequestOptions o) =>
    DioException.connectionError(requestOptions: o, reason: 'sin red');

/// Falla al guardar la fila `boom` (simula un error de disco a mitad de página).
class _FallaAlGuardar extends TaskGroupAdapter {
  const _FallaAlGuardar();

  @override
  Future<void> upsertLocal(AppDatabase db, TaskGroupRow row) async {
    if (row.id == 'boom') throw StateError('disco lleno');
    return super.upsertLocal(db, row);
  }
}

/// Arrendamiento que no llega la primera vez (otro motor lo tuvo demasiado).
class _LeaseQueFallaUnaVez implements CrossIsolateLease {
  var _fallado = false;

  @override
  Future<T> run<T>(String name, Future<T> Function() body) {
    if (_fallado) return body();
    _fallado = true;
    return Future.error(LeaseTimeoutException(name));
  }
}

void main() {
  late AppDatabase db;
  late Outbox outbox;
  late GroupsRepository repo;
  late _Servidor servidor;
  late Dio dio;
  late List<String> logs;
  late int reloj;
  late int ids;

  SyncEngine motor({List<SyncEntityAdapter>? adapters}) => SyncEngine(
    db: db,
    outbox: outbox,
    dio: dio,
    adapters: adapters ?? defaultSyncAdapters,
    log: logs.add,
    nowMs: () => reloj,
    lease: CrossIsolateLease.none,
  );

  Future<void> estado({int cursor = 0}) => db
      .into(db.syncState)
      .insert(
        SyncStateCompanion.insert(
          id: const Value(1),
          ownerUserId: const Value('u1'),
          cursor: Value(cursor),
          schemaVersion: 1,
        ),
      );

  Future<SyncStateData> leerEstado() =>
      (db.select(db.syncState)..where((s) => s.id.equals(1))).getSingle();

  Future<void> sembrar(String id, {int? version = 1, String name = 'G'}) => db
      .into(db.taskGroups)
      .insert(
        TaskGroupsCompanion.insert(
          id: id,
          name: name,
          colorHex: '#3B82F6',
          sortOrder: 0,
          version: Value(version),
          serverSeq: Value(version),
        ),
      );

  Future<LocalTaskGroup?> grupo(String id) => (db.select(
    db.taskGroups,
  )..where((g) => g.id.equals(id))).getSingleOrNull();

  Future<List<SyncOutboxData>> cola() => (db.select(
    db.syncOutbox,
  )..orderBy([(o) => OrderingTerm.asc(o.seq)])).get();

  Future<void> editar(String id, String name) =>
      repo.update(id, name: name, colorHex: '#3B82F6', icon: null);

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    reloj = 5000;
    outbox = Outbox(db, nowMs: () => reloj++);
    ids = 0;
    repo = GroupsRepository(
      db,
      outbox,
      onLocalChange: () {},
      newId: () => 'nuevo${ids++}',
    );
    servidor = _Servidor();
    dio = Dio(BaseOptions(baseUrl: 'http://api.test/api/v1'))
      ..httpClientAdapter = servidor.adapter;
    logs = [];
    await estado();
  });
  tearDown(() => db.close());

  group('push', () {
    test(
      'un fallo de red en el push deja la cola intacta y no hace pull',
      () async {
        await sembrar('x');
        await editar('x', 'Casa');
        final antes = (await cola()).single;
        servidor.onPush = (_, o) async => throw sinRed(o);

        await expectLater(motor().sync(), throwsA(isA<DioException>()));

        final despues = (await cola()).single;
        expect(despues.seq, antes.seq);
        expect(despues.changeId, antes.changeId);
        expect(despues.payload, antes.payload);
        expect(despues.attempts, 1, reason: 'se marcó como enviada');
        expect(servidor.pullSince, isEmpty);
        expect((await grupo('x'))!.name, 'Casa');
        expect((await leerEstado()).lastSyncAt, isNull);
      },
    );

    // Guardia del hallazgo 1 del QA del bloque 2 (marca "Sin subir"): tras un
    // ciclo fallido por red, la tarea sigue marcada y cuenta lo mismo que el
    // aviso "N cambios pendientes".
    test(
      'sin red, la tarea con cambios sigue en watchPendingTaskIds',
      () async {
        await outbox.enqueueUpsert(
          entity: SyncEntity.task,
          rowId: 't1',
          localVersion: 2,
          payload: _entradaTarea,
        );
        servidor.onPush = (_, o) async => throw sinRed(o);

        await expectLater(motor().sync(), throwsA(isA<DioException>()));

        expect((await cola()).single.attempts, 1);
        final marcadas = await outbox.watchPendingTaskIds().first;
        expect(marcadas, {'t1'});
        expect(marcadas, hasLength(await outbox.watchPendingCount().first));
      },
    );

    test('envía el cambio con changeId, baseVersion y la fila; el delete sin '
        'fila', () async {
      await sembrar('x', version: 3);
      await sembrar('y', version: 2);
      await editar('x', 'Casa');
      await repo.delete('y');
      final entradas = await cola();

      await motor().sync();

      final c = cambios(servidor.pushBodies.single);
      expect(c, hasLength(2));
      expect(c[0], {
        'changeId': entradas[0].changeId,
        'entity': 'taskGroup',
        'op': 'upsert',
        'id': 'x',
        'baseVersion': 3,
        'taskGroup': {
          'name': 'Casa',
          'colorHex': '#3B82F6',
          'icon': null,
          'sortOrder': 0,
          'isVisibleInWidget': true,
        },
      });
      expect(c[1], {
        'changeId': entradas[1].changeId,
        'entity': 'taskGroup',
        'op': 'delete',
        'id': 'y',
        'baseVersion': 2,
      });
    });

    test('sube en lotes de 100 y marca cada lote como enviado antes de '
        'enviarlo', () async {
      for (var i = 0; i < 150; i++) {
        await repo.create(name: 'G$i', colorHex: '#3B82F6');
      }
      final tamanos = <int>[];
      final marcadas = <bool>[];
      servidor.onPush = (body, _) async {
        final c = cambios(body);
        tamanos.add(c.length);
        final idsCambio = c.map((e) => e['changeId'] as String).toList();
        final enCola = await (db.select(
          db.syncOutbox,
        )..where((o) => o.changeId.isIn(idsCambio))).get();
        marcadas.add(
          enCola.length == c.length && enCola.every((e) => e.attempts == 1),
        );
        return json(200, servidor.aplicarTodo(body));
      };

      await motor().sync();

      expect(tamanos, [100, 50]);
      expect(marcadas, [true, true]);
      expect(await cola(), isEmpty);
    });

    test(
      'applied guarda version, serverSeq y updatedAt del servidor',
      () async {
        final g = await repo.create(name: 'Gimnasio', colorHex: '#22c55e');
        servidor.onPush = (body, _) async => json(200, {
          'results': [
            resultado(
              cambios(body).single['changeId'] as String,
              'applied',
              row: fila(
                g.id,
                name: 'Gimnasio',
                colorHex: '#22C55E',
                version: 1,
                seq: 120,
                updatedAt: '2026-12-01T10:00:00.000Z',
              ),
            ),
          ],
        });

        await motor().sync();

        final local = (await grupo(g.id))!;
        expect(local.version, 1);
        expect(local.serverSeq, 120);
        expect(
          local.updatedAt,
          DateTime.utc(2026, 12, 1, 10).millisecondsSinceEpoch,
        );
        expect(local.colorHex, '#22C55E');
        expect(await cola(), isEmpty);
      },
    );

    test('duplicate se trata como éxito: reenvía el mismo changeId, quita la '
        'entrada y guarda la fila', () async {
      await sembrar('x');
      await editar('x', 'Casa');
      final entrada = (await cola()).single;
      await outbox.markSent([entrada.seq]); // ya se envió en un ciclo anterior
      servidor.onPush = (body, _) async => json(200, {
        'results': [
          resultado(
            entrada.changeId,
            'duplicate',
            row: fila('x', name: 'Casa', version: 2, seq: 50),
          ),
        ],
      });

      await motor().sync();

      expect(
        cambios(servidor.pushBodies.single).single['changeId'],
        entrada.changeId,
      );
      expect(await cola(), isEmpty);
      final local = (await grupo('x'))!;
      expect(local.version, 2);
      expect(local.serverSeq, 50);
    });

    test('gone borra la fila local y la entrada', () async {
      await sembrar('x');
      await editar('x', 'Casa');
      servidor.onPush = (body, _) async => json(200, {
        'results': [
          resultado(
            cambios(body).single['changeId'] as String,
            'gone',
            row: fila('x', version: 4, seq: 60, deleted: true),
          ),
        ],
      });

      await motor().sync();

      expect(await grupo('x'), isNull);
      expect(await cola(), isEmpty);
    });

    test('gone con fila null (purgada) también borra la fila local', () async {
      await sembrar('x');
      await editar('x', 'Casa');
      servidor.onPush = (body, _) async => json(200, {
        'results': [
          resultado(cambios(body).single['changeId'] as String, 'gone'),
        ],
      });

      await motor().sync();

      expect(await grupo('x'), isNull);
      expect(await cola(), isEmpty);
    });

    test('rejected de una creación borra la fila y la entrada y lo registra '
        'sin datos del grupo', () async {
      final g = await repo.create(name: 'Secreto', colorHex: '#3B82F6');
      servidor.onPush = (body, _) async => json(200, {
        'results': [
          resultado(
            cambios(body).single['changeId'] as String,
            'rejected',
            row: null,
            errorCode: 'validation_error',
          ),
        ],
      });

      await motor().sync();

      expect(await grupo(g.id), isNull);
      expect(await cola(), isEmpty);
      expect(logs.where((l) => l.contains('validation_error')), hasLength(1));
      expect(logs.single, contains(g.id));
      expect(logs.join(), isNot(contains('Secreto')));
    });

    test('rejected publica entidad, etiqueta y código en el aviso, no en el '
        'log', () async {
      final g = await repo.create(name: 'Secreto', colorHex: '#3B82F6');
      servidor.onPush = (body, _) async => json(200, {
        'results': [
          resultado(
            cambios(body).single['changeId'] as String,
            'rejected',
            row: null,
            errorCode: 'validation_error',
          ),
        ],
      });
      final avisos = <SyncRejection>[];
      final duenos = <String>[];
      await SyncEngine(
        db: db,
        outbox: outbox,
        dio: dio,
        log: logs.add,
        nowMs: () => reloj,
        onRejected: (owner, r) {
          duenos.add(owner);
          avisos.add(r);
        },
        lease: CrossIsolateLease.none,
      ).sync();

      expect(avisos, hasLength(1));
      expect(avisos.single.entity, SyncEntity.taskGroup);
      expect(avisos.single.label, 'Secreto');
      expect(avisos.single.code, 'validation_error');
      expect(duenos, ['u1'], reason: 'el aviso dice de qué cuenta es');
      expect(logs.join(), isNot(contains('Secreto')));
      expect(g.id, isNotEmpty);
    });

    test('la respuesta de un cambio no pisa la fila si tiene otro cambio '
        'pendiente; el siguiente ciclo sube ese cambio', () async {
      await sembrar('x');
      await editar('x', 'Primero');
      servidor.onPush = (body, _) async {
        // El usuario edita mientras el push está en vuelo.
        await editar('x', 'Segundo');
        return json(200, {
          'results': [
            resultado(
              cambios(body).single['changeId'] as String,
              'applied',
              row: fila('x', name: 'Primero', version: 2, seq: 70),
            ),
          ],
        });
      };
      // El pull del mismo ciclo trae también la versión 'Primero'.
      servidor.onPull = (since, _) async => json(
        200,
        pagina([fila('x', name: 'Primero', version: 2, seq: 70)], cursor: 70),
      );

      await motor().sync();

      final local = (await grupo('x'))!;
      expect(local.name, 'Segundo');
      expect(local.version, 1, reason: 'no se pisa con la del servidor');
      final pendiente = (await cola()).single;
      expect(pendiente.attempts, 0);
      expect(pendiente.baseVersion, 1);
      expect((await leerEstado()).cursor, 70);

      // Segundo ciclo: el servidor aplica con conflicto (baseVersion 1 ≠ 2).
      servidor.onPush = (body, _) async => json(200, {
        'results': [
          resultado(
            cambios(body).single['changeId'] as String,
            'conflict',
            row: fila('x', name: 'Segundo', version: 3, seq: 71),
          ),
        ],
      });
      servidor.onPull = (since, _) async =>
          json(200, pagina([], cursor: since));

      await motor().sync();

      final fin = (await grupo('x'))!;
      expect(fin.name, 'Segundo');
      expect(fin.version, 3);
      expect(await cola(), isEmpty);
    });

    test('varias respuestas de la misma fila en un lote: solo la última '
        'aplica la fila', () async {
      await sembrar('x');
      await editar('x', 'Primero');
      await outbox.markSent([(await cola()).single.seq]);
      await editar('x', 'Segundo'); // entrada nueva: la enviada es inmutable
      expect(await cola(), hasLength(2));
      servidor.onPush = (body, _) async {
        final c = cambios(body);
        return json(200, {
          'results': [
            resultado(
              c[0]['changeId'] as String,
              'duplicate',
              row: fila('x', name: 'Primero', version: 2, seq: 80),
            ),
            resultado(
              c[1]['changeId'] as String,
              'conflict',
              row: fila('x', name: 'Segundo', version: 3, seq: 81),
            ),
          ],
        });
      };

      await motor().sync();

      final local = (await grupo('x'))!;
      expect(local.name, 'Segundo');
      expect(local.version, 3);
      expect(await cola(), isEmpty);
    });
  });

  group('pull', () {
    test(
      'baja desde el cursor guardado, aplica las filas y guarda el cursor',
      () async {
        await db.delete(db.syncState).go();
        await estado(cursor: 7);
        servidor.onPull = (since, _) async => json(
          200,
          pagina([
            fila('a', name: 'Casa', seq: 8),
            fila('b', name: 'Trabajo', seq: 9),
          ], cursor: 9),
        );

        await motor().sync();

        expect(servidor.pullSince, [7]);
        expect((await grupo('a'))!.name, 'Casa');
        expect((await grupo('b'))!.serverSeq, 9);
        final st = await leerEstado();
        expect(st.cursor, 9);
        expect(st.lastSyncAt, 5000);
      },
    );

    test('una fila borrada del pull borra la fila local', () async {
      await sembrar('x');
      servidor.onPull = (since, _) async => json(
        200,
        pagina([fila('x', version: 2, seq: 9, deleted: true)], cursor: 9),
      );

      await motor().sync();

      expect(await grupo('x'), isNull);
    });

    test('el pull no pisa una fila con cambios pendientes', () async {
      await sembrar('x');
      servidor.onPull = (since, _) async {
        // El usuario edita durante el pull.
        await editar('x', 'Local');
        return json(
          200,
          pagina([
            fila('x', name: 'Servidor', version: 2, seq: 10),
            fila('y', name: 'Otro', seq: 11),
          ], cursor: 11),
        );
      };

      await motor().sync();

      final x = (await grupo('x'))!;
      expect(x.name, 'Local');
      expect(x.version, 1);
      expect((await grupo('y'))!.name, 'Otro');
      expect((await leerEstado()).cursor, 11);
    });

    test(
      'un error al guardar la página 2 deja el cursor en la página 1',
      () async {
        servidor.onPull = (since, _) async => since == 0
            ? json(200, pagina([fila('a', seq: 10)], cursor: 10, hasMore: true))
            : json(
                200,
                pagina(
                  [fila('b', seq: 11), fila('boom', seq: 12)],
                  cursor: 12,
                  hasMore: true,
                ),
              );

        await expectLater(
          motor(adapters: const [_FallaAlGuardar()]).sync(),
          throwsA(isA<StateError>()),
        );

        expect(servidor.pullSince, [0, 10]);
        expect((await leerEstado()).cursor, 10);
        expect(await grupo('a'), isNotNull);
        expect(
          await grupo('b'),
          isNull,
          reason: 'la página 2 se deshace entera',
        );
        expect((await leerEstado()).lastSyncAt, isNull);
      },
    );

    test('baja como mucho 50 páginas por ciclo', () async {
      servidor.onPull = (since, _) async =>
          json(200, pagina([], cursor: since + 1, hasMore: true));

      await motor().sync();

      expect(servidor.pullSince, hasLength(50));
      expect((await leerEstado()).cursor, 50);
    });

    test(
      'sin estado de sincronización (sin dueño) no hace nada y falla',
      () async {
        await db.delete(db.syncState).go();
        await sembrar('x');
        await editar('x', 'Casa');

        await expectLater(motor().sync(), throwsA(isA<StateError>()));

        expect(servidor.adapter.requests, isEmpty);
      },
    );

    test(
      'si la base cambia de dueño durante el ciclo, no guarda la página',
      () async {
        servidor.onPull = (since, _) async {
          // Cierre de sesión y entrada de otro usuario con el pull en vuelo.
          final sesion = LocalSession(db);
          await sesion.wipeAll();
          await sesion.ensureOwner('u2');
          return json(200, pagina([fila('a', seq: 10)], cursor: 10));
        };

        await expectLater(motor().sync(), throwsA(isA<StateError>()));

        expect(await grupo('a'), isNull);
        final st = await leerEstado();
        expect(st.ownerUserId, 'u2');
        expect(st.cursor, 0);
      },
    );

    test(
      'si la base cambia de dueño durante el push, no aplica las respuestas',
      () async {
        await sembrar('x');
        await editar('x', 'Casa');
        servidor.onPush = (body, _) async {
          final sesion = LocalSession(db);
          await sesion.wipeAll();
          await sesion.ensureOwner('u2');
          return json(200, servidor.aplicarTodo(body));
        };

        await expectLater(motor().sync(), throwsA(isA<StateError>()));

        expect(await grupo('x'), isNull);
        expect(servidor.pullSince, isEmpty);
      },
    );

    test(
      'barrera de respaldo (sin CancelToken): si cambia el dueño con el push '
      'en vuelo, falla con StateError y la base y la cola del nuevo dueño '
      'quedan intactas',
      () async {
        await sembrar('x');
        await editar('x', 'Casa');
        final enVuelo = Completer<void>();
        final puerta = Completer<void>();
        servidor.onPush = (body, _) async {
          enVuelo.complete();
          await puerta.future;
          return json(200, servidor.aplicarTodo(body));
        };

        final ciclo = motor().sync();
        final fallo = expectLater(
          ciclo,
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains('cambió de dueño'),
            ),
          ),
        );
        await enVuelo.future;
        // Cierre de sesión de u1 y entrada de u2, que ya tiene datos y cola.
        final sesion = LocalSession(db);
        await sesion.wipeAll();
        await sesion.ensureOwner('u2');
        await sembrar('mio', name: 'De u2');
        await editar('mio', 'Editado por u2');
        final colaAntes = [for (final e in await cola()) (e.seq, e.rowId)];
        expect(colaAntes, isNotEmpty);
        puerta.complete();

        await fallo;
        expect((await leerEstado()).ownerUserId, 'u2');
        expect((await grupo('mio'))!.name, 'Editado por u2');
        expect(await grupo('x'), isNull);
        expect([for (final e in await cola()) (e.seq, e.rowId)], colaAntes);
        expect(servidor.pullSince, isEmpty);
      },
    );

    test('cierre y nueva entrada del MISMO usuario con el pull en vuelo: no '
        'guarda la página ni el cursor en la base nueva', () async {
      final puerta = Completer<void>();
      final enVuelo = Completer<void>();
      servidor.onPull = (since, _) async {
        enVuelo.complete();
        await puerta.future;
        return json(200, pagina([fila('a', seq: 10)], cursor: 10));
      };

      final ciclo = motor().sync();
      await enVuelo.future;
      // Cierre de sesión y nueva entrada del mismo usuario (u1).
      final sesion = LocalSession(db);
      await sesion.wipeAll();
      await sesion.ensureOwner('u1');
      puerta.complete();

      await expectLater(ciclo, throwsA(isA<StateError>()));
      expect(await grupo('a'), isNull);
      final st = await leerEstado();
      expect(st.ownerUserId, 'u1');
      expect(st.cursor, 0);
      expect(st.lastSyncAt, isNull);
    });

    test('cierre y nueva entrada del MISMO usuario durante el push: no aplica '
        'las respuestas ni baja nada', () async {
      await sembrar('x');
      await editar('x', 'Casa');
      servidor.onPush = (body, _) async {
        final sesion = LocalSession(db);
        await sesion.wipeAll();
        await sesion.ensureOwner('u1');
        return json(200, servidor.aplicarTodo(body));
      };

      await expectLater(motor().sync(), throwsA(isA<StateError>()));

      expect(await grupo('x'), isNull);
      expect(servidor.pullSince, isEmpty);
    });

    test('un cambio de versión del esquema con el pull en vuelo descarta la '
        'página (la base se ha vaciado)', () async {
      await db.delete(db.syncState).go();
      await LocalSession(db).ensureOwner('u1');
      servidor.onPull = (since, _) async {
        await LocalSession(
          db,
          schemaVersion: kSyncSchemaVersion + 1,
        ).ensureOwner('u1');
        return json(200, pagina([fila('a', seq: 10)], cursor: 10));
      };

      await expectLater(motor().sync(), throwsA(isA<StateError>()));

      expect(await grupo('a'), isNull);
      expect((await leerEstado()).cursor, 0);
    });
  });

  // T017 (spec 008, research R15): la privacidad del grupo solo baja del
  // servidor; nunca viaja en el push del grupo (se cambia con PATCH
  // /groups/{id}/privacy).
  group('privacidad del grupo para los amigos', () {
    test(
      'el pull guarda los dos campos y la respuesta del push también',
      () async {
        servidor.onPull = (since, _) async => json(
          200,
          pagina([
            fila('x', isVisibleToFriends: true, privateScheduleMode: 'HIDDEN'),
          ], cursor: 1),
        );
        await motor().sync();
        final g = (await grupo('x'))!;
        expect((g.isVisibleToFriends, g.privateScheduleMode), (true, 'HIDDEN'));

        await editar('x', 'Casa');
        servidor.onPull = (since, _) async => json(200, pagina([], cursor: 1));
        servidor.onPush = (body, _) async => json(200, {
          'results': [
            resultado(
              cambios(body).single['changeId'] as String,
              'applied',
              row: fila(
                'x',
                name: 'Casa',
                version: 2,
                privateScheduleMode: 'BUSY',
              ),
            ),
          ],
        });
        await motor().sync();
        final despues = (await grupo('x'))!;
        expect(
          (
            despues.name,
            despues.isVisibleToFriends,
            despues.privateScheduleMode,
          ),
          ('Casa', false, 'BUSY'),
        );
      },
    );

    test('guardia: el payload del push del grupo no lleva los campos de '
        'privacidad (claves exactas)', () async {
      servidor.onPull = (since, _) async => json(
        200,
        pagina([
          fila('x', isVisibleToFriends: true, privateScheduleMode: 'HIDDEN'),
        ], cursor: 1),
      );
      await motor().sync();
      await editar('x', 'Casa');
      await motor().sync();
      final enviado =
          cambios(servidor.pushBodies.last).single['taskGroup']!
              as Map<String, Object?>;
      expect(enviado.keys.toSet(), {
        'name',
        'colorHex',
        'icon',
        'sortOrder',
        'isVisibleInWidget',
      });
    });
  });

  // T009 (spec 006, FR-007): el ajuste viaja con el grupo en los dos sentidos.
  group('isVisibleInWidget del grupo', () {
    Map<String, Object?> enviado() =>
        cambios(servidor.pushBodies.last).single['taskGroup']!
            as Map<String, Object?>;

    test(
      'el pull lo guarda y una edición posterior lo vuelve a enviar',
      () async {
        servidor.onPull = (since, _) async =>
            json(200, pagina([fila('x', isVisibleInWidget: false)], cursor: 1));
        await motor().sync();
        expect((await grupo('x'))!.isVisibleInWidget, isFalse);

        await editar('x', 'Casa');
        await motor().sync();

        expect(enviado()['isVisibleInWidget'], isFalse);
      },
    );

    test('la fila de la respuesta del push también lo guarda', () async {
      await sembrar('x');
      await editar('x', 'Casa');
      servidor.onPush = (body, _) async => json(200, {
        'results': [
          resultado(
            cambios(body).single['changeId'] as String,
            'applied',
            row: fila('x', isVisibleInWidget: false, version: 2),
          ),
        ],
      });

      await motor().sync();

      expect((await grupo('x'))!.isVisibleInWidget, isFalse);
    });

    test('un cambio encolado antes de la spec 006 (sin el campo) se envía tal '
        'cual', () async {
      const antiguo = <String, Object?>{
        'name': 'Casa',
        'colorHex': '#3B82F6',
        'icon': null,
        'sortOrder': 0,
      };
      await outbox.enqueueUpsert(
        entity: SyncEntity.taskGroup,
        rowId: 'x',
        localVersion: 1,
        payload: antiguo,
      );

      await motor().sync();

      expect(enviado(), antiguo);
    });

    test('desmarcarlo en un dispositivo llega al otro por el pull', () async {
      // Servidor con estado: guarda lo que sube un dispositivo y lo sirve al otro.
      final filas = <String, Map<String, Object?>>{};
      var seq = 0;
      servidor.onPush = (body, _) async => json(200, {
        'results': [
          for (final c in cambios(body))
            resultado(
              c['changeId'] as String,
              'applied',
              row: filas[c['id'] as String] = fila(
                c['id'] as String,
                name: (c['taskGroup']! as Map)['name'] as String,
                isVisibleInWidget:
                    (c['taskGroup']! as Map)['isVisibleInWidget'] as bool,
                version: ((c['baseVersion'] as int?) ?? 0) + 1,
                seq: ++seq,
              ),
            ),
        ],
      });
      servidor.onPull = (since, _) async => json(
        200,
        pagina([
          for (final f in filas.values)
            if ((f['serverSeq']! as int) > since) f,
        ], cursor: seq),
      );

      final otra = AppDatabase(NativeDatabase.memory());
      addTearDown(otra.close);
      await otra
          .into(otra.syncState)
          .insert(
            SyncStateCompanion.insert(
              id: const Value(1),
              ownerUserId: const Value('u1'),
              schemaVersion: 1,
            ),
          );
      final motorOtro = SyncEngine(
        db: otra,
        outbox: Outbox(otra),
        dio: dio,
        adapters: defaultSyncAdapters,
        log: logs.add,
        nowMs: () => reloj,
        lease: CrossIsolateLease.none,
      );
      final creado = await repo.create(name: 'Casa', colorHex: '#3B82F6');
      await motor().sync();
      await motorOtro.sync();
      expect(
        (await otra.select(otra.taskGroups).getSingle()).isVisibleInWidget,
        isTrue,
      );

      await repo.update(
        creado.id,
        name: 'Casa',
        colorHex: '#3B82F6',
        icon: null,
        isVisibleInWidget: false,
      );
      await motor().sync();
      await motorOtro.sync();

      expect(
        (await otra.select(otra.taskGroups).getSingle()).isVisibleInWidget,
        isFalse,
      );
    });
  });

  group('410 resync_required', () {
    test('borra las filas sin cambios pendientes, baja desde 0 y conserva y '
        'sube las pendientes', () async {
      await db.delete(db.syncState).go();
      await estado(cursor: 7);
      await sembrar('a');
      final emisiones = <List<String>>[];
      final sub = repo.watchAll().listen(
        (l) => emisiones.add(l.map((g) => g.id).toList()),
      );
      late LocalTaskGroup creado;
      servidor.onPull = (since, _) async {
        if (since == 7) {
          // Grupo creado sin subir todavía cuando llega el 410.
          creado = await repo.create(name: 'Pendiente', colorHex: '#3B82F6');
          return json(410, errorJson('resync_required'));
        }
        return json(
          200,
          pagina([fila('a2', name: 'Del servidor', seq: 30)], cursor: 30),
        );
      };

      await motor().sync();
      await pumpEventQueue();

      expect(servidor.pullSince, [7, 0]);
      expect(await grupo('a'), isNull);
      expect((await grupo('a2'))!.name, 'Del servidor');
      expect((await grupo(creado.id))!.name, 'Pendiente');
      expect((await cola()).single.rowId, creado.id);
      expect((await leerEstado()).cursor, 30);
      expect(emisiones.last.toSet(), {
        'a2',
        creado.id,
      }, reason: 'las listas abiertas se refrescan');
      await sub.cancel();

      // El siguiente ciclo sube lo pendiente.
      servidor.onPull = (since, _) async =>
          json(200, pagina([], cursor: since));
      await motor().sync();
      expect(cambios(servidor.pushBodies.last).single['id'], creado.id);
      expect(await cola(), isEmpty);
    });
  });

  group('ciclo único', () {
    test(
      'dos peticiones de ciclo a la vez hacen un ciclo y otro después',
      () async {
        final puerta = Completer<void>();
        var enVuelo = 0;
        var maxEnVuelo = 0;
        servidor.onPull = (since, _) async {
          enVuelo++;
          if (enVuelo > maxEnVuelo) maxEnVuelo = enVuelo;
          if (servidor.pullSince.length == 1) await puerta.future;
          enVuelo--;
          return json(200, pagina([], cursor: since));
        };
        final m = motor();

        final f1 = m.sync();
        final f2 = m.sync();
        final f3 = m.sync();
        await pumpEventQueue();
        expect(servidor.pullSince, hasLength(1));
        puerta.complete();

        await f2;
        expect(servidor.pullSince, hasLength(2));
        await Future.wait([f1, f3]);
        expect(servidor.pullSince, hasLength(2), reason: 'f2 y f3 se agrupan');
        expect(maxEnVuelo, 1);

        await m.sync();
        expect(servidor.pullSince, hasLength(3));
      },
    );

    test('un ciclo que falla no impide el siguiente', () async {
      var primera = true;
      servidor.onPull = (since, o) async {
        if (primera) {
          primera = false;
          throw sinRed(o);
        }
        return json(200, pagina([], cursor: since));
      };
      final m = motor();

      await expectLater(m.sync(), throwsA(isA<DioException>()));
      await m.sync();

      expect(servidor.pullSince, hasLength(2));
    });

    test('requestSync no lanza aunque el ciclo falle y lo registra', () async {
      servidor.onPull = (since, o) async => throw sinRed(o);

      motor().requestSync();
      await pumpEventQueue();

      expect(servidor.pullSince, hasLength(1));
      expect(logs, isNotEmpty);
    });

    // Spec 006, research R4: la app y un motor de `workmanager` tienen cada uno
    // su `SyncEngine` sobre la misma base.
    test(
      'dos motores sobre la misma base no hacen push ni pull a la vez',
      () async {
        await sembrar('x');
        await editar('x', 'Casa');
        final puerta = Completer<void>();
        var enVuelo = 0;
        var maxEnVuelo = 0;
        Future<T> contar<T>(Future<T> Function() f) async {
          enVuelo++;
          if (enVuelo > maxEnVuelo) maxEnVuelo = enVuelo;
          try {
            return await f();
          } finally {
            enVuelo--;
          }
        }

        servidor.onPush = (body, _) =>
            contar(() async => json(200, servidor.aplicarTodo(body)));
        servidor.onPull = (since, _) => contar(() async {
          if (servidor.pullSince.length == 1) await puerta.future;
          return json(200, pagina([], cursor: since));
        });
        final lease = SqliteCrossIsolateLease(
          db,
          pollInterval: const Duration(milliseconds: 5),
        );
        SyncEngine conArrendamiento() => SyncEngine(
          db: db,
          outbox: outbox,
          dio: dio,
          log: logs.add,
          nowMs: () => reloj,
          lease: lease,
        );

        final app = conArrendamiento().sync();
        await Future<void>.delayed(const Duration(milliseconds: 30));
        final fondo = conArrendamiento().sync();
        await Future<void>.delayed(const Duration(milliseconds: 60));
        expect(servidor.pullSince, hasLength(1), reason: 'el segundo espera');
        puerta.complete();
        await Future.wait([app, fondo]);

        expect(servidor.pushBodies, hasLength(1));
        expect(servidor.pullSince, hasLength(2));
        expect(maxEnVuelo, 1);
      },
    );

    test('si el arrendamiento no llega, el ciclo falla sin tocar la cola y el '
        'siguiente lo sube', () async {
      await sembrar('x');
      await editar('x', 'Casa');
      final m = SyncEngine(
        db: db,
        outbox: outbox,
        dio: dio,
        log: logs.add,
        nowMs: () => reloj,
        lease: _LeaseQueFallaUnaVez(),
      );
      final eventos = <SyncCycleEventKind>[];
      m.events.listen((e) => eventos.add(e.kind));

      await expectLater(m.sync(), throwsA(isA<LeaseTimeoutException>()));
      expect(servidor.pushBodies, isEmpty);
      expect(servidor.pullSince, isEmpty);
      expect((await cola()).single.attempts, 0, reason: 'no se marcó enviada');

      await m.sync();
      expect(servidor.pushBodies, hasLength(1));
      expect(await cola(), isEmpty);
      expect(eventos, [
        SyncCycleEventKind.started,
        SyncCycleEventKind.failed,
        SyncCycleEventKind.started,
        SyncCycleEventKind.succeeded,
      ]);
    });
  });

  group('tareas, excepciones y completados (T010)', () {
    Future<void> sembrarTarea(String id, {int? version = 1, String t = 'T'}) =>
        db
            .into(db.tasks)
            .insert(
              TasksCompanion.insert(
                id: id,
                title: t,
                version: Value(version),
                serverSeq: Value(version),
              ),
            );

    Future<void> sembrarExcepcion(String id, {int? version = 1}) => db
        .into(db.taskExceptions)
        .insert(
          TaskExceptionsCompanion.insert(
            id: id,
            taskId: 't1',
            occurrenceDate: '2026-12-10',
            kind: 'SKIP',
            version: Value(version),
            serverSeq: Value(version),
          ),
        );

    Future<void> sembrarCompletado(String id, {int? version = 1}) => db
        .into(db.taskCompletions)
        .insert(
          TaskCompletionsCompanion.insert(
            id: id,
            taskId: 't1',
            occurrenceDate: '2026-12-07',
            completedAt: 1000,
            version: Value(version),
            serverSeq: Value(version),
          ),
        );

    Future<LocalTask?> tarea(String id) =>
        (db.select(db.tasks)..where((t) => t.id.equals(id))).getSingleOrNull();

    Future<LocalTaskException?> excepcion(String id) => (db.select(
      db.taskExceptions,
    )..where((t) => t.id.equals(id))).getSingleOrNull();

    Future<LocalTaskCompletion?> completado(String id) => (db.select(
      db.taskCompletions,
    )..where((t) => t.id.equals(id))).getSingleOrNull();

    test('una HH:MM mal formada descarta esa fila con aviso y aplica el resto '
        'sin abortar el ciclo', () async {
      servidor.onPull = (since, _) async => json(
        200,
        paginaDe(
          cursor: 40,
          groups: [fila('g1', name: 'Casa', seq: 31)],
          tasks: [
            filaTarea('mala', title: 'Secreto', startTime: '9:5', seq: 32),
            filaTarea('buena', title: 'Buena', startTime: '09:30', seq: 33),
            filaTarea('mala2', title: 'Otra', alarmTime: '25:00', seq: 34),
          ],
          exceptions: [
            filaExcepcion('em', newStartTime: 'tarde', seq: 35),
            filaExcepcion('eb', newStartTime: '20:00', seq: 36),
          ],
        ),
      );

      await motor().sync();

      expect(await tarea('mala'), isNull);
      expect(await tarea('mala2'), isNull);
      expect((await tarea('buena'))!.startTime, 570);
      expect(await excepcion('em'), isNull);
      expect((await excepcion('eb'))!.newStartTime, 1200);
      expect((await grupo('g1'))!.name, 'Casa');
      // El ciclo termina y el cursor avanza: la fila mala no se reintenta.
      expect((await leerEstado()).cursor, 40);
      final avisos = logs.where((l) => l.contains('descartada')).toList();
      expect(avisos, hasLength(3));
      // El aviso no lleva datos de la fila.
      expect(avisos.join(), isNot(contains('Secreto')));
      expect(avisos.join(), isNot(contains('tarde')));
    });

    test('una página con filas de las cuatro entidades las guarda con los '
        'tipos locales', () async {
      servidor.onPull = (since, _) async => json(
        200,
        paginaDe(
          cursor: 40,
          groups: [fila('g1', name: 'Casa', seq: 31)],
          tasks: [
            filaTarea(
              't1',
              title: 'Gimnasio',
              groupId: 'g1',
              notes: 'Llevar toalla',
              startTime: '09:30',
              durationMinutes: 45,
              alarmOffsetMinutes: 10,
              recurrenceType: 'WEEKLY',
              recurrenceDays: [1, 4],
              recurrenceStartDate: '2026-12-01',
              recurrenceEndDate: '2027-01-31',
              version: 3,
              seq: 32,
              updatedAt: '2026-12-01T10:00:00.000Z',
            ),
            filaTarea(
              't2',
              title: 'Llamar',
              scheduledDate: '2026-12-05',
              alarmTime: '08:00',
              seq: 33,
            ),
            filaTarea('t3', title: 'Sin fecha', seq: 34),
          ],
          exceptions: [
            filaExcepcion(
              'e1',
              newDate: '2026-12-11',
              newStartTime: '20:00',
              newDurationMinutes: 15,
              seq: 35,
            ),
            filaExcepcion(
              'e2',
              kind: 'SKIP',
              occurrenceDate: '2026-12-14',
              seq: 36,
            ),
          ],
          completions: [filaCompletado('c1', version: 2, seq: 37)],
        ),
      );

      await motor().sync();

      expect((await grupo('g1'))!.name, 'Casa');

      final t1 = (await tarea('t1'))!;
      expect(t1.title, 'Gimnasio');
      expect(t1.groupId, 'g1');
      expect(t1.notes, 'Llevar toalla');
      expect(t1.scheduledDate, isNull);
      expect(t1.startTime, 570);
      expect(t1.durationMinutes, 45);
      expect(t1.alarmOffsetMinutes, 10);
      expect(t1.alarmTime, isNull);
      expect(t1.recurrenceType, 'WEEKLY');
      expect(t1.recurrenceDays, '[1,4]');
      expect(t1.recurrenceStartDate, '2026-12-01');
      expect(t1.recurrenceEndDate, '2027-01-31');
      expect(t1.version, 3);
      expect(t1.serverSeq, 32);
      expect(
        t1.updatedAt,
        DateTime.utc(2026, 12, 1, 10).millisecondsSinceEpoch,
      );

      final t2 = (await tarea('t2'))!;
      expect(t2.scheduledDate, '2026-12-05');
      expect(t2.startTime, isNull);
      expect(t2.alarmTime, 480);
      expect(t2.recurrenceType, isNull);
      expect(t2.recurrenceDays, isNull);

      final t3 = (await tarea('t3'))!;
      expect(t3.scheduledDate, isNull);
      expect(t3.recurrenceType, isNull);

      final e1 = (await excepcion('e1'))!;
      expect(e1.taskId, 't1');
      expect(e1.occurrenceDate, '2026-12-10');
      expect(e1.kind, 'MOVE');
      expect(e1.newDate, '2026-12-11');
      expect(e1.newStartTime, 1200);
      expect(e1.newDurationMinutes, 15);
      expect(e1.serverSeq, 35);

      final e2 = (await excepcion('e2'))!;
      expect(e2.kind, 'SKIP');
      expect(e2.newStartTime, isNull);

      final c1 = (await completado('c1'))!;
      expect(c1.taskId, 't1');
      expect(c1.occurrenceDate, '2026-12-07');
      expect(
        c1.completedAt,
        DateTime.utc(2026, 12, 7, 17, 10).millisecondsSinceEpoch,
      );
      expect(c1.version, 2);

      expect((await leerEstado()).cursor, 40);
    });

    test('el pull no pisa una tarea con cambios pendientes', () async {
      await sembrarTarea('t1', t: 'Local');
      servidor.onPull = (since, _) async {
        // El usuario edita la tarea mientras baja el pull.
        await outbox.enqueueUpsert(
          entity: SyncEntity.task,
          rowId: 't1',
          localVersion: 1,
          payload: _entradaTarea,
        );
        return json(
          200,
          paginaDe(
            cursor: 50,
            tasks: [
              filaTarea('t1', title: 'Servidor', version: 2, seq: 49),
              filaTarea('t2', title: 'Otra', seq: 50),
            ],
          ),
        );
      };

      await motor().sync();

      final t1 = (await tarea('t1'))!;
      expect(t1.title, 'Local');
      expect(t1.version, 1);
      expect((await tarea('t2'))!.title, 'Otra');
      expect((await leerEstado()).cursor, 50);
    });

    test('una tarea, una excepción y un completado borrados en el pull borran '
        'sus filas locales', () async {
      await sembrarTarea('t1');
      await sembrarExcepcion('e1');
      await sembrarCompletado('c1');
      servidor.onPull = (since, _) async => json(
        200,
        paginaDe(
          cursor: 60,
          tasks: [filaTarea('t1', version: 2, seq: 58, deleted: true)],
          exceptions: [filaExcepcion('e1', version: 2, seq: 59, deleted: true)],
          completions: [
            filaCompletado('c1', version: 2, seq: 60, deleted: true),
          ],
        ),
      );

      await motor().sync();

      expect(await tarea('t1'), isNull);
      expect(await excepcion('e1'), isNull);
      expect(await completado('c1'), isNull);
    });

    test('410 borra las filas sin pendientes de las cuatro tablas y conserva '
        'las pendientes de todas', () async {
      await db.delete(db.syncState).go();
      await estado(cursor: 7);
      await sembrar('g-viejo');
      await sembrarTarea('t-viejo');
      await sembrarExcepcion('e-viejo');
      await sembrarCompletado('c-viejo');
      await sembrar('g-pend');
      await sembrarTarea('t-pend');
      await sembrarExcepcion('e-pend');
      await sembrarCompletado('c-pend');

      servidor.onPull = (since, _) async {
        if (since == 7) {
          // Cambios locales sin subir cuando llega el 410.
          await editar('g-pend', 'Pendiente');
          await outbox.enqueueUpsert(
            entity: SyncEntity.task,
            rowId: 't-pend',
            localVersion: 1,
            payload: _entradaTarea,
          );
          await outbox.enqueueDelete(
            entity: SyncEntity.taskException,
            rowId: 'e-pend',
            localVersion: 1,
          );
          await outbox.enqueueDelete(
            entity: SyncEntity.taskCompletion,
            rowId: 'c-pend',
            localVersion: 1,
          );
          return json(410, errorJson('resync_required'));
        }
        return json(
          200,
          paginaDe(cursor: 30, tasks: [filaTarea('t-nuevo', seq: 30)]),
        );
      };

      await motor().sync();

      expect(servidor.pullSince, [7, 0]);
      expect(await grupo('g-viejo'), isNull);
      expect(await tarea('t-viejo'), isNull);
      expect(await excepcion('e-viejo'), isNull);
      expect(await completado('c-viejo'), isNull);
      expect(await grupo('g-pend'), isNotNull);
      expect(await tarea('t-pend'), isNotNull);
      expect(await excepcion('e-pend'), isNotNull);
      expect(await completado('c-pend'), isNotNull);
      expect(await tarea('t-nuevo'), isNotNull);
      expect((await cola()).map((e) => e.rowId).toSet(), {
        'g-pend',
        't-pend',
        'e-pend',
        'c-pend',
      });
      expect((await leerEstado()).cursor, 30);
    });

    test('envía cada entidad con su campo en el upsert y sin él en el delete; '
        'applied guarda la fila', () async {
      const entradaExcepcion = <String, Object?>{
        'taskId': 't1',
        'occurrenceDate': '2026-12-10',
        'kind': 'MOVE',
        'newDate': null,
        'newStartTime': '20:00',
        'newDurationMinutes': null,
      };
      const entradaCompletado = <String, Object?>{
        'taskId': 't1',
        'occurrenceDate': '2026-12-07',
        'completedAt': '2026-12-07T17:10:00.000Z',
      };
      await sembrarExcepcion('e-borrar', version: 4);
      await outbox.enqueueUpsert(
        entity: SyncEntity.task,
        rowId: 't1',
        localVersion: null,
        payload: _entradaTarea,
      );
      await outbox.enqueueUpsert(
        entity: SyncEntity.taskException,
        rowId: 'e1',
        localVersion: null,
        payload: entradaExcepcion,
      );
      await outbox.enqueueUpsert(
        entity: SyncEntity.taskCompletion,
        rowId: 'c1',
        localVersion: null,
        payload: entradaCompletado,
      );
      await outbox.enqueueDelete(
        entity: SyncEntity.taskException,
        rowId: 'e-borrar',
        localVersion: 4,
      );
      final entradas = await cola();
      servidor.onPush = (body, _) async {
        final c = cambios(body);
        return json(200, {
          'results': [
            {
              'changeId': c[0]['changeId'],
              'status': 'applied',
              'task': filaTarea(
                't1',
                title: 'Local',
                scheduledDate: '2026-12-01',
                startTime: '09:30',
                durationMinutes: 30,
                alarmOffsetMinutes: 10,
                seq: 70,
              ),
            },
            {
              'changeId': c[1]['changeId'],
              'status': 'applied',
              'taskException': filaExcepcion(
                'e1',
                newStartTime: '20:00',
                seq: 71,
              ),
            },
            {
              'changeId': c[2]['changeId'],
              'status': 'applied',
              'taskCompletion': filaCompletado('c1', seq: 72),
            },
            {
              'changeId': c[3]['changeId'],
              'status': 'applied',
              'taskException': filaExcepcion(
                'e-borrar',
                version: 5,
                seq: 73,
                deleted: true,
              ),
            },
          ],
        });
      };

      await motor().sync();

      final c = cambios(servidor.pushBodies.single);
      expect(c[0], {
        'changeId': entradas[0].changeId,
        'entity': 'task',
        'op': 'upsert',
        'id': 't1',
        'baseVersion': null,
        'task': _entradaTarea,
      });
      expect(c[1], {
        'changeId': entradas[1].changeId,
        'entity': 'taskException',
        'op': 'upsert',
        'id': 'e1',
        'baseVersion': null,
        'taskException': entradaExcepcion,
      });
      expect(c[2], {
        'changeId': entradas[2].changeId,
        'entity': 'taskCompletion',
        'op': 'upsert',
        'id': 'c1',
        'baseVersion': null,
        'taskCompletion': entradaCompletado,
      });
      expect(c[3], {
        'changeId': entradas[3].changeId,
        'entity': 'taskException',
        'op': 'delete',
        'id': 'e-borrar',
        'baseVersion': 4,
      });

      expect(await cola(), isEmpty);
      final t1 = (await tarea('t1'))!;
      expect(t1.startTime, 570);
      expect(t1.serverSeq, 70);
      expect((await excepcion('e1'))!.newStartTime, 1200);
      expect((await completado('c1'))!.serverSeq, 72);
      expect(await excepcion('e-borrar'), isNull);
    });

    test('rejected de un completado borra la fila local y la entrada y lo '
        'registra sin datos de la fila', () async {
      await db
          .into(db.taskCompletions)
          .insert(
            TaskCompletionsCompanion.insert(
              id: 'c1',
              taskId: 't-secreta',
              occurrenceDate: '2026-12-07',
              completedAt: 1000,
            ),
          );
      await outbox.enqueueUpsert(
        entity: SyncEntity.taskCompletion,
        rowId: 'c1',
        localVersion: null,
        payload: const {
          'taskId': 't-secreta',
          'occurrenceDate': '2026-12-07',
          'completedAt': '2026-12-07T17:10:00.000Z',
        },
      );
      servidor.onPush = (body, _) async => json(200, {
        'results': [
          {
            'changeId': cambios(body).single['changeId'],
            'status': 'rejected',
            'taskCompletion': null,
            'error': {'code': 'task_gone', 'message': 'msg'},
          },
        ],
      });

      await motor().sync();

      expect(await completado('c1'), isNull);
      expect(await cola(), isEmpty);
      expect(logs.where((l) => l.contains('task_gone')), hasLength(1));
      expect(logs.single, contains('taskCompletion'));
      expect(logs.single, contains('c1'));
      expect(logs.join(), isNot(contains('t-secreta')));
      expect(logs.join(), isNot(contains('2026-12-07')));
    });
  });

  group('copa y día de copas del completado (spec 007, T006)', () {
    Future<LocalTaskCompletion?> completado(String id) => (db.select(
      db.taskCompletions,
    )..where((t) => t.id.equals(id))).getSingleOrNull();

    /// Completado local recién hecho: copa provisional (null) y día
    /// provisional, con su alta en la cola.
    Future<void> completadoProvisional(String id) async {
      await db
          .into(db.taskCompletions)
          .insert(
            TaskCompletionsCompanion.insert(
              id: id,
              taskId: 't1',
              occurrenceDate: '2026-12-07',
              completedAt: DateTime.utc(
                2026,
                12,
                7,
                17,
                10,
              ).millisecondsSinceEpoch,
              cupDate: const Value('2026-12-07'),
            ),
          );
      await outbox.enqueueUpsert(
        entity: SyncEntity.taskCompletion,
        rowId: id,
        localVersion: null,
        payload: const {
          'taskId': 't1',
          'occurrenceDate': '2026-12-07',
          'completedAt': '2026-12-07T17:10:00.000Z',
        },
      );
    }

    test('el pull guarda la copa y el día de copas del servidor', () async {
      servidor.onPull = (since, _) async => json(
        200,
        paginaDe(
          cursor: 50,
          completions: [
            filaCompletado('c1', cupDate: '2026-12-07', seq: 41),
            filaCompletado(
              'c2',
              pointsAwarded: 0,
              cupDate: '2026-12-08',
              completedAt: '2026-12-07T23:30:00.000Z',
              seq: 42,
            ),
          ],
        ),
      );

      await motor().sync();

      final c1 = (await completado('c1'))!;
      expect((c1.pointsAwarded, c1.cupDate), (1, '2026-12-07'));
      final c2 = (await completado('c2'))!;
      expect((c2.pointsAwarded, c2.cupDate), (0, '2026-12-08'));
    });

    test('el resultado del push convierte un completado provisional en '
        'confirmado', () async {
      await completadoProvisional('c1');
      final antes = (await completado('c1'))!;
      expect((antes.pointsAwarded, antes.cupDate), (null, '2026-12-07'));

      servidor.onPush = (body, _) async => json(200, {
        'results': [
          {
            'changeId': cambios(body).single['changeId'],
            'status': 'applied',
            'taskCompletion': filaCompletado(
              'c1',
              cupDate: '2026-12-08',
              seq: 90,
            ),
          },
        ],
      });

      await motor().sync();

      final c1 = (await completado('c1'))!;
      expect((c1.pointsAwarded, c1.cupDate), (1, '2026-12-08'));
      expect((c1.version, c1.serverSeq), (1, 90));
      expect(await cola(), isEmpty);
    });

    // Hallazgo 1 del QA del bloque 1 de la 007: el `PushResult` de un
    // completado lleva la copa del momento en que se aplicó; si el mismo lote
    // la retira después, la fila final llega por el `pull` con más versión.
    test('una copa del resultado del push que el mismo lote retira la corrige '
        'el pull siguiente: el push no avanza el cursor', () async {
      await db
          .update(db.syncState)
          .write(const SyncStateCompanion(cursor: Value(80)));
      await completadoProvisional('c1');

      servidor.onPush = (body, _) async => json(200, {
        'results': [
          {
            'changeId': cambios(body).single['changeId'],
            'status': 'applied',
            'taskCompletion': filaCompletado('c1', version: 2, seq: 90),
          },
        ],
      });
      servidor.onPull = (since, _) async => json(
        200,
        paginaDe(
          cursor: 91,
          completions: [
            filaCompletado('c1', pointsAwarded: 0, version: 3, seq: 91),
          ],
        ),
      );

      await motor().sync();

      expect(
        servidor.pullSince.first,
        80,
        reason: 'el push no movió el cursor',
      );
      final c1 = (await completado('c1'))!;
      expect((c1.pointsAwarded, c1.version, c1.serverSeq), (0, 3, 91));
      expect((await leerEstado()).cursor, 91);
    });
  });

  group('parte social del completado (spec 009, T013)', () {
    Future<LocalTaskCompletion> completado(String id) => (db.select(
      db.taskCompletions,
    )..where((t) => t.id.equals(id))).getSingle();

    (String?, int?, String?, bool, bool) social(LocalTaskCompletion c) =>
        (c.comment, c.publishedAt, c.postId, c.hasPhoto, c.publishPending);

    test('el pull guarda los cuatro campos del servidor y apaga la intención '
        'de publicar', () async {
      await db
          .into(db.taskCompletions)
          .insert(
            TaskCompletionsCompanion.insert(
              id: 'c1',
              taskId: 't1',
              occurrenceDate: '2026-12-07',
              completedAt: 1,
              comment: const Value('local'),
              publishPending: const Value(true),
              version: const Value(1),
            ),
          );
      servidor.onPull = (since, _) async => json(
        200,
        paginaDe(
          cursor: 50,
          completions: [
            filaCompletado(
              'c1',
              version: 2,
              seq: 41,
              comment: 'Por fin',
              publishedAt: '2026-12-07T17:10:01.000Z',
              postId: '0193a0a0-0000-4000-8000-000000000001',
              hasPhoto: true,
            ),
            filaCompletado('c2', seq: 42),
          ],
        ),
      );

      await motor().sync();

      expect(social(await completado('c1')), (
        'Por fin',
        DateTime.utc(2026, 12, 7, 17, 10, 1).millisecondsSinceEpoch,
        '0193a0a0-0000-4000-8000-000000000001',
        true,
        false,
      ));
      expect(social(await completado('c2')), (null, null, null, false, false));
    });

    test('el resultado del push apaga la intención de publicar aunque el '
        'servidor no publique', () async {
      await db
          .into(db.taskCompletions)
          .insert(
            TaskCompletionsCompanion.insert(
              id: 'c1',
              taskId: 't1',
              occurrenceDate: '2026-12-07',
              completedAt: 1,
              comment: const Value('Hecho'),
              publishPending: const Value(true),
            ),
          );
      await outbox.enqueueUpsert(
        entity: SyncEntity.taskCompletion,
        rowId: 'c1',
        localVersion: null,
        payload: const {
          'taskId': 't1',
          'occurrenceDate': '2026-12-07',
          'completedAt': '2026-12-07T17:10:00.000Z',
          'comment': 'Hecho',
          'publish': true,
        },
      );
      servidor.onPush = (body, _) async => json(200, {
        'results': [
          {
            'changeId': cambios(body).single['changeId'],
            'status': 'applied',
            'taskCompletion': filaCompletado('c1', seq: 90, comment: 'Hecho'),
          },
        ],
      });

      await motor().sync();

      expect(social(await completado('c1')), (
        'Hecho',
        null,
        null,
        false,
        false,
      ));
    });
  });

  // Spec 009, T030 (QA del bloque 4, hallazgo 1): desmarcar un completado
  // publicado y volver a completarlo sin red deja `[delete, upsert]` en la
  // cola. El resultado del `delete` no toca la fila local (sigue la entrada del
  // `upsert`); el del `upsert` la deja viva con el `postId` nuevo.
  group('[delete, upsert] del mismo completado (T030)', () {
    const nuevo = '0193a0a0-0000-4000-8000-0000000000b2';

    Future<void> preparar({int otras = 0}) async {
      for (var i = 0; i < otras; i++) {
        await outbox.enqueueUpsert(
          entity: SyncEntity.taskGroup,
          rowId: 'g$i',
          localVersion: null,
          payload: {
            'name': 'G$i',
            'colorHex': '#3B82F6',
            'icon': null,
            'sortOrder': i,
          },
        );
      }
      await db
          .into(db.taskCompletions)
          .insert(
            TaskCompletionsCompanion.insert(
              id: 'c1',
              taskId: 't1',
              occurrenceDate: '2026-12-07',
              completedAt: 1,
              comment: const Value('Otro'),
              publishPending: const Value(true),
            ),
          );
      await outbox.enqueueDelete(
        entity: SyncEntity.taskCompletion,
        rowId: 'c1',
        localVersion: 4,
      );
      await outbox.enqueueUpsert(
        entity: SyncEntity.taskCompletion,
        rowId: 'c1',
        localVersion: null,
        payload: const {
          'taskId': 't1',
          'occurrenceDate': '2026-12-07',
          'completedAt': '2026-12-07T18:00:00.000Z',
          'comment': 'Otro',
          'publish': true,
        },
      );
    }

    Map<String, Object?> resultadoDe(Map<String, Object?> c) {
      final changeId = c['changeId'];
      if (c['entity'] == 'taskGroup') {
        return {
          'changeId': changeId,
          'status': 'applied',
          'taskGroup': fila(c['id'] as String, seq: 10),
        };
      }
      if (c['op'] == 'delete') {
        return {
          'changeId': changeId,
          'status': 'applied',
          'taskCompletion': filaCompletado(
            'c1',
            version: 5,
            seq: 200,
            deleted: true,
          ),
        };
      }
      return {
        'changeId': changeId,
        'status': 'conflict',
        'taskCompletion': filaCompletado(
          'c1',
          version: 6,
          seq: 201,
          completedAt: '2026-12-07T18:00:00.000Z',
          comment: 'Otro',
          publishedAt: '2026-12-07T18:00:01.000Z',
          postId: nuevo,
        ),
      };
    }

    for (final (nombre, otras) in [
      ('en un lote', 0),
      ('partida entre dos lotes', SyncEngine.pushBatchSize - 1),
    ]) {
      test(nombre, () async {
        await preparar(otras: otras);
        final lotes = <List<String>>[];
        servidor.onPush = (body, _) async {
          final c = cambios(body);
          lotes.add([
            for (final x in c)
              if (x['entity'] == 'taskCompletion') '${x['op']}',
          ]);
          return json(200, {
            'results': [for (final x in c) resultadoDe(x)],
          });
        };

        await motor().sync();

        expect(lotes.where((l) => l.isNotEmpty).expand((l) => l), [
          'delete',
          'upsert',
        ]);
        if (otras > 0) expect(lotes, hasLength(2));
        final c = await (db.select(
          db.taskCompletions,
        )..where((t) => t.id.equals('c1'))).getSingle();
        expect(
          (c.version, c.postId, c.publishPending, c.comment),
          (6, nuevo, false, 'Otro'),
        );
        expect(await cola(), isEmpty);
      });
    }

    test('si el lote se corta tras el delete, la fila local sigue viva y '
        'pendiente', () async {
      await preparar(otras: SyncEngine.pushBatchSize - 1);
      var n = 0;
      servidor.onPush = (body, _) async {
        n++;
        if (n == 2) {
          return json(500, {
            'error': {'code': 'internal_error', 'message': 'x'},
          });
        }
        return json(200, {
          'results': [for (final x in cambios(body)) resultadoDe(x)],
        });
      };

      await expectLater(motor().sync(), throwsA(anything));

      final c = await (db.select(
        db.taskCompletions,
      )..where((t) => t.id.equals('c1'))).getSingleOrNull();
      expect(
        c,
        isNotNull,
        reason: 'el resultado del delete no borra la fila: sigue el upsert',
      );
      expect(c!.publishPending, isTrue);
    });
  });

  group('Retry-After en 429 (T021)', () {
    ResponseBody r429(String? retryAfter) => ResponseBody.fromString(
      jsonEncode({
        'error': {'code': 'rate_limited', 'message': 'Demasiados intentos.'},
      }),
      429,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
        if (retryAfter != null) 'retry-after': [retryAfter],
      },
    );

    Future<void> falla429(SyncEngine m, String? retryAfter) async {
      servidor.onPull = (since, o) async => r429(retryAfter);
      await expectLater(m.sync(), throwsA(isA<DioException>()));
    }

    Future<void> pedir(SyncEngine m) async {
      m.requestSync();
      await pumpEventQueue();
    }

    test('con Retry-After en segundos no lanza ciclos automáticos hasta que '
        'pasa la espera', () async {
      final m = motor();
      await falla429(m, '30');
      final antes = servidor.pullSince.length;

      await pedir(m);
      reloj += 29000;
      await pedir(m);
      expect(servidor.pullSince, hasLength(antes), reason: 'aún en espera');

      servidor.onPull = (since, o) async =>
          json(200, pagina([], cursor: since));
      reloj += 1000;
      await pedir(m);
      expect(servidor.pullSince, hasLength(antes + 1));
    });

    test('Retry-After en forma de fecha HTTP', () async {
      final m = motor();
      final fecha = HttpDate.format(
        DateTime.fromMillisecondsSinceEpoch(reloj + 45000, isUtc: true),
      );
      await falla429(m, fecha);
      final antes = servidor.pullSince.length;

      reloj += 44000;
      await pedir(m);
      expect(servidor.pullSince, hasLength(antes));

      servidor.onPull = (since, o) async =>
          json(200, pagina([], cursor: since));
      reloj += 1000;
      await pedir(m);
      expect(servidor.pullSince, hasLength(antes + 1));
    });

    test('la espera tiene tope de 5 minutos', () async {
      final m = motor();
      await falla429(m, '86400');
      final antes = servidor.pullSince.length;

      reloj += kRetryAfterMaximo.inMilliseconds - 1;
      await pedir(m);
      expect(servidor.pullSince, hasLength(antes));

      servidor.onPull = (since, o) async =>
          json(200, pagina([], cursor: since));
      reloj += 1;
      await pedir(m);
      expect(servidor.pullSince, hasLength(antes + 1));
    });

    test('sin cabecera, o con una inválida, se mantiene el comportamiento '
        'actual: el siguiente aviso reintenta', () async {
      for (final valor in [null, 'pronto', '0', '-5', '']) {
        final m = motor();
        servidor.pullSince.clear();
        await falla429(m, valor);
        await pedir(m);
        expect(servidor.pullSince, hasLength(2), reason: 'Retry-After: $valor');
      }
    });

    test('un sync() explícito (p. ej. al cerrar sesión) no espera', () async {
      final m = motor();
      await falla429(m, '60');
      servidor.onPull = (since, o) async =>
          json(200, pagina([], cursor: since));

      await m.sync();

      expect(servidor.pullSince, hasLength(2));
    });

    test('un ciclo en cola que pidió solo requestSync no se lanza si el que '
        'estaba en curso acaba en 429 con espera', () async {
      final m = motor();
      final suelta = Completer<void>();
      servidor.onPull = (since, o) async {
        await suelta.future;
        return r429('30');
      };
      m.requestSync();
      await pumpEventQueue();
      m.requestSync(); // queda en cola
      await pumpEventQueue();

      suelta.complete();
      await pumpEventQueue();

      expect(servidor.pullSince, hasLength(1));
    });

    test(
      'un ciclo en cola al que se suma un sync() explícito sí se hace',
      () async {
        final m = motor();
        final suelta = Completer<void>();
        var llamadas = 0;
        servidor.onPull = (since, o) async {
          llamadas++;
          if (llamadas == 1) {
            await suelta.future;
            return r429('30');
          }
          return json(200, pagina([], cursor: since));
        };
        m.requestSync();
        await pumpEventQueue();
        m.requestSync();
        final explicito = m.sync();
        suelta.complete();
        await explicito;

        expect(servidor.pullSince, hasLength(2));
      },
    );

    test('un ciclo correcto borra la espera', () async {
      final m = motor();
      await falla429(m, '30');
      servidor.onPull = (since, o) async =>
          json(200, pagina([], cursor: since));
      await m.sync();
      final antes = servidor.pullSince.length;

      await pedir(m);

      expect(servidor.pullSince, hasLength(antes + 1));
    });
  });
}
