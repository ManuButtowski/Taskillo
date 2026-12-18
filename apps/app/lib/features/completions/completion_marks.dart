// Parte social de los completados en la base local (spec 009, T017 y T018; research R9): el
// completado de cada ocurrencia, si está publicado o pendiente de publicar y si tiene foto
// pendiente de subir. Lo leen la ficha, la fila de la lista y el historial, sin red.

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/features/auth/auth_providers.dart';

/// Estado de publicación de un completado (FR-004).
enum PublishState {
  /// Sin publicar ni intención de publicar.
  none,

  /// Con intención de publicar que aún no ha confirmado el servidor.
  pending,

  /// Publicado en el timeline.
  published,
}

PublishState publishStateOf(LocalTaskCompletion c) => c.publishedAt != null
    ? PublishState.published
    : c.publishPending
    ? PublishState.pending
    : PublishState.none;

/// Completados locales por tarea.
class CompletionIndex {
  CompletionIndex(Iterable<LocalTaskCompletion> rows) {
    for (final c in rows) {
      _byTask.putIfAbsent(c.taskId, () => []).add(c);
    }
  }

  static final empty = CompletionIndex(const []);

  final _byTask = <String, List<LocalTaskCompletion>>{};

  /// El completado de [occurrence] de [task] (como `CupMarks.forOccurrence`):
  /// en una no recurrente, el primero; en una recurrente, el de su fecha
  /// original. `null` si no está completada.
  LocalTaskCompletion? forOccurrence(LocalTask task, Occurrence? occurrence) {
    final filas = _byTask[task.id];
    if (filas == null || filas.isEmpty) return null;
    if (task.recurrenceType == null) {
      return filas.reduce((a, b) => a.completedAt <= b.completedAt ? a : b);
    }
    if (occurrence == null) return null;
    final fecha = occurrence.occurrenceDate.toString();
    for (final c in filas) {
      if (c.occurrenceDate == fecha) return c;
    }
    return null;
  }
}

/// Completados de la base local; se recalcula con cada cambio.
final completionIndexProvider = StreamProvider.autoDispose<CompletionIndex>((
  ref,
) {
  final db = ref.watch(appDatabaseProvider);
  return db.select(db.taskCompletions).watch().map(CompletionIndex.new);
});

/// Ids de los completados con foto pendiente de subir (sin leer los bytes).
final pendingPhotoIdsProvider = StreamProvider.autoDispose<Set<String>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final q = db.selectOnly(db.pendingPhotos)
    ..addColumns([db.pendingPhotos.completionId]);
  return q.watch().map(
    (filas) => {for (final f in filas) f.read(db.pendingPhotos.completionId)!},
  );
});

/// Bytes de la foto pendiente de [completionId] (WebP ya comprimido), o `null`.
final pendingPhotoBytesProvider = StreamProvider.autoDispose
    .family<Uint8List?, String>((ref, completionId) {
      final db = ref.watch(appDatabaseProvider);
      return (db.select(db.pendingPhotos)
            ..where((p) => p.completionId.equals(completionId)))
          .watchSingleOrNull()
          .map((p) => p?.bytes);
    });

/// Ajustes de la cuenta que deciden lo que ofrece la ficha.
typedef SocialFlags = ({bool socialEnabled, bool photosEnabled});

/// Lo social y las fotos de la cuenta de la sesión. Sin sesión activa, lo social
/// apagado y las fotos disponibles.
final socialFlagsProvider = Provider<SocialFlags>((ref) {
  final s = ref.watch(sessionProvider);
  return s is SessionActive
      ? (
          socialEnabled: s.user.socialEnabled,
          photosEnabled: s.user.photosEnabled,
        )
      : (socialEnabled: false, photosEnabled: true);
});
