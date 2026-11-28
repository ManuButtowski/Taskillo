import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/data/local/local_session.dart';

Future<void> _grupo(AppDatabase db, String id, {int sortOrder = 0}) => db
    .into(db.taskGroups)
    .insert(
      TaskGroupsCompanion.insert(
        id: id,
        name: 'Grupo $id',
        colorHex: '#3B82F6',
        sortOrder: sortOrder,
      ),
    );

Future<void> _enCola(AppDatabase db, String rowId) => db
    .into(db.syncOutbox)
    .insert(
      SyncOutboxCompanion.insert(
        changeId: 'cambio-$rowId',
        entity: 'taskGroup',
        rowId: rowId,
        op: 'upsert',
        createdAt: 1,
      ),
    );

Future<List<String>> _ids(AppDatabase db) async =>
    (await db.select(db.taskGroups).get()).map((g) => g.id).toList()..sort();

Future<SyncStateData> _estado(AppDatabase db) =>
    db.select(db.syncState).getSingle();

void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  test('la primera vez fija el dueño y la versión, con cursor 0', () async {
    await LocalSession(db).ensureOwner('u1');
    final s = await _estado(db);
    expect(s.id, 1);
    expect(s.ownerUserId, 'u1');
    expect(s.cursor, 0);
    expect(s.schemaVersion, kSyncSchemaVersion);
  });

  test('otro dueño borra todo (filas, cola y cursor)', () async {
    final sesion = LocalSession(db);
    await sesion.ensureOwner('u1');
    await _grupo(db, 'a');
    await _enCola(db, 'a');
    await db
        .update(db.syncState)
        .write(const SyncStateCompanion(cursor: Value(42)));

    await sesion.ensureOwner('u2');

    expect(await _ids(db), isEmpty);
    expect(await db.select(db.syncOutbox).get(), isEmpty);
    final s = await _estado(db);
    expect(s.ownerUserId, 'u2');
    expect(s.cursor, 0);
  });

  test('el mismo dueño conserva filas, cola y cursor', () async {
    final sesion = LocalSession(db);
    await sesion.ensureOwner('u1');
    await _grupo(db, 'a');
    await _enCola(db, 'a');
    await db
        .update(db.syncState)
        .write(const SyncStateCompanion(cursor: Value(42)));

    await sesion.ensureOwner('u1');

    expect(await _ids(db), ['a']);
    expect(await db.select(db.syncOutbox).get(), hasLength(1));
    expect((await _estado(db)).cursor, 42);
  });

  test('un cambio de versión conserva las filas con cola pendiente', () async {
    await LocalSession(db).ensureOwner('u1');
    await _grupo(db, 'con-cola');
    await _grupo(db, 'sin-cola');
    await _enCola(db, 'con-cola');
    await db
        .update(db.syncState)
        .write(const SyncStateCompanion(cursor: Value(42)));

    await LocalSession(
      db,
      schemaVersion: kSyncSchemaVersion + 1,
    ).ensureOwner('u1');

    expect(await _ids(db), ['con-cola']);
    expect(await db.select(db.syncOutbox).get(), hasLength(1));
    final s = await _estado(db);
    expect(s.cursor, 0);
    expect(s.schemaVersion, kSyncSchemaVersion + 1);
    expect(s.ownerUserId, 'u1');
  });

  test('un cambio de versión avisa a los watch() de las filas borradas',
      () async {
    await LocalSession(db).ensureOwner('u1');
    await _grupo(db, 'con-cola');
    await _grupo(db, 'sin-cola');
    await _enCola(db, 'con-cola');

    final emisiones = <List<String>>[];
    final sub = db.select(db.taskGroups).watch().listen(
      (l) => emisiones.add(l.map((g) => g.id).toList()..sort()),
    );
    addTearDown(sub.cancel);
    await pumpEventQueue();
    expect(emisiones.last, ['con-cola', 'sin-cola']);

    await LocalSession(
      db,
      schemaVersion: kSyncSchemaVersion + 1,
    ).ensureOwner('u1');
    await pumpEventQueue();

    expect(emisiones.last, ['con-cola']);
  });

  test('wipeAll borra las tres tablas y también el estado', () async {
    final sesion = LocalSession(db);
    await sesion.ensureOwner('u1');
    await _grupo(db, 'a');
    await _enCola(db, 'a');

    await sesion.wipeAll();

    expect(await _ids(db), isEmpty);
    expect(await db.select(db.syncOutbox).get(), isEmpty);
    expect(await db.select(db.syncState).get(), isEmpty);
  });

  group('generación de la base local', () {
    test('la primera vez fija una generación', () async {
      await LocalSession(db).ensureOwner('u1');
      expect((await _estado(db)).generation, isNotEmpty);
    });

    test('el mismo dueño sin cambio de versión conserva la generación',
        () async {
      final sesion = LocalSession(db);
      await sesion.ensureOwner('u1');
      final antes = (await _estado(db)).generation;
      await sesion.ensureOwner('u1');
      expect((await _estado(db)).generation, antes);
    });

    test('borrar y volver a entrar con el mismo usuario cambia la generación',
        () async {
      final sesion = LocalSession(db);
      await sesion.ensureOwner('u1');
      final antes = (await _estado(db)).generation;
      await sesion.wipeAll();
      await sesion.ensureOwner('u1');
      expect((await _estado(db)).generation, isNot(antes));
    });

    test('otro dueño cambia la generación', () async {
      final sesion = LocalSession(db);
      await sesion.ensureOwner('u1');
      final antes = (await _estado(db)).generation;
      await sesion.ensureOwner('u2');
      expect((await _estado(db)).generation, isNot(antes));
    });

    test('un cambio de versión del esquema cambia la generación', () async {
      await LocalSession(db).ensureOwner('u1');
      final antes = (await _estado(db)).generation;
      await LocalSession(
        db,
        schemaVersion: kSyncSchemaVersion + 1,
      ).ensureOwner('u1');
      expect((await _estado(db)).generation, isNot(antes));
    });

    test('una base v1 sin generación recibe una al fijar el dueño', () async {
      // Fila heredada de la versión 1 del esquema drift (columna a NULL).
      await db.into(db.syncState).insert(SyncStateCompanion.insert(
            id: const Value(1),
            ownerUserId: const Value('u1'),
            schemaVersion: kSyncSchemaVersion,
          ));
      expect((await _estado(db)).generation, isNull);
      await LocalSession(db).ensureOwner('u1');
      expect((await _estado(db)).generation, isNotEmpty);
    });
  });
}
