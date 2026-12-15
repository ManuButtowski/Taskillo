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
        'isVisibleInWidget': true,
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

  group('isVisibleInWidget (spec 006)', () {
    Future<Object?> ultimoEnviado() async =>
        (jsonDecode((await _cola(db)).last.payload!) as Map)['isVisibleInWidget'];

    test('el alta lo guarda (activado por defecto) y lo encola', () async {
      final visible = await repo.create(name: 'A', colorHex: '#3B82F6');
      expect(visible.isVisibleInWidget, isTrue);
      final oculto = await repo.create(
        name: 'B',
        colorHex: '#3B82F6',
        isVisibleInWidget: false,
      );
      expect(oculto.isVisibleInWidget, isFalse);
      expect(await ultimoEnviado(), isFalse);
    });

    test('editar lo cambia; sin indicarlo se conserva', () async {
      await _sembrar(db, 'a', 0);
      await repo.update(
        'a',
        name: 'N',
        colorHex: '#3B82F6',
        icon: null,
        isVisibleInWidget: false,
      );
      expect((await repo.watchAll().first).single.isVisibleInWidget, isFalse);
      expect(await ultimoEnviado(), isFalse);

      await repo.update('a', name: 'M', colorHex: '#3B82F6', icon: null);
      expect((await repo.watchAll().first).single.isVisibleInWidget, isFalse);
      expect(await ultimoEnviado(), isFalse);
    });

    test('reordenar envía el valor de cada grupo', () async {
      await repo.create(name: 'A', colorHex: '#3B82F6');
      await repo.create(
        name: 'B',
        colorHex: '#3B82F6',
        isVisibleInWidget: false,
      );
      await repo.reorder(['id-1', 'id-0']);
      final porFila = {
        for (final e in await _cola(db))
          e.rowId: (jsonDecode(e.payload!) as Map)['isVisibleInWidget'],
      };
      expect(porFila, {'id-0': true, 'id-1': false});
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
        'isVisibleInWidget': true,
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

  _pruebasBorradoConTareas();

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

/// Borrado de un grupo con tareas (T016, research R7, D18).
void _pruebasBorradoConTareas() {
  late AppDatabase db;
  late GroupsRepository repo;
  late int cambios;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    cambios = 0;
    repo = GroupsRepository(db, Outbox(db), onLocalChange: () => cambios++);
  });
  tearDown(() => db.close());

  Future<void> sembrarTarea(String id, {String? grupo, int? version = 2}) => db
      .into(db.tasks)
      .insert(
        TasksCompanion.insert(
          id: id,
          title: 'Tarea $id',
          groupId: Value(grupo),
          version: Value(version),
        ),
      );

  Future<void> sembrarExcepcion(String tarea) => db
      .into(db.taskExceptions)
      .insert(
        TaskExceptionsCompanion.insert(
          id: 'e-$tarea',
          taskId: tarea,
          occurrenceDate: '2027-03-10',
          kind: 'SKIP',
          version: const Value(1),
        ),
      );

  String resumen(SyncOutboxData e) => '${e.entity}:${e.op}:${e.rowId}';

  group('delete con tareas', () {
    test('dejarSinGrupo: las tareas van antes que el grupo, en una '
        'transacción, con groupId nulo', () async {
      await _sembrar(db, 'g', 0, version: 4);
      await sembrarTarea('t1', grupo: 'g');
      await sembrarTarea('t2', grupo: 'g');
      await sembrarTarea('otra', grupo: 'h');
      await sembrarTarea('libre');

      await repo.delete('g', tasks: TareasDelGrupo.dejarSinGrupo);

      expect(await db.select(db.taskGroups).get(), isEmpty);
      final tareas = {
        for (final t in await db.select(db.tasks).get()) t.id: t.groupId,
      };
      expect(tareas, {'t1': null, 't2': null, 'otra': 'h', 'libre': null});

      final cola = await _cola(db);
      expect(cola.map(resumen).toList(), [
        'task:upsert:t1',
        'task:upsert:t2',
        'taskGroup:delete:g',
      ]);
      for (final e in cola.take(2)) {
        expect(jsonDecode(e.payload!)['groupId'], isNull);
        expect(e.baseVersion, 2);
      }
      expect(cola.last.baseVersion, 4);
      expect(cambios, 1);
    });

    test('borrar: borra las tareas y sus excepciones antes que el grupo',
        () async {
      await _sembrar(db, 'g', 0, version: 4);
      await sembrarTarea('t1', grupo: 'g');
      await sembrarTarea('t2', grupo: 'g');
      await sembrarTarea('otra', grupo: 'h');
      await sembrarExcepcion('t1');

      await repo.delete('g', tasks: TareasDelGrupo.borrar);

      expect(await db.select(db.taskGroups).get(), isEmpty);
      expect((await db.select(db.tasks).get()).map((t) => t.id), ['otra']);
      expect(await db.select(db.taskExceptions).get(), isEmpty);
      expect((await _cola(db)).map(resumen).toList(), [
        'taskException:delete:e-t1',
        'task:delete:t1',
        'task:delete:t2',
        'taskGroup:delete:g',
      ]);
      expect(cambios, 1);
    });

    test('si falla el borrado del grupo, las tareas tampoco cambian', () async {
      await _sembrar(db, 'g', 0);
      await sembrarTarea('t1', grupo: 'g');
      final roto = GroupsRepository(
        db,
        _OutboxSoloTareas(db),
        onLocalChange: () => cambios++,
      );
      await expectLater(
        roto.delete('g', tasks: TareasDelGrupo.dejarSinGrupo),
        throwsA(isA<UnimplementedError>()),
      );
      expect((await db.select(db.tasks).get()).single.groupId, 'g');
      expect(await db.select(db.taskGroups).get(), hasLength(1));
      expect(await _cola(db), isEmpty);
      expect(cambios, 0);
    });

    test('un grupo sin tareas solo escribe su delete', () async {
      await _sembrar(db, 'g', 0);
      await repo.delete('g');
      expect((await _cola(db)).map(resumen).toList(), ['taskGroup:delete:g']);
    });
  });
}

/// Cola que deja pasar los cambios de tareas y falla con el borrado del grupo.
class _OutboxSoloTareas extends Outbox {
  _OutboxSoloTareas(super.db);

  @override
  Future<void> enqueueDelete({
    required SyncEntity entity,
    required String rowId,
    required int? localVersion,
  }) {
    if (entity == SyncEntity.taskGroup) throw UnimplementedError();
    return super.enqueueDelete(
      entity: entity,
      rowId: rowId,
      localVersion: localVersion,
    );
  }
}
