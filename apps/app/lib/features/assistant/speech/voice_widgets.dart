import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/ui/app_icons.dart';
import '../../../shared/ui/app_notice.dart';
import 'speech_input.dart';
import 'voice_controller.dart';

/// Botón del micrófono, dentro del campo del asistente. Con la voz en marcha,
/// para; mientras se prepara o se espera el resultado, no hace nada.
class VoiceButton extends ConsumerWidget {
  const VoiceButton({super.key, required this.onStart});

  final VoidCallback onStart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final phase = ref.watch(voiceProvider.select((v) => v.phase));
    final listening = phase == VoicePhase.listening;
    return IconButton(
      key: const Key('asistente-microfono'),
      tooltip: listening ? 'Parar' : 'Dictar',
      icon: listening
          ? Icon(
              AppIcons.stop,
              fill: 1,
              color: Theme.of(context).colorScheme.error,
            )
          : const Icon(AppIcons.microphone),
      onPressed: switch (phase) {
        VoicePhase.idle => onStart,
        VoicePhase.listening => ref.read(voiceProvider.notifier).stop,
        _ => null,
      },
    );
  }
}

/// En Windows, tras tocar el micrófono (US3, escenario 5).
class WindowsDictationHint extends StatelessWidget {
  const WindowsDictationHint({super.key});

  @override
  Widget build(BuildContext context) => const AppNotice(
    key: Key('asistente-voz-windows'),
    kind: NoticeKind.info,
    icon: AppIcons.microphone,
    message:
        'Pulsa Windows + H para dictar. El dictado de Windows envía la voz a '
        'Microsoft y necesita Internet.',
  );
}

/// Debajo del campo: el estado de la voz o su último fallo (los dos se
/// anuncian al lector de pantalla) y siempre el recordatorio (FR-014).
class VoiceStatus extends ConsumerWidget {
  const VoiceStatus({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (phase, failure) = ref.watch(
      voiceProvider.select((v) => (v.phase, v.failure)),
    );
    final tema = Theme.of(context);
    final status = switch (phase) {
      VoicePhase.idle || VoicePhase.notice => null,
      VoicePhase.starting => 'Preparando el micrófono…',
      VoicePhase.listening => 'Escuchando… Habla y toca Parar al acabar.',
      VoicePhase.finishing => 'Terminando…',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'La voz la reconoce Android y puede pasar por Google.',
          key: const Key('asistente-voz-recordatorio'),
          style: tema.textTheme.bodySmall?.copyWith(
            color: tema.colorScheme.onSurfaceVariant,
          ),
        ),
        if (status != null) ...[
          const SizedBox(height: 12),
          AppNotice(
            key: const Key('asistente-voz-estado'),
            kind: NoticeKind.info,
            icon: AppIcons.microphone,
            message: status,
            actionLabel: 'Cancelar',
            onAction: ref.read(voiceProvider.notifier).cancel,
          ),
        ] else if (failure != null) ...[
          const SizedBox(height: 12),
          AppNotice(
            key: const Key('asistente-voz-fallo'),
            kind: NoticeKind.warning,
            icon: AppIcons.info,
            message: speechFailureText(failure),
          ),
        ],
      ],
    );
  }
}
