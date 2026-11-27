import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'sync_status.dart';

/// Indicador discreto del estado de sincronización para la barra superior
/// (FR-013). Solo informa: no es interactivo y nunca bloquea la interfaz.
/// El estado se distingue por el icono (no solo por el color) y se anuncia
/// con una etiqueta semántica.
class SyncIndicator extends ConsumerWidget {
  const SyncIndicator({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final estado = ref.watch(syncStatusProvider);
    final texto = textoDeEstado(estado);
    final esquema = Theme.of(context).colorScheme;
    final (icono, color) = switch (estado.kind) {
      SyncKind.synced => (Icons.cloud_done_outlined, esquema.onSurfaceVariant),
      SyncKind.syncing => (Icons.sync, esquema.onSurfaceVariant),
      SyncKind.offline => (Icons.cloud_off_outlined, esquema.onSurfaceVariant),
      SyncKind.error => (Icons.sync_problem_outlined, esquema.error),
    };
    return Semantics(
      key: const Key('sync-indicator'),
      label: texto,
      container: true,
      excludeSemantics: true,
      child: Tooltip(
        message: texto,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Icon(icono, size: 20, color: color),
        ),
      ),
    );
  }
}
