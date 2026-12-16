// Ranking entre amigos (spec 008, T022; research R4, R9; US4).
//
// Semana, Mes y Año con anterior y siguiente; filas con posición, avatar, nombre ("Tú" en la
// propia), copas y racha. Sin red, el del periodo actual de la copia con su fecha.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/features/social/social_format.dart';
import 'package:taskillo/features/social/social_navigation.dart';
import 'package:taskillo/features/social/social_providers.dart';
import 'package:taskillo/features/social/social_repository.dart';
import 'package:taskillo/features/stats/stats_format.dart';
import 'package:taskillo/shared/ui/app_icons.dart';
import 'package:taskillo/shared/ui/app_notice.dart';
import 'package:taskillo/shared/ui/empty_state.dart';
import 'package:taskillo/shared/ui/initials_avatar.dart';

/// Periodo elegido en el ranking (se conserva al cambiar de pestaña).
final rankingPeriodProvider =
    NotifierProvider<RankingPeriodChoice, RankingPeriod>(
      RankingPeriodChoice.new,
    );

class RankingPeriodChoice extends Notifier<RankingPeriod> {
  @override
  RankingPeriod build() => RankingPeriod.week;

  void set(RankingPeriod p) => state = p;
}

class RankingView extends ConsumerWidget {
  const RankingView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final periodo = ref.watch(rankingPeriodProvider);
    final desplazamiento = ref.watch(rankingOffsetProvider(periodo));
    final datos = ref.watch(friendRankingProvider(periodo));
    final rango = datos.value?.data;
    return ListView(
      key: const Key('vista-ranking'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        SegmentedButton<RankingPeriod>(
          key: const Key('ranking-periodo'),
          showSelectedIcon: false,
          segments: [
            for (final p in RankingPeriod.values)
              ButtonSegment(value: p, label: Text(nombreDePeriodo(p))),
          ],
          selected: {periodo},
          onSelectionChanged: (s) =>
              ref.read(rankingPeriodProvider.notifier).set(s.single),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            IconButton(
              key: const Key('ranking-anterior'),
              tooltip: 'Periodo anterior',
              icon: const Icon(AppIcons.previous),
              onPressed: () =>
                  ref.read(rankingOffsetProvider(periodo).notifier).previous(),
            ),
            Expanded(
              child: Text(
                rango == null
                    ? ''
                    : textoDeRango(periodo, rango.from, rango.to),
                key: const Key('ranking-rango'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            IconButton(
              key: const Key('ranking-siguiente'),
              tooltip: 'Periodo siguiente',
              icon: const Icon(AppIcons.next),
              onPressed: desplazamiento < 0
                  ? () =>
                        ref.read(rankingOffsetProvider(periodo).notifier).next()
                  : null,
            ),
          ],
        ),
        ...switch (datos) {
          AsyncValue(:final value?) => _contenido(context, value),
          AsyncError(:final error) => [
            AppNotice(
              key: const Key('ranking-error'),
              kind: NoticeKind.error,
              message: error is SocialException
                  ? error.message
                  : 'Ha ocurrido un error inesperado. Inténtalo de nuevo.',
              actionLabel: 'Reintentar',
              onAction: () => ref.invalidate(friendRankingProvider(periodo)),
            ),
          ],
          _ => [
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            ),
          ],
        },
      ],
    );
  }

  List<Widget> _contenido(
    BuildContext context,
    SocialSnapshot<FriendRanking> s,
  ) {
    final r = s.data;
    final hayAmigos = r.entries.any((e) => !e.isMe);
    final tema = Theme.of(context);
    return [
      if (s.stale) ...[
        AppNotice(
          key: const Key('ranking-caducado'),
          kind: NoticeKind.warning,
          icon: AppIcons.offline,
          message: textoDeCaducado(s.savedAt!),
        ),
        const SizedBox(height: 8),
      ],
      if (!hayAmigos)
        EmptyState(
          key: const Key('ranking-vacio'),
          title: 'Añade amigos',
          message:
              'Compite con tus amigos por las copas de cada semana, mes y '
              'año.',
          icon: AppIcons.ranking,
          action: FilledButton.icon(
            key: const Key('ranking-anadir'),
            onPressed: s.stale ? null : () => abrirAnadirAmigo(context),
            icon: const Icon(AppIcons.addFriend),
            label: const Text('Añadir amigo'),
          ),
        )
      else
        for (final e in r.entries) RankingRow(entry: e),
      const SizedBox(height: 12),
      Text(
        'Las copas registradas con más de ${r.lateDays} días de retraso no '
        'cuentan aquí.',
        key: const Key('ranking-retraso'),
        style: tema.textTheme.bodySmall?.copyWith(
          color: tema.colorScheme.onSurfaceVariant,
        ),
      ),
    ];
  }
}

/// Fila del ranking. La propia no se abre.
class RankingRow extends StatelessWidget {
  const RankingRow({super.key, required this.entry});

  final RankingEntry entry;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final suave = tema.colorScheme.onSurfaceVariant;
    final nombre = entry.isMe ? 'Tú' : entry.displayName;
    return Semantics(
      label:
          'Posición ${entry.position}, $nombre, ${textoDeCopas(entry.cups)}, '
          'racha de ${textoDeDias(entry.currentStreak)}',
      button: !entry.isMe,
      excludeSemantics: true,
      child: InkWell(
        key: Key('ranking-fila-${entry.userId}'),
        borderRadius: BorderRadius.circular(12),
        onTap: entry.isMe ? null : () => abrirAmigo(context, entry.userId),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          child: Row(
            children: [
              SizedBox(
                width: 32,
                child: Text(
                  '${entry.position}',
                  style: tema.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              InitialsAvatar(entry.displayName, size: 36),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      nombre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: entry.isMe
                          ? const TextStyle(fontWeight: FontWeight.w600)
                          : null,
                    ),
                    Text(
                      '@${entry.username}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tema.textTheme.bodySmall?.copyWith(color: suave),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(AppIcons.trophy, size: 18, fill: 1, color: suave),
              const SizedBox(width: 4),
              Text('${entry.cups}', key: Key('ranking-copas-${entry.userId}')),
              const SizedBox(width: 12),
              Icon(AppIcons.streak, size: 18, fill: 1, color: suave),
              const SizedBox(width: 4),
              Text('${entry.currentStreak}'),
            ],
          ),
        ),
      ),
    );
  }
}
