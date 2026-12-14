import 'package:material_ui/material_ui.dart';

import '../marca/taskillo_logo.dart';

/// Barra superior de las pestañas (FR-003, research R8): logo opcional,
/// título, acción "Hoy" opcional, otras acciones e indicador de
/// sincronización (el de `lib/sync/`, que se pasa en [sync]).
class TopBar extends StatelessWidget implements PreferredSizeWidget {
  const TopBar({
    super.key,
    required this.title,
    this.showLogo = false,
    this.onToday,
    this.todayKey,
    this.actions = const [],
    this.sync,
    this.leading,
  });

  final String title;
  final bool showLogo;

  /// Si no es nulo, muestra el botón "Hoy".
  final VoidCallback? onToday;

  /// Clave del botón "Hoy" (para los tests de cada pantalla).
  final Key? todayKey;
  final List<Widget> actions;
  final Widget? sync;
  final Widget? leading;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      leading: leading,
      titleSpacing: leading == null ? 16 : 0,
      title: Row(
        children: [
          if (showLogo) ...[
            const TaskilloLogo(size: 28),
            const SizedBox(width: 10),
          ],
          Flexible(
            child: Semantics(
              header: true,
              // Si no cabe (320 dp con letra grande) se reduce; nunca se corta.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(title, maxLines: 1, softWrap: false),
              ),
            ),
          ),
        ],
      ),
      actions: [
        if (onToday != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: OutlinedButton(
              key: todayKey,
              onPressed: onToday,
              style: OutlinedButton.styleFrom(
                // Pastilla de 36 dp como en las láminas; la zona táctil sigue
                // siendo de 48 dp (padded).
                minimumSize: const Size(56, 36),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                tapTargetSize: MaterialTapTargetSize.padded,
              ),
              child: const Text('Hoy'),
            ),
          ),
        ...actions,
        ?sync,
        const SizedBox(width: 4),
      ],
    );
  }
}
