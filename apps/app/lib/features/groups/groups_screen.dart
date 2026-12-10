import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/shared/widgets.dart';
import 'package:taskillo/features/tasks/pending_deletions.dart';
import 'package:taskillo/shared/ui/top_bar.dart';
import 'package:taskillo/sync/sync_indicator.dart';
import 'package:taskillo/sync/offline_notice.dart';

import 'catalogo.dart';
import 'groups_providers.dart';

/// Lista de grupos desde la base local: color, icono y nombre, con reordenación
/// por arrastre (asas visibles en escritorio, pulsación larga en móvil).
///
/// [onCrear] y [onEditar] los conecta el formulario (T017); mientras no estén,
/// los botones correspondientes quedan desactivados.
class GroupsScreen extends ConsumerStatefulWidget {
  const GroupsScreen({super.key, this.onCrear, this.onEditar});

  final VoidCallback? onCrear;
  final void Function(LocalTaskGroup grupo)? onEditar;

  @override
  ConsumerState<GroupsScreen> createState() => _GroupsScreenState();
}

bool _esEscritorio(TargetPlatform p) =>
    p == TargetPlatform.windows ||
    p == TargetPlatform.linux ||
    p == TargetPlatform.macOS;

class _GroupsScreenState extends ConsumerState<GroupsScreen> {
  /// Orden mostrado justo tras soltar, hasta que la base lo confirme.
  List<LocalTaskGroup>? _provisional;

  /// Guardados de orden en curso: mientras haya alguno, un dato de la base que
  /// aún no trae el orden nuevo (un `pull` que cambia otra cosa) no descarta el
  /// orden provisional, para que no parpadee el orden antiguo.
  int _guardando = 0;

  Future<void> _reordenar(List<LocalTaskGroup> grupos, int de, int a) async {
    if (a == de) return;
    final nuevo = [...grupos];
    nuevo.insert(a, nuevo.removeAt(de));
    setState(() => _provisional = nuevo);
    final mensajes = ScaffoldMessenger.of(context);
    String? aviso;
    _guardando++;
    try {
      await ref.read(groupsRepositoryProvider).reorder([
        for (final g in nuevo) g.id,
      ]);
    } on ArgumentError {
      // La lista cambió mientras se arrastraba (p. ej. un pull creó un grupo):
      // se descarta el orden obsoleto y se muestra la lista actual.
      aviso = 'La lista ha cambiado; se ha actualizado.';
    } catch (_) {
      // Cualquier otro fallo de la base: nunca queda sin capturar.
      aviso = 'No se ha podido guardar el nuevo orden.';
    } finally {
      _guardando--;
    }
    if (!mounted) return;
    if (aviso != null) {
      setState(() => _provisional = null);
      mensajes.showSnackBar(SnackBar(content: Text(aviso)));
    }
  }

  /// La lista actual de la base en el orden provisional (con los datos más
  /// recientes de cada grupo). Si los grupos ya no son los mismos, la actual.
  List<LocalTaskGroup> _conOrdenProvisional(List<LocalTaskGroup> lista) {
    final provisional = _provisional;
    if (provisional == null || provisional.length != lista.length) return lista;
    final porId = {for (final g in lista) g.id: g};
    final ordenados = [for (final g in provisional) ?porId[g.id]];
    return ordenados.length == lista.length ? ordenados : lista;
  }

  @override
  Widget build(BuildContext context) {
    final grupos = ref.watch(visibleGroupsProvider);
    // Un nuevo dato de la base sustituye al orden provisional.
    ref.listen(visibleGroupsProvider, (_, nuevo) {
      final provisional = _provisional;
      if (provisional == null) return;
      final lista = nuevo.value;
      final yaGuardado = lista != null && _mismoOrden(lista, provisional);
      if (yaGuardado || _guardando == 0) {
        setState(() => _provisional = null);
      }
    });
    return Scaffold(
      appBar: const TopBar(title: 'Grupos', sync: SyncIndicator()),
      floatingActionButton: grupos.value?.isNotEmpty == true
          ? FloatingActionButton.extended(
              onPressed: widget.onCrear,
              icon: const Icon(Icons.add),
              label: const Text('Nuevo grupo'),
            )
          : null,
      body: OfflineNoticeArea(
        child: grupos.when(
          data: (lista) {
            final visibles = _conOrdenProvisional(lista);
            return visibles.isEmpty ? _vacio() : _lista(visibles);
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: AvisoDeError(
                  'No se pudieron leer los grupos de este dispositivo.',
                  onReintentar: () => ref.invalidate(groupsProvider),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _vacio() => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.folder_outlined,
            size: 48,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text(
            'Aún no tienes grupos',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            'Un grupo reúne tareas del mismo tema (trabajo, casa, estudios) '
            'y les da un color para distinguirlas.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: widget.onCrear,
            child: const Text('Crear grupo'),
          ),
        ],
      ),
    ),
  );

  Widget _lista(List<LocalTaskGroup> grupos) {
    final escritorio = _esEscritorio(Theme.of(context).platform);
    return ReorderableListView.builder(
      buildDefaultDragHandles: false,
      padding: const EdgeInsets.only(bottom: 88),
      // Con un solo grupo no hay nada que reordenar: sin pista.
      header: grupos.length < 2
          ? null
          : Padding(
              key: const Key('pista-reordenar'),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text(
                escritorio
                    ? 'Arrastra el asa de un grupo para reordenarlo (o Alt + flechas).'
                    : 'Mantén pulsado un grupo para reordenarlo.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
      itemCount: grupos.length,
      onReorderItem: (de, a) => _reordenar(grupos, de, a),
      itemBuilder: (context, i) {
        final g = grupos[i];
        final fila = _Fila(
          key: ValueKey(g.id),
          grupo: g,
          onTap: widget.onEditar == null ? null : () => widget.onEditar!(g),
          // Teclado (Windows): Alt + flecha arriba/abajo mueve la fila.
          onMover: (delta) {
            final a = i + delta;
            if (a >= 0 && a < grupos.length) _reordenar(grupos, i, a);
          },
          asa: escritorio
              ? ReorderableDragStartListener(
                  index: i,
                  child: const Tooltip(
                    message: 'Arrastra para reordenar (o Alt + flechas)',
                    child: Padding(
                      padding: EdgeInsets.all(12),
                      child: Icon(Icons.drag_indicator),
                    ),
                  ),
                )
              : null,
        );
        return escritorio
            ? fila
            : ReorderableDelayedDragStartListener(
                key: ValueKey(g.id),
                index: i,
                child: fila,
              );
      },
    );
  }
}

bool _mismoOrden(List<LocalTaskGroup> a, List<LocalTaskGroup> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i].id != b[i].id) return false;
  }
  return true;
}

class _Fila extends StatelessWidget {
  const _Fila({
    super.key,
    required this.grupo,
    required this.onMover,
    this.onTap,
    this.asa,
  });

  final LocalTaskGroup grupo;
  final VoidCallback? onTap;
  final void Function(int delta) onMover;
  final Widget? asa;

  @override
  Widget build(BuildContext context) {
    final color = colorDeGrupo(grupo, brillo: Theme.of(context).brightness);
    final icono = iconoDeGrupo(grupo.icon);
    final inicial = grupo.name.trim().isEmpty
        ? '?'
        : grupo.name.trim().characters.first.toUpperCase();
    final tile = ListTile(
      onTap: onTap,
      minTileHeight: 56,
      leading: CircleAvatar(
        backgroundColor: color,
        foregroundColor: colorSobre(color),
        child: icono != null ? Icon(icono) : Text(inicial),
      ),
      title: Text(
        grupo.name,
        key: const Key('grupo-nombre'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: asa,
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowUp, alt: true): () =>
            onMover(-1),
        const SingleActivator(LogicalKeyboardKey.arrowDown, alt: true): () =>
            onMover(1),
      },
      child: tile,
    );
  }
}
