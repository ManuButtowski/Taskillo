import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

/// Explica el permiso de alarmas exactas antes de abrir los ajustes de Android
/// (FR-022; lámina 10). Devuelve `true` con "Ir a ajustes" y `false` con "Ahora
/// no" o si se cierra sin elegir: en ese caso no se abren los ajustes y las
/// alarmas pueden llegar con unos minutos de retraso.
Future<bool> showExactAlarmDialog(BuildContext context) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (context) {
      final tema = Theme.of(context);
      final cuerpo = tema.textTheme.bodyMedium?.copyWith(
        color: tema.colorScheme.onSurfaceVariant,
      );
      return AlertDialog(
        key: const Key('alarmas-exactas'),
        icon: const Icon(Symbols.alarm_rounded),
        title: const Text('Alarmas a la hora exacta'),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  const TextSpan(
                    text:
                        'Para que tus alarmas suenen justo a su hora, Android '
                        'pide un permiso: ',
                  ),
                  TextSpan(
                    text: 'Alarmas y recordatorios',
                    style: TextStyle(
                      fontWeight: FontWeight.w500,
                      color: tema.colorScheme.onSurface,
                    ),
                  ),
                  const TextSpan(
                    text: '. Te llevamos a los ajustes para activarlo.',
                  ),
                ],
              ),
              style: cuerpo,
            ),
            const SizedBox(height: 12),
            Text(
              'Si no lo activas, pueden sonar con unos minutos de retraso.',
              style: cuerpo,
            ),
          ],
        ),
        actions: [
          TextButton(
            key: const Key('alarmas-exactas-ahora-no'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Ahora no'),
          ),
          TextButton(
            key: const Key('alarmas-exactas-ajustes'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Ir a ajustes'),
          ),
        ],
      );
    },
  );
  return r ?? false;
}
