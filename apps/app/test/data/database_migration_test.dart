import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/data/local/database.dart';

/// Tablas tal como las creaba la versión 1 del esquema drift.
const _esquemaV1 = [
  'CREATE TABLE task_groups (id TEXT NOT NULL, name TEXT NOT NULL, '
      'color_hex TEXT NOT NULL, icon TEXT NULL, sort_order INTEGER NOT NULL, '
      'version INTEGER NULL, server_seq INTEGER NULL, updated_at INTEGER NULL, '
      'PRIMARY KEY (id))',
  'CREATE TABLE sync_outbox (seq INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
      'change_id TEXT NOT NULL UNIQUE, entity TEXT NOT NULL, '
      'row_id TEXT NOT NULL, op TEXT NOT NULL, base_version INTEGER NULL, '
      'payload TEXT NULL, created_at INTEGER NOT NULL, '
      'attempts INTEGER NOT NULL DEFAULT 0, last_error TEXT NULL)',
  'CREATE TABLE sync_state (id INTEGER NOT NULL, owner_user_id TEXT NULL, '
      'cursor INTEGER NOT NULL DEFAULT 0, schema_version INTEGER NOT NULL, '
      'last_sync_at INTEGER NULL, PRIMARY KEY (id))',
  "INSERT INTO task_groups (id, name, color_hex, sort_order) "
      "VALUES ('a', 'Casa', '#3B82F6', 0)",
  "INSERT INTO sync_state (id, owner_user_id, cursor, schema_version) "
      "VALUES (1, 'u1', 7, 1)",
  'PRAGMA user_version = 1',
];

/// Esquema 2: el 1 más `sync_state.generation`, con un cambio en la cola.
final _esquemaV2 = [
  ..._esquemaV1.where((s) => !s.startsWith('PRAGMA')),
  'ALTER TABLE sync_state ADD COLUMN generation TEXT NULL',
  "UPDATE sync_state SET generation = 'g0'",
  "INSERT INTO sync_outbox (change_id, entity, row_id, op, created_at) "
      "VALUES ('c1', 'taskGroup', 'a', 'upsert', 1)",
  'PRAGMA user_version = 2',
];

/// Esquema 3 completo (el que creaba drift antes de la spec 006), con un grupo
/// y una tarea.
const _esquemaV3 = [
  'CREATE TABLE task_groups (id TEXT NOT NULL, name TEXT NOT NULL, '
      'color_hex TEXT NOT NULL, icon TEXT NULL, sort_order INTEGER NOT NULL, '
      'version INTEGER NULL, server_seq INTEGER NULL, updated_at INTEGER NULL, '
      'PRIMARY KEY (id))',
  'CREATE TABLE tasks (id TEXT NOT NULL, group_id TEXT NULL, '
      'title TEXT NOT NULL, notes TEXT NULL, scheduled_date TEXT NULL, '
      'start_time INTEGER NULL, duration_minutes INTEGER NULL, '
      'alarm_offset_minutes INTEGER NULL, alarm_time INTEGER NULL, '
      'recurrence_type TEXT NULL, recurrence_days TEXT NULL, '
      'recurrence_start_date TEXT NULL, recurrence_end_date TEXT NULL, '
      'version INTEGER NULL, server_seq INTEGER NULL, updated_at INTEGER NULL, '
      'PRIMARY KEY (id))',
  'CREATE TABLE task_exceptions (id TEXT NOT NULL, task_id TEXT NOT NULL, '
      'occurrence_date TEXT NOT NULL, kind TEXT NOT NULL, new_date TEXT NULL, '
      'new_start_time INTEGER NULL, new_duration_minutes INTEGER NULL, '
      'version INTEGER NULL, server_seq INTEGER NULL, updated_at INTEGER NULL, '
      'PRIMARY KEY (id))',
  'CREATE TABLE task_completions (id TEXT NOT NULL, task_id TEXT NOT NULL, '
      'occurrence_date TEXT NOT NULL, completed_at INTEGER NOT NULL, '
      'version INTEGER NULL, server_seq INTEGER NULL, updated_at INTEGER NULL, '
      'PRIMARY KEY (id))',
  'CREATE TABLE scheduled_alarms (notification_id INTEGER NOT NULL PRIMARY KEY '
      'AUTOINCREMENT, task_id TEXT NOT NULL, occurrence_date TEXT NOT NULL, '
      'fire_at INTEGER NOT NULL, title TEXT NOT NULL, body TEXT NOT NULL, '
      'fired_at INTEGER NULL, UNIQUE (task_id, occurrence_date))',
  'CREATE TABLE sync_outbox (seq INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
      'change_id TEXT NOT NULL UNIQUE, entity TEXT NOT NULL, '
      'row_id TEXT NOT NULL, op TEXT NOT NULL, base_version INTEGER NULL, '
      'payload TEXT NULL, created_at INTEGER NOT NULL, '
      'attempts INTEGER NOT NULL DEFAULT 0, last_error TEXT NULL)',
  'CREATE TABLE sync_state (id INTEGER NOT NULL, owner_user_id TEXT NULL, '
      'cursor INTEGER NOT NULL DEFAULT 0, schema_version INTEGER NOT NULL, '
      'last_sync_at INTEGER NULL, generation TEXT NULL, PRIMARY KEY (id))',
  'CREATE INDEX idx_task_groups_order ON task_groups (sort_order, id)',
  'CREATE INDEX idx_tasks_scheduled_date ON tasks (scheduled_date)',
  'CREATE INDEX idx_tasks_recurrence_type ON tasks (recurrence_type)',
  'CREATE INDEX idx_tasks_group_id ON tasks (group_id)',
  'CREATE INDEX idx_task_exceptions_task ON task_exceptions (task_id)',
  'CREATE INDEX idx_task_completions_occurrence '
      'ON task_completions (task_id, occurrence_date)',
  'CREATE INDEX idx_sync_outbox_row ON sync_outbox (entity, row_id)',
  "INSERT INTO task_groups (id, name, color_hex, sort_order) "
      "VALUES ('a', 'Casa', '#3B82F6', 0)",
  "INSERT INTO tasks (id, group_id, title) VALUES ('t', 'a', 'Regar')",
  "INSERT INTO sync_state (id, owner_user_id, cursor, schema_version, "
      "generation) VALUES (1, 'u1', 7, 2, 'g0')",
  'PRAGMA user_version = 3',
];

/// Esquema 4 (el que creaba drift en la spec 006): el 3 más
/// `task_groups.is_visible_in_widget` y `cross_isolate_leases`, con dos
/// completados (uno con un cambio en la cola).
final _esquemaV4 = [
  ..._esquemaV3.where((s) => !s.startsWith('PRAGMA')),
  'ALTER TABLE task_groups ADD COLUMN is_visible_in_widget INTEGER NOT NULL '
      'DEFAULT 1 CHECK (is_visible_in_widget IN (0, 1))',
  'CREATE TABLE cross_isolate_leases (name TEXT NOT NULL, holder TEXT NULL, '
      'expires_at INTEGER NULL, PRIMARY KEY (name))',
  "INSERT INTO task_completions (id, task_id, occurrence_date, completed_at, "
      "version, server_seq, updated_at) "
      "VALUES ('c1', 't', '2026-12-14', 1796000000000, 2, 40, 1796000000000)",
  "INSERT INTO task_completions (id, task_id, occurrence_date, completed_at) "
      "VALUES ('c2', 't', '2026-12-15', 1796100000000)",
  "INSERT INTO sync_outbox (change_id, entity, row_id, op, payload, "
      "created_at) VALUES ('cc2', 'taskCompletion', 'c2', 'upsert', '{}', 1)",
  'PRAGMA user_version = 4',
];

/// Esquema 5 (el que creaba drift en la spec 007): el 4 más
/// `task_completions.points_awarded` y `cup_date` con su índice, y un grupo
/// más con un cambio pendiente en la cola.
final _esquemaV5 = [
  ..._esquemaV4.where((s) => !s.startsWith('PRAGMA')),
  'ALTER TABLE task_completions ADD COLUMN points_awarded INTEGER NULL',
  'ALTER TABLE task_completions ADD COLUMN cup_date TEXT NULL',
  'CREATE INDEX idx_task_completions_cup_date ON task_completions (cup_date)',
  "UPDATE task_completions SET points_awarded = 1, cup_date = '2026-12-14' "
      "WHERE id = 'c1'",
  "INSERT INTO task_groups (id, name, color_hex, sort_order, "
      "is_visible_in_widget, version) VALUES ('b', 'Deporte', '#22C55E', 1, 0, 3)",
  'PRAGMA user_version = 5',
];

/// Esquema 6 (el que creaba drift en la spec 008): el 5 más la privacidad del
/// grupo para los amigos. Con dos completados (c1 confirmado, c2 con su alta en
/// la cola) y el cursor en 7.
final _esquemaV6 = [
  ..._esquemaV5.where((s) => !s.startsWith('PRAGMA')),
  'ALTER TABLE task_groups ADD COLUMN is_visible_to_friends INTEGER NOT NULL '
      'DEFAULT 0 CHECK (is_visible_to_friends IN (0, 1))',
  "ALTER TABLE task_groups ADD COLUMN private_schedule_mode TEXT NOT NULL "
      "DEFAULT 'BUSY'",
  "UPDATE task_groups SET is_visible_to_friends = 1 WHERE id = 'b'",
  'PRAGMA user_version = 6',
];

AppDatabase _abrir(List<String> sql) => AppDatabase(
  NativeDatabase.memory(
    setup: (raw) {
      for (final s in sql) {
        raw.execute(s);
      }
    },
  ),
);

/// Abre el fichero en [schemaVersion] sin ejecutar ninguna migración.
class _SinMigrar extends QueryExecutorUser {
  _SinMigrar(this.schemaVersion);

  @override
  final int schemaVersion;

  @override
  Future<void> beforeOpen(
    QueryExecutor executor,
    OpeningDetails details,
  ) async {}
}

/// Ejecuta [accion] sobre el fichero sin migrarlo. [preparar] corre antes, sobre
/// la conexión recién abierta.
Future<void> _sinMigrar(
  File fichero, {
  List<String> preparar = const [],
  Future<void> Function(QueryExecutor executor)? accion,
  int version = 3,
}) async {
  final executor = NativeDatabase(
    fichero,
    setup: (raw) {
      for (final s in preparar) {
        raw.execute(s);
      }
    },
  );
  await executor.ensureOpen(_SinMigrar(version));
  try {
    await accion?.call(executor);
  } finally {
    await executor.close();
  }
}

/// Fichero nuevo con el esquema 3, ya cerrado, en un directorio temporal.
Future<File> _ficheroV3() async {
  final dir = await Directory.systemTemp.createTemp('taskillo_v3_');
  addTearDown(() => dir.delete(recursive: true));
  final fichero = File('${dir.path}/taskillo.sqlite');
  await _sinMigrar(fichero, preparar: _esquemaV3);
  return fichero;
}

/// Fichero nuevo con el esquema 4, ya cerrado, en un directorio temporal.
Future<File> _ficheroV4() async {
  final dir = await Directory.systemTemp.createTemp('taskillo_v4_');
  addTearDown(() => dir.delete(recursive: true));
  final fichero = File('${dir.path}/taskillo.sqlite');
  await _sinMigrar(fichero, preparar: _esquemaV4, version: 4);
  return fichero;
}

/// Fichero nuevo con el esquema 5, ya cerrado, en un directorio temporal.
Future<File> _ficheroV5() async {
  final dir = await Directory.systemTemp.createTemp('taskillo_v5_');
  addTearDown(() => dir.delete(recursive: true));
  final fichero = File('${dir.path}/taskillo.sqlite');
  await _sinMigrar(fichero, preparar: _esquemaV5, version: 5);
  return fichero;
}

/// Fichero nuevo con el esquema 6, ya cerrado, en un directorio temporal.
Future<File> _ficheroV6() async {
  final dir = await Directory.systemTemp.createTemp('taskillo_v6_');
  addTearDown(() => dir.delete(recursive: true));
  final fichero = File('${dir.path}/taskillo.sqlite');
  await _sinMigrar(fichero, preparar: _esquemaV6, version: 6);
  return fichero;
}

Future<int> _versionDe(AppDatabase db) async {
  final fila = await db.customSelect('PRAGMA user_version').getSingle();
  return fila.read<int>('user_version');
}

/// La misma espera ante bloqueos que la app. De nivel superior para poder
/// enviarla al aislado de la conexión.
// ignore: avoid_dynamic_calls
void _esperarSiOcupada(dynamic db) => db.execute('PRAGMA busy_timeout = 5000');

void main() {
  test(
    'de la versión 1 a la 2 añade la generación y conserva los datos',
    () async {
      final db = _abrir(_esquemaV1);
      addTearDown(db.close);

      final estado = await db.select(db.syncState).getSingle();
      expect(estado.ownerUserId, 'u1');
      expect(estado.cursor, 7);
      expect(estado.generation, isNull);
      expect((await db.select(db.taskGroups).get()).single.id, 'a');

      await db
          .update(db.syncState)
          .write(const SyncStateCompanion(generation: Value('g1')));
      expect((await db.select(db.syncState).getSingle()).generation, 'g1');
    },
  );

  group('de la versión 2 a la 3', () {
    test('conserva grupos, cola y estado, y crea las tablas nuevas', () async {
      final db = _abrir(_esquemaV2);
      addTearDown(db.close);

      expect((await db.select(db.taskGroups).get()).single.id, 'a');
      expect((await db.select(db.syncOutbox).get()).single.changeId, 'c1');
      final estado = await db.select(db.syncState).getSingle();
      expect(estado.cursor, 7);
      expect(estado.generation, 'g0');

      expect(await db.select(db.tasks).get(), isEmpty);
      expect(await db.select(db.taskExceptions).get(), isEmpty);
      expect(await db.select(db.taskCompletions).get(), isEmpty);
      expect(await db.select(db.scheduledAlarms).get(), isEmpty);
    });

    test('las tablas nuevas aceptan filas con los tipos locales', () async {
      final db = _abrir(_esquemaV2);
      addTearDown(db.close);

      await db
          .into(db.tasks)
          .insert(
            TasksCompanion.insert(
              id: 't1',
              title: 'Correr',
              startTime: const Value(9 * 60 + 30),
              recurrenceType: const Value('WEEKLY'),
              recurrenceDays: const Value('[1,4]'),
              recurrenceStartDate: const Value('2026-12-01'),
            ),
          );
      await db
          .into(db.taskExceptions)
          .insert(
            TaskExceptionsCompanion.insert(
              id: 'e1',
              taskId: 't1',
              occurrenceDate: '2026-12-04',
              kind: 'SKIP',
            ),
          );
      await db
          .into(db.taskCompletions)
          .insert(
            TaskCompletionsCompanion.insert(
              id: 'c1',
              taskId: 't1',
              occurrenceDate: '2026-12-01',
              completedAt: 1796000000000,
            ),
          );
      final id = await db
          .into(db.scheduledAlarms)
          .insert(
            ScheduledAlarmsCompanion.insert(
              taskId: 't1',
              occurrenceDate: '2026-12-01',
              fireAt: 1796000000000,
              title: 'Correr',
              body: 'A las 09:30',
            ),
          );
      expect(id, 1);

      final t = await db.select(db.tasks).getSingle();
      expect(t.startTime, 570);
      expect(t.recurrenceDays, '[1,4]');
      expect(t.version, isNull);

      // (task_id, occurrence_date) es único en las alarmas.
      await expectLater(
        db
            .into(db.scheduledAlarms)
            .insert(
              ScheduledAlarmsCompanion.insert(
                taskId: 't1',
                occurrenceDate: '2026-12-01',
                fireAt: 1,
                title: 'x',
                body: 'y',
              ),
            ),
        throwsA(anything),
      );
    });

    test('la migración crea los índices de data-model.md', () async {
      final db = _abrir(_esquemaV2);
      addTearDown(db.close);
      final filas = await db
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'index' "
            "AND name LIKE 'idx_task%'",
          )
          .get();
      final nombres = filas.map((f) => f.read<String>('name')).toSet();
      expect(
        nombres,
        containsAll([
          'idx_tasks_scheduled_date',
          'idx_tasks_recurrence_type',
          'idx_tasks_group_id',
          'idx_task_exceptions_task',
          'idx_task_completions_occurrence',
        ]),
      );
    });

    test('desde la versión 1 también llega a la última', () async {
      final db = _abrir(_esquemaV1);
      addTearDown(db.close);
      expect(await db.select(db.tasks).get(), isEmpty);
      expect((await db.select(db.syncState).getSingle()).generation, isNull);
    });

    test('una base nueva se crea ya en la versión 7', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      expect(db.schemaVersion, 7);
      expect(await db.select(db.pendingPhotos).get(), isEmpty);
      expect(await _versionDe(db), 7);
      expect(await db.select(db.tasks).get(), isEmpty);
      expect(await db.select(db.scheduledAlarms).get(), isEmpty);
      expect(await db.select(db.crossIsolateLeases).get(), isEmpty);
    });
  });

  test(
    'desde la versión 3 (fichero real): los grupos quedan visibles en el '
    'widget, se conservan las tareas y se crea cross_isolate_leases',
    () async {
      final fichero = await _ficheroV3();
      final db = AppDatabase(NativeDatabase(fichero));
      addTearDown(db.close);

      final grupo = await db.select(db.taskGroups).getSingle();
      expect(grupo.name, 'Casa');
      expect(grupo.isVisibleInWidget, isTrue);
      final tarea = await db.select(db.tasks).getSingle();
      expect((tarea.title, tarea.groupId), ('Regar', 'a'));
      expect((await db.select(db.syncState).getSingle()).cursor, 7);

      await db
          .into(db.crossIsolateLeases)
          .insert(CrossIsolateLeasesCompanion.insert(name: 'sync'));
      final arriendo = await db.select(db.crossIsolateLeases).getSingle();
      expect((arriendo.holder, arriendo.expiresAt), (null, null));
      expect(await _versionDe(db), 7);
    },
  );

  test(
    'de la versión 4 a la 5 (fichero real, spec 007): conserva los '
    'completados con la copa y el día nulos y crea el índice por día',
    () async {
      final fichero = await _ficheroV4();
      final db = AppDatabase(NativeDatabase(fichero));
      addTearDown(db.close);

      final completados = await (db.select(
        db.taskCompletions,
      )..orderBy([(c) => OrderingTerm.asc(c.id)])).get();
      expect(completados.map((c) => c.id), ['c1', 'c2']);
      final c1 = completados.first;
      expect(
        (
          c1.taskId,
          c1.occurrenceDate,
          c1.completedAt,
          c1.version,
          c1.serverSeq,
        ),
        ('t', '2026-12-14', 1796000000000, 2, 40),
      );
      for (final c in completados) {
        expect((c.pointsAwarded, c.cupDate), (null, null));
      }
      expect((await db.select(db.syncOutbox).getSingle()).rowId, 'c2');
      expect(
        (await db.select(db.taskGroups).getSingle()).isVisibleInWidget,
        isTrue,
      );
      expect((await db.select(db.syncState).getSingle()).cursor, 7);

      final indice = await db
          .customSelect(
            "SELECT sql FROM sqlite_master WHERE type = 'index' "
            "AND name = 'idx_task_completions_cup_date'",
          )
          .getSingle();
      expect(indice.read<String>('sql'), contains('cup_date'));
      expect(await _versionDe(db), 7);

      // Las columnas nuevas aceptan los valores del servidor.
      await (db.update(
        db.taskCompletions,
      )..where((c) => c.id.equals('c1'))).write(
        const TaskCompletionsCompanion(
          pointsAwarded: Value(1),
          cupDate: Value('2026-12-14'),
        ),
      );
      final leido = await (db.select(
        db.taskCompletions,
      )..where((c) => c.id.equals('c1'))).getSingle();
      expect((leido.pointsAwarded, leido.cupDate), (1, '2026-12-14'));
    },
  );

  // Guardia del principio IX (spec 007): la migración 4 → 5 también es
  // atómica y repetible.
  test('una migración 4 → 5 cortada deja el esquema v4 intacto y el segundo '
      'intento abre', () async {
    final fichero = await _ficheroV4();
    // Una tabla con el nombre del índice nuevo hace fallar el último paso.
    await _sinMigrar(
      fichero,
      version: 4,
      preparar: ['CREATE TABLE idx_task_completions_cup_date (a INTEGER)'],
    );

    final cortada = AppDatabase(NativeDatabase(fichero));
    await expectLater(
      cortada.select(cortada.taskCompletions).get(),
      throwsA(anything),
    );
    await cortada.close();

    await _sinMigrar(
      fichero,
      version: 4,
      accion: (executor) async {
        final version = await executor.runSelect('PRAGMA user_version', []);
        expect(version.single['user_version'], 4);
        final columnas = await executor.runSelect(
          'PRAGMA table_info(task_completions)',
          [],
        );
        expect(
          columnas.map((c) => c['name']),
          isNot(anyOf(contains('points_awarded'), contains('cup_date'))),
        );
        await executor.runCustom('DROP TABLE idx_task_completions_cup_date');
      },
    );

    final db = AppDatabase(NativeDatabase(fichero));
    addTearDown(db.close);
    expect(await db.select(db.taskCompletions).get(), hasLength(2));
    expect(await _versionDe(db), 7);
  });

  test('de la versión 5 a la 6 (fichero real, spec 008): conserva los grupos '
      'con la privacidad por defecto (no visibles, Ocupado)', () async {
    final fichero = await _ficheroV5();
    final db = AppDatabase(NativeDatabase(fichero));
    addTearDown(db.close);

    final grupos = await (db.select(
      db.taskGroups,
    )..orderBy([(g) => OrderingTerm.asc(g.id)])).get();
    expect(
      grupos.map(
        (g) => (
          g.id,
          g.name,
          g.isVisibleInWidget,
          g.version,
          g.isVisibleToFriends,
          g.privateScheduleMode,
        ),
      ),
      [
        ('a', 'Casa', true, null, false, 'BUSY'),
        ('b', 'Deporte', false, 3, false, 'BUSY'),
      ],
    );
    final c1 = await (db.select(
      db.taskCompletions,
    )..where((c) => c.id.equals('c1'))).getSingle();
    expect((c1.pointsAwarded, c1.cupDate), (1, '2026-12-14'));
    expect((await db.select(db.syncOutbox).getSingle()).rowId, 'c2');
    expect((await db.select(db.syncState).getSingle()).cursor, 7);
    expect(await _versionDe(db), 7);

    // Las columnas nuevas aceptan los valores del servidor.
    await (db.update(db.taskGroups)..where((g) => g.id.equals('a'))).write(
      const TaskGroupsCompanion(
        isVisibleToFriends: Value(true),
        privateScheduleMode: Value('HIDDEN'),
      ),
    );
    final a = await (db.select(
      db.taskGroups,
    )..where((g) => g.id.equals('a'))).getSingle();
    expect((a.isVisibleToFriends, a.privateScheduleMode), (true, 'HIDDEN'));
  });

  // Guardia del principio IX (spec 008): la migración 5 → 6 también es
  // atómica y repetible.
  test('una migración 5 → 6 cortada deja el esquema v5 intacto y el segundo '
      'intento abre', () async {
    final fichero = await _ficheroV5();
    // La segunda columna ya existe: falla después de añadir la primera.
    await _sinMigrar(
      fichero,
      version: 5,
      preparar: [
        'ALTER TABLE task_groups ADD COLUMN private_schedule_mode TEXT NULL',
      ],
    );

    final cortada = AppDatabase(NativeDatabase(fichero));
    await expectLater(
      cortada.select(cortada.taskGroups).get(),
      throwsA(anything),
    );
    await cortada.close();

    await _sinMigrar(
      fichero,
      version: 5,
      accion: (executor) async {
        final version = await executor.runSelect('PRAGMA user_version', []);
        expect(version.single['user_version'], 5);
        final columnas = await executor.runSelect(
          'PRAGMA table_info(task_groups)',
          [],
        );
        expect(
          columnas.map((c) => c['name']),
          isNot(contains('is_visible_to_friends')),
        );
        await executor.runCustom(
          'ALTER TABLE task_groups DROP COLUMN private_schedule_mode',
        );
      },
    );

    final db = AppDatabase(NativeDatabase(fichero));
    addTearDown(db.close);
    expect(await db.select(db.taskGroups).get(), hasLength(2));
    expect(await _versionDe(db), 7);
  });

  test('de la versión 6 a la 7 (fichero real, spec 009): conserva los '
      'completados, la cola y el cursor, con la parte social vacía y la tabla '
      'de fotos pendientes', () async {
    final fichero = await _ficheroV6();
    final db = AppDatabase(NativeDatabase(fichero));
    addTearDown(db.close);

    final completados = await (db.select(
      db.taskCompletions,
    )..orderBy([(c) => OrderingTerm.asc(c.id)])).get();
    expect(
      completados.map(
        (c) => (
          c.id,
          c.pointsAwarded,
          c.cupDate,
          c.version,
          c.comment,
          c.publishedAt,
          c.postId,
          c.hasPhoto,
          c.publishPending,
        ),
      ),
      [
        ('c1', 1, '2026-12-14', 2, null, null, null, false, false),
        ('c2', null, null, null, null, null, null, false, false),
      ],
    );
    expect((await db.select(db.syncOutbox).getSingle()).rowId, 'c2');
    expect((await db.select(db.syncState).getSingle()).cursor, 7);
    final b = await (db.select(
      db.taskGroups,
    )..where((g) => g.id.equals('b'))).getSingle();
    expect(b.isVisibleToFriends, isTrue);
    expect(await _versionDe(db), 7);

    // Las columnas y la tabla nuevas aceptan los valores de data-model.md.
    await (db.update(
      db.taskCompletions,
    )..where((c) => c.id.equals('c1'))).write(
      const TaskCompletionsCompanion(
        comment: Value('Hecho'),
        publishedAt: Value(1796000000000),
        postId: Value('p1'),
        hasPhoto: Value(true),
        publishPending: Value(true),
      ),
    );
    await db
        .into(db.pendingPhotos)
        .insert(
          PendingPhotosCompanion.insert(
            completionId: 'c2',
            bytes: Uint8List.fromList([1, 2, 3]),
            createdAt: 1796100000000,
          ),
        );
    final foto = await db.select(db.pendingPhotos).getSingle();
    expect(
      (foto.completionId, foto.attempts, foto.nextAttemptAt),
      ('c2', 0, null),
    );
    expect(foto.bytes, [1, 2, 3]);
    expect(foto.failure, isNull);
    final c1 = await (db.select(
      db.taskCompletions,
    )..where((c) => c.id.equals('c1'))).getSingle();
    expect(
      (c1.comment, c1.publishedAt, c1.postId, c1.hasPhoto, c1.publishPending),
      ('Hecho', 1796000000000, 'p1', true, true),
    );
  });

  // Guardia del principio IX (spec 009): la migración 6 → 7 también es
  // atómica y repetible.
  test('una migración 6 → 7 cortada deja el esquema v6 intacto y el segundo '
      'intento abre', () async {
    final fichero = await _ficheroV6();
    // La última columna ya existe: falla después de añadir las otras y la tabla.
    await _sinMigrar(
      fichero,
      version: 6,
      preparar: [
        'ALTER TABLE task_completions ADD COLUMN publish_pending INTEGER NULL',
      ],
    );

    final cortada = AppDatabase(NativeDatabase(fichero));
    await expectLater(
      cortada.select(cortada.taskCompletions).get(),
      throwsA(anything),
    );
    await cortada.close();

    await _sinMigrar(
      fichero,
      version: 6,
      accion: (executor) async {
        final version = await executor.runSelect('PRAGMA user_version', []);
        expect(version.single['user_version'], 6);
        final columnas = await executor.runSelect(
          'PRAGMA table_info(task_completions)',
          [],
        );
        expect(columnas.map((c) => c['name']), isNot(contains('comment')));
        final tablas = await executor.runSelect(
          "SELECT name FROM sqlite_master WHERE name = 'pending_photos'",
          [],
        );
        expect(tablas, isEmpty);
        await executor.runCustom(
          'ALTER TABLE task_completions DROP COLUMN publish_pending',
        );
      },
    );

    final db = AppDatabase(NativeDatabase(fichero));
    addTearDown(db.close);
    expect(await db.select(db.taskCompletions).get(), hasLength(2));
    expect(await db.select(db.pendingPhotos).get(), isEmpty);
    expect(await _versionDe(db), 7);
  });

  // Guardia del principio IX: en Android la app y el aislado de `workmanager`
  // comparten la base y pueden migrarla a la vez.
  test('dos conexiones abren a la vez un fichero v3 y ninguna falla', () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    addTearDown(
      () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false,
    );

    // Es una carrera: varias rondas, cada una con su fichero.
    for (var ronda = 0; ronda < 5; ronda++) {
      final fichero = await _ficheroV3();
      final bases = [
        for (var i = 0; i < 2; i++)
          AppDatabase(
            NativeDatabase.createInBackground(
              fichero,
              setup: _esperarSiOcupada,
            ),
          ),
      ];
      try {
        final tareas = await Future.wait([
          for (final db in bases) db.select(db.tasks).get(),
        ]);
        expect(tareas.map((t) => t.single.title), ['Regar', 'Regar']);
      } finally {
        for (final db in bases) {
          await db.close();
        }
      }
    }
  });

  // Guardia del principio IX: en modo de diario clásico SQLite puede devolver
  // «database is locked» al momento, sin esperar a `busy_timeout` (fallo
  // intermitente en la CI). Sin espera, un cerrojo ajeno lo provoca siempre.
  for (final (nombre, existente) in [
    ('una migración', true),
    ('una base nueva', false),
  ]) {
    test('$nombre reintenta si otra conexión tiene el cerrojo', () async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      addTearDown(
        () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false,
      );
      final File fichero;
      if (existente) {
        fichero = await _ficheroV3();
      } else {
        final dir = await Directory.systemTemp.createTemp('taskillo_nueva_');
        addTearDown(() => dir.delete(recursive: true));
        fichero = File('${dir.path}/taskillo.sqlite');
      }

      final tomado = Completer<void>();
      final soltar = Completer<void>();
      final ajena = _sinMigrar(
        fichero,
        accion: (executor) async {
          // Abrir la conexión ajena fija la versión: en la base nueva se deja a 0.
          if (!existente) await executor.runCustom('PRAGMA user_version = 0');
          await executor.runCustom('BEGIN IMMEDIATE');
          tomado.complete();
          await soltar.future;
          await executor.runCustom('COMMIT');
        },
      );
      await tomado.future;
      final suelta = Timer(const Duration(milliseconds: 300), soltar.complete);
      addTearDown(suelta.cancel);

      final db = AppDatabase(NativeDatabase.createInBackground(fichero));
      addTearDown(db.close);

      final tareas = await db.select(db.tasks).get();
      expect(tareas, hasLength(existente ? 1 : 0));
      await ajena;
    });
  }

  // Guardia del principio IX: un fallo o la muerte del proceso a mitad no puede
  // dejar la base a medio migrar.
  test('una migración cortada deja el esquema v3 intacto y el segundo intento '
      'abre', () async {
    final fichero = await _ficheroV3();
    // Un índice con el nombre de la tabla nueva hace fallar el segundo paso de
    // la migración 3 a 4.
    await _sinMigrar(
      fichero,
      preparar: ['CREATE INDEX cross_isolate_leases ON tasks (title)'],
    );

    final cortada = AppDatabase(NativeDatabase(fichero));
    await expectLater(cortada.select(cortada.tasks).get(), throwsA(anything));
    await cortada.close();

    await _sinMigrar(
      fichero,
      accion: (executor) async {
        final version = await executor.runSelect('PRAGMA user_version', []);
        expect(version.single['user_version'], 3);
        final columnas = await executor.runSelect(
          'PRAGMA table_info(task_groups)',
          [],
        );
        expect(
          columnas.map((c) => c['name']),
          isNot(contains('is_visible_in_widget')),
        );
        await executor.runCustom('DROP INDEX cross_isolate_leases');
      },
    );

    final db = AppDatabase(NativeDatabase(fichero));
    addTearDown(db.close);
    final grupo = await db.select(db.taskGroups).getSingle();
    expect(grupo.isVisibleInWidget, isTrue);
    expect(await db.select(db.crossIsolateLeases).get(), isEmpty);
  });

  // Guardia del principio IX: lo mismo al crear una base nueva. La app y un
  // motor en segundo plano (widget, avisos) pueden abrirla a la vez el primer
  // día.
  test(
    'dos conexiones crean a la vez una base nueva y ninguna falla',
    () async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      addTearDown(
        () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false,
      );

      for (var ronda = 0; ronda < 5; ronda++) {
        final dir = await Directory.systemTemp.createTemp('taskillo_nueva_');
        addTearDown(() => dir.delete(recursive: true));
        final fichero = File('${dir.path}/taskillo.sqlite');
        final bases = [
          for (var i = 0; i < 2; i++)
            AppDatabase(
              NativeDatabase.createInBackground(
                fichero,
                setup: _esperarSiOcupada,
              ),
            ),
        ];
        try {
          final tareas = await Future.wait([
            for (final db in bases) db.select(db.tasks).get(),
          ]);
          expect(tareas, [isEmpty, isEmpty]);
          expect(await _versionDe(bases.first), 7);
        } finally {
          for (final db in bases) {
            await db.close();
          }
        }
      }
    },
  );

  // Guardia del principio IX: una creación cortada no puede dejar tablas sin
  // versión, que impedirían abrir la base para siempre.
  test(
    'una creación cortada no deja objetos y el segundo intento abre',
    () async {
      final dir = await Directory.systemTemp.createTemp('taskillo_nueva_');
      addTearDown(() => dir.delete(recursive: true));
      final fichero = File('${dir.path}/taskillo.sqlite');
      // Un índice ajeno con el nombre del último índice de la app hace fallar
      // la creación cuando ya están todas las tablas. La versión sigue en 0.
      await _sinMigrar(
        fichero,
        version: 0,
        preparar: [
          'CREATE TABLE ajena (a INTEGER)',
          'CREATE INDEX idx_sync_outbox_row ON ajena (a)',
        ],
      );

      final cortada = AppDatabase(NativeDatabase(fichero));
      await expectLater(cortada.select(cortada.tasks).get(), throwsA(anything));
      await cortada.close();

      await _sinMigrar(
        fichero,
        version: 0,
        accion: (executor) async {
          final objetos = await executor.runSelect(
            'SELECT name FROM sqlite_master',
            [],
          );
          expect(objetos.map((o) => o['name']).toSet(), {
            'ajena',
            'idx_sync_outbox_row',
          });
          await executor.runCustom('DROP TABLE ajena');
        },
      );

      final db = AppDatabase(NativeDatabase(fichero));
      addTearDown(db.close);
      expect(await db.select(db.tasks).get(), isEmpty);
      expect(await db.select(db.crossIsolateLeases).get(), isEmpty);
      expect(await _versionDe(db), 7);
    },
  );
}
