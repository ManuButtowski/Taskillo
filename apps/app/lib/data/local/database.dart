import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

part 'database.g.dart';

/// Espejo local de los grupos vivos del servidor más los creados sin conexión.
/// Sin lápidas: un borrado elimina la fila (data-model.md, "Cliente").
@DataClassName('LocalTaskGroup')
@TableIndex(name: 'idx_task_groups_order', columns: {#sortOrder, #id})
class TaskGroups extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get colorHex => text()();
  TextColumn get icon => text().nullable()();
  IntColumn get sortOrder => integer()();

  /// Última versión conocida del servidor; null = nunca la devolvió.
  IntColumn get version => integer().nullable()();
  IntColumn get serverSeq => integer().nullable()();

  /// Del servidor, ms desde epoch UTC.
  IntColumn get updatedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Cola de cambios pendientes de subir. Solo existe en el cliente.
@TableIndex(name: 'idx_sync_outbox_row', columns: {#entity, #rowId})
class SyncOutbox extends Table {
  IntColumn get seq => integer().autoIncrement()();
  TextColumn get changeId => text().unique()();
  TextColumn get entity => text()();
  TextColumn get rowId => text()();

  /// `upsert` | `delete`.
  TextColumn get op => text()();
  IntColumn get baseVersion => integer().nullable()();

  /// JSON del `*Input`; null en `delete`.
  TextColumn get payload => text().nullable()();
  IntColumn get createdAt => integer()();

  /// > 0 = ya se envió alguna vez: inmutable.
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();
}

/// Una sola fila, `id = 1`.
class SyncState extends Table {
  IntColumn get id => integer()();
  TextColumn get ownerUserId => text().nullable()();
  IntColumn get cursor => integer().withDefault(const Constant(0))();
  IntColumn get schemaVersion => integer()();
  IntColumn get lastSyncAt => integer().nullable()();

  /// Generación de la base local: valor aleatorio nuevo cada vez que se vacía
  /// (cierre de sesión, otro dueño o cambio de versión del esquema). El motor
  /// lo comprueba antes de cada escritura para descartar ciclos de una
  /// generación anterior, aunque el dueño sea el mismo. Null solo en una base
  /// migrada de la versión 1 hasta el siguiente `ensureOwner`.
  TextColumn get generation => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DriftDatabase(tables: [TaskGroups, SyncOutbox, SyncState])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// Fichero `taskillo.sqlite` en el directorio de soporte de la app.
  AppDatabase.abierta() : super(driftDatabase(name: 'taskillo'));

  /// 1: tablas iniciales. 2: `sync_state.generation`.
  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (m, from, to) async {
      if (from < 2) await m.addColumn(syncState, syncState.generation);
    },
  );
}

/// Se cierra con el contenedor de providers.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase.abierta();
  ref.onDispose(db.close);
  return db;
});
