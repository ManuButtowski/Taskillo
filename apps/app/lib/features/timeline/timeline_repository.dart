// Timeline, publicaciones, me gusta y comentarios (spec 009, T016; contracts/api.md §3, §4 y §6). Rutas
// REST directas con el cliente de la API; este repositorio no toca el disco (FR-013): ni drift ni
// `shared_preferences`. Las respuestas se leen con los modelos generados (estrictos) y los errores se
// traducen con los textos de §6.
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:taskillo/core/errores.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/domain/social/comment_text.dart';
import 'package:taskillo/features/auth/auth_repository.dart';
import 'package:taskillo/features/social/social_repository.dart';

/// Qué se estaba haciendo, para el texto del error.
enum TimelineAction { read, like, comment, other }

/// Texto de §6 para [e].
String timelineErrorText(AuthException e, TimelineAction action) {
  if (e.code == 'network' || e.code == 'unreachable') {
    return action == TimelineAction.read
        ? 'Sin conexión. El timeline no se guarda en el dispositivo.'
        : 'Necesitas conexión para esto.';
  }
  return switch (e.code) {
    'not_found' => 'Esta publicación ya no está disponible.',
    'social_disabled' =>
      'Activa lo social en Privacidad para usar esta función.',
    'validation_error' when action == TimelineAction.comment =>
      'El comentario debe tener entre 1 y 500 caracteres.',
    'rate_limited' when action == TimelineAction.comment =>
      'Has escrito muchos comentarios seguidos. Espera un momento.',
    _ => textoDeError(e),
  };
}

class TimelineRepository {
  TimelineRepository({required this._dio, this._hayRed});

  final Dio _dio;
  final Future<bool> Function()? _hayRed;

  static String _seg(String s) => Uri.encodeComponent(s);

  /// Página del timeline desde [cursor] (null = la más reciente).
  Future<TimelineResponse> timeline({String? cursor, int limit = 20}) => _call(
    TimelineAction.read,
    () => _dio.get<Object?>(
      '/timeline',
      queryParameters: {'limit': limit, 'cursor': ?cursor},
    ),
    (j) => TimelineResponse.fromJson(_map(j)),
  );

  /// Una publicación (también para renovar la URL de su foto).
  Future<TimelinePost> post(String postId) => _call(
    TimelineAction.read,
    () => _dio.get<Object?>('/posts/${_seg(postId)}'),
    (j) => PostResponse.fromJson(_map(j)).post,
  );

  Future<LikeState> setLike(String postId, {required bool liked}) => _call(
    TimelineAction.like,
    () => liked
        ? _dio.put<Object?>('/posts/${_seg(postId)}/like')
        : _dio.delete<Object?>('/posts/${_seg(postId)}/like'),
    (j) => LikeState.fromJson(_map(j)),
  );

  Future<CommentsResponse> comments(
    String postId, {
    String? cursor,
    int limit = 50,
  }) => _call(
    TimelineAction.read,
    () => _dio.get<Object?>(
      '/posts/${_seg(postId)}/comments',
      queryParameters: {'limit': limit, 'cursor': ?cursor},
    ),
    (j) => CommentsResponse.fromJson(_map(j)),
  );

  /// Publica un comentario. [clientId]: clave de idempotencia del borrador.
  /// El texto se normaliza; si queda vacío, no se llama a la API.
  Future<PostComment> addComment(
    String postId, {
    required String clientId,
    required String body,
  }) async {
    final text = normalizeOutgoingComment(body, maxLength: kPostCommentMax);
    if (text == null) {
      throw const SocialException(
        'validation_error',
        'El comentario debe tener entre 1 y 500 caracteres.',
        status: 422,
      );
    }
    return _call(
      TimelineAction.comment,
      () => _dio.post<Object?>(
        '/posts/${_seg(postId)}/comments',
        data: CommentRequest(clientId: clientId, body: text).toJson(),
      ),
      (j) => CommentResponse.fromJson(_map(j)).comment,
    );
  }

  Future<void> deleteComment(String postId, String commentId) => _call(
    TimelineAction.other,
    () => _dio.delete<Object?>(
      '/posts/${_seg(postId)}/comments/${_seg(commentId)}',
    ),
    (_) {},
  );

  Future<void> hide(String postId) => _call(
    TimelineAction.other,
    () => _dio.post<Object?>('/posts/${_seg(postId)}/hide'),
    (_) {},
  );

  // --------------------------------------------------------------------------

  static Map<String, Object?> _map(Object? j) => j! as Map<String, Object?>;

  Future<T> _call<T>(
    TimelineAction action,
    Future<Response<Object?>> Function() request,
    T Function(Object? body) parse,
  ) async {
    final Response<Object?> r;
    try {
      r = await request();
    } on DioException catch (e) {
      final api = await apiExceptionOf(e, _hayRed);
      throw SocialException(
        api.code,
        timelineErrorText(api, action),
        status: api.status,
      );
    }
    try {
      return parse(r.data);
    } on Object catch (e) {
      // Solo el tipo: nunca el cuerpo, que trae datos de otras personas.
      debugPrint('timeline: respuesta ilegible (${e.runtimeType})');
      throw SocialException(
        'unknown',
        textoDeError(const AuthException('unknown', '')),
      );
    }
  }
}
