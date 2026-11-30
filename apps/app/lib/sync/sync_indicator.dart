import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'sync_rejections.dart';
import 'sync_scheduler.dart';
import 'sync_status.dart';

/// Texto de la marca de aviso: "1 cambio no se pudo guardar" / "N cambios no
/// se pudieron guardar".
String textoDeRechazos(int n) => n == 1
    ? '1 cambio no se pudo guardar'
    : '$n cambios no se pudieron guardar';

/// Indicador discreto del estado de sincronización para la barra superior
/// (FR-013). El estado se distingue por el icono (no solo por el color) y se
/// anuncia con una etiqueta semántica; no es interactivo y nunca bloquea la
/// interfaz. Si el servidor rechazó cambios, añade una marca de aviso que
/// abre un diálogo con la lista (research.md R8).
class SyncIndicator extends ConsumerWidget {
  const SyncIndicator({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final estado = ref.watch(syncStatusProvider);
    final rechazos = ref.watch(syncRejectionsProvider);
    final texto = textoDeEstado(estado);
    final esquema = Theme.of(context).colorScheme;
    final (icono, color) = switch (estado.kind) {
      SyncKind.synced => (Icons.cloud_done_outlined, esquema.onSurfaceVariant),
      SyncKind.syncing => (Icons.sync, esquema.onSurfaceVariant),
      SyncKind.offline => (Icons.cloud_off_outlined, esquema.onSurfaceVariant),
      SyncKind.error => (Icons.sync_problem_outlined, esquema.error),
    };
    final estadoWidget = Semantics(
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
    if (rechazos.isEmpty) return estadoWidget;
    final aviso = textoDeRechazos(rechazos.length);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          key: const Key('sync-rejections'),
          tooltip: aviso,
          icon: Icon(Icons.error_outline, size: 20, color: esquema.error),
          onPressed: () => mostrarRechazos(context),
        ),
        estadoWidget,
      ],
    );
  }
}

/// Diálogo con los cambios rechazados; "Entendido" vacía la lista.
Future<void> mostrarRechazos(BuildContext context) =>
    showDialog<void>(context: context, builder: (_) => const _RechazosDialog());

class _RechazosDialog extends ConsumerWidget {
  const _RechazosDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rechazos = ref.watch(syncRejectionsProvider);
    return AlertDialog(
      title: Text(textoDeRechazos(rechazos.length)),
      content: SizedBox(
        width: 400,
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final r in rechazos) ListTile(title: Text(r.mensaje)),
          ],
        ),
      ),
      actions: [
        // Pide un ciclo con los canales de siempre (no cambia el sondeo ni el
        // ciclo): deja la copia local igual que el servidor. No borra los avisos.
        TextButton(
          onPressed: () {
            ref.read(syncSchedulerProvider).notifyLocalChange();
            Navigator.of(context).pop();
          },
          child: const Text('Sincronizar ahora'),
        ),
        FilledButton(
          onPressed: () {
            ref.read(syncRejectionsProvider.notifier).clear();
            Navigator.of(context).pop();
          },
          child: const Text('Entendido'),
        ),
      ],
    );
  }
}
