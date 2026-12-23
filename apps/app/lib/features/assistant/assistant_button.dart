import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/ui/app_icons.dart';

/// Botones flotantes del Calendario y del Cuadrante: el «+» de siempre y, justo
/// encima, el del asistente (pequeño, para que el «+» siga siendo lo principal).
/// Los dos van sin `Hero` porque las ramas de las pestañas siguen montadas.
class NewTaskButtons extends StatelessWidget {
  const NewTaskButtons({super.key, required this.newKey, required this.onNew});

  /// Clave del «+» (la que ya tenían las pantallas).
  final Key newKey;
  final VoidCallback onNew;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        FloatingActionButton.small(
          key: const Key('abrir-asistente'),
          heroTag: null,
          tooltip: 'Asistente',
          onPressed: () => context.push<bool>('/asistente'),
          child: const Icon(AppIcons.assistant),
        ),
        const SizedBox(height: 12),
        FloatingActionButton(
          key: newKey,
          heroTag: null,
          tooltip: 'Nueva tarea',
          onPressed: onNew,
          child: const Icon(AppIcons.add),
        ),
      ],
    );
  }
}
