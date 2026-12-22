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

  test('desde la versión 3 de sincronización (spec 007) los completados sin '
      'cambios pendientes se borran para volver a descargarse con su copa y '
      'los que tienen cola se conservan', () async {
    await db
        .into(db.syncState)
        .insert(
          SyncStateCompanion.insert(
            id: const Value(1),
            ownerUserId: const Value('u1'),
            cursor: const Value(42),
            schemaVersion: 3,
          ),
        );
    for (final id in ['c-con', 'c-sin']) {
      await db
          .into(db.taskCompletions)
          .insert(
            TaskCompletionsCompanion.insert(
              id: id,
              taskId: 't1',
              occurrenceDate: '2026-12-15',
              completedAt: 1,
            ),
          );
    }
    await db
        .into(db.syncOutbox)
        .insert(
          SyncOutboxCompanion.insert(
            changeId: 'cambio-c-con',
            entity: 'taskCompletion',
            rowId: 'c-con',
            op: 'upsert',
            createdAt: 1,
          ),
        );
    await _grupo(db, 'g-sin');

    await LocalSession(db).ensureOwner('u1');

    expect((await db.select(db.taskCompletions).get()).map((c) => c.id), [
      'c-con',
    ]);
    expect(await _ids(db), isEmpty);
    expect(await db.select(db.syncOutbox).get(), hasLength(1));
    final s = await _estado(db);
    expect(s.cursor, 0);
    expect(s.schemaVersion, kSyncSchemaVersion);
  });

  test('de la versión 4 a la 5 de sincronización (spec 008): reinicia el '
      'cursor para volver a descargar los grupos con su privacidad, sin tocar '
      'la cola', () async {
    await db
        .into(db.syncState)
        .insert(
          SyncStateCompanion.insert(
            id: const Value(1),
            ownerUserId: const Value('u1'),
            cursor: const Value(99),
            schemaVersion: 4,
            generation: const Value('g-antes'),
          ),
        );
    await _grupo(db, 'con-cola');
    await _grupo(db, 'sin-cola');
    await _enCola(db, 'con-cola');

    await LocalSession(db).ensureOwner('u1');

    expect(await _ids(db), ['con-cola']);
    final cola = await db.select(db.syncOutbox).get();
    expect(cola.map((c) => (c.changeId, c.rowId)), [
      ('cambio-con-cola', 'con-cola'),
    ]);
    final s = await _estado(db);
    expect((s.ownerUserId, s.cursor, s.schemaVersion), ('u1', 0, kSyncSchemaVersion));
    expect(s.generation, isNot('g-antes'));
  });

  test('de la versión 5 a la 6 de sincronización (spec 009): reinicia el '
      'cursor para volver a descargar los completados con su parte social, sin '
      'tocar la cola ni las fotos pendientes', () async {
    expect(kSyncSchemaVersion, 6);
    await db
        .into(db.syncState)
        .insert(
          SyncStateCompanion.insert(
            id: const Value(1),
            ownerUserId: const Value('u1'),
            cursor: const Value(99),
            schemaVersion: 5,
            generation: const Value('g-antes'),
          ),
        );
    for (final id in ['c-cola', 'c-sin-cola']) {
      await db
          .into(db.taskCompletions)
          .insert(
            TaskCompletionsCompanion.insert(
              id: id,
              taskId: 't',
              occurrenceDate: '2026-12-01',
              completedAt: 1,
            ),
          );
      await db
          .into(db.pendingPhotos)
          .insert(
            PendingPhotosCompanion.insert(
              completionId: id,
              bytes: Uint8List.fromList([1]),
              createdAt: 1,
            ),
          );
    }
    await db
        .into(db.syncOutbox)
        .insert(
          SyncOutboxCompanion.insert(
            changeId: 'cambio-c',
            entity: 'taskCompletion',
            rowId: 'c-cola',
            op: 'upsert',
            createdAt: 1,
          ),
        );

    await LocalSession(db).ensureOwner('u1');

    final completados = await db.select(db.taskCompletions).get();
    expect(completados.map((c) => c.id), ['c-cola']);
    expect((await db.select(db.syncOutbox).getSingle()).changeId, 'cambio-c');
    final fotos = await db.select(db.pendingPhotos).get();
    expect(fotos.map((f) => f.completionId).toSet(), {'c-cola', 'c-sin-cola'});
    final s = await _estado(db);
    expect((s.ownerUserId, s.cursor, s.schemaVersion), ('u1', 0, 6));
    expect(s.generation, isNot('g-antes'));
  });

  test(
    'un cambio de versión avisa a los watch() de las filas borradas',
    () async {
      await LocalSession(db).ensureOwner('u1');
      await _grupo(db, 'con-cola');
      await _grupo(db, 'sin-cola');
      await _enCola(db, 'con-cola');

      final emisiones = <List<String>>[];
      final sub = db
          .select(db.taskGroups)
          .watch()
          .listen((l) => emisiones.add(l.map((g) => g.id).toList()..sort()));
      addTearDown(sub.cancel);
      await pumpEventQueue();
      expect(emisiones.last, ['con-cola', 'sin-cola']);

      await LocalSession(
        db,
        schemaVersion: kSyncSchemaVersion + 1,
      ).ensureOwner('u1');
      await pumpEventQueue();

      expect(emisiones.last, ['con-cola']);
    },
  );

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

  group('las cuatro entidades sincronizables', () {
    Future<void> filas(String sufijo) async {
      await db
          .into(db.tasks)
          .insert(TasksCompanion.insert(id: 't-$sufijo', title: 'T $sufijo'));
      await db
          .into(db.taskExceptions)
          .insert(
            TaskExceptionsCompanion.insert(
              id: 'e-$sufijo',
              taskId: 't-$sufijo',
              occurrenceDate: '2026-12-01',
              kind: 'SKIP',
            ),
          );
      await db
          .into(db.taskCompletions)
          .insert(
            TaskCompletionsCompanion.insert(
              id: 'c-$sufijo',
              taskId: 't-$sufijo',
              occurrenceDate: '2026-12-01',
              completedAt: 1,
            ),
          );
    }

    Future<void> cola(String entidad, String rowId) => db
        .into(db.syncOutbox)
        .insert(
          SyncOutboxCompanion.insert(
            changeId: 'cambio-$entidad-$rowId',
            entity: entidad,
            rowId: rowId,
            op: 'upsert',
            createdAt: 1,
          ),
        );

    Future<void> alarma(String taskId) => db
        .into(db.scheduledAlarms)
        .insert(
          ScheduledAlarmsCompanion.insert(
            taskId: taskId,
            occurrenceDate: '2026-12-01',
            fireAt: 1,
            title: 'x',
            body: 'y',
          ),
        );

    test('un cambio de versión conserva las filas con cola pendiente de '
        'las cuatro entidades, borra el resto y no toca las alarmas', () async {
      await LocalSession(db).ensureOwner('u1');
      await _grupo(db, 'g-con');
      await _grupo(db, 'g-sin');
      await filas('con');
      await filas('sin');
      await _enCola(db, 'g-con');
      await cola('task', 't-con');
      await cola('taskException', 'e-con');
      await cola('taskCompletion', 'c-con');
      await alarma('t-con');

      await LocalSession(
        db,
        schemaVersion: kSyncSchemaVersion + 1,
      ).ensureOwner('u1');

      expect(await _ids(db), ['g-con']);
      expect((await db.select(db.tasks).get()).map((t) => t.id), ['t-con']);
      expect((await db.select(db.taskExceptions).get()).map((t) => t.id), [
        'e-con',
      ]);
      expect((await db.select(db.taskCompletions).get()).map((t) => t.id), [
        'c-con',
      ]);
      expect(await db.select(db.syncOutbox).get(), hasLength(4));
      expect(await db.select(db.scheduledAlarms).get(), hasLength(1));
    });

    Future<void> fotoPendiente(String completionId) => db
        .into(db.pendingPhotos)
        .insert(
          PendingPhotosCompanion.insert(
            completionId: completionId,
            bytes: Uint8List.fromList([1, 2]),
            createdAt: 1,
          ),
        );

    test('wipeAll vacía también las cuatro tablas nuevas', () async {
      final sesion = LocalSession(db);
      await sesion.ensureOwner('u1');
      await filas('a');
      await alarma('t-a');
      await fotoPendiente('c-a');
      await sesion.wipeAll();

      expect(await db.select(db.pendingPhotos).get(), isEmpty);

      expect(await db.select(db.tasks).get(), isEmpty);
      expect(await db.select(db.taskExceptions).get(), isEmpty);
      expect(await db.select(db.taskCompletions).get(), isEmpty);
      expect(await db.select(db.scheduledAlarms).get(), isEmpty);
    });

    // Guardia (spec 009, T013): las fotos de una cuenta no se suben con otra.
    test('otro dueño vacía las tablas nuevas y las fotos pendientes', () async {
      final sesion = LocalSession(db);
      await sesion.ensureOwner('u1');
      await filas('a');
      await alarma('t-a');
      await fotoPendiente('c-a');
      await sesion.ensureOwner('u2');

      expect(await db.select(db.pendingPhotos).get(), isEmpty);

      expect(await db.select(db.tasks).get(), isEmpty);
      expect(await db.select(db.taskExceptions).get(), isEmpty);
      expect(await db.select(db.taskCompletions).get(), isEmpty);
      expect(await db.select(db.scheduledAlarms).get(), isEmpty);
    });
  });

  group('generación de la base local', () {
    test('la primera vez fija una generación', () async {
      await LocalSession(db).ensureOwner('u1');
      expect((await _estado(db)).generation, isNotEmpty);
    });

    test(
      'el mismo dueño sin cambio de versión conserva la generación',
      () async {
        final sesion = LocalSession(db);
        await sesion.ensureOwner('u1');
        final antes = (await _estado(db)).generation;
        await sesion.ensureOwner('u1');
        expect((await _estado(db)).generation, antes);
      },
    );

    test(
      'borrar y volver a entrar con el mismo usuario cambia la generación',
      () async {
        final sesion = LocalSession(db);
        await sesion.ensureOwner('u1');
        final antes = (await _estado(db)).generation;
        await sesion.wipeAll();
        await sesion.ensureOwner('u1');
        expect((await _estado(db)).generation, isNot(antes));
      },
    );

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
      await db
          .into(db.syncState)
          .insert(
            SyncStateCompanion.insert(
              id: const Value(1),
              ownerUserId: const Value('u1'),
              schemaVersion: kSyncSchemaVersion,
            ),
          );
      expect((await _estado(db)).generation, isNull);
      await LocalSession(db).ensureOwner('u1');
      expect((await _estado(db)).generation, isNotEmpty);
    });
  });

  group('cancelación de alarmas (T019)', () {
    test('otro dueño y wipeAll cancelan; el mismo dueño no', () async {
      var cancelaciones = 0;
      final sesion = LocalSession(
        db,
        cancelAlarms: () async => cancelaciones++,
      );

      await sesion.ensureOwner('u1'); // primera vez: no había dueño
      expect(cancelaciones, 1);
      await sesion.ensureOwner('u1'); // mismo dueño
      expect(cancelaciones, 1);
      await sesion.ensureOwner('u2'); // otro dueño
      expect(cancelaciones, 2);
      await sesion.wipeAll();
      expect(cancelaciones, 3);
    });

    test('si cancelar falla, no se borra nada y se puede reintentar', () async {
      await LocalSession(db).ensureOwner('u1');
      await _grupo(db, 'a');
      var falla = true;
      final sesion = LocalSession(
        db,
        cancelAlarms: () async {
          if (falla) throw StateError('sistema');
        },
      );

      await expectLater(sesion.ensureOwner('u2'), throwsStateError);
      expect(await _ids(db), ['a']);
      expect((await _estado(db)).ownerUserId, 'u1');

      falla = false;
      await sesion.ensureOwner('u2');
      expect(await _ids(db), isEmpty);
    });
  });
}
