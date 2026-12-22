// Fotos pendientes de subir (spec 009, T015; research R9; data-model.md "Base local drift v7"). La foto
// se guarda ya comprimida en `pending_photos` y se sube tras cada ciclo de sincronización con éxito en
// primer plano (`completionSyncWatcherProvider`), cuando el completado ya está en el servidor (tiene
// `version`):
//
// - `429`/`503`/sin red/servidor con fallos → se reintenta, respetando `Retry-After` o con una espera
//   que crece con los intentos;
// - `422`/`413` (`invalid`) o `404` (`gone`, el completado ya no existe) → se descarta y queda el aviso;
// - más de 7 días sin subir (`expired`) → se descarta y queda el aviso.
//
// Un descarte vacía los bytes y deja la fila con `failure` hasta que se avisa ([takeNotices] la borra:
// un aviso por foto). Guardia: solo sube una sesión de la cuenta dueña de la base local (la misma regla
// de época que el repositorio); al cambiar de dueño `_borrarTodo` vacía la tabla.
import 'dart:async';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show debugPrint, immutable;
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/features/completions/completion_social_repository.dart';

/// A los 7 días una foto sin subir se descarta.
const Duration kPendingPhotoMaxAge = Duration(days: 7);

/// Aviso de una foto descartada.
@immutable
class PendingPhotoNotice {
  const PendingPhotoNotice({
    required this.completionId,
    required this.taskTitle,
    required this.failure,
  });

  final String completionId;

  /// Título de la tarea, o "una tarea" si ya no está en local.
  final String taskTitle;

  /// `expired`, `invalid` o `gone`.
  final String failure;

  /// Texto de contracts/api.md §6.
  String get message => failure == 'gone'
      ? 'No se pudo subir la foto de «$taskTitle».'
      : 'No se pudo subir la foto de «$taskTitle». La publicación sigue, sin foto.';
}

class PendingPhotoUploader {
  PendingPhotoUploader({
    required this._db,
    required this._repository,
    required this._sessionUserId,
    required this._now,
  });

  final AppDatabase _db;
  final CompletionSocialRepository _repository;
  final String? Function() _sessionUserId;
  final DateTime Function() _now;

  Future<void>? _running;

  /// Guarda [webp] (ya comprimido) para [completionId]; sustituye la anterior.
  Future<void> save(String completionId, Uint8List webp) => _db
      .into(_db.pendingPhotos)
      .insertOnConflictUpdate(
        PendingPhotosCompanion.insert(
          completionId: completionId,
          bytes: webp,
          createdAt: _now().millisecondsSinceEpoch,
          attempts: const Value(0),
          nextAttemptAt: const Value(null),
          failure: const Value(null),
        ),
      );

  /// Sube las que tocan. Si ya hay una pasada en curso, espera a esa.
  Future<void> uploadDue() => _running ??= _upload().whenComplete(() {
    _running = null;
  });

  Future<void> _upload() async {
    if (!await _ownerSession()) return;
    final rows = await (_db.select(_db.pendingPhotos)
          ..where((p) => p.failure.isNull())
          ..orderBy([(p) => OrderingTerm.asc(p.createdAt)]))
        .get();
    for (final p in rows) {
      final now = _now();
      if (now.millisecondsSinceEpoch - p.createdAt >
          kPendingPhotoMaxAge.inMilliseconds) {
        await _discard(p.completionId, 'expired');
        continue;
      }
      if ((p.nextAttemptAt ?? 0) > now.millisecondsSinceEpoch) continue;
      final c = await (_db.select(
        _db.taskCompletions,
      )..where((t) => t.id.equals(p.completionId))).getSingleOrNull();
      if (c == null) {
        await _discard(p.completionId, 'gone');
        continue;
      }
      // Aún no está en el servidor: la sube un ciclo posterior.
      if (c.version == null) continue;
      if (!await _ownerSession()) return;
      try {
        await _repository.uploadPhoto(p.completionId, p.bytes);
        await (_db.delete(_db.pendingPhotos)..where(
              (x) =>
                  x.completionId.equals(p.completionId) &
                  x.createdAt.equals(p.createdAt),
            ))
            .go();
      } on CompletionSocialException catch (e) {
        switch (e.code) {
          case 'invalid_photo' || 'payload_too_large' || 'validation_error':
            await _discard(p.completionId, 'invalid');
          case 'not_found':
            await _discard(p.completionId, 'gone');
          case 'not_synced':
            break;
          case _ when e.retryLater:
            await _retryLater(p, e.retryAfter);
            // Sin red o con el servidor ocupado, las demás tampoco subirían.
            return;
          default:
            // Sesión caducada u otro fallo: se queda para la próxima pasada.
            debugPrint('fotos: subida aplazada (${e.code})');
            return;
        }
      }
    }
  }

  /// Avisos pendientes; cada uno sale una sola vez.
  Future<List<PendingPhotoNotice>> takeNotices() => _db.transaction(() async {
    final rows = await (_db.select(
      _db.pendingPhotos,
    )..where((p) => p.failure.isNotNull())).get();
    final notices = <PendingPhotoNotice>[];
    for (final p in rows) {
      final c = await (_db.select(
        _db.taskCompletions,
      )..where((t) => t.id.equals(p.completionId))).getSingleOrNull();
      final t = c == null
          ? null
          : await (_db.select(
              _db.tasks,
            )..where((x) => x.id.equals(c.taskId))).getSingleOrNull();
      notices.add(
        PendingPhotoNotice(
          completionId: p.completionId,
          taskTitle: t?.title ?? 'una tarea',
          failure: p.failure!,
        ),
      );
      await (_db.delete(
        _db.pendingPhotos,
      )..where((x) => x.completionId.equals(p.completionId))).go();
    }
    return notices;
  });

  /// Hay sesión y es la de la cuenta dueña de la base local.
  Future<bool> _ownerSession() async {
    final user = _sessionUserId();
    if (user == null) return false;
    final s = await (_db.select(
      _db.syncState,
    )..where((t) => t.id.equals(1))).getSingleOrNull();
    return s != null && s.ownerUserId == user;
  }

  Future<void> _discard(String completionId, String failure) =>
      (_db.update(_db.pendingPhotos)
            ..where((p) => p.completionId.equals(completionId)))
          .write(
            PendingPhotosCompanion(
              bytes: Value(Uint8List(0)),
              failure: Value(failure),
            ),
          );

  Future<void> _retryLater(PendingPhoto p, Duration? retryAfter) {
    final attempts = p.attempts + 1;
    // 1, 2, 4… minutos, hasta una hora, si el servidor no dice cuánto.
    final wait =
        retryAfter ?? Duration(minutes: min(60, 1 << min(attempts - 1, 6)));
    return (_db.update(
      _db.pendingPhotos,
    )..where((x) => x.completionId.equals(p.completionId))).write(
      PendingPhotosCompanion(
        attempts: Value(attempts),
        nextAttemptAt: Value(_now().add(wait).millisecondsSinceEpoch),
      ),
    );
  }
}
