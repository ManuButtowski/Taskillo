import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/data/generated/models/sync_entity.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/sync/outbox.dart';

const _g = SyncEntity.taskGroup;

final _uuidV7 = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
);

Map<String, Object?> _fila(String name, {int sortOrder = 0}) => {
  'name': name,
  'colorHex': '#3B82F6',
  'icon': null,
  'sortOrder': sortOrder,
};

Future<List<SyncOutboxData>> _cola(AppDatabase db) =>
    (db.select(db.syncOutbox)..orderBy([(o) => OrderingTerm.asc(o.seq)])).get();

Map<String, Object?> _payload(SyncOutboxData e) =>
    jsonDecode(e.payload!) as Map<String, Object?>;

void main() {
  late AppDatabase db;
  late Outbox outbox;
  late int reloj;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    reloj = 1000;
    outbox = Outbox(db, nowMs: () => reloj++);
  });
  tearDown(() => db.close());

  group('compactación (una prueba por fila de la tabla)', () {
    test(
      'upsert sin P: nueva entrada upsert con base_version = versión local',
      () async {
        await outbox.enqueueUpsert(
          entity: _g,
          rowId: 'a',
          localVersion: 4,
          payload: _fila('Casa'),
        );

        final cola = await _cola(db);
        expect(cola, hasLength(1));
        final e = cola.single;
        expect(e.entity, 'taskGroup');
        expect(e.rowId, 'a');
        expect(e.op, 'upsert');
        expect(e.baseVersion, 4);
        expect(_payload(e), _fila('Casa'));
        expect(e.attempts, 0);
        expect(e.lastError, isNull);
        expect(e.createdAt, 1000);
        expect(e.changeId, matches(_uuidV7));
      },
    );

    test('upsert con P.op = upsert: sustituye el payload y conserva '
        'base_version, change_id y seq', () async {
      await outbox.enqueueUpsert(
        entity: _g,
        rowId: 'a',
        localVersion: 4,
        payload: _fila('Casa'),
      );
      final antes = (await _cola(db)).single;

      await outbox.enqueueUpsert(
        entity: _g,
        rowId: 'a',
        localVersion: 4,
        payload: _fila('Hogar', sortOrder: 2),
      );

      final e = (await _cola(db)).single;
      expect(e.seq, antes.seq);
      expect(e.changeId, antes.changeId);
      expect(e.baseVersion, 4);
      expect(e.op, 'upsert');
      expect(_payload(e), _fila('Hogar', sortOrder: 2));
    });

    test('delete con P, sin versión local y sin entradas enviadas: '
        'se quita P y no se envía nada', () async {
      await outbox.enqueueUpsert(
        entity: _g,
        rowId: 'a',
        localVersion: null,
        payload: _fila('Casa'),
      );
      await outbox.enqueueUpsert(
        entity: _g,
        rowId: 'a',
        localVersion: null,
        payload: _fila('Hogar'),
      );

      await outbox.enqueueDelete(entity: _g, rowId: 'a', localVersion: null);

      expect(await _cola(db), isEmpty);
    });

    test(
      'delete con P y con versión local: P pasa a delete sin payload',
      () async {
        await outbox.enqueueUpsert(
          entity: _g,
          rowId: 'a',
          localVersion: 7,
          payload: _fila('Casa'),
        );
        final antes = (await _cola(db)).single;

        await outbox.enqueueDelete(entity: _g, rowId: 'a', localVersion: 7);

        final e = (await _cola(db)).single;
        expect(e.seq, antes.seq);
        expect(e.changeId, antes.changeId);
        expect(e.op, 'delete');
        expect(e.payload, isNull);
        expect(e.baseVersion, 7);
        expect(e.attempts, 0);
      },
    );

    test('delete con P, sin versión local pero con una entrada enviada: '
        'P pasa a delete y la enviada no se toca', () async {
      await outbox.enqueueUpsert(
        entity: _g,
        rowId: 'a',
        localVersion: null,
        payload: _fila('Casa'),
      );
      final enviada = (await _cola(db)).single;
      await outbox.markSent([enviada.seq]);
      await outbox.enqueueUpsert(
        entity: _g,
        rowId: 'a',
        localVersion: null,
        payload: _fila('Hogar'),
      );

      await outbox.enqueueDelete(entity: _g, rowId: 'a', localVersion: null);

      final cola = await _cola(db);
      expect(cola, hasLength(2));
      expect(cola[0].seq, enviada.seq);
      expect(cola[0].changeId, enviada.changeId);
      expect(cola[0].op, 'upsert');
      expect(_payload(cola[0]), _fila('Casa'));
      expect(cola[0].attempts, 1);
      expect(cola[1].op, 'delete');
      expect(cola[1].payload, isNull);
      expect(cola[1].attempts, 0);
      expect(cola[1].changeId, isNot(enviada.changeId));
    });

    test(
      'delete sin P: nueva entrada delete con base_version = versión local',
      () async {
        await outbox.enqueueDelete(entity: _g, rowId: 'a', localVersion: 9);

        final e = (await _cola(db)).single;
        expect(e.op, 'delete');
        expect(e.payload, isNull);
        expect(e.baseVersion, 9);
        expect(e.attempts, 0);
        expect(e.changeId, matches(_uuidV7));
      },
    );
  });

  group('entradas enviadas', () {
    test('una entrada con attempts > 0 no se modifica: el cambio siguiente '
        'añade otra', () async {
      await outbox.enqueueUpsert(
        entity: _g,
        rowId: 'a',
        localVersion: 3,
        payload: _fila('Casa'),
      );
      final enviada = (await _cola(db)).single;
      await outbox.markSent([enviada.seq]);

      await outbox.enqueueUpsert(
        entity: _g,
        rowId: 'a',
        localVersion: 3,
        payload: _fila('Hogar'),
      );

      final cola = await _cola(db);
      expect(cola, hasLength(2));
      expect(cola[0].changeId, enviada.changeId);
      expect(_payload(cola[0]), _fila('Casa'));
      expect(cola[0].attempts, 1);
      expect(cola[1].op, 'upsert');
      expect(_payload(cola[1]), _fila('Hogar'));
      expect(cola[1].baseVersion, 3);
      expect(cola[1].attempts, 0);
      expect(cola[1].changeId, isNot(enviada.changeId));
    });

    test('crear y borrar sin haber enviado nada deja la cola vacía', () async {
      await outbox.enqueueUpsert(
        entity: _g,
        rowId: 'a',
        localVersion: null,
        payload: _fila('Casa'),
      );
      await outbox.enqueueDelete(entity: _g, rowId: 'a', localVersion: null);

      expect(await _cola(db), isEmpty);
      expect(await outbox.hasPending(_g, 'a'), isFalse);
    });

    test('crear, enviar (sin respuesta) y borrar deja la entrada enviada y '
        'un delete', () async {
      await outbox.enqueueUpsert(
        entity: _g,
        rowId: 'a',
        localVersion: null,
        payload: _fila('Casa'),
      );
      final enviada = (await _cola(db)).single;
      await outbox.markSent([enviada.seq]);

      await outbox.enqueueDelete(entity: _g, rowId: 'a', localVersion: null);

      final cola = await _cola(db);
      expect(cola, hasLength(2));
      expect(cola[0].changeId, enviada.changeId);
      expect(cola[0].op, 'upsert');
      expect(_payload(cola[0]), _fila('Casa'));
      expect(cola[0].attempts, 1);
      expect(cola[1].op, 'delete');
      expect(cola[1].payload, isNull);
      expect(cola[1].baseVersion, isNull);
      expect(cola[1].attempts, 0);
    });

    test('grupos (tombstone): un upsert tras un delete pendiente no resucita '
        'la entrada: añade otra', () async {
      await outbox.enqueueDelete(entity: _g, rowId: 'a', localVersion: 2);
      await outbox.enqueueUpsert(
        entity: _g,
        rowId: 'a',
        localVersion: 2,
        payload: _fila('Casa'),
      );

      final cola = await _cola(db);
      expect(cola.map((e) => e.op), ['delete', 'upsert']);
    });

    test('markSent sube attempts solo de las entradas indicadas', () async {
      await outbox.enqueueUpsert(
        entity: _g,
        rowId: 'a',
        localVersion: null,
        payload: _fila('A'),
      );
      await outbox.enqueueUpsert(
        entity: _g,
        rowId: 'b',
        localVersion: null,
        payload: _fila('B'),
      );
      final cola = await _cola(db);

      await outbox.markSent([cola[0].seq]);
      await outbox.markSent([cola[0].seq]);

      final despues = await _cola(db);
      expect(despues[0].attempts, 2);
      expect(despues[1].attempts, 0);
    });
  });

  // Spec 009, T030 (QA del bloque 4, hallazgo 1; decisiones.md 2026-12-18): un
  // `delete` pendiente nunca se fusiona con un `upsert` posterior de la misma
  // fila, en ninguna entidad. Fusionarlos ocultaba al servidor un efecto del
  // borrado (retirar la publicación, recalcular las copas del día).
  group('upsert sobre P.op = delete: entrada aparte, en orden', () {
    const c = SyncEntity.taskCompletion;
    const x = SyncEntity.taskException;

    Map<String, Object?> completado(String at) => {
      'taskId': 't1',
      'occurrenceDate': '2026-12-07',
      'completedAt': at,
    };

    test('completar → desmarcar → completar sin enviar (fila del servidor): '
        '[delete, upsert] con change_id distintos', () async {
      await outbox.enqueueUpsert(
        entity: c,
        rowId: 'k',
        localVersion: 3,
        payload: completado('2026-12-07T10:00:00.000Z'),
      );
      final antes = (await _cola(db)).single;
      await outbox.enqueueDelete(entity: c, rowId: 'k', localVersion: 3);
      expect((await _cola(db)).single.op, 'delete');

      await outbox.enqueueUpsert(
        entity: c,
        rowId: 'k',
        localVersion: null,
        payload: completado('2026-12-07T11:00:00.000Z'),
      );

      final cola = await _cola(db);
      expect(cola.map((e) => e.op), ['delete', 'upsert']);
      expect(cola[0].seq, antes.seq);
      expect(cola[0].baseVersion, 3);
      expect(cola[0].payload, isNull);
      expect(cola[1].changeId, isNot(cola[0].changeId));
      expect(cola[1].baseVersion, isNull);
      expect(_payload(cola[1]), completado('2026-12-07T11:00:00.000Z'));
    });

    test('desmarcar → completar → desmarcar sin enviar: solo [delete] (el '
        'upsert nunca enviado se quita)', () async {
      await outbox.enqueueDelete(entity: c, rowId: 'k', localVersion: 4);
      await outbox.enqueueUpsert(
        entity: c,
        rowId: 'k',
        localVersion: null,
        payload: completado('2026-12-07T11:00:00.000Z'),
      );
      await outbox.enqueueDelete(entity: c, rowId: 'k', localVersion: null);

      final e = (await _cola(db)).single;
      expect((e.op, e.baseVersion, e.payload), ('delete', 4, null));
    });

    test('desmarcar → completar → completar sin enviar: el segundo upsert '
        'se compacta sobre el primero', () async {
      await outbox.enqueueDelete(entity: c, rowId: 'k', localVersion: 4);
      await outbox.enqueueUpsert(
        entity: c,
        rowId: 'k',
        localVersion: null,
        payload: completado('2026-12-07T11:00:00.000Z'),
      );
      await outbox.enqueueUpsert(
        entity: c,
        rowId: 'k',
        localVersion: null,
        payload: completado('2026-12-07T12:00:00.000Z'),
      );

      final cola = await _cola(db);
      expect(cola.map((e) => e.op), ['delete', 'upsert']);
      expect(_payload(cola[1]), completado('2026-12-07T12:00:00.000Z'));
    });

    test('completar → desmarcar → completar sin enviar (fila nueva): una '
        'sola entrada upsert', () async {
      await outbox.enqueueUpsert(
        entity: c,
        rowId: 'k',
        localVersion: null,
        payload: completado('2026-12-07T10:00:00.000Z'),
      );
      await outbox.enqueueDelete(entity: c, rowId: 'k', localVersion: null);
      await outbox.enqueueUpsert(
        entity: c,
        rowId: 'k',
        localVersion: null,
        payload: completado('2026-12-07T11:00:00.000Z'),
      );

      final e = (await _cola(db)).single;
      expect(e.op, 'upsert');
      expect(e.baseVersion, isNull);
      expect(_payload(e), completado('2026-12-07T11:00:00.000Z'));
    });

    test('completar y desmarcar sin enviar deja la cola vacía', () async {
      await outbox.enqueueUpsert(
        entity: c,
        rowId: 'k',
        localVersion: null,
        payload: completado('2026-12-07T10:00:00.000Z'),
      );
      await outbox.enqueueDelete(entity: c, rowId: 'k', localVersion: null);

      expect(await _cola(db), isEmpty);
    });

    test('desmarcar (delete) sin enviar y volver a completar sobre una fila '
        'del servidor: el delete se queda y el upsert va detrás', () async {
      await outbox.enqueueDelete(entity: c, rowId: 'k', localVersion: 5);
      final antes = (await _cola(db)).single;

      await outbox.enqueueUpsert(
        entity: c,
        rowId: 'k',
        localVersion: null,
        payload: completado('2026-12-07T11:00:00.000Z'),
      );

      final cola = await _cola(db);
      expect(cola.map((e) => e.op), ['delete', 'upsert']);
      expect(cola[0].changeId, antes.changeId);
      expect(cola[0].baseVersion, 5);
      expect(cola[1].changeId, isNot(antes.changeId));
      expect(cola[1].baseVersion, isNull);
    });

    test(
      'con el delete ya enviado, volver a completar añade otra entrada',
      () async {
        await outbox.enqueueDelete(entity: c, rowId: 'k', localVersion: 5);
        await outbox.markSent([(await _cola(db)).single.seq]);

        await outbox.enqueueUpsert(
          entity: c,
          rowId: 'k',
          localVersion: null,
          payload: completado('2026-12-07T11:00:00.000Z'),
        );

        final cola = await _cola(db);
        expect(cola.map((e) => e.op), ['delete', 'upsert']);
        expect(cola[0].attempts, 1);
        expect(cola[0].payload, isNull, reason: 'la enviada no cambia');
        expect(cola[1].attempts, 0);
        expect(cola[1].baseVersion, isNull);
      },
    );

    test('upsert enviado, después desmarcar y completar sin enviar: queda la '
        'enviada, el delete y el upsert nuevo, en orden', () async {
      await outbox.enqueueUpsert(
        entity: c,
        rowId: 'k',
        localVersion: null,
        payload: completado('2026-12-07T10:00:00.000Z'),
      );
      await outbox.markSent([(await _cola(db)).single.seq]);
      await outbox.enqueueDelete(entity: c, rowId: 'k', localVersion: null);
      await outbox.enqueueUpsert(
        entity: c,
        rowId: 'k',
        localVersion: null,
        payload: completado('2026-12-07T11:00:00.000Z'),
      );

      final cola = await _cola(db);
      expect(cola.map((e) => e.op), ['upsert', 'delete', 'upsert']);
      expect(cola[0].attempts, 1);
      expect(_payload(cola[0]), completado('2026-12-07T10:00:00.000Z'));
      expect(_payload(cola[2]), completado('2026-12-07T11:00:00.000Z'));
    });

    test('saltar → deshacer → saltar una excepción subida, sin enviar: '
        '[delete, upsert]', () async {
      const skip = {
        'taskId': 't1',
        'occurrenceDate': '2026-12-10',
        'kind': 'SKIP',
        'newDate': null,
        'newStartTime': null,
        'newDurationMinutes': null,
      };
      await outbox.enqueueUpsert(
        entity: x,
        rowId: 'e',
        localVersion: 2,
        payload: skip,
      );
      await outbox.enqueueDelete(entity: x, rowId: 'e', localVersion: 2);
      await outbox.enqueueUpsert(
        entity: x,
        rowId: 'e',
        localVersion: null,
        payload: skip,
      );

      final cola = await _cola(db);
      expect(cola.map((e) => e.op), ['delete', 'upsert']);
      expect(cola[0].baseVersion, 2);
      expect(cola[1].baseVersion, isNull);
      expect(cola[1].changeId, isNot(cola[0].changeId));
    });

    test(
      'tareas (tombstone): un upsert tras un delete pendiente añade otra',
      () async {
        await outbox.enqueueDelete(
          entity: SyncEntity.task,
          rowId: 't',
          localVersion: 2,
        );
        await outbox.enqueueUpsert(
          entity: SyncEntity.task,
          rowId: 't',
          localVersion: 2,
          payload: const {'title': 'X'},
        );

        expect((await _cola(db)).map((e) => e.op), ['delete', 'upsert']);
      },
    );
  });

  group('orden y consultas', () {
    test('pending devuelve en orden de seq y la compactación conserva el '
        'puesto', () async {
      await outbox.enqueueUpsert(
        entity: _g,
        rowId: 'a',
        localVersion: null,
        payload: _fila('A'),
      );
      await outbox.enqueueUpsert(
        entity: _g,
        rowId: 'b',
        localVersion: null,
        payload: _fila('B'),
      );
      await outbox.enqueueDelete(entity: _g, rowId: 'c', localVersion: 5);
      // Compacta sobre la de `a`: sigue la primera.
      await outbox.enqueueUpsert(
        entity: _g,
        rowId: 'a',
        localVersion: null,
        payload: _fila('A2'),
      );

      final p = await outbox.pending(100);
      expect(p.map((e) => e.rowId), ['a', 'b', 'c']);
      expect(_payload(p[0]), _fila('A2'));
      final seqs = p.map((e) => e.seq).toList();
      expect(seqs, [...seqs]..sort());
    });

    test('pending incluye las enviadas y respeta el límite', () async {
      for (final id in ['a', 'b', 'c']) {
        await outbox.enqueueUpsert(
          entity: _g,
          rowId: id,
          localVersion: null,
          payload: _fila(id),
        );
      }
      final primera = (await _cola(db)).first;
      await outbox.markSent([primera.seq]);

      final p = await outbox.pending(2);
      expect(p.map((e) => e.rowId), ['a', 'b']);
      expect(p.first.attempts, 1);
    });

    test('hasPending distingue fila y cuenta las enviadas', () async {
      await outbox.enqueueUpsert(
        entity: _g,
        rowId: 'a',
        localVersion: null,
        payload: _fila('A'),
      );
      expect(await outbox.hasPending(_g, 'a'), isTrue);
      expect(await outbox.hasPending(_g, 'b'), isFalse);

      await outbox.markSent([(await _cola(db)).single.seq]);
      expect(await outbox.hasPending(_g, 'a'), isTrue);
    });

    test('watchPendingCount avisa de cada cambio en la cola', () async {
      final cuentas = <int>[];
      final sub = outbox.watchPendingCount().listen(cuentas.add);
      await pumpEventQueue();

      await outbox.enqueueUpsert(
        entity: _g,
        rowId: 'a',
        localVersion: null,
        payload: _fila('A'),
      );
      await pumpEventQueue();
      await outbox.enqueueUpsert(
        entity: _g,
        rowId: 'b',
        localVersion: 1,
        payload: _fila('B'),
      );
      await pumpEventQueue();
      await outbox.enqueueDelete(entity: _g, rowId: 'a', localVersion: null);
      await pumpEventQueue();
      await sub.cancel();

      expect(cuentas.first, 0);
      expect(cuentas.last, 1);
      expect(cuentas, containsAllInOrder([0, 1, 2, 1]));
    });
  });

  group('transacción de quien escribe', () {
    test('si la transacción falla, ni la fila ni la entrada quedan', () async {
      await expectLater(
        db.transaction(() async {
          await db
              .into(db.taskGroups)
              .insert(
                TaskGroupsCompanion.insert(
                  id: 'a',
                  name: 'Casa',
                  colorHex: '#3B82F6',
                  sortOrder: 0,
                ),
              );
          await outbox.enqueueUpsert(
            entity: _g,
            rowId: 'a',
            localVersion: null,
            payload: _fila('Casa'),
          );
          throw StateError('falla la escritura');
        }),
        throwsStateError,
      );

      expect(await db.select(db.taskGroups).get(), isEmpty);
      expect(await _cola(db), isEmpty);
    });

    test(
      'dentro de la transacción la fila y su entrada se guardan juntas',
      () async {
        await db.transaction(() async {
          await db
              .into(db.taskGroups)
              .insert(
                TaskGroupsCompanion.insert(
                  id: 'a',
                  name: 'Casa',
                  colorHex: '#3B82F6',
                  sortOrder: 0,
                ),
              );
          await outbox.enqueueUpsert(
            entity: _g,
            rowId: 'a',
            localVersion: null,
            payload: _fila('Casa'),
          );
        });

        expect(await db.select(db.taskGroups).get(), hasLength(1));
        expect(await outbox.hasPending(_g, 'a'), isTrue);
      },
    );
  });

  test('cada entrada nueva tiene un change_id UUIDv7 distinto', () async {
    final real = Outbox(db);
    for (final id in ['a', 'b', 'c']) {
      await real.enqueueUpsert(
        entity: _g,
        rowId: id,
        localVersion: null,
        payload: _fila(id),
      );
    }
    final ids = (await _cola(db)).map((e) => e.changeId).toList();
    expect(ids.toSet(), hasLength(3));
    for (final id in ids) {
      expect(id, matches(_uuidV7));
    }
  });

  group('watchPendingTaskIds (marca "Sin subir", solo lectura)', () {
    Future<Set<String>> ids() => outbox.watchPendingTaskIds().first;

    test('sin cambios en la cola no sale ninguna tarea', () async {
      expect(await ids(), isEmpty);
    });

    test('una tarea editada sale por su id', () async {
      await outbox.enqueueUpsert(
        entity: SyncEntity.task,
        rowId: 't1',
        localVersion: 3,
        payload: {'title': 'Pagar luz'},
      );
      expect(await ids(), {'t1'});
    });

    test('un completado y una excepción salen por su task_id', () async {
      await outbox.enqueueUpsert(
        entity: SyncEntity.taskCompletion,
        rowId: 'c1',
        localVersion: null,
        payload: {
          'taskId': 't2',
          'occurrenceDate': '2026-12-09',
          'completedAt': '2026-12-09T08:00:00.000Z',
        },
      );
      await outbox.enqueueUpsert(
        entity: SyncEntity.taskException,
        rowId: 'x1',
        localVersion: null,
        payload: {
          'taskId': 't3',
          'occurrenceDate': '2026-12-10',
          'kind': 'SKIP',
        },
      );
      expect(await ids(), {'t2', 't3'});
    });

    test('un grupo en la cola no marca ninguna tarea', () async {
      await outbox.enqueueUpsert(
        entity: _g,
        rowId: 'g1',
        localVersion: null,
        payload: _fila('Casa'),
      );
      expect(await ids(), isEmpty);
    });

    // QA del bloque 2, hallazgo 1: el motor llama a markSent antes del POST,
    // así que sin red la entrada se queda con attempts = 1 y la tarea debe
    // seguir marcada hasta que la respuesta del servidor borre la entrada.
    test('con markSent siguen; al borrarse la entrada desaparecen', () async {
      await outbox.enqueueUpsert(
        entity: SyncEntity.task,
        rowId: 't1',
        localVersion: null,
        payload: {'title': 'Pagar luz'},
      );
      await outbox.enqueueUpsert(
        entity: SyncEntity.taskCompletion,
        rowId: 'c1',
        localVersion: null,
        payload: {
          'taskId': 't2',
          'occurrenceDate': '2026-12-09',
          'completedAt': '2026-12-09T08:00:00.000Z',
        },
      );
      expect(await ids(), {'t1', 't2'});
      final seqs = (await _cola(db)).map((e) => e.seq);
      await outbox.markSent(seqs);
      expect(await ids(), {'t1', 't2'}, reason: 'enviado no es recibido');

      // Respuesta del servidor: el motor borra la entrada de la cola.
      await (db.delete(db.syncOutbox)..where((o) => o.rowId.equals('t1'))).go();
      expect(await ids(), {'t2'});
      await db.delete(db.syncOutbox).go();
      expect(await ids(), isEmpty);
    });

    test('emite de nuevo al cambiar la cola', () async {
      final emisiones = <Set<String>>[];
      final sub = outbox.watchPendingTaskIds().listen(emisiones.add);
      addTearDown(sub.cancel);
      await pumpEventQueue();
      await outbox.enqueueUpsert(
        entity: SyncEntity.task,
        rowId: 't9',
        localVersion: null,
        payload: {'title': 'Nueva'},
      );
      await pumpEventQueue();
      expect(emisiones.first, isEmpty);
      expect(emisiones.last, {'t9'});
    });

    test('no escribe en la cola', () async {
      await outbox.enqueueUpsert(
        entity: SyncEntity.task,
        rowId: 't1',
        localVersion: null,
        payload: {'title': 'Pagar luz'},
      );
      final antes = await _cola(db);
      await ids();
      expect(await _cola(db), antes);
    });
  });
}
