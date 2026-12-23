import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ubicacion_base.dart';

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

  /// Se ve en el widget y la notificación de Android (spec 006, FR-007). No
  /// cambia nada de lo que muestra la app.
  BoolColumn get isVisibleInWidget =>
      boolean().withDefault(const Constant(true))();

  /// Privacidad del grupo para los amigos (spec 008, research R5 y R15). Solo
  /// la escribe el servidor (`pull` o la respuesta de `PATCH
  /// /groups/{id}/privacy`); nunca viaja en el `push` del grupo.
  BoolColumn get isVisibleToFriends =>
      boolean().withDefault(const Constant(false))();

  /// Cómo ven los amigos las tareas del grupo si no es visible: `BUSY`
  /// (Ocupado) u `HIDDEN` (no aparecen).
  TextColumn get privateScheduleMode =>
      text().withDefault(const Constant('BUSY'))();

  /// Última versión conocida del servidor; null = nunca la devolvió.
  IntColumn get version => integer().nullable()();
  IntColumn get serverSeq => integer().nullable()();

  /// Del servidor, ms desde epoch UTC.
  IntColumn get updatedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Espejo local de las tareas vivas. Mismos campos que `TaskRow` con los tipos
/// locales de data-model.md: `HH:MM` en minutos del día, días como JSON.
@DataClassName('LocalTask')
@TableIndex(name: 'idx_tasks_scheduled_date', columns: {#scheduledDate})
@TableIndex(name: 'idx_tasks_recurrence_type', columns: {#recurrenceType})
@TableIndex(name: 'idx_tasks_group_id', columns: {#groupId})
class Tasks extends Table {
  TextColumn get id => text()();
  TextColumn get groupId => text().nullable()();
  TextColumn get title => text()();
  TextColumn get notes => text().nullable()();

  /// `YYYY-MM-DD`.
  TextColumn get scheduledDate => text().nullable()();

  /// Minutos del día, 0-1439.
  IntColumn get startTime => integer().nullable()();
  IntColumn get durationMinutes => integer().nullable()();
  IntColumn get alarmOffsetMinutes => integer().nullable()();

  /// Minutos del día, 0-1439.
  IntColumn get alarmTime => integer().nullable()();

  /// `DAILY` | `WEEKLY` | `MONTHLY`.
  TextColumn get recurrenceType => text().nullable()();

  /// JSON, por ejemplo `[1,4]`.
  TextColumn get recurrenceDays => text().nullable()();
  TextColumn get recurrenceStartDate => text().nullable()();
  TextColumn get recurrenceEndDate => text().nullable()();

  /// Del servidor; null = nunca la devolvió.
  IntColumn get version => integer().nullable()();
  IntColumn get serverSeq => integer().nullable()();

  /// Del servidor, ms desde epoch UTC.
  IntColumn get updatedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Excepciones (saltar o mover una ocurrencia) de tareas recurrentes.
@DataClassName('LocalTaskException')
@TableIndex(name: 'idx_task_exceptions_task', columns: {#taskId})
class TaskExceptions extends Table {
  TextColumn get id => text()();
  TextColumn get taskId => text()();
  TextColumn get occurrenceDate => text()();

  /// `SKIP` | `MOVE`.
  TextColumn get kind => text()();
  TextColumn get newDate => text().nullable()();
  IntColumn get newStartTime => integer().nullable()();
  IntColumn get newDurationMinutes => integer().nullable()();

  IntColumn get version => integer().nullable()();
  IntColumn get serverSeq => integer().nullable()();
  IntColumn get updatedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Completados de ocurrencias (una fila por tarea y fecha original).
@DataClassName('LocalTaskCompletion')
@TableIndex(
  name: 'idx_task_completions_occurrence',
  columns: {#taskId, #occurrenceDate},
)
@TableIndex(name: 'idx_task_completions_cup_date', columns: {#cupDate})
class TaskCompletions extends Table {
  TextColumn get id => text()();
  TextColumn get taskId => text()();
  TextColumn get occurrenceDate => text()();

  /// ms desde epoch UTC.
  IntColumn get completedAt => integer()();

  /// Copa que decidió el servidor (0 o 1, spec 007). Null = provisional: el
  /// servidor aún no ha visto el completado.
  IntColumn get pointsAwarded => integer().nullable()();

  /// Día de copas `YYYY-MM-DD`: el del servidor o, en un completado local, el
  /// provisional con la zona del perfil. Null solo en filas anteriores a la
  /// versión 5 hasta que llega el `pull`.
  TextColumn get cupDate => text().nullable()();

  /// Parte social (spec 009, data-model.md "Base local drift v7"). Comentario
  /// del servidor o el escrito al completar.
  TextColumn get comment => text().nullable()();

  /// Momento de la publicación (ms UTC), del servidor; null = no publicado.
  IntColumn get publishedAt => integer().nullable()();

  /// Id de la publicación ("Ver publicación"), del servidor.
  TextColumn get postId => text().nullable()();

  /// El completado tiene foto, del servidor.
  BoolColumn get hasPhoto => boolean().withDefault(const Constant(false))();

  /// Solo local: intención de publicar aún sin respuesta del servidor. Se
  /// apaga al llegar la fila del servidor (`pull` o resultado del `push`).
  BoolColumn get publishPending =>
      boolean().withDefault(const Constant(false))();

  IntColumn get version => integer().nullable()();
  IntColumn get serverSeq => integer().nullable()();
  IntColumn get updatedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Foto de un completado ya comprimida que aún no se ha subido (spec 009,
/// research R9). Solo local: no se sincroniza y se vacía al cambiar de dueño.
/// Una por completado (la última sustituye).
class PendingPhotos extends Table {
  TextColumn get completionId => text()();

  /// WebP ya comprimido (< 280 000 bytes).
  BlobColumn get bytes => blob()();

  /// ms desde epoch; a los 7 días se descarta.
  IntColumn get createdAt => integer()();
  IntColumn get attempts => integer().withDefault(const Constant(0))();

  /// ms desde epoch: espera tras `429`/`503`.
  IntColumn get nextAttemptAt => integer().nullable()();

  /// `expired`, `invalid` o `gone`: pendiente de avisar; se borra al avisar.
  TextColumn get failure => text().nullable()();

  @override
  Set<Column> get primaryKey => {completionId};
}

/// Alarmas programadas en el sistema. Solo local: no se sincroniza.
@DataClassName('LocalScheduledAlarm')
class ScheduledAlarms extends Table {
  /// Id de la notificación del sistema.
  IntColumn get notificationId => integer().autoIncrement()();
  TextColumn get taskId => text()();
  TextColumn get occurrenceDate => text()();

  /// ms desde epoch UTC.
  IntColumn get fireAt => integer()();
  TextColumn get title => text()();
  TextColumn get body => text()();

  /// Escritorio: ms UTC en que ya se mostró; null = pendiente.
  IntColumn get firedAt => integer().nullable()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {taskId, occurrenceDate},
  ];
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

/// Arrendamiento entre motores de Flutter que comparten la base (spec 006,
/// research R4). Solo local, sin datos del usuario: no se sincroniza ni se vacía
/// al cerrar sesión.
@DataClassName('LocalCrossIsolateLease')
class CrossIsolateLeases extends Table {
  /// `refresh`, `sync` o `today`.
  TextColumn get name => text()();

  /// Id aleatorio de quien lo tiene; null = libre.
  TextColumn get holder => text().nullable()();

  /// ms desde epoch; caducado = libre.
  IntColumn get expiresAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {name};
}

@DriftDatabase(
  tables: [
    TaskGroups,
    Tasks,
    TaskExceptions,
    TaskCompletions,
    ScheduledAlarms,
    SyncOutbox,
    SyncState,
    CrossIsolateLeases,
    PendingPhotos,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// Fichero `taskillo.sqlite`: en Windows, en el directorio de soporte de la
  /// app (con migración única desde Documentos, T015); en Android, en el
  /// directorio de datos de la app (sin cambios).
  AppDatabase.abierta()
    : super(
        driftDatabase(
          name: 'taskillo',
          native: const DriftNativeOptions(
            databasePath: rutaBaseLocal,
            setup: _esperarSiOcupada,
          ),
        ),
      );

  /// Apertura desde el segundo plano de Android (T020, research R9-b): misma
  /// base, con `shareAcrossIsolates` y espera ante bloqueos. Ojo: drift avisa de
  /// que `shareAcrossIsolates` no enlaza bases abiertas desde motores de Flutter
  /// independientes (como el de `workmanager`); la protección real frente al
  /// proceso principal es la espera de [_esperarSiOcupada].
  AppDatabase.enSegundoPlano()
    : super(
        driftDatabase(
          name: 'taskillo',
          native: const DriftNativeOptions(
            shareAcrossIsolates: true,
            databasePath: rutaBaseLocal,
            setup: _esperarSiOcupada,
          ),
        ),
      );

  /// 1: tablas iniciales. 2: `sync_state.generation`. 3: tareas, excepciones,
  /// completados y alarmas programadas. 4: `task_groups.is_visible_in_widget` y
  /// `cross_isolate_leases` (spec 006). 5: `task_completions.points_awarded` y
  /// `cup_date` con su índice (spec 007). 6: `task_groups.is_visible_to_friends`
  /// y `private_schedule_mode` (spec 008). 7: parte social del completado y
  /// `pending_photos` (spec 009).
  @override
  int get schemaVersion => 7;

  /// La app y el segundo plano de Android comparten la base y pueden abrirla a
  /// la vez (al crearla y tras actualizar). Por eso la creación y la migración
  /// van enteras en una transacción que toma el cerrojo de escritura antes de
  /// leer la versión: quien llega segundo espera y ya no encuentra nada que
  /// hacer, y un corte a mitad deja la base como estaba.
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => _conCerrojo(() async {
      // Aún no hay tablas que tocar: crear la primera (lleva `IF NOT EXISTS`)
      // toma el cerrojo. Si otra conexión la está creando, espera a que
      // confirme y entonces ya no hace nada.
      await m.createTable(taskGroups);
      if (await _versionActual() >= schemaVersion) return;
      await m.createAll();
      await customStatement('PRAGMA user_version = $schemaVersion');
    }),
    onUpgrade: (m, _, to) => _conCerrojo(() async {
      // No cambia ningún dato: solo toma el cerrojo de escritura.
      await customStatement('UPDATE sync_state SET id = id');
      // La versión que leyó drift al abrir puede haber quedado vieja.
      final from = await _versionActual();
      if (from >= to) return;

      if (from < 2) await m.addColumn(syncState, syncState.generation);
      if (from < 3) {
        await m.createTable(tasks);
        await m.createTable(taskExceptions);
        await m.createTable(taskCompletions);
        await m.createTable(scheduledAlarms);
        await m.createIndex(idxTasksScheduledDate);
        await m.createIndex(idxTasksRecurrenceType);
        await m.createIndex(idxTasksGroupId);
        await m.createIndex(idxTaskExceptionsTask);
        await m.createIndex(idxTaskCompletionsOccurrence);
      }
      if (from < 4) {
        await m.addColumn(taskGroups, taskGroups.isVisibleInWidget);
        await m.createTable(crossIsolateLeases);
      }
      if (from < 5) {
        // Si la tabla se acaba de crear (desde < 3), ya trae las columnas.
        if (from >= 3) {
          await m.addColumn(taskCompletions, taskCompletions.pointsAwarded);
          await m.addColumn(taskCompletions, taskCompletions.cupDate);
        }
        await m.createIndex(idxTaskCompletionsCupDate);
      }
      if (from < 6) {
        await m.addColumn(taskGroups, taskGroups.isVisibleToFriends);
        await m.addColumn(taskGroups, taskGroups.privateScheduleMode);
      }
      if (from < 7) {
        // Si la tabla se acaba de crear (desde < 3), ya trae las columnas.
        if (from >= 3) {
          await m.addColumn(taskCompletions, taskCompletions.comment);
          await m.addColumn(taskCompletions, taskCompletions.publishedAt);
          await m.addColumn(taskCompletions, taskCompletions.postId);
          await m.addColumn(taskCompletions, taskCompletions.hasPhoto);
          await m.addColumn(taskCompletions, taskCompletions.publishPending);
        }
        await m.createTable(pendingPhotos);
      }
      // Drift la fija después, fuera de la transacción: tiene que confirmarse
      // junto con el esquema.
      await customStatement('PRAGMA user_version = $to');
    }),
  );

  /// Transacción de creación o migración, que se repite si la otra conexión
  /// (app o segundo plano) tiene el cerrojo. Con el diario clásico, SQLite
  /// puede fallar con "database is locked" sin esperar a `busy_timeout`. No
  /// deja nada a medias: cada intento es una transacción entera que relee
  /// `user_version`.
  Future<void> _conCerrojo(Future<void> Function() accion) async {
    final espera = Stopwatch()..start();
    while (true) {
      try {
        return await transaction(accion);
      } on Object catch (e) {
        if (!_esBloqueo(e) || espera.elapsed >= _esperaDeMigracion) rethrow;
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  static const _esperaDeMigracion = Duration(seconds: 10);

  /// `SQLITE_BUSY` (5) o `SQLITE_LOCKED` (6), que `drift` envuelve en una
  /// `DriftRemoteException` al venir de otro aislado.
  static bool _esBloqueo(Object e) {
    final texto = e.toString();
    return texto.contains('database is locked') ||
        texto.contains('(code 5)') ||
        texto.contains('(code 6)');
  }

  Future<int> _versionActual() async {
    final fila = await customSelect('PRAGMA user_version').getSingle();
    return fila.read<int>('user_version');
  }
}

/// Con dos conexiones al mismo fichero (app y segundo plano), un escritor espera
/// hasta 5 s a que se libere el bloqueo en lugar de fallar al instante. Recibe
/// la base de `sqlite3` (`CommonDatabase`).
// ignore: avoid_dynamic_calls
void _esperarSiOcupada(dynamic db) => db.execute('PRAGMA busy_timeout = 5000');

/// Se cierra con el contenedor de providers.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase.abierta();
  ref.onDispose(db.close);
  return db;
});
