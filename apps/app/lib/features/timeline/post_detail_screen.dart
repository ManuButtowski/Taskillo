// Detalle de una publicación (spec 009, T020; research R9; FR-014, FR-015, FR-019):
// `/social/publicaciones/:postId` en compacto y medio, y panel derecho de Social en amplio. La
// tarjeta, los comentarios en orden con autor y hora, "Borrar" solo con `canDelete` (con
// confirmación) y el campo para escribir: contador 0/500, conserva el texto si falla, no duplica
// con un doble toque (la clave de idempotencia del borrador, T026 y T034) y no deja enviar un
// texto sin caracteres visibles (T028). Una publicación que ya no está: "Esta publicación ya no
// está disponible." y vuelta atrás.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/core/breakpoints.dart';
import 'package:taskillo/data/generated/models/post_comment.dart';
import 'package:taskillo/data/generated/models/timeline_post.dart';
import 'package:taskillo/domain/clock_time.dart';
import 'package:taskillo/domain/social/comment_text.dart';
import 'package:taskillo/features/social/social_repository.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/shared/ui/app_icons.dart';
import 'package:taskillo/shared/ui/app_notice.dart';
import 'package:taskillo/shared/ui/initials_avatar.dart';
import 'package:taskillo/shared/ui/section_header.dart';
import 'package:taskillo/shared/ui/top_bar.dart';

import 'post_card.dart';
import 'timeline_providers.dart';
import 'timeline_view.dart';

/// Texto de una publicación que ya no está (§6).
const textoPublicacionNoDisponible = 'Esta publicación ya no está disponible.';

class PostDetailScreen extends StatelessWidget {
  const PostDetailScreen({super.key, required this.postId});

  final String postId;

  @override
  Widget build(BuildContext context) => Scaffold(
    key: const Key('pantalla-publicacion'),
    appBar: const TopBar(title: 'Publicación', leading: BackButton()),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: anchoMaximoDeLista),
          child: PostDetailView(
            postId: postId,
            onGone: () {
              if (context.canPop()) context.pop();
            },
          ),
        ),
      ),
    ),
  );
}

/// Detalle de [postId]; [onGone] cuando deja de estar (404, ocultar o
/// bloquear): la pantalla vuelve atrás y el panel se cierra.
class PostDetailView extends ConsumerStatefulWidget {
  const PostDetailView({super.key, required this.postId, required this.onGone});

  final String postId;
  final VoidCallback onGone;

  @override
  ConsumerState<PostDetailView> createState() => _PostDetailViewState();
}

class _PostDetailViewState extends ConsumerState<PostDetailView> {
  final _campo = TextEditingController();
  final _foco = FocusNode();
  var _enviando = false;
  String? _error;
  var _avisadoNoDisponible = false;

  String get _id => widget.postId;

  @override
  void initState() {
    super.initState();
    _campo.text = ref.read(commentDraftsProvider.notifier).draftOf(_id).text;
  }

  @override
  void dispose() {
    _campo.dispose();
    _foco.dispose();
    super.dispose();
  }

  /// Lleva el cambio de la publicación al timeline, si está abierto (sin
  /// crearlo: sería otra petición).
  void _alTimeline(TimelinePost p) {
    final owner = ref.read(timelineOwnerProvider);
    if (owner == null || !ref.read(timelineSourceProvider(owner).exists)) {
      return;
    }
    ref.read(timelineSourceProvider(owner).notifier).replacePost(p);
  }

  void _fuera() {
    final owner = ref.read(timelineOwnerProvider);
    if (owner != null && ref.read(timelineSourceProvider(owner).exists)) {
      ref.read(timelineSourceProvider(owner).notifier).removePost(_id);
    }
    widget.onGone();
  }

  void _aviso(String texto) {
    final m = ScaffoldMessenger.maybeOf(context);
    m?.hideCurrentSnackBar();
    m?.showSnackBar(SnackBar(content: Text(texto), persist: false));
  }

  PostSource _fuente(String owner) =>
      ref.read(postSourceProvider((owner: owner, postId: _id)).notifier);

  PostCommentsSource _comentarios(String owner) => ref.read(
    postCommentsSourceProvider((owner: owner, postId: _id)).notifier,
  );

  Future<void> _meGusta(String owner) async {
    try {
      await _fuente(owner).toggleLike();
    } on SocialException catch (e) {
      if (e.code == 'not_found') return _noDisponible();
      if (mounted) _aviso(e.message);
    }
    final p = ref.read(postProvider(_id)).value;
    if (p != null) _alTimeline(p);
  }

  void _noDisponible() {
    if (_avisadoNoDisponible || !mounted) return;
    _avisadoNoDisponible = true;
    _aviso(textoPublicacionNoDisponible);
    _fuera();
  }

  Future<void> _enviar(String owner) async {
    // Un doble toque en el mismo fotograma no envía dos veces: la marca se
    // pone antes del primer `await`.
    if (_enviando) return;
    final texto = normalizeOutgoingComment(
      _campo.text,
      maxLength: kPostCommentMax,
    );
    if (texto == null) return;
    setState(() {
      _enviando = true;
      _error = null;
    });
    try {
      await _comentarios(owner).send();
      if (!mounted) return;
      _campo.clear();
      _fuente(owner).adjustCommentCount(1);
      final p = ref.read(postProvider(_id)).value;
      if (p != null) _alTimeline(p);
    } on SocialException catch (e) {
      // El texto se conserva para volver a intentarlo.
      if (e.code == 'not_found') return _noDisponible();
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  Future<void> _borrar(String owner, PostComment c) async {
    final ok =
        await showDialog<bool>(
          context: context,
          builder: (d) => AlertDialog(
            title: const Text('¿Borrar el comentario?'),
            content: const Text('Se borrará para todos.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(d, false),
                child: const Text('Cancelar'),
              ),
              TextButton(
                key: const Key('confirmar-borrar-comentario'),
                onPressed: () => Navigator.pop(d, true),
                child: const Text('Borrar'),
              ),
            ],
          ),
        ) ??
        false;
    if (!ok) return;
    try {
      await _comentarios(owner).delete(c.commentId);
      _fuente(owner).adjustCommentCount(-1);
      final p = ref.read(postProvider(_id)).value;
      if (p != null) _alTimeline(p);
    } on SocialException catch (e) {
      if (mounted) _aviso(e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final owner = ref.watch(timelineOwnerProvider);
    final publicacion = ref.watch(postProvider(_id));
    if (owner == null) return const SizedBox.shrink();
    if (publicacion.hasError && !publicacion.isLoading) {
      final e = publicacion.error;
      if (e is SocialException && e.code == 'not_found') {
        WidgetsBinding.instance.addPostFrameCallback((_) => _noDisponible());
        return const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(textoPublicacionNoDisponible),
          ),
        );
      }
      final sinRed =
          e is SocialException &&
          (e.code == 'network' || e.code == 'unreachable');
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AppNotice(
            key: const Key('publicacion-error'),
            kind: sinRed ? NoticeKind.warning : NoticeKind.error,
            message: sinRed
                ? textoTimelineSinRed
                : e is SocialException
                ? e.message
                : 'No se ha podido cargar la publicación.',
            actionLabel: 'Reintentar',
            onAction: () =>
                ref.invalidate(postSourceProvider((owner: owner, postId: _id))),
          ),
        ],
      );
    }
    final p = publicacion.value;
    if (p == null) return const Center(child: CircularProgressIndicator());

    final comentarios = ref.watch(postCommentsProvider(_id));
    final fuente = _fuente(owner);
    final puedeEnviar =
        !_enviando &&
        normalizeOutgoingComment(_campo.text, maxLength: kPostCommentMax) !=
            null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            key: const Key('publicacion-lista'),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            children: [
              PostCard(
                post: p,
                actions: accionesDeTarjeta(
                  context,
                  ref,
                  owner,
                  p,
                  onLike: () => _meGusta(owner),
                  onPhotoFailed: () async {
                    try {
                      await fuente.renewPhoto();
                    } on SocialException catch (e) {
                      if (e.code == 'not_found') _noDisponible();
                    }
                  },
                  onComments: _foco.requestFocus,
                  afterRemoved: widget.onGone,
                ),
              ),
              const SizedBox(height: 16),
              const SectionHeader('Comentarios'),
              ..._listaDeComentarios(owner, comentarios),
            ],
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_error != null) ...[
                AppNotice(
                  key: const Key('comentario-error'),
                  kind: NoticeKind.error,
                  message: _error!,
                ),
                const SizedBox(height: 8),
              ],
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('comentario-campo'),
                      controller: _campo,
                      focusNode: _foco,
                      maxLength: kPostCommentMax,
                      minLines: 1,
                      maxLines: 5,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        hintText: 'Escribe un comentario',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (t) {
                        ref
                            .read(commentDraftsProvider.notifier)
                            .setText(_id, t);
                        setState(() {});
                      },
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    key: const Key('comentario-enviar'),
                    tooltip: 'Enviar',
                    onPressed: puedeEnviar ? () => _enviar(owner) : null,
                    icon: _enviando
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(AppIcons.send),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _listaDeComentarios(
    String owner,
    AsyncValue<CommentsFeed> comentarios,
  ) {
    if (comentarios.hasError && !comentarios.isLoading) {
      final e = comentarios.error;
      return [
        AppNotice(
          key: const Key('comentarios-error'),
          kind: NoticeKind.error,
          message: e is SocialException
              ? e.message
              : 'No se han podido cargar los comentarios.',
          actionLabel: 'Reintentar',
          onAction: () => ref.invalidate(
            postCommentsSourceProvider((owner: owner, postId: _id)),
          ),
        ),
      ];
    }
    final feed = comentarios.value;
    if (feed == null) {
      return const [
        Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (feed.items.isEmpty) {
      return [
        Padding(
          key: const Key('comentarios-vacio'),
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text(
            'Sin comentarios todavía.',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ];
    }
    return [
      for (final c in feed.items)
        _Comentario(
          comment: c,
          onDelete: c.canDelete ? () => _borrar(owner, c) : null,
        ),
      if (feed.hasMore)
        Center(
          child: TextButton(
            key: const Key('comentarios-mas'),
            onPressed: () async {
              try {
                await _comentarios(owner).loadMore();
              } on SocialException catch (e) {
                if (mounted) _aviso(e.message);
              }
            },
            child: const Text('Ver más comentarios'),
          ),
        ),
    ];
  }
}

class _Comentario extends ConsumerWidget {
  const _Comentario({required this.comment, required this.onDelete});

  final PostComment comment;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = Theme.of(context);
    final c = comment;
    final zona = ref.watch(userTimeZoneProvider);
    final hoy = localDateIn(zona, ref.watch(clockProvider)());
    final dia = localDateIn(zona, c.createdAt);
    final hora = formatClockTime(localMinuteIn(zona, c.createdAt));
    final cuando =
        '${textoDeDiaDePublicacion(dia.toString(), hoy)} a las $hora';
    return Padding(
      key: Key('comentario-${c.commentId}'),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InitialsAvatar(c.author.displayName, size: 32),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      c.author.displayName,
                      style: tema.textTheme.titleSmall,
                    ),
                    Text(
                      cuando,
                      style: tema.textTheme.bodySmall!.copyWith(
                        color: tema.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(c.body, style: tema.textTheme.bodyMedium),
              ],
            ),
          ),
          if (onDelete != null)
            TextButton(
              key: Key('comentario-borrar-${c.commentId}'),
              onPressed: onDelete,
              child: const Text('Borrar'),
            ),
        ],
      ),
    );
  }
}
