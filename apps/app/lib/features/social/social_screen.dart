// Pestaña Social (spec 008, T022; research R9).
//
// Con lo social apagado: explicación y botón a Privacidad. Encendido: Timeline · Ranking ·
// Amigos (spec 009, T019: el timeline es el primero y el elegido por defecto). En amplio, la lista a
// la izquierda y, a la derecha, el detalle del amigo o de la publicación. Se refresca al abrirse.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/features/timeline/timeline_providers.dart';
import 'package:taskillo/features/timeline/timeline_view.dart';
import 'package:taskillo/core/breakpoints.dart';
import 'package:taskillo/features/social/friend_detail_screen.dart';
import 'package:taskillo/features/social/friends_view.dart';
import 'package:taskillo/features/social/ranking_view.dart';
import 'package:taskillo/features/social/social_navigation.dart';
import 'package:taskillo/features/social/social_providers.dart';
import 'package:taskillo/shared/ui/app_icons.dart';
import 'package:taskillo/shared/ui/empty_state.dart';
import 'package:taskillo/shared/ui/top_bar.dart';
import 'package:taskillo/sync/offline_notice.dart';
import 'package:taskillo/sync/sync_indicator.dart';

enum SocialSegment { timeline, ranking, friends }

/// Segmento elegido (se conserva al cambiar de pestaña).
final socialSegmentProvider =
    NotifierProvider<SocialSegmentChoice, SocialSegment>(
      SocialSegmentChoice.new,
    );

class SocialSegmentChoice extends Notifier<SocialSegment> {
  @override
  SocialSegment build() => SocialSegment.timeline;

  void set(SocialSegment s) => state = s;
}

class SocialScreen extends ConsumerStatefulWidget {
  const SocialScreen({super.key});

  @override
  ConsumerState<SocialScreen> createState() => _SocialScreenState();
}

class _SocialScreenState extends ConsumerState<SocialScreen> {
  @override
  void initState() {
    super.initState();
    // Al abrir Social, datos al día (sin red se queda la copia).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && (ref.read(socialSessionProvider)?.enabled ?? false)) {
        ref.read(socialRefresherProvider)();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final sesion = ref.watch(socialSessionProvider);
    final encendido = sesion?.enabled ?? false;
    final amplio = windowClassOf(context) == WindowClass.expanded;
    return Scaffold(
      key: const Key('pantalla-social'),
      appBar: const TopBar(title: 'Social', sync: SyncIndicator()),
      body: OfflineNoticeArea(
        child: SafeArea(
          child: !encendido
              ? const _Apagado()
              : amplio
              ? const _Amplio()
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: const _Lista(),
                  ),
                ),
        ),
      ),
    );
  }
}

class _Lista extends ConsumerWidget {
  const _Lista();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final segmento = ref.watch(socialSegmentProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: SegmentedButton<SocialSegment>(
            key: const Key('social-segmento'),
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: SocialSegment.timeline,
                icon: Icon(AppIcons.timeline),
                label: Text('Timeline'),
              ),
              ButtonSegment(
                value: SocialSegment.ranking,
                icon: Icon(AppIcons.ranking),
                label: Text('Ranking'),
              ),
              ButtonSegment(
                value: SocialSegment.friends,
                icon: Icon(AppIcons.friends),
                label: Text('Amigos'),
              ),
            ],
            selected: {segmento},
            onSelectionChanged: (s) =>
                ref.read(socialSegmentProvider.notifier).set(s.single),
          ),
        ),
        Expanded(
          child: switch (segmento) {
            SocialSegment.timeline => const TimelineView(),
            SocialSegment.ranking => const RankingView(),
            SocialSegment.friends => const FriendsView(),
          },
        ),
      ],
    );
  }
}

class _Amplio extends ConsumerWidget {
  const _Amplio();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final elegido = ref.watch(selectedFriendProvider);
    final segmento = ref.watch(socialSegmentProvider);
    final publicacion = ref.watch(selectedPostProvider);
    return Row(
      key: const Key('social-amplio'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(width: 440, child: _Lista()),
        const VerticalDivider(width: 1),
        Expanded(
          child: segmento == SocialSegment.timeline
              ? (publicacion == null
                    ? const Center(
                        child: EmptyState(
                          key: Key('social-sin-publicacion'),
                          title: 'Elige una publicación',
                          message:
                              'Toca una publicación para ver sus comentarios y '
                              'escribir el tuyo.',
                          icon: AppIcons.timeline,
                        ),
                      )
                    : SelectedPostPanel(postId: publicacion))
              : elegido == null
              ? const Center(
                  child: EmptyState(
                    key: Key('social-sin-amigo'),
                    title: 'Elige a alguien',
                    message:
                        'Toca un amigo o una fila del ranking para ver sus '
                        'copas y su cuadrante.',
                    icon: AppIcons.friends,
                  ),
                )
              : FriendDetailView(
                  key: ValueKey(elegido),
                  userId: elegido,
                  onClosed: () =>
                      ref.read(selectedFriendProvider.notifier).select(null),
                ),
        ),
      ],
    );
  }
}

class _Apagado extends StatelessWidget {
  const _Apagado();

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: EmptyState(
          key: const Key('social-apagado'),
          title: 'Lo social está apagado',
          message:
              'Actívalo para añadir amigos, competir en el ranking y '
              'compartir tu cuadrante. Tú decides qué grupos ven.',
          icon: AppIcons.privacy,
          action: FilledButton(
            key: const Key('social-ir-privacidad'),
            onPressed: () => context.go('/perfil/privacidad'),
            child: const Text('Ir a Privacidad'),
          ),
        ),
      ),
    ),
  );
}
