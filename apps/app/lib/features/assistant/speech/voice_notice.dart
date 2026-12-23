import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../auth/auth_providers.dart';

/// Usuario de la sesión actual (`null` sin sesión).
final voiceUserProvider = Provider<String?>(
  (ref) => ref.watch(
    sessionProvider.select((s) => s is SessionActive ? s.user.id : null),
  ),
);

/// Si el usuario actual ha aceptado, en este dispositivo, el aviso de adónde
/// puede ir el audio (FR-014). Es lo único de la voz que se guarda.
final voiceConsentProvider = NotifierProvider<VoiceConsent, bool>(
  VoiceConsent.new,
);

class VoiceConsent extends Notifier<bool> {
  static String _key(String userId) => 'assistant_voice_notice:$userId';

  @override
  bool build() {
    final user = ref.watch(voiceUserProvider);
    if (user == null) return false;
    return ref.watch(sharedPreferencesProvider).getBool(_key(user)) ?? false;
  }

  /// [owner] es quien ha aceptado; si la sesión ya es de otra cuenta, no vale.
  Future<void> accept(String owner) async {
    if (owner != ref.read(voiceUserProvider)) return;
    state = true;
    try {
      await ref.read(sharedPreferencesProvider).setBool(_key(owner), true);
    } on Object {
      // Vale hasta cerrar la app; la próxima vez se vuelve a preguntar.
    }
  }

  Future<void> revoke(String owner) async {
    if (owner != ref.read(voiceUserProvider)) return;
    state = false;
    await ref.read(sharedPreferencesProvider).remove(_key(owner));
  }
}

/// Aviso del primer uso del micrófono (FR-014). `true` solo si se acepta: cerrar
/// el diálogo de cualquier otra forma es un «no».
Future<bool> askVoiceNotice(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('voz-aviso'),
        scrollable: true,
        title: const Text('Antes de dictar'),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'El reconocimiento de voz lo hace Android, no Taskillo, y puede '
              'enviar el audio a Google.',
            ),
            SizedBox(height: 12),
            Text(
              'Taskillo prefiere el reconocimiento del propio móvil, pero no '
              'todos lo tienen en español. En Android 11 o anterior, siempre se '
              'usa el servicio del sistema, sin reconocimiento local.',
            ),
            SizedBox(height: 12),
            Text(
              'Taskillo no guarda el audio ni lo que dices: solo la tarea que '
              'crees.',
            ),
            SizedBox(height: 12),
            Text(
              'Si aceptas, Android te pedirá permiso para usar el micrófono. '
              'Puedes dejar de usar la voz cuando quieras en Perfil.',
            ),
          ],
        ),
        actions: [
          TextButton(
            key: const Key('voz-aviso-no'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Ahora no'),
          ),
          TextButton(
            key: const Key('voz-aviso-aceptar'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Aceptar y dictar'),
          ),
        ],
      ),
    ) ??
    false;

/// Retirar la aceptación, en Perfil. Solo se enseña si se ha aceptado.
class VoiceConsentSetting extends ConsumerWidget {
  const VoiceConsentSetting({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        'Has aceptado dictar tareas con el reconocimiento de voz de Android, '
        'que puede enviar el audio a Google.',
      ),
      TextButton(
        key: const Key('perfil-voz-retirar'),
        style: TextButton.styleFrom(padding: EdgeInsets.zero),
        onPressed: () {
          final messenger = ScaffoldMessenger.of(context);
          final user = ref.read(voiceUserProvider);
          if (user == null) return;
          ref.read(voiceConsentProvider.notifier).revoke(user);
          messenger
            ..hideCurrentSnackBar()
            ..showSnackBar(
              const SnackBar(
                content: Text(
                  'Hecho. El asistente volverá a preguntar antes de escuchar.',
                ),
              ),
            );
        },
        child: const Text('Dejar de usar la voz'),
      ),
    ],
  );
}
