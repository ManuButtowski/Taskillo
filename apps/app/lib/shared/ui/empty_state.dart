import 'package:material_ui/material_ui.dart';

import 'app_icons.dart';

/// Estado vacío (FR-003, research R8): icono en un círculo, título y texto,
/// con una acción opcional. "Día libre", Plantillas vacía...
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    required this.message,
    this.icon = AppIcons.empty,
    this.action,
  });

  final String title;
  final String message;
  final IconData icon;

  /// Botón opcional (por ejemplo, "Nueva tarea").
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final e = Theme.of(context).colorScheme;
    final texto = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: e.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Icon(icon, size: 32, color: e.onPrimaryContainer),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Semantics(
            header: true,
            child: Text(
              title,
              style: texto.titleMedium!.copyWith(fontWeight: FontWeight.w500),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Text(
              message,
              style: texto.bodyMedium!.copyWith(color: e.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
          ),
          if (action case final a?) ...[const SizedBox(height: 16), a],
        ],
      ),
    );
  }
}
