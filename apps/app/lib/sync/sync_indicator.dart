import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/breakpoints.dart';
import '../core/errores.dart';
import '../core/fallo_de_red.dart';
import '../core/theme.dart';
import '../shared/ui/app_icons.dart';
import 'sync_rejections.dart';
import 'sync_scheduler.dart';
import 'sync_status.dart';

/// Texto de la marca de aviso: "1 cambio no se pudo guardar" / "N cambios no
/// se pudieron guardar".
String textoDeRechazos(int n) => n == 1
    ? '1 cambio no se pudo guardar'
    : '$n cambios no se pudieron guardar';

/// Texto corto del estado, el que se ve junto al icono en amplio (FR-020).
String etiquetaDeEstado(SyncKind k) => switch (k) {
  SyncKind.synced => 'Sincronizado',
  SyncKind.syncing => 'Sincronizando…',
  SyncKind.offline => 'Sin conexión',
  SyncKind.error => 'Error al sincronizar',
};

/// Explicación del aviso flotante que se abre al tocar el indicador (lámina
/// 10): qué pasa y, si los hay, cuántos cambios quedan por subir. Fija: no
/// incluye nada del error ni de las filas.
String explicacionDeEstado(SyncStatus s) {
  final base = switch (s.kind) {
    SyncKind.synced => 'Tus cambios están guardados en el servidor.',
    SyncKind.syncing => 'Guardando tus cambios en el servidor…',
    SyncKind.offline =>
      'Sin conexión. Tus cambios se guardan en este dispositivo y se suben '
          'al volver la red.',
    SyncKind.error => textoDeFallo(s.fallo ?? FalloDeRed.servidor),
  };
  if (s.pending <= 0) return base;
  return '$base · ${textoDePendientes(s.pending)}';
}

/// "1 cambio pendiente" / "N cambios pendientes".
String textoDePendientes(int n) =>
    n == 1 ? '1 cambio pendiente' : '$n cambios pendientes';

/// Indicador del estado de sincronización para la barra superior (FR-020,
/// research R13): un icono de nube distinto para cada estado (no solo el
/// color) y, en amplio, su texto. Al tocarlo, un aviso flotante explica el
/// estado y los cambios pendientes. Nunca bloquea la interfaz. Si el servidor
/// rechazó cambios, añade una marca de aviso que abre un diálogo con la lista
/// (research.md R8 de la 002).
class SyncIndicator extends ConsumerStatefulWidget {
  const SyncIndicator({super.key});

  @override
  ConsumerState<SyncIndicator> createState() => _SyncIndicatorState();
}

class _SyncIndicatorState extends ConsumerState<SyncIndicator> {
  final _aviso = GlobalKey<TooltipState>();

  Timer? _cerrar;

  /// Muestra el aviso flotante y lo quita solo a los 6 s (también se quita al
  /// tocar fuera).
  void _explicar() {
    _aviso.currentState?.ensureTooltipVisible();
    _cerrar?.cancel();
    _cerrar = Timer(const Duration(seconds: 6), Tooltip.dismissAllToolTips);
  }

  @override
  void dispose() {
    _cerrar?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final estado = ref.watch(syncStatusProvider);
    final rechazos = ref.watch(syncRejectionsProvider);
    final esquema = Theme.of(context).colorScheme;
    final t = context.tokens;
    final amplio = windowClassOf(context) == WindowClass.expanded;
    // El icono va a 3:1 (componente); el texto, a 4,5:1 (QA del bloque 2,
    // hallazgo 2): en "Sin conexión" el texto usa `warningText`, no `warning`.
    final (icono, color, colorTexto) = switch (estado.kind) {
      SyncKind.synced => (AppIcons.synced, t.success, t.success),
      SyncKind.syncing => (
        AppIcons.syncing,
        esquema.onSurfaceVariant,
        esquema.onSurfaceVariant,
      ),
      SyncKind.offline => (AppIcons.offline, t.warning, t.warningText),
      SyncKind.error => (AppIcons.syncError, esquema.error, esquema.error),
    };
    final estadoWidget = Semantics(
      key: const Key('sync-indicator'),
      label: textoDeEstado(estado),
      button: true,
      container: true,
      excludeSemantics: true,
      onTap: _explicar,
      child: Tooltip(
        key: _aviso,
        message: explicacionDeEstado(estado),
        triggerMode: TooltipTriggerMode.manual,
        excludeFromSemantics: true,
        child: InkWell(
          key: const Key('sync-indicator-boton'),
          onTap: _explicar,
          customBorder: const StadiumBorder(),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icono, size: 22, color: color),
                  if (amplio) ...[
                    const SizedBox(width: 6),
                    Text(
                      etiquetaDeEstado(estado.kind),
                      key: const Key('sync-indicator-texto'),
                      style: Theme.of(context).textTheme.labelLarge!
                          .copyWith(color: colorTexto),
                    ),
                  ],
                ],
              ),
            ),
          ),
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
          icon: Icon(AppIcons.error, size: 20, color: esquema.error),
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
