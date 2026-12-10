import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../shared/ui/app_icons.dart';
import '../shared/ui/app_notice.dart';
import 'sync_indicator.dart' show textoDePendientes;
import 'sync_status.dart';

/// Título del aviso sin conexión: "Sin conexión · N cambios pendientes", o
/// solo "Sin conexión" si no queda nada por subir.
String tituloSinConexion(int pendientes) => pendientes <= 0
    ? 'Sin conexión'
    : 'Sin conexión · ${textoDePendientes(pendientes)}';

/// Aviso ámbar mientras no hay conexión (FR-021, research R13, lámina 10).
/// Solo lee el estado de sincronización; no cambia nada.
class OfflineNotice extends ConsumerWidget {
  const OfflineNotice({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final estado = ref.watch(syncStatusProvider);
    if (estado.kind != SyncKind.offline) return const SizedBox.shrink();
    return Padding(
      key: const Key('aviso-sin-conexion'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: AppNotice(
        kind: NoticeKind.warning,
        icon: AppIcons.offline,
        title: tituloSinConexion(estado.pending),
        message:
            'Puedes seguir usando Taskillo; se sincroniza al volver la red.',
      ),
    );
  }
}

/// Cuerpo de un destino con el [OfflineNotice] encima, justo bajo la barra
/// superior.
class OfflineNoticeArea extends StatelessWidget {
  const OfflineNoticeArea({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const OfflineNotice(),
      Expanded(child: child),
    ],
  );
}
