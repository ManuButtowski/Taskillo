// Mi completado en lo social: publicar, retirar, comentario y foto (spec 009, T015; contracts/api.md
// §2 y §6; research R2). Son rutas REST con red, nunca la cola de sincronización: sin red, "Necesitas
// conexión" y nada cambia. Cada ruta devuelve la `TaskCompletionRow` nueva, que se escribe en drift
// solo si sigue siendo la misma época:
//
// - la sesión es de la misma cuenta que al pedir y la base local tiene el mismo dueño y la misma
//   generación (`sync_state`; cerrar sesión, cambiar de cuenta o vaciar la base cambian la generación:
//   como el hallazgo 6 de la 008);
// - el completado no tiene cambios en la cola (manda lo local hasta que suba);
// - el completado sigue en local y no tiene ya una versión más nueva (llegada por el `pull`).
//
// Si no, la respuesta se descarta: el `pull` siguiente trae la fila buena.

import 'package:dio/dio.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show debugPrint, immutable;
import 'package:taskillo/core/errores.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/social/comment_text.dart';
import 'package:taskillo/features/auth/auth_repository.dart';
import 'package:taskillo/sync/retry_after.dart';
import 'package:taskillo/sync/sync_entities.dart';

/// Error de una ruta del completado social con el texto que se enseña (§6).
@immutable
class CompletionSocialException implements Exception {
  const CompletionSocialException(
    this.code,
    this.message, {
    this.status,
    this.retryAfter,
  });

  /// Código de la API, `network`, `unreachable`, `not_synced`, `no_session` o
  /// `unknown`.
  final String code;

  /// Texto para la interfaz; nunca lleva datos de la respuesta.
  final String message;
  final int? status;

  /// Espera que pidió el servidor (`Retry-After` de un `429` o un `503`).
  final Duration? retryAfter;

  /// Se puede volver a intentar más tarde tal cual: sin red, ocupado, cuota o
  /// servidor con fallos.
  bool get retryLater =>
      code == 'network' ||
      code == 'unreachable' ||
      code == 'rate_limited' ||
      code == 'photo_quota' ||
      code == 'photos_unavailable' ||
      code == 'internal_error' ||
      (status ?? 0) >= 500;

  @override
  String toString() => 'CompletionSocialException($code)';
}

const textoNecesitasConexion = 'Necesitas conexión para esto.';

/// Texto de §6 para [e].
String completionSocialErrorText(AuthException e) {
  if (e.code == 'network' || e.code == 'unreachable') {
    return textoNecesitasConexion;
  }
  return switch (e.code) {
    'group_not_visible' =>
      'El grupo de esta tarea no es visible para tus amigos.',
    'invalid_photo' => 'La foto no es una imagen válida.',
    'payload_too_large' => 'La foto es demasiado grande.',
    'photo_quota' =>
      'Has llegado al máximo de 20 fotos en 24 horas. Se subirá más tarde.',
    'photos_unavailable' =>
      'Las fotos no están disponibles ahora. Se subirá más tarde.',
    _ => textoDeError(e),
  };
}

/// Dueño y generación de la base local al pedir.
typedef _Epoch = ({String userId, String generation});

/// Tiempo máximo para enviar la foto (`PUT …/photo`).
const kPhotoSendTimeout = Duration(seconds: 90);

/// Tiempo máximo esperando la respuesta de la subida.
const kPhotoReceiveTimeout = Duration(seconds: 30);

class CompletionSocialRepository {
  CompletionSocialRepository({
    required this._dio,
    required this._db,
    required this._sessionUserId,
    this._hayRed,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final Dio _dio;
  final AppDatabase _db;

  /// Cuenta de la sesión activa; null sin sesión.
  final String? Function() _sessionUserId;
  final Future<bool> Function()? _hayRed;
  final DateTime Function() _now;

  static const _adapter = TaskCompletionAdapter();

  static String _ruta(String completionId, String recurso) =>
      '/me/completions/${Uri.encodeComponent(completionId)}/$recurso';

  /// Publica en el timeline (`409 group_not_visible` sin un grupo visible).
  Future<void> publish(String completionId) => _mutate(
    completionId,
    () => _dio.put<Object?>(_ruta(completionId, 'publication')),
  );

  /// Retira la publicación (borra me gusta, comentarios y la foto).
  Future<void> unpublish(String completionId) => _mutate(
    completionId,
    () => _dio.delete<Object?>(_ruta(completionId, 'publication')),
  );

  /// Cambia el comentario; se envía normalizado (vacío = null).
  Future<void> setComment(String completionId, String? comment) => _mutate(
    completionId,
    () => _dio.put<Object?>(
      _ruta(completionId, 'comment'),
      data: CompletionCommentRequest(
        comment: normalizeOutgoingComment(
          comment,
          maxLength: kCompletionCommentMax,
        ),
      ).toJson(),
    ),
  );

  /// Sube la foto ya comprimida (WebP).
  Future<void> uploadPhoto(String completionId, Uint8List webp) => _mutate(
    completionId,
    () => _dio.put<Object?>(
      _ruta(completionId, 'photo'),
      data: webp,
      // Tiempos propios de la subida (T031), no del cliente global: una subida
      // colgada no deja la pasada esperando. Agotados = "sin red" (reintentar).
      options: Options(
        contentType: 'image/webp',
        sendTimeout: kPhotoSendTimeout,
        receiveTimeout: kPhotoReceiveTimeout,
      ),
    ),
  );

  /// Quita la foto.
  Future<void> removePhoto(String completionId) => _mutate(
    completionId,
    () => _dio.delete<Object?>(_ruta(completionId, 'photo')),
  );

  /// URL firmada (300 s) de la foto de mi completado. No escribe nada.
  Future<PhotoUrl> photoUrl(String completionId) async {
    await _epochFor(completionId);
    final r = await _send(
      () => _dio.get<Object?>(_ruta(completionId, 'photo')),
    );
    try {
      return PhotoUrl.fromJson(r.data! as Map<String, Object?>);
    } on Object catch (e) {
      debugPrint('completado: respuesta ilegible (${e.runtimeType})');
      throw CompletionSocialException(
        'unknown',
        textoDeError(const AuthException('unknown', '')),
      );
    }
  }

  // ---------------------------------------------------------------------------

  Future<void> _mutate(
    String completionId,
    Future<Response<Object?>> Function() request,
  ) async {
    final epoch = await _epochFor(completionId);
    final r = await _send(request);
    final TaskCompletionRow row;
    try {
      row = CompletionResponse.fromJson(r.data! as Map<String, Object?>)
          .taskCompletion!;
    } on Object catch (e) {
      debugPrint('completado: respuesta ilegible (${e.runtimeType})');
      throw CompletionSocialException(
        'unknown',
        textoDeError(const AuthException('unknown', '')),
      );
    }
    await _writeIfSameEpoch(epoch, row);
  }

  /// Época actual si hay sesión de la cuenta dueña de la base y el completado
  /// ya está en el servidor; si no, lanza sin llamar a la API.
  Future<_Epoch> _epochFor(String completionId) async {
    final epoch = await _currentEpoch();
    if (epoch == null) {
      throw const CompletionSocialException(
        'no_session',
        'Tu sesión ha caducado. Inicia sesión de nuevo.',
      );
    }
    final c = await (_db.select(
      _db.taskCompletions,
    )..where((t) => t.id.equals(completionId))).getSingleOrNull();
    if (c == null || c.version == null) {
      throw const CompletionSocialException(
        'not_synced',
        textoNecesitasConexion,
      );
    }
    return epoch;
  }

  Future<_Epoch?> _currentEpoch() async {
    final user = _sessionUserId();
    if (user == null) return null;
    final s = await (_db.select(
      _db.syncState,
    )..where((t) => t.id.equals(1))).getSingleOrNull();
    if (s == null || s.ownerUserId != user || s.generation == null) return null;
    return (userId: user, generation: s.generation!);
  }

  Future<Response<Object?>> _send(
    Future<Response<Object?>> Function() request,
  ) async {
    try {
      return await request();
    } on DioException catch (e) {
      final api = await apiExceptionOf(e, _hayRed);
      throw CompletionSocialException(
        api.code,
        completionSocialErrorText(api),
        status: api.status,
        retryAfter: esperaDeRetryAfter(
          e,
          _now(),
          estados: const {429, 503},
          maximo: kPhotoRetryAfterMaximo,
        ),
      );
    }
  }

  Future<void> _writeIfSameEpoch(_Epoch epoch, TaskCompletionRow row) =>
      _db.transaction(() async {
        if (await _currentEpoch() != epoch) return;
        final pending =
            await (_db.select(_db.syncOutbox)..where(
                  (o) =>
                      o.entity.equals(_adapter.entity.value) &
                      o.rowId.equals(row.id),
                ))
                .get();
        if (pending.isNotEmpty) return;
        final local = await (_db.select(
          _db.taskCompletions,
        )..where((t) => t.id.equals(row.id))).getSingleOrNull();
        if (local == null || (local.version ?? 0) > row.version) return;
        await _adapter.upsertLocal(_db, row);
      });
}
