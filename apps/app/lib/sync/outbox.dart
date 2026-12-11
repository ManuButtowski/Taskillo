import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../data/generated/models/sync_entity.dart';
import '../data/generated/models/sync_op.dart';
import '../data/local/database.dart';

/// Cola de cambios del cliente (data-model.md, `sync_outbox`, y research.md
/// R9).
///
/// `enqueueUpsert` y `enqueueDelete` se llaman **dentro de la transacción de
/// quien escribe la fila** (`db.transaction`), para que fila y entrada se
/// guarden o se descarten juntas (FR-004). Cada una abre además su propia
/// transacción, que dentro de otra es un `SAVEPOINT`.
///
/// Compactación (`P` = última entrada de la misma fila con `attempts = 0`):
/// solo se tocan entradas nunca enviadas. Una entrada con `attempts > 0` es
/// inmutable: su `changeId` pudo llegar al servidor y un cambio con el mismo
/// `changeId` se tomaría por duplicado.
///
/// Un `upsert` sobre un `P` con `op = delete` solo se compacta en las
/// entidades con política `revive` ([_reviveEntities]); en las `tombstone`
/// (grupos y tareas) se añade otra entrada.
class Outbox {
  Outbox(this._db, {String Function()? newChangeId, int Function()? nowMs})
    : _newChangeId = newChangeId ?? (() => const Uuid().v7()),
      _nowMs = nowMs ?? (() => DateTime.now().millisecondsSinceEpoch);

  final AppDatabase _db;
  final String Function() _newChangeId;
  final int Function() _nowMs;

  /// Encola la fila nueva o cambiada. [localVersion] es la `version` local de
  /// la fila antes de esta escritura (`null` si el servidor nunca la devolvió);
  /// [payload] es el `toJson()` del `*Input` de la entidad.
  Future<void> enqueueUpsert({
    required SyncEntity entity,
    required String rowId,
    required int? localVersion,
    required Map<String, Object?> payload,
  }) => _db.transaction(() async {
    final p = await _lastUnsent(entity, rowId);
    final json = jsonEncode(payload);

    if (p != null &&
        (p.op == SyncOp.upsert.value || _reviveEntities.contains(entity))) {
      // Conserva seq, change_id y base_version. En las entidades `revive`
      // un `delete` sin enviar pasa a `upsert` (data-model.md, "Cola"): el
      // servidor revive la fila con el mismo id, así que no enviar el
      // `delete` da el mismo resultado.
      await (_db.update(
        _db.syncOutbox,
      )..where((o) => o.seq.equals(p.seq))).write(
        SyncOutboxCompanion(
          op: Value(SyncOp.upsert.value),
          payload: Value(json),
        ),
      );
      return;
    }

    // Sin P, o P es un `delete` pendiente de una entidad `tombstone`: el
    // borrado es definitivo en el servidor y no se resucita; se añade otra.
    await _insert(
      entity: entity,
      rowId: rowId,
      op: SyncOp.upsert,
      baseVersion: localVersion,
      payload: json,
    );
  });

  /// Encola el borrado. [localVersion] es la `version` local de la fila
  /// **leída antes de borrarla** (`null` si nunca llegó del servidor).
  Future<void> enqueueDelete({
    required SyncEntity entity,
    required String rowId,
    required int? localVersion,
  }) => _db.transaction(() async {
    final p = await _lastUnsent(entity, rowId);

    if (p == null) {
      await _insert(
        entity: entity,
        rowId: rowId,
        op: SyncOp.delete,
        baseVersion: localVersion,
        payload: null,
      );
      return;
    }

    if (localVersion == null && !await _hasSent(entity, rowId)) {
      // Nunca llegó al servidor: crear y borrar no sube nada.
      await (_db.delete(
        _db.syncOutbox,
      )..where((o) => o.seq.equals(p.seq))).go();
      return;
    }

    await (_db.update(_db.syncOutbox)..where((o) => o.seq.equals(p.seq))).write(
      SyncOutboxCompanion(
        op: Value(SyncOp.delete.value),
        payload: const Value(null),
      ),
    );
  });

  /// Marca las entradas como enviadas (sube `attempts`). Se llama **antes** de
  /// enviarlas: desde ese momento son inmutables.
  Future<void> markSent(Iterable<int> seqs) async {
    final lista = seqs.toList();
    if (lista.isEmpty) return;
    await (_db.update(_db.syncOutbox)..where((o) => o.seq.isIn(lista))).write(
      SyncOutboxCompanion.custom(
        attempts: _db.syncOutbox.attempts + const Constant(1),
      ),
    );
  }

  /// Si la fila tiene alguna entrada en la cola, enviada o no.
  Future<bool> hasPending(SyncEntity entity, String rowId) async {
    final q = _db.selectOnly(_db.syncOutbox)
      ..addColumns([_db.syncOutbox.seq])
      ..where(_deFila(entity, rowId))
      ..limit(1);
    return (await q.getSingleOrNull()) != null;
  }

  /// Las primeras [limit] entradas de la cola en orden de subida (`seq`),
  /// enviadas o no.
  Future<List<SyncOutboxData>> pending(int limit) =>
      (_db.select(_db.syncOutbox)
            ..orderBy([(o) => OrderingTerm.asc(o.seq)])
            ..limit(limit))
          .get();

  /// Número de entradas en la cola ahora mismo.
  Future<int> count() async {
    final n = _db.syncOutbox.seq.count();
    final q = _db.selectOnly(_db.syncOutbox)..addColumns([n]);
    return (await q.map((r) => r.read(n) ?? 0).getSingle());
  }

  /// Número de entradas en la cola; emite de nuevo con cada cambio.
  Stream<int> watchPendingCount() {
    final n = _db.syncOutbox.seq.count();
    return (_db.selectOnly(
      _db.syncOutbox,
    )..addColumns([n])).map((r) => r.read(n) ?? 0).watchSingle();
  }

  /// Ids de las tareas con cambios en la cola (marca "Sin subir", FR-021 y
  /// research R13): la propia tarea y el `taskId` de sus completados y
  /// excepciones, **enviados o no**. El motor llama a [markSent] antes del
  /// envío, así que `attempts` no dice si el servidor lo recibió: la marca dura
  /// mientras la entrada exista y se va cuando la respuesta del servidor la
  /// borra, igual que el recuento de [watchPendingCount] (QA del bloque 2,
  /// hallazgo 1). **Solo lectura**: no toca la cola ni el ciclo de
  /// sincronización. Un borrado de completado o de excepción no lleva
  /// `payload` ni deja fila local, así que no marca su tarea.
  Stream<Set<String>> watchPendingTaskIds() {
    final o = _db.syncOutbox;
    final q = _db.selectOnly(o)
      ..addColumns([o.entity, o.rowId, o.payload])
      ..where(
        o.entity.isIn([
          SyncEntity.task.value,
          SyncEntity.taskCompletion.value,
          SyncEntity.taskException.value,
        ]),
      );
    return q.watch().map((filas) {
      final ids = <String>{};
      for (final f in filas) {
        if (f.read(o.entity) == SyncEntity.task.value) {
          ids.add(f.read(o.rowId)!);
          continue;
        }
        final payload = f.read(o.payload);
        if (payload == null) continue;
        final taskId = (jsonDecode(payload) as Map<String, Object?>)['taskId'];
        if (taskId is String) ids.add(taskId);
      }
      return ids;
    });
  }

  Expression<bool> _deFila(SyncEntity entity, String rowId) =>
      _db.syncOutbox.entity.equals(entity.value) &
      _db.syncOutbox.rowId.equals(rowId);

  Future<SyncOutboxData?> _lastUnsent(SyncEntity entity, String rowId) =>
      (_db.select(_db.syncOutbox)
            ..where((o) => _deFila(entity, rowId) & o.attempts.equals(0))
            ..orderBy([(o) => OrderingTerm.desc(o.seq)])
            ..limit(1))
          .getSingleOrNull();

  Future<bool> _hasSent(SyncEntity entity, String rowId) async {
    final q = _db.selectOnly(_db.syncOutbox)
      ..addColumns([_db.syncOutbox.seq])
      ..where(
        _deFila(entity, rowId) & _db.syncOutbox.attempts.isBiggerThanValue(0),
      )
      ..limit(1);
    return (await q.getSingleOrNull()) != null;
  }

  Future<void> _insert({
    required SyncEntity entity,
    required String rowId,
    required SyncOp op,
    required int? baseVersion,
    required String? payload,
  }) => _db
      .into(_db.syncOutbox)
      .insert(
        SyncOutboxCompanion.insert(
          changeId: _newChangeId(),
          entity: entity.value,
          rowId: rowId,
          op: op.value,
          baseVersion: Value(baseVersion),
          payload: Value(payload),
          createdAt: _nowMs(),
        ),
      );
}

/// Entidades con política `revive` en el servidor (decisiones de la 003): un
/// `upsert` sobre una fila borrada la revive con el mismo id.
const _reviveEntities = {SyncEntity.taskException, SyncEntity.taskCompletion};

final outboxProvider = Provider<Outbox>(
  (ref) => Outbox(ref.watch(appDatabaseProvider)),
);

/// Tareas con cambios sin subir (marca "Sin subir" de la fila, T011).
final pendingTaskIdsProvider = StreamProvider<Set<String>>(
  (ref) => ref.watch(outboxProvider).watchPendingTaskIds(),
);
