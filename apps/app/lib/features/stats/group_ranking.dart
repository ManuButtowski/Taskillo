// Ranking de mis grupos (spec 007, research R4 y R12, T018): los grupos ordenados por las copas
// del periodo elegido (semana, mes, año o siempre), con su nombre y su color. Los grupos sin copas
// no salen; "Sin grupo" sale cuando tiene copas.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../groups/catalogo.dart';
import 'stats_format.dart';
import 'stats_providers.dart';
import 'stats_queries.dart';

String textoDePeriodo(StatsPeriod p) => switch (p) {
  StatsPeriod.week => 'Semana',
  StatsPeriod.month => 'Mes',
  StatsPeriod.year => 'Año',
  StatsPeriod.allTime => 'Siempre',
};

class GroupRanking extends ConsumerWidget {
  const GroupRanking({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final periodo = ref.watch(statsRankingPeriodProvider);
    final datos = ref.watch(statsRankingProvider);
    final tema = Theme.of(context);
    final lista = [
      for (final g in datos.value ?? const <GroupCups>[])
        if (g.stats.cups > 0) g,
    ];
    return Column(
      key: const Key('ranking-de-grupos'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            'Ranking de mis grupos',
            style: tema.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final p in StatsPeriod.values)
              ChoiceChip(
                key: Key('ranking-periodo-${p.name}'),
                label: Text(textoDePeriodo(p)),
                selected: p == periodo,
                onSelected: (_) =>
                    ref.read(statsRankingPeriodProvider.notifier).set(p),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (datos.value == null && !datos.hasError)
          const SizedBox(
            height: 48,
            child: Center(child: CircularProgressIndicator()),
          )
        else if (lista.isEmpty)
          Text(
            'Ningún grupo tiene copas en este periodo.',
            key: const Key('ranking-vacio'),
            style: tema.textTheme.bodyMedium?.copyWith(
              color: tema.colorScheme.onSurfaceVariant,
            ),
          )
        else
          for (var i = 0; i < lista.length; i++)
            _FilaDeRanking(
              key: ValueKey('ranking-${lista[i].groupId ?? 'sin-grupo'}'),
              puesto: i + 1,
              grupo: lista[i],
              maximo: lista.first.stats.cups,
            ),
      ],
    );
  }
}

class _FilaDeRanking extends StatelessWidget {
  const _FilaDeRanking({
    super.key,
    required this.puesto,
    required this.grupo,
    required this.maximo,
  });

  final int puesto;
  final GroupCups grupo;
  final int maximo;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final base = grupo.groupId == null
        ? colorSinGrupo
        : colorDeHex(grupo.colorHex);
    final color = tema.brightness == Brightness.dark
        ? Color.lerp(base, const Color(0xFFFFFFFF), 0.2)!
        : base;
    final nombre = grupo.name ?? 'Sin grupo';
    final copas = grupo.stats.cups;
    final pendiente = grupo.stats.provisional;
    return Semantics(
      container: true,
      label:
          'Puesto $puesto, $nombre: ${textoDeCopas(copas)}'
          '${pendiente ? ', pendiente de confirmar' : ''}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 22,
                  child: Text(
                    '$puesto',
                    style: tema.textTheme.bodyMedium?.copyWith(
                      color: tema.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 5, right: 8),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                    child: const SizedBox(width: 12, height: 12),
                  ),
                ),
                Expanded(
                  child: Text(
                    nombre,
                    style: tema.textTheme.bodyMedium,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  pendiente
                      ? '${textoDeCopas(copas)} · pendiente'
                      : textoDeCopas(copas),
                  style: tema.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.only(left: 22),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: maximo == 0 ? 0 : copas / maximo,
                  minHeight: 6,
                  color: color,
                  backgroundColor: tema.colorScheme.surfaceContainerHighest,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
