import 'package:dio/dio.dart';

import '../data/local/database.dart';
import 'outbox.dart';
import 'sync_entities.dart';

/// Motor de sincronización del cliente (research.md R9).
class SyncEngine {
  SyncEngine({
    required AppDatabase db,
    required Outbox outbox,
    required Dio dio,
    List<SyncEntityAdapter> adapters = defaultSyncAdapters,
    void Function(String message)? log,
    int Function()? nowMs,
  });

  static const pushBatchSize = 100;
  static const maxPullPages = 50;

  Future<void> sync() => throw UnimplementedError();

  void requestSync() => throw UnimplementedError();
}
