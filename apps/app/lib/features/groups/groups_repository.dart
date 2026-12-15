import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../data/generated/models/sync_entity.dart';
import '../../data/generated/models/task_group_input.dart';
import '../../data/local/database.dart';
import '../../sync/outbox.dart';
import '../tasks/tasks_repository.dart';

/// Un dato del grupo no cumple las reglas de la API (data-model.md, `Grupo`).
class GroupValidationException implements Exception {
  GroupValidationException(this.field, this.message);

  /// `name`, `colorHex` o `icon`.
  final String field;
  final String message;

  @override
  String toString() => 'GroupValidationException($field): $message';
}

final _colorRe = RegExp(r'^#[0-9A-Fa-f]{6}$');
final _iconRe = RegExp(r'^[a-z0-9_]{1,50}$');

/// Máximo de caracteres del nombre de un grupo (como la API).
const maxNombreGrupo = 80;

/// Longitud del nombre que cuentan el repositorio y la API (Zod): unidades
/// UTF-16 del nombre ya recortado, no caracteres visibles.
int largoNombreGrupo(String nombre) => nombre.trim().length;

/// Qué hacer con las tareas vivas de un grupo que se borra (research R7).
enum TareasDelGrupo { dejarSinGrupo, borrar }

/// Grupos de tareas sobre la base local. Cada escritura guarda la fila y su
/// entrada en la cola en **una** transacción y, al confirmarse, avisa al
/// motor con [onLocalChange] (FR-004).
class GroupsRepository {
  GroupsRepository(
    this._db,
    this._outbox, {
    required this.onLocalChange,
    String Function()? newId,
    TasksRepository? tasks,
  }) : _newId = newId ?? (() => const Uuid().v7()),
       // Solo se usan sus escrituras de grupo, que no necesitan el reloj.
       _tasks =
           tasks ??
           TasksRepository(
             _db,
             _outbox,
             onLocalChange: onLocalChange,
             today: () => throw StateError('Sin reloj en GroupsRepository'),
             timeZone: () => throw StateError('Sin zona en GroupsRepository'),
           );

  final AppDatabase _db;
  final Outbox _outbox;
  final void Function() onLocalChange;
  final String Function() _newId;
  final TasksRepository _tasks;

  static const _entity = SyncEntity.taskGroup;

  /// Por `sort_order` y, en empate, por `id` (mismo orden en todos los
  /// dispositivos).
  Stream<List<LocalTaskGroup>> watchAll() =>
      (_db.select(_db.taskGroups)..orderBy([
            (g) => OrderingTerm.asc(g.sortOrder),
            (g) => OrderingTerm.asc(g.id),
          ]))
          .watch();

  Future<LocalTaskGroup> create({
    required String name,
    required String colorHex,
    String? icon,
    bool isVisibleInWidget = true,
  }) async {
    final v = _validar(name, colorHex, icon);
    final grupo = await _db.transaction(() async {
      final max = _db.taskGroups.sortOrder.max();
      final fila = await (_db.selectOnly(
        _db.taskGroups,
      )..addColumns([max])).getSingle();
      final sortOrder = (fila.read(max) ?? -1) + 1;
      final id = _newId();
      await _db
          .into(_db.taskGroups)
          .insert(
            TaskGroupsCompanion.insert(
              id: id,
              name: v.name,
              colorHex: v.colorHex,
              icon: Value(v.icon),
              sortOrder: sortOrder,
              isVisibleInWidget: Value(isVisibleInWidget),
            ),
          );
      await _outbox.enqueueUpsert(
        entity: _entity,
        rowId: id,
        localVersion: null,
        payload: _payload(
          v.name,
          v.colorHex,
          v.icon,
          sortOrder,
          isVisibleInWidget,
        ),
      );
      return _porId(id).getSingle();
    });
    onLocalChange();
    return grupo;
  }

  /// Sin [isVisibleInWidget] se conserva el valor guardado.
  Future<void> update(
    String id, {
    required String name,
    required String colorHex,
    required String? icon,
    bool? isVisibleInWidget,
  }) async {
    final v = _validar(name, colorHex, icon);
    await _db.transaction(() async {
      final actual = await _porId(id).getSingleOrNull();
      if (actual == null) throw StateError('El grupo $id no existe');
      final visible = isVisibleInWidget ?? actual.isVisibleInWidget;
      await (_db.update(_db.taskGroups)..where((g) => g.id.equals(id))).write(
        TaskGroupsCompanion(
          name: Value(v.name),
          colorHex: Value(v.colorHex),
          icon: Value(v.icon),
          isVisibleInWidget: Value(visible),
        ),
      );
      await _outbox.enqueueUpsert(
        entity: _entity,
        rowId: id,
        localVersion: actual.version,
        payload: _payload(
          v.name,
          v.colorHex,
          v.icon,
          actual.sortOrder,
          visible,
        ),
      );
    });
    onLocalChange();
  }

  /// [ids] es el orden deseado de **todos** los grupos. Reescribe `sort_order`
  /// (0..n-1) solo en los que cambian de valor.
  Future<void> reorder(List<String> ids) async {
    final cambiado = await _db.transaction(() async {
      final actuales =
          await (_db.select(_db.taskGroups)..orderBy([
                (g) => OrderingTerm.asc(g.sortOrder),
                (g) => OrderingTerm.asc(g.id),
              ]))
              .get();
      final porId = {for (final g in actuales) g.id: g};
      if (ids.length != porId.length ||
          ids.toSet().length != ids.length ||
          !ids.every(porId.containsKey)) {
        throw ArgumentError.value(
          ids,
          'ids',
          'debe contener exactamente los grupos existentes, sin repetir',
        );
      }

      var alguno = false;
      for (var i = 0; i < ids.length; i++) {
        final g = porId[ids[i]]!;
        if (g.sortOrder == i) continue;
        alguno = true;
        await (_db.update(_db.taskGroups)..where((t) => t.id.equals(g.id)))
            .write(TaskGroupsCompanion(sortOrder: Value(i)));
        await _outbox.enqueueUpsert(
          entity: _entity,
          rowId: g.id,
          localVersion: g.version,
          payload: _payload(
            g.name,
            g.colorHex,
            g.icon,
            i,
            g.isVisibleInWidget,
          ),
        );
      }
      return alguno;
    });
    if (cambiado) onLocalChange();
  }

  /// Borra el grupo y, en la **misma** transacción y **antes** que él, escribe
  /// lo que toque con sus tareas vivas (research R7, D18): con
  /// [TareasDelGrupo.dejarSinGrupo] un `upsert` por tarea con `groupId = null`;
  /// con [TareasDelGrupo.borrar] un `delete` por tarea y por excepción. Así la
  /// cola sube las tareas antes que el grupo. Un grupo sin tareas solo escribe
  /// su `delete`.
  Future<void> delete(
    String id, {
    TareasDelGrupo tasks = TareasDelGrupo.dejarSinGrupo,
  }) async {
    final borrado = await _db.transaction(() async {
      final actual = await _porId(id).getSingleOrNull();
      if (actual == null) return false;
      switch (tasks) {
        case TareasDelGrupo.dejarSinGrupo:
          await _tasks.releaseGroupTasks(id);
        case TareasDelGrupo.borrar:
          await _tasks.deleteGroupTasks(id);
      }
      // La versión se lee antes de borrar la fila.
      await (_db.delete(_db.taskGroups)..where((g) => g.id.equals(id))).go();
      await _outbox.enqueueDelete(
        entity: _entity,
        rowId: id,
        localVersion: actual.version,
      );
      return true;
    });
    if (borrado) onLocalChange();
  }

  SimpleSelectStatement<$TaskGroupsTable, LocalTaskGroup> _porId(String id) =>
      _db.select(_db.taskGroups)..where((g) => g.id.equals(id));

  Map<String, Object?> _payload(
    String name,
    String colorHex,
    String? icon,
    int sortOrder,
    bool isVisibleInWidget,
  ) => TaskGroupInput(
    name: name,
    colorHex: colorHex,
    icon: icon,
    sortOrder: sortOrder,
    isVisibleInWidget: isVisibleInWidget,
  ).toJson();

  ({String name, String colorHex, String? icon}) _validar(
    String name,
    String colorHex,
    String? icon,
  ) {
    final n = name.trim();
    if (n.isEmpty || largoNombreGrupo(n) > maxNombreGrupo) {
      throw GroupValidationException(
        'name',
        'El nombre debe tener de 1 a 80 caracteres',
      );
    }
    if (!_colorRe.hasMatch(colorHex)) {
      throw GroupValidationException('colorHex', 'El color debe ser #RRGGBB');
    }
    if (icon != null && !_iconRe.hasMatch(icon)) {
      throw GroupValidationException('icon', 'Icono no válido');
    }
    return (name: n, colorHex: colorHex.toUpperCase(), icon: icon);
  }
}
