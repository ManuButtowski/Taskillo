// Meta diaria (spec 007, research R4 y R12, T018): la tarjeta de racha de las estadísticas y el
// diálogo para cambiar la meta (de 1 al tope). Cambiarla exige conexión: la decide el servidor y
// rige desde mañana; sin red o con error, aviso en el diálogo y no cambia nada.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/theme.dart';
import '../../domain/cups/streaks.dart';
import '../../shared/ui/app_icons.dart';
import '../../shared/ui/app_notice.dart';
import '../auth/auth_repository.dart';
import '../auth/auth_providers.dart';
import 'gamification_repository.dart';
import 'stats_format.dart';
import 'stats_providers.dart';

/// Racha actual y máxima y la meta diaria, con el botón para cambiarla.
class StreakCard extends ConsumerWidget {
  const StreakCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final resumen = ref.watch(statsSummaryProvider).value;
    final hoy = ref.watch(statsTodayProvider);
    final metas = ref.watch(
      gamificationSettingsProvider.select((s) => s.streakGoals),
    );
    final metaDeHoy = goalFor(hoy, metas);
    final metaDeManana = goalFor(hoy.addDays(1), metas);
    final tema = Theme.of(context);
    final suave = tema.colorScheme.onSurfaceVariant;
    final actual = resumen?.currentStreak ?? 0;
    final maxima = resumen?.longestStreak ?? 0;
    return Column(
      key: const Key('tarjeta-de-racha'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            'Racha',
            style: tema.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Icon(
              AppIcons.streak,
              fill: 1,
              size: 32,
              color: actual > 0 ? context.tokens.warning : suave,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Semantics(
                container: true,
                label:
                    'Racha actual: ${textoDeDias(actual)}. '
                    'Máxima: ${textoDeDias(maxima)}'
                    '${resumen?.streakProvisional == true ? '. Pendiente de confirmar' : ''}',
                excludeSemantics: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      textoDeDias(actual),
                      key: const Key('racha-actual'),
                      style: tema.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Máxima: ${textoDeDias(maxima)}',
                      key: const Key('racha-maxima'),
                      style: tema.textTheme.bodyMedium?.copyWith(color: suave),
                    ),
                    if (resumen?.streakProvisional == true)
                      Text(
                        'Pendiente de confirmar',
                        key: const Key('racha-pendiente'),
                        style: tema.textTheme.bodyMedium?.copyWith(
                          color: suave,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(AppIcons.goal, size: 20, color: suave),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Meta diaria: ${textoDeCopas(metaDeHoy)}',
                    key: const Key('meta-de-hoy'),
                    style: tema.textTheme.bodyMedium,
                  ),
                  if (metaDeManana != metaDeHoy)
                    Text(
                      'Desde mañana: ${textoDeCopas(metaDeManana)}',
                      key: const Key('meta-de-manana'),
                      style: tema.textTheme.bodyMedium?.copyWith(color: suave),
                    ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton(
            key: const Key('cambiar-meta'),
            onPressed: () => showStreakGoalDialog(
              context,
              inicial: metaDeManana,
              tope: ref.read(gamificationSettingsProvider).dailyCupCap,
            ),
            child: const Text('Cambiar la meta'),
          ),
        ),
      ],
    );
  }
}

/// Pide la meta nueva y la guarda. Devuelve `true` si se guardó.
Future<bool?> showStreakGoalDialog(
  BuildContext context, {
  required int inicial,
  required int tope,
}) => showDialog<bool>(
  context: context,
  builder: (_) => StreakGoalDialog(inicial: inicial, tope: tope),
);

class StreakGoalDialog extends ConsumerStatefulWidget {
  const StreakGoalDialog({
    super.key,
    required this.inicial,
    required this.tope,
  });

  /// Meta con la que se abre (la de mañana).
  final int inicial;

  /// Máximo de la meta: el tope diario de copas.
  final int tope;

  @override
  ConsumerState<StreakGoalDialog> createState() => _StreakGoalDialogState();
}

class _StreakGoalDialogState extends ConsumerState<StreakGoalDialog> {
  late int _meta = widget.inicial.clamp(1, widget.tope);
  bool _guardando = false;
  String? _error;

  Future<void> _guardar() async {
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await ref
          .read(gamificationSettingsProvider.notifier)
          .updateStreakGoal(
            sessionUserIdOf(ref.read(sessionProvider)) ?? '',
            _meta,
          );
      if (mounted) Navigator.of(context).pop(true);
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _guardando = false;
        _error = e.code == 'network'
            ? 'Sin conexión. Cambiar la meta necesita conexión: '
                  'inténtalo cuando vuelvas a tenerla.'
            : textoDeError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final suave = tema.colorScheme.onSurfaceVariant;
    return AlertDialog(
      title: const Text('Meta diaria'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Copas que necesitas cada día para mantener la racha.',
            style: tema.textTheme.bodyMedium?.copyWith(color: suave),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton.outlined(
                key: const Key('meta-menos'),
                tooltip: 'Bajar la meta',
                onPressed: _guardando || _meta <= 1
                    ? null
                    : () => setState(() => _meta--),
                icon: const Icon(AppIcons.remove),
              ),
              Semantics(
                liveRegion: true,
                label: 'Meta: ${textoDeCopas(_meta)}',
                excludeSemantics: true,
                child: SizedBox(
                  width: 96,
                  child: Text(
                    '$_meta',
                    key: const Key('meta-valor'),
                    textAlign: TextAlign.center,
                    style: tema.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              IconButton.outlined(
                key: const Key('meta-mas'),
                tooltip: 'Subir la meta',
                onPressed: _guardando || _meta >= widget.tope
                    ? null
                    : () => setState(() => _meta++),
                icon: const Icon(AppIcons.add),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'De 1 a ${widget.tope} copas. Se aplica desde mañana.',
            key: const Key('meta-ayuda'),
            textAlign: TextAlign.center,
            style: tema.textTheme.bodyMedium?.copyWith(color: suave),
          ),
          if (_error case final e?) ...[
            const SizedBox(height: 16),
            AppNotice(
              key: const Key('meta-error'),
              kind: NoticeKind.error,
              message: e,
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          key: const Key('meta-cancelar'),
          onPressed: _guardando ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('meta-guardar'),
          onPressed: _guardando ? null : _guardar,
          child: Text(_guardando ? 'Guardando…' : 'Guardar'),
        ),
      ],
    );
  }
}
