import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/data/generated/models/task_group_row.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/data/local/local_session.dart';
import 'package:taskillo/features/groups/groups_repository.dart';
import 'package:taskillo/sync/outbox.dart';
import 'package:taskillo/sync/sync_engine.dart';
import 'package:taskillo/sync/sync_entities.dart';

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
  String updatedAt = '2026-11-27T10:00:00.000Z',
}) => {
  'id': id,
  'name': name,
  'colorHex': colorHex,
  'icon': icon,
  'sortOrder': sortOrder,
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
}) => {'cursor': cursor, 'hasMore': hasMore, 'taskGroups': rows};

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
      'cierre y nueva entrada del MISMO usuario con el pull en vuelo: no '
      'guarda la página ni el cursor en la base nueva',
      () async {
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
      },
    );

    test(
      'cierre y nueva entrada del MISMO usuario durante el push: no aplica '
      'las respuestas ni baja nada',
      () async {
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
      },
    );

    test(
      'un cambio de versión del esquema con el pull en vuelo descarta la '
      'página (la base se ha vaciado)',
      () async {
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
      },
    );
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
  });
}
