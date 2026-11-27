import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/generated/models/sync_entity.dart';
import '../data/local/database.dart';

/// Cola de cambios del cliente (data-model.md, `sync_outbox`).
class Outbox {
  Outbox(this._db, {String Function()? newChangeId, int Function()? nowMs});

  // ignore: unused_field
  final AppDatabase _db;

  Future<void> enqueueUpsert({
    required SyncEntity entity,
    required String rowId,
    required int? localVersion,
    required Map<String, Object?> payload,
  }) => throw UnimplementedError();

  Future<void> enqueueDelete({
    required SyncEntity entity,
    required String rowId,
    required int? localVersion,
  }) => throw UnimplementedError();

  Future<void> markSent(Iterable<int> seqs) => throw UnimplementedError();

  Future<bool> hasPending(SyncEntity entity, String rowId) =>
      throw UnimplementedError();

  Future<List<SyncOutboxData>> pending(int limit) => throw UnimplementedError();

  Stream<int> watchPendingCount() => throw UnimplementedError();
}

final outboxProvider = Provider<Outbox>(
  (ref) => Outbox(ref.watch(appDatabaseProvider)),
);
