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

    test('un upsert tras un delete pendiente no resucita la entrada: '
        'añade otra', () async {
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
}
