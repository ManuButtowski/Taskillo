// Datos y dobles del timeline para los tests de pantalla (spec 009, T019 a T021): publicaciones en
// JSON como las de la API y un repositorio en memoria que anota lo que se le pide.
import 'dart:async';

import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/features/social/social_repository.dart';
import 'package:taskillo/features/timeline/timeline_repository.dart';

const idBeto = '00000000-0000-4000-8000-0000000000b0';
const idCarla = '00000000-0000-4000-8000-0000000000c0';

/// Una publicación como la manda la API.
TimelinePost publicacion(
  String id, {
  String autor = 'Beto',
  String autorId = idBeto,
  String tarea = 'Salir a correr',
  String? grupo = 'Deporte',
  String? color = '#22C55E',
  String? comentario,
  String? foto,
  int likes = 0,
  bool liked = false,
  int comentarios = 0,
  bool mia = false,
  String completedAt = '2026-12-17T07:42:10.123Z',
  String completedOn = '2026-12-17',
}) => TimelinePost.fromJson({
  'postId': id,
  'author': {
    'userId': autorId,
    'username': autor.toLowerCase(),
    'displayName': autor,
  },
  'taskTitle': tarea,
  'groupName': grupo,
  'colorHex': grupo == null ? null : color,
  'completedAt': completedAt,
  'completedOn': completedOn,
  'publishedAt': completedAt,
  'comment': comentario,
  'photo': foto == null
      ? null
      : {'url': foto, 'expiresAt': '2026-12-17T08:47:12.000Z'},
  'likeCount': likes,
  'likedByMe': liked,
  'commentCount': comentarios,
  'isMine': mia,
});

/// Un comentario como lo manda la API.
PostComment comentario(
  String id, {
  String autor = 'Carla',
  bool mio = false,
  String texto = 'Bien hecho',
  bool canDelete = false,
  String createdAt = '2026-12-17T08:00:00.000Z',
}) => PostComment.fromJson({
  'commentId': id,
  'author': {
    'username': autor.toLowerCase(),
    'displayName': autor,
    'isMe': mio,
  },
  'body': texto,
  'createdAt': createdAt,
  'canDelete': canDelete,
});

/// Repositorio del timeline en memoria. [paginas] por cursor (`null` es la
/// primera); [error] hace fallar `timeline`.
class TimelineRepoFalso implements TimelineRepository {
  TimelineRepoFalso({
    Map<String?, TimelineResponse>? paginas,
    this.error,
    Map<String, TimelinePost>? publicaciones,
    Map<String, List<PostComment>>? comentarios,
  }) : paginas = paginas ?? {},
       publicaciones = publicaciones ?? {},
       comentarios = comentarios ?? {};

  final Map<String?, TimelineResponse> paginas;
  final Map<String, TimelinePost> publicaciones;
  final Map<String, List<PostComment>> comentarios;
  Object? error;

  /// Si no es nulo, `setLike` espera a que se complete.
  Completer<void>? likeRetenido;

  /// Si no es nulo, `addComment` espera a que se complete.
  Completer<void>? comentarioRetenido;

  /// Si no es nulo, `addComment` lo lanza.
  Object? errorAlComentar;

  final llamadas = <String>[];
  final enviados = <({String postId, String body, String clientId})>[];

  @override
  Future<TimelineResponse> timeline({String? cursor, int limit = 20}) async {
    llamadas.add('timeline $cursor');
    final e = error;
    if (e != null) throw e;
    return paginas[cursor] ??
        TimelineResponse.fromJson({'items': <Object?>[], 'nextCursor': null});
  }

  @override
  Future<TimelinePost> post(String postId) async {
    llamadas.add('post $postId');
    final p = publicaciones[postId];
    if (p != null) return p;
    for (final pag in paginas.values) {
      for (final q in pag.items) {
        if (q.postId == postId) return q;
      }
    }
    throw const SocialException(
      'not_found',
      'Esta publicación ya no está disponible.',
      status: 404,
    );
  }

  @override
  Future<LikeState> setLike(String postId, {required bool liked}) async {
    llamadas.add('like $postId $liked');
    await likeRetenido?.future;
    return LikeState.fromJson({'liked': liked, 'likeCount': liked ? 1 : 0});
  }

  @override
  Future<void> hide(String postId) async => llamadas.add('hide $postId');

  @override
  Future<CommentsResponse> comments(
    String postId, {
    String? cursor,
    int limit = 50,
  }) async {
    llamadas.add('comments $postId');
    return CommentsResponse.fromJson({
      'items': [for (final c in comentarios[postId] ?? []) c.toJson()],
      'nextCursor': null,
    });
  }

  @override
  Future<PostComment> addComment(
    String postId, {
    required String body,
    required String clientId,
  }) async {
    llamadas.add('addComment $postId');
    enviados.add((postId: postId, body: body, clientId: clientId));
    await comentarioRetenido?.future;
    final e = errorAlComentar;
    if (e != null) throw e;
    final c = comentario(
      'n${enviados.length}',
      autor: 'Yo',
      mio: true,
      texto: body,
      canDelete: true,
    );
    comentarios.putIfAbsent(postId, () => []).add(c);
    return c;
  }

  @override
  Future<void> deleteComment(String postId, String commentId) async {
    llamadas.add('deleteComment $postId $commentId');
    comentarios[postId]?.removeWhere((c) => c.commentId == commentId);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

TimelineResponse pagina(List<TimelinePost> items, {String? siguiente}) =>
    TimelineResponse.fromJson({
      'items': [for (final p in items) p.toJson()],
      'nextCursor': siguiente,
    });

/// Repositorio social que solo anota los bloqueos.
class SocialRepoFalso implements SocialRepository {
  final bloqueados = <String>[];

  @override
  Future<void> block(String userId) async => bloqueados.add(userId);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
