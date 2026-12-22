import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/local/database.dart';
import '../../domain/clock_time.dart';
import '../../shared/ui/app_icons.dart';
import '../../shared/ui/group_chip.dart';
import '../groups/groups_providers.dart';
import '../tasks/rule_text.dart';
import 'assistant_providers.dart';

/// "30 minutos", "1 hora", "1 h 30 min".
String describeDuration(int minutos) {
  if (minutos < 60) return '$minutos min';
  final h = minutos ~/ 60, m = minutos % 60;
  return m == 0 ? '$h h' : '$h h $m min';
}

/// "Al empezar", "10 minutos antes", "1 hora antes", "1 día antes".
String describeAlarm(int minutos) => switch (minutos) {
  0 => 'A la hora de inicio',
  60 => '1 hora antes',
  120 => '2 horas antes',
  1440 => '1 día antes',
  _ => '$minutos minutos antes',
};

/// Tarjeta con lo que ha entendido el asistente (FR-002): título, fecha, hora,
/// duración, repetición, grupo y alarma, de la frase y de los cambios a mano.
class AssistantCard extends ConsumerWidget {
  const AssistantCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(assistantDraftProvider);
    final grupos = {
      for (final g
          in ref.watch(groupsProvider).value ?? const <LocalTaskGroup>[])
        g.id: g,
    };
    final tema = Theme.of(context);
    final hoy = d.today;
    final grupo = d.groupId == null ? null : grupos[d.groupId];

    return Card(
      key: const Key('asistente-tarjeta'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Fila(
              key: const Key('asistente-titulo'),
              icono: AppIcons.edit,
              etiqueta: 'Título',
              texto: d.title.trim().isEmpty ? 'Sin título' : d.title.trim(),
              fuerte: true,
              apagado: d.title.trim().isEmpty,
            ),
            if (d.recurrence case final r?)
              _Fila(
                key: const Key('asistente-repeticion'),
                icono: AppIcons.repeats,
                etiqueta: 'Repetición',
                texto:
                    '${describeRuleOf(r.type, r.days)}, desde '
                    '${describeNext(r.start, hoy)}'
                    '${r.end == null ? '' : ' hasta ${describeNext(r.end!, hoy)}'}',
              )
            else if (d.date case final f?)
              _Fila(
                key: const Key('asistente-fecha'),
                icono: AppIcons.calendar,
                etiqueta: 'Fecha',
                texto: _capital(describeNext(f, hoy)),
              ),
            if (!d.hasWhen) ...[
              const _Fila(
                key: Key('asistente-sin-fecha'),
                icono: AppIcons.calendar,
                etiqueta: 'Fecha',
                texto: 'Sin fecha',
                apagado: true,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton(
                    key: const Key('asistente-atajo-hoy'),
                    onPressed: () =>
                        ref.read(assistantInputProvider.notifier).setDate(hoy),
                    child: const Text('Hoy'),
                  ),
                  OutlinedButton(
                    key: const Key('asistente-atajo-manana'),
                    onPressed: () => ref
                        .read(assistantInputProvider.notifier)
                        .setDate(hoy.addDays(1)),
                    child: const Text('Mañana'),
                  ),
                ],
              ),
            ],
            if (d.startTime case final h?)
              _Fila(
                key: const Key('asistente-hora'),
                icono: AppIcons.time,
                etiqueta: 'Hora',
                texto: formatClockTime(h),
              ),
            if (d.durationMinutes case final m?)
              _Fila(
                key: const Key('asistente-duracion'),
                icono: AppIcons.duration,
                etiqueta: 'Duración',
                texto: describeDuration(m),
              ),
            if (grupo != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  key: const Key('asistente-grupo'),
                  children: [
                    const Icon(AppIcons.group, size: 20),
                    const SizedBox(width: 12),
                    Flexible(
                      child: GroupChip.ofGroup(
                        grupo,
                        brightness: tema.brightness,
                      ),
                    ),
                  ],
                ),
              ),
            if (d.alarmOffsetMinutes case final a?)
              _Fila(
                key: const Key('asistente-alarma'),
                icono: AppIcons.alarm,
                etiqueta: 'Alarma',
                texto: describeAlarm(a),
              ),
          ],
        ),
      ),
    );
  }
}

String _capital(String s) =>
    s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

/// Una fila de la tarjeta: icono y texto (la etiqueta solo se lee).
class _Fila extends StatelessWidget {
  const _Fila({
    super.key,
    required this.icono,
    required this.etiqueta,
    required this.texto,
    this.fuerte = false,
    this.apagado = false,
  });

  final IconData icono;
  final String etiqueta;
  final String texto;
  final bool fuerte;
  final bool apagado;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final estilo =
        (fuerte ? tema.textTheme.titleMedium : tema.textTheme.bodyLarge)!
            .copyWith(
              color: apagado ? tema.colorScheme.onSurfaceVariant : null,
            );
    return Padding(
      padding: EdgeInsets.only(top: fuerte ? 0 : 8),
      child: Semantics(
        container: true,
        label: '$etiqueta: $texto',
        excludeSemantics: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icono, size: 20, color: tema.colorScheme.onSurfaceVariant),
            const SizedBox(width: 12),
            Expanded(child: Text(texto, style: estilo)),
          ],
        ),
      ),
    );
  }
}
