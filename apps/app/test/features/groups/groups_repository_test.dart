import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/data/generated/models/sync_entity.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/features/groups/groups_repository.dart';
import 'package:taskillo/sync/outbox.dart';

Future<List<SyncOutboxData>> _cola(AppDatabase db) =>
    (db.select(db.syncOutbox)..orderBy([(o) => OrderingTerm.asc(o.seq)])).get();

Future<void> _sembrar(
  AppDatabase db,
  String id,
  int sortOrder, {
  int? version = 1,
}) => db
    .into(db.taskGroups)
    .insert(
      TaskGroupsCompanion.insert(
        id: id,
        name: 'G $id',
        colorHex: '#3B82F6',
        sortOrder: sortOrder,
        version: Value(version),
      ),
    );

void main() {
  late AppDatabase db;
  late GroupsRepository repo;
  late int cambios;
  late int n;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    cambios = 0;
    n = 0;
    repo = GroupsRepository(
      db,
      Outbox(db),
      onLocalChange: () => cambios++,
      newId: () => 'id-${n++}',
    );
  });
  tearDown(() => db.close());

  group('create', () {
    test('sale en watchAll sin red y deja su entrada en la cola', () async {
      await repo.create(name: '  Trabajo ', colorHex: '#3b82f6', icon: 'work');

      final todos = await repo.watchAll().first;
      expect(todos, hasLength(1));
      expect(todos.single.name, 'Trabajo');
      expect(todos.single.colorHex, '#3B82F6');
      expect(todos.single.sortOrder, 0);
      expect(todos.single.version, isNull);

      final cola = await _cola(db);
      expect(cola, hasLength(1));
      expect(cola.single.op, 'upsert');
      expect(cola.single.rowId, todos.single.id);
      expect(cola.single.baseVersion, isNull);
      expect(jsonDecode(cola.single.payload!), {
        'name': 'Trabajo',
        'colorHex': '#3B82F6',
        'icon': 'work',
        'sortOrder': 0,
      });
      expect(cambios, 1);
    });

    test('sortOrder = max + 1', () async {
      await _sembrar(db, 'a', 4);
      await _sembrar(db, 'b', 9);
      final g = await repo.create(name: 'N', colorHex: '#3B82F6');
      expect(g.sortOrder, 10);
    });

    test('valida nombre, color e icono sin escribir nada', () async {
      for (final args in [
        ('', '#3B82F6', null),
        ('   ', '#3B82F6', null),
        ('x' * 81, '#3B82F6', null),
        ('ok', '3B82F6', null),
        ('ok', '#3B82F', null),
        ('ok', '#GGGGGG', null),
        ('ok', '#3B82F6', 'Work'),
        ('ok', '#3B82F6', ''),
        ('ok', '#3B82F6', 'a' * 51),
      ]) {
        await expectLater(
          repo.create(name: args.$1, colorHex: args.$2, icon: args.$3),
          throwsA(isA<GroupValidationException>()),
          reason: '$args',
        );
      }
      expect(await _cola(db), isEmpty);
      expect(await db.select(db.taskGroups).get(), isEmpty);
      expect(cambios, 0);
    });

    test('80 caracteres tras recortar es válido', () async {
      final g = await repo.create(name: ' ${'x' * 80} ', colorHex: '#3B82F6');
      expect(g.name.length, 80);
    });
  });

  group('update', () {
    test('cambia la fila, conserva version y encola con base_version', () async {
      await _sembrar(db, 'a', 3, version: 5);
      await repo.update('a', name: 'Nuevo', colorHex: '#ef4444', icon: null);

      final g = (await repo.watchAll().first).single;
      expect(g.name, 'Nuevo');
      expect(g.colorHex, '#EF4444');
      expect(g.sortOrder, 3);
      expect(g.version, 5);

      final cola = await _cola(db);
      expect(cola, hasLength(1));
      expect(cola.single.baseVersion, 5);
      expect(jsonDecode(cola.single.payload!), {
        'name': 'Nuevo',
        'colorHex': '#EF4444',
        'icon': null,
        'sortOrder': 3,
      });
      expect(cambios, 1);
    });

    test('validación: no escribe nada', () async {
      await _sembrar(db, 'a', 0);
      await expectLater(
        repo.update('a', name: '', colorHex: '#3B82F6', icon: null),
        throwsA(isA<GroupValidationException>()),
      );
      expect(await _cola(db), isEmpty);
      expect(cambios, 0);
    });

    test('grupo inexistente: error y nada escrito', () async {
      await expectLater(
        repo.update('zz', name: 'a', colorHex: '#3B82F6', icon: null),
        throwsA(isA<StateError>()),
      );
      expect(await _cola(db), isEmpty);
    });
  });

  group('reorder', () {
    test('reescribe solo las filas que cambian de posición', () async {
      await _sembrar(db, 'a', 0);
      await _sembrar(db, 'b', 1);
      await _sembrar(db, 'c', 2);
      await _sembrar(db, 'd', 3);

      await repo.reorder(['a', 'c', 'b', 'd']);

      expect((await repo.watchAll().first).map((g) => g.id), [
        'a',
        'c',
        'b',
        'd',
      ]);
      final cola = await _cola(db);
      expect(cola.map((e) => e.rowId), unorderedEquals(['b', 'c']));
      expect(cola.every((e) => e.baseVersion == 1), isTrue);
      expect(cambios, 1);
    });

    test('mismo orden: no escribe ni avisa', () async {
      await _sembrar(db, 'a', 0);
      await _sembrar(db, 'b', 1);
      await repo.reorder(['a', 'b']);
      expect(await _cola(db), isEmpty);
      expect(cambios, 0);
    });

    test('normaliza a 0..n-1', () async {
      await _sembrar(db, 'a', 5);
      await _sembrar(db, 'b', 9);
      await repo.reorder(['b', 'a']);
      final todos = await repo.watchAll().first;
      expect(todos.map((g) => (g.id, g.sortOrder)), [('b', 0), ('a', 1)]);
    });

    test('ids que no son exactamente los grupos: error', () async {
      await _sembrar(db, 'a', 0);
      await _sembrar(db, 'b', 1);
      for (final ids in [
        ['a'],
        ['a', 'b', 'c'],
        ['a', 'a'],
      ]) {
        await expectLater(repo.reorder(ids), throwsA(isA<ArgumentError>()));
      }
      expect(await _cola(db), isEmpty);
    });
  });

  test('watchAll: empates de sortOrder se ordenan por id', () async {
    await _sembrar(db, 'b', 1);
    await _sembrar(db, 'a', 1);
    await _sembrar(db, 'c', 0);
    expect((await repo.watchAll().first).map((g) => g.id), ['c', 'a', 'b']);
  });

  test('watchAll emite de nuevo con cada cambio', () async {
    final emisiones = <List<String>>[];
    final sub = repo.watchAll().listen(
      (l) => emisiones.add(l.map((g) => g.name).toList()),
    );
    await pumpEventQueue();
    await repo.create(name: 'Uno', colorHex: '#3B82F6');
    await pumpEventQueue();
    await sub.cancel();
    expect(emisiones.last, ['Uno']);
  });

  group('delete', () {
    test('de un grupo del servidor: quita la fila y encola con su version', () async {
      await _sembrar(db, 'a', 0, version: 7);
      await repo.delete('a');

      expect(await db.select(db.taskGroups).get(), isEmpty);
      final cola = await _cola(db);
      expect(cola, hasLength(1));
      expect(cola.single.op, 'delete');
      expect(cola.single.baseVersion, 7);
      expect(cola.single.payload, isNull);
      expect(cambios, 1);
    });

    test('creado y borrado sin conexión: no sube nada', () async {
      final g = await repo.create(name: 'Temporal', colorHex: '#3B82F6');
      await repo.delete(g.id);
      expect(await db.select(db.taskGroups).get(), isEmpty);
      expect(await _cola(db), isEmpty);
    });

    test('inexistente: no hace nada ni avisa', () async {
      await repo.delete('zz');
      expect(await _cola(db), isEmpty);
      expect(cambios, 0);
    });
  });

  test('si falla la cola, la fila tampoco se escribe', () async {
    final roto = GroupsRepository(
      db,
      _OutboxRoto(db),
      onLocalChange: () => cambios++,
      newId: () => 'x',
    );
    await expectLater(
      roto.create(name: 'A', colorHex: '#3B82F6'),
      throwsA(isA<UnimplementedError>()),
    );
    expect(await db.select(db.taskGroups).get(), isEmpty);
    expect(cambios, 0);
  });
}

class _OutboxRoto extends Outbox {
  _OutboxRoto(super.db);

  @override
  Future<void> enqueueUpsert({
    required SyncEntity entity,
    required String rowId,
    required int? localVersion,
    required Map<String, Object?> payload,
  }) => throw UnimplementedError();
}
