// Timeline en la pestaña Social (spec 009, T019; research R9; FR-010, FR-013, FR-018): las
// publicaciones de mis amigos, de la más reciente a la más antigua. Carga más al llegar al final y
// se refresca al abrir Social, al volver a primer plano (`socialRefresherProvider`) y tirando hacia
// abajo. Solo en memoria: sin conexión no se enseña ningún dato antiguo.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/breakpoints.dart';
import 'package:taskillo/data/generated/models/timeline_post.dart';
import 'package:taskillo/features/social/requests_screen.dart'
    show confirmarBloqueo;
import 'package:taskillo/features/social/social_providers.dart';
import 'package:taskillo/features/social/social_repository.dart';
import 'package:taskillo/shared/ui/app_icons.dart';
import 'package:taskillo/shared/ui/app_notice.dart';
import 'package:taskillo/shared/ui/empty_state.dart';

import 'post_card.dart';
import 'timeline_providers.dart';

/// Texto sin conexión (§6).
const textoTimelineSinRed =
    'Sin conexión. El timeline no se guarda en el dispositivo.';

/// Texto del timeline vacío (§6).
const textoTimelineVacio =
    'Aquí verás lo que completan tus amigos cuando lo publiquen. Para '
    'publicar, marca «Publicar en el timeline» al completar una tarea de un '
    'grupo visible.';

/// Abre la publicación [postId]: en amplio la elige para el panel derecho; si
/// no, abre su pantalla.
void abrirPublicacion(BuildContext context, WidgetRef ref, String postId) {
  if (windowClassOf(context) == WindowClass.expanded) {
    ref.read(selectedPostProvider.notifier).select(postId);
  } else {
    context.push('/social/publicaciones/$postId');
  }
}

/// Acciones de la tarjeta [p] de la fuente de [owner] (timeline y detalle).
PostCardActions accionesDeTarjeta(
  BuildContext context,
  WidgetRef ref,
  String owner,
  TimelinePost p, {
  required VoidCallback onLike,
  required VoidCallback onPhotoFailed,
  VoidCallback? onOpen,
  VoidCallback? onComments,
  VoidCallback? afterRemoved,
}) {
  void aviso(String texto) {
    final m = ScaffoldMessenger.maybeOf(context);
    m?.hideCurrentSnackBar();
    m?.showSnackBar(SnackBar(content: Text(texto), persist: false));
  }

  return PostCardActions(
    onLike: onLike,
    onPhotoFailed: onPhotoFailed,
    onOpen: onOpen,
    onComments: onComments ?? () => abrirPublicacion(context, ref, p.postId),
    onHide: () async {
      try {
        await ref.read(timelineSourceProvider(owner).notifier).hide(p.postId);
        if (ref.read(selectedPostProvider) == p.postId) {
          ref.read(selectedPostProvider.notifier).select(null);
        }
        afterRemoved?.call();
        aviso('Publicación oculta.');
      } on SocialException catch (e) {
        aviso(e.message);
      }
    },
    onBlock: () async {
      final nombre = p.author.displayName;
      if (!await confirmarBloqueo(context, nombre)) return;
      try {
        await ref.read(socialRepositoryProvider).block(p.author.userId);
        // Fuera todo lo suyo, y lo social al día (amigos y ranking).
        final fuente = ref.read(timelineSourceProvider(owner).notifier);
        for (final q
            in ref.read(timelineSourceProvider(owner)).value?.items ??
                const <TimelinePost>[]) {
          if (q.author.userId == p.author.userId) fuente.removePost(q.postId);
        }
        ref.read(selectedPostProvider.notifier).select(null);
        ref.read(socialRefresherProvider)();
        afterRemoved?.call();
        aviso('Bloqueado.');
      } on SocialException catch (e) {
        aviso(e.message);
      }
    },
  );
}

class TimelineView extends ConsumerWidget {
  const TimelineView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final owner = ref.watch(timelineOwnerProvider);
    final feed = ref.watch(timelineProvider);
    if (owner == null) return const SizedBox.shrink();

    Future<void> refrescar() async {
      ref.invalidate(timelineSourceProvider(owner));
      try {
        await ref.read(timelineSourceProvider(owner).future);
      } on Object {
        // El error se enseña en la lista.
      }
    }

    final Widget contenido;
    if (feed.hasError && !feed.isLoading) {
      final e = feed.error;
      final sinRed =
          e is SocialException &&
          (e.code == 'network' || e.code == 'unreachable');
      contenido = _Mensaje(
        child: AppNotice(
          key: Key(sinRed ? 'timeline-sin-red' : 'timeline-error'),
          kind: sinRed ? NoticeKind.warning : NoticeKind.error,
          message: sinRed
              ? textoTimelineSinRed
              : e is SocialException
              ? e.message
              : 'No se ha podido cargar el timeline.',
          actionLabel: 'Reintentar',
          onAction: refrescar,
        ),
      );
    } else if (feed.value == null) {
      contenido = const _Mensaje(
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(32),
            child: CircularProgressIndicator(),
          ),
        ),
      );
    } else if (feed.value!.items.isEmpty) {
      contenido = _Mensaje(
        child: EmptyState(
          key: const Key('timeline-vacio'),
          icon: AppIcons.timeline,
          title: 'Aún no hay publicaciones',
          message: textoTimelineVacio,
          action: FilledButton.icon(
            key: const Key('timeline-anadir-amigos'),
            onPressed: () => context.push('/social/anadir'),
            icon: const Icon(AppIcons.addFriend),
            label: const Text('Añadir amigos'),
          ),
        ),
      );
    } else {
      contenido = _Lista(owner: owner, feed: feed.value!);
    }
    return RefreshIndicator(
      key: const Key('timeline'),
      onRefresh: refrescar,
      child: contenido,
    );
  }
}

/// Un mensaje que se puede arrastrar para refrescar.
class _Mensaje extends StatelessWidget {
  const _Mensaje({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ListView(
    physics: const AlwaysScrollableScrollPhysics(),
    padding: const EdgeInsets.all(16),
    children: [child],
  );
}

class _Lista extends ConsumerWidget {
  const _Lista({required this.owner, required this.feed});

  final String owner;
  final TimelineFeed feed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final elegida = ref.watch(selectedPostProvider);
    final amplio = windowClassOf(context) == WindowClass.expanded;
    final fuente = ref.read(timelineSourceProvider(owner).notifier);
    final items = feed.items;

    Future<void> cargarMas() async {
      try {
        await fuente.loadMore();
      } on SocialException catch (e) {
        if (!context.mounted) return;
        ScaffoldMessenger.maybeOf(context)
            ?.showSnackBar(SnackBar(content: Text(e.message), persist: false));
      }
    }

    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.extentAfter < 600 && feed.hasMore && !feed.loadingMore) {
          cargarMas();
        }
        return false;
      },
      child: ListView.separated(
        key: const Key('timeline-lista'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        itemCount: items.length + (feed.hasMore ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, i) {
          if (i == items.length) {
            return Center(
              child: feed.loadingMore
                  ? const Padding(
                      padding: EdgeInsets.all(16),
                      child: CircularProgressIndicator(),
                    )
                  : TextButton(
                      key: const Key('timeline-mas'),
                      onPressed: cargarMas,
                      child: const Text('Cargar más'),
                    ),
            );
          }
          final p = items[i];
          return PostCard(
            post: p,
            selected: amplio && elegida == p.postId,
            actions: accionesDeTarjeta(
              context,
              ref,
              owner,
              p,
              onLike: () => _meGusta(context, fuente, p.postId),
              onPhotoFailed: () => fuente.renewPhoto(p.postId),
              onOpen: () => abrirPublicacion(context, ref, p.postId),
            ),
          );
        },
      ),
    );
  }

  Future<void> _meGusta(
    BuildContext context,
    TimelineSource fuente,
    String postId,
  ) async {
    try {
      await fuente.toggleLike(postId);
    } on SocialException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(e.message), persist: false));
    }
  }
}

/// Panel derecho de Social en amplio con la publicación elegida.
class SelectedPostPanel extends ConsumerWidget {
  const SelectedPostPanel({super.key, required this.postId});

  final String postId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feed = ref.watch(timelineProvider).value;
    TimelinePost? p;
    for (final q in feed?.items ?? const <TimelinePost>[]) {
      if (q.postId == postId) p = q;
    }
    final owner = ref.watch(timelineOwnerProvider);
    if (p == null || owner == null) return const SizedBox.shrink();
    final fuente = ref.read(timelineSourceProvider(owner).notifier);
    final post = p;
    return ListView(
      key: const Key('social-publicacion'),
      padding: const EdgeInsets.all(16),
      children: [
        PostCard(
          post: post,
          actions: accionesDeTarjeta(
            context,
            ref,
            owner,
            post,
            onLike: () => fuente.toggleLike(post.postId),
            onPhotoFailed: () => fuente.renewPhoto(post.postId),
            onComments: () {},
          ),
        ),
      ],
    );
  }
}
