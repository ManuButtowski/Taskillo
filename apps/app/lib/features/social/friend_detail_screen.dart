// Detalle de un amigo (spec 008, T024; research R9; US3, US4-3): `/social/amigos/:userId` en
// compacto y medio, y columna derecha de Social en amplio.
//
// Copas del periodo con su desglose por grupo visible (nombre y color) y "Otros" sin color, la
// racha, "Ver cuadrante" solo si lo comparte, y Eliminar y Bloquear con confirmación (no se le
// avisa). Dos grupos visibles con el mismo nombre salen por separado, cada uno con su color:
// el servidor los manda así y juntarlos sumaría copas de grupos distintos.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/features/groups/catalogo.dart';
import 'package:taskillo/features/social/ranking_view.dart';
import 'package:taskillo/features/social/requests_screen.dart';
import 'package:taskillo/features/social/social_format.dart';
import 'package:taskillo/features/social/social_providers.dart';
import 'package:taskillo/features/social/social_repository.dart';
import 'package:taskillo/features/stats/stats_format.dart';
import 'package:taskillo/shared/ui/app_icons.dart';
import 'package:taskillo/shared/ui/app_notice.dart';
import 'package:taskillo/shared/ui/initials_avatar.dart';
import 'package:taskillo/shared/ui/section_header.dart';
import 'package:taskillo/shared/ui/top_bar.dart';

/// Texto de §8 cuando el amigo ya no lo es o no comparte.
const textoSinPermiso = 'No puedes ver esta información.';

/// Pantalla de la ruta (compacto y medio).
class FriendDetailScreen extends ConsumerWidget {
  const FriendDetailScreen({super.key, required this.userId});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      key: const Key('pantalla-amigo'),
      // Título corto: el nombre (hasta 100 caracteres) va entero en el cuerpo;
      // en la barra se encogía a una línea ilegible (CI del PR #22).
      appBar: const TopBar(title: 'Amigo', leading: BackButton()),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: FriendDetailView(
              userId: userId,
              showHeader: false,
              onClosed: () {
                if (context.canPop()) context.pop();
              },
            ),
          ),
        ),
      ),
    );
  }
}

Friend? _amigo(WidgetRef ref, String userId) {
  final lista = ref.watch(friendsListProvider).value?.data.friends;
  if (lista == null) return null;
  for (final f in lista) {
    if (f.userId == userId) return f;
  }
  return null;
}

/// Contenido del detalle. [onClosed] se llama al eliminar o bloquear.
class FriendDetailView extends ConsumerStatefulWidget {
  const FriendDetailView({
    super.key,
    required this.userId,
    required this.onClosed,
    this.showHeader = true,
  });

  final String userId;
  final VoidCallback onClosed;

  /// En amplio: botón de cerrar junto al nombre (en la ruta, la flecha atrás
  /// de la barra). El avatar y el nombre van siempre, enteros.
  final bool showHeader;

  @override
  ConsumerState<FriendDetailView> createState() => _FriendDetailViewState();
}

class _FriendDetailViewState extends ConsumerState<FriendDetailView> {
  var _ocupado = false;

  Future<void> _eliminar(Friend f) async {
    final ok =
        await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text('¿Eliminar a ${f.displayName} de tus amigos?'),
            content: const Text(
              'Dejaréis de ver vuestras copas y cuadrantes. No se le avisa.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                key: const Key('confirmar-eliminar'),
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Eliminar'),
              ),
            ],
          ),
        ) ??
        false;
    if (!ok) return;
    await _accion((r) => r.removeFriend(f.userId), 'Amigo eliminado.');
  }

  Future<void> _bloquear(Friend f) async {
    if (!await confirmarBloqueo(context, f.displayName)) return;
    await _accion((r) => r.block(f.userId), 'Bloqueado.');
  }

  Future<void> _accion(
    Future<void> Function(SocialRepository r) hacer,
    String exito,
  ) async {
    setState(() => _ocupado = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await hacer(ref.read(socialRepositoryProvider));
      ref.read(socialRefresherProvider)();
      messenger?.showSnackBar(SnackBar(content: Text(exito)));
      widget.onClosed();
    } on SocialException catch (e) {
      messenger?.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lista = ref.watch(friendsListProvider);
    final f = _amigo(ref, widget.userId);
    if (f == null) {
      if (lista.isLoading && !lista.hasValue) {
        return const Center(child: CircularProgressIndicator());
      }
      return _SinPermiso(onClosed: widget.onClosed);
    }
    final sinRed = lista.value?.stale ?? false;
    final periodo = ref.watch(rankingPeriodProvider);
    final fecha = ref.watch(rankingAnchorProvider(periodo));
    final copas = ref.watch(
      friendCupsProvider((userId: f.userId, period: periodo, date: fecha)),
    );
    final racha = _racha(ref.watch(friendRankingProvider(periodo)).value);
    final tema = Theme.of(context);
    return ListView(
      key: Key('detalle-amigo-${f.userId}'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InitialsAvatar(f.displayName, size: 48),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Semantics(
                  header: true,
                  child: Text(
                    f.displayName,
                    key: const Key('detalle-nombre'),
                    style: tema.textTheme.titleLarge,
                  ),
                ),
              ),
            ),
            if (widget.showHeader)
              IconButton(
                key: const Key('detalle-cerrar'),
                tooltip: 'Cerrar',
                icon: const Icon(AppIcons.close),
                onPressed: widget.onClosed,
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(left: 60, bottom: 12),
          child: Text(
            '@${f.username}',
            style: tema.textTheme.bodyMedium?.copyWith(
              color: tema.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        if (racha != null)
          Row(
            key: const Key('detalle-racha'),
            children: [
              Icon(AppIcons.streak, fill: 1, color: tema.colorScheme.primary),
              const SizedBox(width: 8),
              Text('Racha: ${textoDeRacha(racha)}'),
            ],
          ),
        const SizedBox(height: 16),
        SegmentedButton<RankingPeriod>(
          showSelectedIcon: false,
          segments: [
            for (final p in RankingPeriod.values)
              ButtonSegment(value: p, label: Text(nombreDePeriodo(p))),
          ],
          selected: {periodo},
          onSelectionChanged: (s) =>
              ref.read(rankingPeriodProvider.notifier).set(s.single),
        ),
        const SizedBox(height: 12),
        ...switch (copas) {
          AsyncValue(value: final c?) => _desglose(context, c),
          AsyncError(:final error) => [
            AppNotice(
              key: const Key('detalle-error'),
              kind: NoticeKind.error,
              message: error is SocialException
                  ? error.message
                  : 'Ha ocurrido un error inesperado. Inténtalo de nuevo.',
              // 404: ya no es amigo o no lo permite; se vuelve atrás.
              actionLabel: _noEncontrado(error) ? 'Volver' : 'Reintentar',
              onAction: _noEncontrado(error)
                  ? widget.onClosed
                  : () => ref.invalidate(friendCupsSourceProvider),
            ),
          ],
          _ => [
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            ),
          ],
        },
        const SizedBox(height: 24),
        if (f.sharesSchedule)
          FilledButton.icon(
            key: const Key('detalle-ver-cuadrante'),
            onPressed: () => context.push(
              '/social/amigos/${Uri.encodeComponent(f.userId)}/cuadrante',
            ),
            icon: const Icon(AppIcons.navSchedule),
            label: const Text('Ver cuadrante'),
          )
        else
          Text(
            'No comparte su cuadrante.',
            key: const Key('detalle-no-comparte'),
            style: tema.textTheme.bodyMedium?.copyWith(
              color: tema.colorScheme.onSurfaceVariant,
            ),
          ),
        const SizedBox(height: 24),
        const Divider(height: 1),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton(
              key: const Key('detalle-eliminar'),
              onPressed: _ocupado || sinRed
                  ? null
                  : () => unawaited(_eliminar(f)),
              child: const Text('Eliminar amigo'),
            ),
            TextButton.icon(
              key: const Key('detalle-bloquear'),
              onPressed: _ocupado || sinRed
                  ? null
                  : () => unawaited(_bloquear(f)),
              icon: const Icon(AppIcons.block),
              label: const Text('Bloquear'),
            ),
          ],
        ),
      ],
    );
  }

  static bool _noEncontrado(Object e) =>
      e is SocialException && e.code == 'not_found';

  int? _racha(SocialSnapshot<FriendRanking>? s) {
    for (final e in s?.data.entries ?? const <RankingEntry>[]) {
      if (e.userId == widget.userId) return e.currentStreak;
    }
    return null;
  }

  List<Widget> _desglose(BuildContext context, FriendCups c) {
    final tema = Theme.of(context);
    return [
      Text(
        textoDeRango(c.period, c.from, c.to),
        style: tema.textTheme.bodyMedium?.copyWith(
          color: tema.colorScheme.onSurfaceVariant,
        ),
      ),
      const SizedBox(height: 4),
      Row(
        children: [
          Icon(AppIcons.trophy, fill: 1, color: tema.colorScheme.primary),
          const SizedBox(width: 8),
          Text(
            textoDeCopas(c.total),
            key: const Key('detalle-total'),
            style: tema.textTheme.headlineSmall,
          ),
        ],
      ),
      const SizedBox(height: 12),
      const SectionHeader('Por grupo'),
      if (c.groups.isEmpty && c.others == 0)
        const Text('Sin copas en este periodo.'),
      for (final (i, g) in c.groups.indexed)
        _FilaGrupo(
          key: Key('detalle-grupo-$i'),
          color: colorDeHex(g.colorHex),
          nombre: g.name,
          copas: g.cups,
        ),
      if (c.others > 0)
        _FilaGrupo(
          key: const Key('detalle-otros'),
          color: null,
          nombre: 'Otros',
          copas: c.others,
        ),
    ];
  }
}

class _FilaGrupo extends StatelessWidget {
  const _FilaGrupo({
    super.key,
    required this.color,
    required this.nombre,
    required this.copas,
  });

  final Color? color;
  final String nombre;
  final int copas;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Icon(
              color == null ? AppIcons.noGroup : AppIcons.groupDot,
              fill: 1,
              size: 16,
              color: color ?? tema.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(nombre, maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
            const SizedBox(width: 12),
            Text(textoDeCopas(copas)),
          ],
        ),
      ),
    );
  }
}

class _SinPermiso extends StatelessWidget {
  const _SinPermiso({required this.onClosed});

  final VoidCallback onClosed;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      key: const Key('detalle-sin-permiso'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const AppNotice(kind: NoticeKind.info, message: textoSinPermiso),
        const SizedBox(height: 12),
        TextButton(onPressed: onClosed, child: const Text('Volver')),
      ],
    ),
  );
}
