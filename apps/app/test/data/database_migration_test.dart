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

void main() {
  test('de la versión 1 a la 2 añade la generación y conserva los datos',
      () async {
    final db = AppDatabase(NativeDatabase.memory(setup: (raw) {
      for (final sql in _esquemaV1) {
        raw.execute(sql);
      }
    }));
    addTearDown(db.close);

    final estado = await db.select(db.syncState).getSingle();
    expect(estado.ownerUserId, 'u1');
    expect(estado.cursor, 7);
    expect(estado.generation, isNull);
    expect((await db.select(db.taskGroups).get()).single.id, 'a');

    await db.update(db.syncState).write(
          const SyncStateCompanion(generation: Value('g1')),
        );
    expect((await db.select(db.syncState).getSingle()).generation, 'g1');
  });
}
