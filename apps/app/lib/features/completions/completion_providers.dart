// Providers del completado social (spec 009, T015): repositorio de las rutas de §2, subida de fotos
// pendientes y avisos. La subida y el aviso "no se publicó" cuelgan de los ciclos de sincronización
// en primer plano (`completionSyncWatcherProvider`, que crea el planificador al pedir un ciclo).
import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskillo/core/fallo_de_red.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/features/auth/auth_providers.dart';
import 'package:taskillo/features/completions/completion_social_repository.dart';
import 'package:taskillo/features/completions/pending_photos.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/sync/sync_engine.dart';

String? _sessionUserId(Ref ref) => switch (ref.read(sessionProvider)) {
  SessionActive(:final user) => user.id,
  _ => null,
};

final completionSocialRepositoryProvider = Provider<CompletionSocialRepository>(
  (ref) => CompletionSocialRepository(
    dio: ref.watch(dioProvider),
    db: ref.watch(appDatabaseProvider),
    sessionUserId: () => _sessionUserId(ref),
    hayRed: ref.watch(hayRedProvider),
    now: ref.watch(clockProvider),
  ),
);

final pendingPhotoUploaderProvider = Provider<PendingPhotoUploader>(
  (ref) => PendingPhotoUploader(
    db: ref.watch(appDatabaseProvider),
    repository: ref.watch(completionSocialRepositoryProvider),
    sessionUserId: () => _sessionUserId(ref),
    now: ref.watch(clockProvider),
  ),
);

/// Avisos del completado social para la interfaz (foto descartada, "no se
/// publicó"). Solo en memoria; se vacían al cambiar de sesión.
final completionNoticesProvider =
    NotifierProvider<CompletionNotices, List<String>>(CompletionNotices.new);

class CompletionNotices extends Notifier<List<String>> {
  @override
  List<String> build() {
    // Otra sesión, otra lista: los avisos de una cuenta no salen en otra.
    ref.watch(sessionProvider.select(_userOf));
    return const [];
  }

  static String? _userOf(SessionState s) =>
      s is SessionActive ? s.user.id : null;

  void addAll(Iterable<String> notices) {
    if (notices.isEmpty) return;
    state = [...state, ...notices];
  }

  /// Quita el primero (ya enseñado).
  void dismissFirst() {
    if (state.isNotEmpty) state = state.sublist(1);
  }
}

/// Texto de contracts/api.md §6 cuando una intención de publicar vuelve sin
/// publicar.
String notPublishedText(String taskTitle) =>
    '«$taskTitle» no se publicó: su grupo ya no es visible para tus amigos.';

/// Tras cada ciclo de sincronización con éxito: avisa de las intenciones de
/// publicar que el servidor no publicó y sube las fotos pendientes. Las
/// intenciones se apuntan al crear el vigilante y al empezar cada ciclo (antes
/// de que llegue la respuesta del `push`). Residuo: un ciclo de segundo plano de
/// Android con la app cerrada no avisa de "no se publicó".
final completionSyncWatcherProvider = Provider<void>((ref) {
  final engine = ref.watch(syncEngineProvider);
  final db = ref.watch(appDatabaseProvider);
  final watched = <String>{};
  var disposed = false;

  Future<void> remember() async {
    final rows = await (db.select(
      db.taskCompletions,
    )..where((c) => c.publishPending.equals(true))).get();
    watched.addAll(rows.map((c) => c.id));
  }

  Future<List<String>> notPublished() async {
    if (watched.isEmpty) return const [];
    final rows = await (db.select(
      db.taskCompletions,
    )..where((c) => c.id.isIn(watched))).get();
    final texts = <String>[];
    final present = rows.map((c) => c.id).toSet();
    watched.removeWhere((id) => !present.contains(id));
    for (final c in rows) {
      if (c.publishPending) continue;
      watched.remove(c.id);
      if (c.publishedAt != null) continue;
      final t = await (db.select(
        db.tasks,
      )..where((x) => x.id.equals(c.taskId))).getSingleOrNull();
      texts.add(notPublishedText(t?.title ?? 'La tarea'));
    }
    return texts;
  }

  Future<void> afterSync() async {
    final texts = await notPublished();
    await ref.read(pendingPhotoUploaderProvider).uploadDue();
    final photos = await ref.read(pendingPhotoUploaderProvider).takeNotices();
    if (disposed) return;
    ref.read(completionNoticesProvider.notifier).addAll([
      ...texts,
      ...photos.map((n) => n.message),
    ]);
  }

  void guard(Future<void> Function() f) => unawaited(
    f().catchError((Object e) {
      debugPrint('completados: pasada fallida (${e.runtimeType})');
    }),
  );

  guard(remember);
  final sub = engine.events.listen((e) {
    switch (e.kind) {
      case SyncCycleEventKind.started:
        guard(remember);
      case SyncCycleEventKind.succeeded:
        guard(afterSync);
      case SyncCycleEventKind.failed:
        break;
    }
  });
  ref.onDispose(() {
    disposed = true;
    sub.cancel();
  });
});
