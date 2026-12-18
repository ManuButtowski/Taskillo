// Tarjeta "Tus copas" del Perfil (spec 007, research R12, T015): copas totales, racha actual y
// máxima, completadas, el aviso "Pendiente de confirmar" si hay algo sin confirmar y el botón
// "Ver estadísticas". Lee el resumen de la base local, sin red.
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../shared/ui/app_icons.dart';
import '../auth/auth_providers.dart';
import 'gamification_repository.dart';
import 'stats_format.dart';
import 'stats_providers.dart';

class CupsCard extends ConsumerStatefulWidget {
  const CupsCard({super.key});

  @override
  ConsumerState<CupsCard> createState() => _CupsCardState();
}

class _CupsCardState extends ConsumerState<CupsCard> {
  @override
  void initState() {
    super.initState();
    // Los ajustes (meta y tope) al día al entrar; los providers no se tocan
    // mientras se construye el árbol.
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final yo = sessionUserIdOf(ref.read(sessionProvider));
      if (yo != null) {
        ref.read(gamificationSettingsProvider.notifier).refresh(yo);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final resumen = ref.watch(statsSummaryProvider).value;
    final tema = Theme.of(context);
    final suave = tema.colorScheme.onSurfaceVariant;
    final copas = resumen?.cups ?? 0;
    final actual = resumen?.currentStreak ?? 0;
    final maxima = resumen?.longestStreak ?? 0;
    final completadas = resumen?.completed ?? 0;
    final pendiente = resumen?.provisional ?? false;
    return Column(
      key: const Key('tarjeta-tus-copas'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            'Tus copas',
            style: tema.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Semantics(
          container: true,
          label: 'Copas totales: ${textoDeCopas(copas)}',
          excludeSemantics: true,
          child: Row(
            children: [
              Icon(
                AppIcons.trophy,
                fill: 1,
                size: 36,
                color: copas > 0 ? context.tokens.warning : suave,
              ),
              const SizedBox(width: 12),
              Text(
                '$copas',
                key: const Key('copas-totales'),
                style: tema.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  copas == 1 ? 'copa' : 'copas',
                  style: tema.textTheme.bodyLarge?.copyWith(color: suave),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 24,
          runSpacing: 8,
          children: [
            _Dato(
              etiqueta: 'Racha actual',
              valor: textoDeDias(actual),
              claveDelValor: const Key('copas-racha-actual'),
              icono: AppIcons.streak,
              colorDelIcono: actual > 0 ? context.tokens.warning : suave,
            ),
            _Dato(
              etiqueta: 'Racha máxima',
              valor: textoDeDias(maxima),
              claveDelValor: const Key('copas-racha-maxima'),
            ),
            _Dato(
              etiqueta: 'Completadas',
              valor: '$completadas',
              claveDelValor: const Key('copas-completadas'),
            ),
          ],
        ),
        if (pendiente) ...[
          const SizedBox(height: 12),
          Semantics(
            container: true,
            child: Text(
              'Pendiente de confirmar',
              key: const Key('copas-pendientes'),
              style: tema.textTheme.bodyMedium?.copyWith(color: suave),
            ),
          ),
        ],
        if (resumen != null && copas == 0 && completadas == 0) ...[
          const SizedBox(height: 12),
          Text(
            'Completa tareas para ganar copas.',
            key: const Key('copas-sin-copas'),
            style: tema.textTheme.bodyMedium?.copyWith(color: suave),
          ),
        ],
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonal(
            key: const Key('ver-estadisticas'),
            onPressed: () => context.push('/perfil/estadisticas'),
            child: const Text('Ver estadísticas'),
          ),
        ),
      ],
    );
  }
}

class _Dato extends StatelessWidget {
  const _Dato({
    required this.etiqueta,
    required this.valor,
    required this.claveDelValor,
    this.icono,
    this.colorDelIcono,
  });

  final String etiqueta;
  final String valor;
  final Key claveDelValor;
  final IconData? icono;
  final Color? colorDelIcono;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Semantics(
      container: true,
      label: '$etiqueta: $valor',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            etiqueta,
            style: tema.textTheme.labelMedium?.copyWith(
              color: tema.colorScheme.onSurfaceVariant,
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icono != null) ...[
                Icon(icono, fill: 1, size: 20, color: colorDelIcono),
                const SizedBox(width: 4),
              ],
              Text(
                valor,
                key: claveDelValor,
                style: tema.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
