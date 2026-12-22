// Providers del timeline (spec 009, T016; research R9; FR-013). Todo vive en memoria: nada del
// timeline, las publicaciones o los comentarios se escribe en drift ni en `shared_preferences`.
//
// Dueño en la clave (lección del hallazgo 1 del cierre de la 008): cada dato sale de una fuente
// `…SourceProvider` autoDispose cuya clave lleva el usuario de la sesión, y las vistas leen el
// provider público, que solo mira la fuente de la sesión actual. Al salir o cambiar de cuenta, la
// fuente anterior se queda sin oyentes y se desecha; la cuenta nueva empieza sin valor (ni cargando
// ni con error enseña nada de la anterior). Para refrescar se invalida la fuente.
//
// - Timeline: páginas acumuladas con su cursor; me gusta optimista que se corrige con la respuesta (o
//   se deshace si falla); una URL de foto caducada se renueva una vez con `GET /posts/{id}`.
// - Publicación y comentarios del detalle: sus propias fuentes, con la misma regla.
// - Borrador de comentario por publicación (texto y clave de idempotencia) y publicación elegida en
//   amplio: en memoria, vuelven a vacío al cambiar de sesión.
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:taskillo/core/fallo_de_red.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/domain/social/comment_text.dart';
import 'package:taskillo/features/auth/auth_providers.dart';
import 'package:taskillo/features/social/social_repository.dart';
import 'package:taskillo/features/timeline/timeline_repository.dart';
import 'package:uuid/uuid.dart';

/// Lo social no se reintenta solo (cada intento cuenta para el límite).
Duration? _noRetry(int retryCount, Object error) => null;

const _sinSesion = SocialException(
  'unauthorized',
  'Tu sesión ha caducado. Inicia sesión de nuevo.',
  status: 401,
);

String? _ownerOf(SessionState s) => s is SessionActive ? s.user.id : null;

/// Cuenta de la sesión actual (null sin sesión).
final timelineOwnerProvider = Provider<String?>(
  (ref) => ref.watch(sessionProvider.select(_ownerOf)),
);

final timelineRepositoryProvider = Provider<TimelineRepository>(
  (ref) => TimelineRepository(
    dio: ref.watch(dioProvider),
    hayRed: ref.watch(hayRedProvider),
  ),
);

/// La fuente es de [owner]: si la sesión ya es de otra cuenta (o no hay), no
/// vale.
void _checkOwner(Ref ref, String owner) {
  if (ref.watch(timelineOwnerProvider) != owner) throw _sinSesion;
}

/// Estado de la fuente de la sesión actual; sin sesión, el error de sesión.
AsyncValue<T> _ofSession<T>(
  Ref ref,
  ProviderListenable<AsyncValue<T>> Function(String owner) source,
) {
  final owner = ref.watch(timelineOwnerProvider);
  if (owner == null) return AsyncError<T>(_sinSesion, StackTrace.empty);
  final v = ref.watch(source(owner));
  // Un error al refrescar no enseña los datos de antes (sin red, ningún dato
  // antiguo: FR-013).
  if (v.hasError && !v.isLoading) {
    return AsyncError<T>(v.error!, v.stackTrace ?? StackTrace.empty);
  }
  return v;
}

TimelinePost _withLike(
  TimelinePost p, {
  required bool liked,
  required int count,
}) => TimelinePost.fromJson({
  ...p.toJson(),
  'likedByMe': liked,
  'likeCount': count < 0 ? 0 : count,
});

// --- Timeline ---------------------------------------------------------------

@immutable
class TimelineFeed {
  const TimelineFeed({
    required this.items,
    required this.nextCursor,
    this.loadingMore = false,
  });

  final List<TimelinePost> items;
  final String? nextCursor;
  final bool loadingMore;

  bool get hasMore => nextCursor != null;

  TimelineFeed copyWith({
    List<TimelinePost>? items,
    String? Function()? nextCursor,
    bool? loadingMore,
  }) => TimelineFeed(
    items: items ?? this.items,
    nextCursor: nextCursor == null ? this.nextCursor : nextCursor(),
    loadingMore: loadingMore ?? this.loadingMore,
  );
}

/// Timeline de la sesión actual (lo que leen las vistas).
final timelineProvider = Provider<AsyncValue<TimelineFeed>>(
  (ref) => _ofSession(ref, timelineSourceProvider.call),
);

/// Fuente del timeline de [owner]; se invalida para refrescar.
final timelineSourceProvider = AsyncNotifierProvider.autoDispose
    .family<TimelineSource, TimelineFeed, String>(
      TimelineSource.new,
      retry: _noRetry,
    );

class TimelineSource extends AsyncNotifier<TimelineFeed> {
  TimelineSource(this.owner);

  final String owner;

  /// URLs de foto ya renovadas (una renovación por URL, no por publicación:
  /// T034; una URL nueva que caduca se renueva otra vez, sin bucles).
  final _renewedUrls = <String>{};

  /// Publicaciones con un me gusta en vuelo: los toques siguientes se ignoran.
  final _likeInFlight = <String>{};

  TimelineRepository get _repo => ref.read(timelineRepositoryProvider);

  @override
  Future<TimelineFeed> build() async {
    _checkOwner(ref, owner);
    final repo = ref.watch(timelineRepositoryProvider);
    final page = await repo.timeline();
    return TimelineFeed(items: page.items, nextCursor: page.nextCursor);
  }

  /// Carga la página siguiente y la añade.
  Future<void> loadMore() async {
    final feed = state.value;
    if (feed == null || !feed.hasMore || feed.loadingMore) return;
    state = AsyncData(feed.copyWith(loadingMore: true));
    try {
      final page = await _repo.timeline(cursor: feed.nextCursor);
      if (!ref.mounted) return;
      final seen = feed.items.map((p) => p.postId).toSet();
      state = AsyncData(
        TimelineFeed(
          items: [
            ...feed.items,
            ...page.items.where((p) => !seen.contains(p.postId)),
          ],
          nextCursor: page.nextCursor,
        ),
      );
    } catch (_) {
      if (ref.mounted) state = AsyncData(feed.copyWith(loadingMore: false));
      rethrow;
    }
  }

  /// Me gusta optimista; se corrige con la respuesta o se deshace si falla.
  Future<void> toggleLike(String postId) async {
    if (_likeInFlight.contains(postId)) return;
    final before = _find(postId);
    if (before == null) return;
    _likeInFlight.add(postId);
    try {
      await _toggleLike(postId, before);
    } finally {
      _likeInFlight.remove(postId);
    }
  }

  Future<void> _toggleLike(String postId, TimelinePost before) async {
    final want = !before.likedByMe;
    _replace(
      _withLike(before, liked: want, count: before.likeCount + (want ? 1 : -1)),
    );
    try {
      final r = await _repo.setLike(postId, liked: want);
      if (!ref.mounted) return;
      final now = _find(postId);
      if (now != null) {
        _replace(_withLike(now, liked: r.liked, count: r.likeCount));
      }
    } on SocialException catch (e) {
      if (!ref.mounted) rethrow;
      if (e.code == 'not_found') {
        _remove(postId);
      } else {
        final now = _find(postId);
        if (now != null) {
          _replace(
            _withLike(now, liked: before.likedByMe, count: before.likeCount),
          );
        }
      }
      rethrow;
    }
  }

  /// La URL de la foto caducó: se pide la publicación otra vez (una vez por
  /// URL).
  Future<void> renewPhoto(String postId) async {
    final url = _find(postId)?.photo?.url;
    if (url == null || !_renewedUrls.add(url)) return;
    try {
      final fresh = await _repo.post(postId);
      if (ref.mounted) _replace(fresh);
    } on SocialException catch (e) {
      if (ref.mounted && e.code == 'not_found') _remove(postId);
    }
  }

  /// Oculta la publicación para mí (`POST /posts/{id}/hide`).
  Future<void> hide(String postId) async {
    await _repo.hide(postId);
    if (ref.mounted) _remove(postId);
  }

  /// Cambios hechos desde el detalle (me gusta, comentarios).
  void replacePost(TimelinePost post) => _replace(post);

  /// La publicación ya no está (404 en el detalle, ocultar, bloquear).
  void removePost(String postId) => _remove(postId);

  TimelinePost? _find(String postId) {
    for (final p in state.value?.items ?? const <TimelinePost>[]) {
      if (p.postId == postId) return p;
    }
    return null;
  }

  void _replace(TimelinePost post) {
    final feed = state.value;
    if (feed == null) return;
    state = AsyncData(
      feed.copyWith(
        items: [for (final p in feed.items) p.postId == post.postId ? post : p],
      ),
    );
  }

  void _remove(String postId) {
    final feed = state.value;
    if (feed == null) return;
    state = AsyncData(
      feed.copyWith(
        items: feed.items.where((p) => p.postId != postId).toList(),
      ),
    );
  }
}

// --- Detalle de una publicación ----------------------------------------------

typedef PostKey = ({String owner, String postId});

/// Publicación [postId] para la sesión actual.
final postProvider = Provider.autoDispose
    .family<AsyncValue<TimelinePost>, String>(
      (ref, postId) => _ofSession(
        ref,
        (owner) => postSourceProvider((owner: owner, postId: postId)),
      ),
    );

final postSourceProvider = AsyncNotifierProvider.autoDispose
    .family<PostSource, TimelinePost, PostKey>(PostSource.new, retry: _noRetry);

class PostSource extends AsyncNotifier<TimelinePost> {
  PostSource(this.key);

  final PostKey key;
  final _renewedUrls = <String>{};
  bool _likeInFlight = false;

  TimelineRepository get _repo => ref.read(timelineRepositoryProvider);

  @override
  Future<TimelinePost> build() async {
    _checkOwner(ref, key.owner);
    return ref.watch(timelineRepositoryProvider).post(key.postId);
  }

  /// Me gusta optimista; los toques con una petición en vuelo se ignoran.
  /// Tras la espera se mira `ref.mounted` antes de leer `state` (T034).
  Future<void> toggleLike() async {
    if (_likeInFlight) return;
    final before = state.value;
    if (before == null) return;
    _likeInFlight = true;
    final want = !before.likedByMe;
    state = AsyncData(
      _withLike(before, liked: want, count: before.likeCount + (want ? 1 : -1)),
    );
    final repo = _repo;
    try {
      final r = await repo.setLike(key.postId, liked: want);
      if (!ref.mounted) return;
      final now = state.value;
      if (now != null) {
        state = AsyncData(_withLike(now, liked: r.liked, count: r.likeCount));
      }
    } catch (_) {
      if (ref.mounted) {
        final now = state.value;
        if (now != null) {
          state = AsyncData(
            _withLike(now, liked: before.likedByMe, count: before.likeCount),
          );
        }
      }
      rethrow;
    } finally {
      _likeInFlight = false;
    }
  }

  /// Renueva la URL caducada de la foto, una vez por URL.
  Future<void> renewPhoto() async {
    final url = state.value?.photo?.url;
    if (url == null || !_renewedUrls.add(url)) return;
    final fresh = await _repo.post(key.postId);
    if (ref.mounted) state = AsyncData(fresh);
  }

  /// Ajusta el número de comentarios tras añadir o borrar uno.
  void adjustCommentCount(int delta) {
    final p = state.value;
    if (p == null) return;
    state = AsyncData(
      TimelinePost.fromJson({
        ...p.toJson(),
        'commentCount': (p.commentCount + delta).clamp(0, 1 << 30),
      }),
    );
  }
}

// --- Comentarios del detalle ------------------------------------------------

@immutable
class CommentsFeed {
  const CommentsFeed({required this.items, required this.nextCursor});

  final List<PostComment> items;
  final String? nextCursor;

  bool get hasMore => nextCursor != null;
}

final postCommentsProvider = Provider.autoDispose
    .family<AsyncValue<CommentsFeed>, String>(
      (ref, postId) => _ofSession(
        ref,
        (owner) => postCommentsSourceProvider((owner: owner, postId: postId)),
      ),
    );

final postCommentsSourceProvider = AsyncNotifierProvider.autoDispose
    .family<PostCommentsSource, CommentsFeed, PostKey>(
      PostCommentsSource.new,
      retry: _noRetry,
    );

class PostCommentsSource extends AsyncNotifier<CommentsFeed> {
  PostCommentsSource(this.key);

  final PostKey key;

  TimelineRepository get _repo => ref.read(timelineRepositoryProvider);

  @override
  Future<CommentsFeed> build() async {
    _checkOwner(ref, key.owner);
    final page = await ref
        .watch(timelineRepositoryProvider)
        .comments(key.postId);
    return CommentsFeed(items: page.items, nextCursor: page.nextCursor);
  }

  Future<void> loadMore() async {
    final feed = state.value;
    if (feed == null || !feed.hasMore) return;
    final page = await _repo.comments(key.postId, cursor: feed.nextCursor);
    if (!ref.mounted) return;
    final seen = feed.items.map((c) => c.commentId).toSet();
    state = AsyncData(
      CommentsFeed(
        items: [
          ...feed.items,
          ...page.items.where((c) => !seen.contains(c.commentId)),
        ],
        nextCursor: page.nextCursor,
      ),
    );
  }

  /// Publica el borrador de [key]. Si falla, el borrador se conserva.
  Future<void> send() async {
    final drafts = ref.read(commentDraftsProvider.notifier);
    final draft = drafts.beginAttempt(key.postId);
    final comment = await _repo.addComment(
      key.postId,
      clientId: draft.clientId,
      body: draft.text,
    );
    if (!ref.mounted) return;
    drafts.clear(key.postId);
    final feed = state.value;
    if (feed != null &&
        !feed.items.any((c) => c.commentId == comment.commentId)) {
      state = AsyncData(
        CommentsFeed(
          items: [...feed.items, comment],
          nextCursor: feed.nextCursor,
        ),
      );
    }
  }

  Future<void> delete(String commentId) async {
    await _repo.deleteComment(key.postId, commentId);
    if (!ref.mounted) return;
    final feed = state.value;
    if (feed == null) return;
    state = AsyncData(
      CommentsFeed(
        items: feed.items.where((c) => c.commentId != commentId).toList(),
        nextCursor: feed.nextCursor,
      ),
    );
  }
}

// --- Borradores y publicación elegida (memoria) ------------------------------

/// Borrador de un comentario: el texto y la clave de idempotencia del alta
/// (UUIDv7). La clave se reutiliza en los reintentos del **mismo texto
/// normalizado**; si el texto cambia tras un intento, se toma otra (T034), y
/// tras enviarlo bien el borrador empieza de cero.
@immutable
class CommentDraft {
  const CommentDraft({
    required this.text,
    required this.clientId,
    this.attemptedBody,
  });

  final String text;
  final String clientId;

  /// Texto normalizado del último intento con [clientId] (null sin intentos).
  final String? attemptedBody;
}

final commentDraftsProvider =
    NotifierProvider<CommentDrafts, Map<String, CommentDraft>>(
      CommentDrafts.new,
    );

class CommentDrafts extends Notifier<Map<String, CommentDraft>> {
  static const _uuid = Uuid();

  @override
  Map<String, CommentDraft> build() {
    // Otra sesión, sin borradores.
    ref.watch(timelineOwnerProvider);
    return const {};
  }

  CommentDraft draftOf(String postId) =>
      state[postId] ?? CommentDraft(text: '', clientId: _uuid.v7());

  // sesión: no añade datos de cuenta (lo escribe la interfaz de la sesión actual, sin esperas)
  void setText(String postId, String text) {
    final d = draftOf(postId);
    state = {
      ...state,
      postId: CommentDraft(
        text: text,
        clientId: d.clientId,
        attemptedBody: d.attemptedBody,
      ),
    };
  }

  /// Borrador para enviar ahora, con la clave que toca: la misma si el texto
  /// normalizado es el del intento anterior; otra si cambió.
  // sesión: no añade datos de cuenta (lo llama send antes de su primera espera)
  CommentDraft beginAttempt(String postId) {
    final d = draftOf(postId);
    final body = normalizeOutgoingComment(d.text, maxLength: kPostCommentMax);
    final changed = d.attemptedBody != null && d.attemptedBody != body;
    final next = CommentDraft(
      text: d.text,
      clientId: changed ? _uuid.v7() : d.clientId,
      attemptedBody: body,
    );
    state = {...state, postId: next};
    return next;
  }

  // sesión: no añade datos de cuenta (solo quita un borrador)
  void clear(String postId) {
    state = {...state}..remove(postId);
  }
}

/// Publicación elegida en el ancho amplio (detalle a la derecha).
final selectedPostProvider = NotifierProvider<SelectedPost, String?>(
  SelectedPost.new,
);

class SelectedPost extends Notifier<String?> {
  @override
  String? build() {
    // Al cambiar de sesión vuelve a null.
    ref.watch(timelineOwnerProvider);
    return null;
  }

  // sesión: no añade datos de cuenta (elección síncrona desde la interfaz de la sesión actual)
  void select(String? postId) => state = postId;
}
