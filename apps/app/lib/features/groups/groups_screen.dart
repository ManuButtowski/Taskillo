import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/breakpoints.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/features/tasks/pending_deletions.dart';
import 'package:taskillo/shared/confirmar_salida.dart';
import 'package:taskillo/shared/ui/app_icons.dart';
import 'package:taskillo/shared/ui/empty_state.dart';
import 'package:taskillo/shared/ui/top_bar.dart';
import 'package:taskillo/shared/widgets.dart';
import 'package:taskillo/sync/offline_notice.dart';
import 'package:taskillo/sync/sync_indicator.dart';

import 'group_form.dart';
import 'groups_providers.dart';

/// Grupos (FR-017; láminas 9 y 14): filas con el icono en un cuadrado de su
/// color, nombre y "N tareas", asa para reordenar y "Sin grupo · color neutro"
/// al final. En compacto y medio, tocar abre el editor a pantalla completa
/// ([onCrear], [onEditar]); en amplio, lista y editor van juntos en la misma
/// vista (`selectedGroupProvider`, sin cambiar de ruta).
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

  /// En amplio: el editor del panel tiene cambios sin guardar (lo dice el
  /// propio editor en cada construcción con `onCambios`).
  bool _panelConCambios = false;

  /// En amplio, cambia el grupo del panel. Con cambios sin guardar pregunta
  /// antes, como al salir del editor en compacto (QA del bloque 6, hallazgo 2).
  Future<void> _elegirEnPanel(GroupSelection seleccion) async {
    final notificador = ref.read(selectedGroupProvider.notifier);
    if (ref.read(selectedGroupProvider) == seleccion) return;
    if (_panelConCambios) {
      final descartar = await confirmarDescartar(context);
      if (!descartar || !mounted) return;
    }
    _panelConCambios = false;
    notificador.select(seleccion);
  }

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
    final amplio = windowClassOf(context) == WindowClass.expanded;
    final hayGrupos = grupos.value?.isNotEmpty == true;
    final crear = amplio
        ? () => _elegirEnPanel(const NewGroup())
        : widget.onCrear;
    return Scaffold(
      appBar: TopBar(
        title: 'Grupos',
        actions: [
          if (amplio && hayGrupos)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: FilledButton.icon(
                key: const Key('grupos-nuevo'),
                onPressed: crear,
                icon: const Icon(AppIcons.add),
                label: const Text('Nuevo grupo'),
              ),
            ),
        ],
        sync: const SyncIndicator(),
      ),
      floatingActionButton: !amplio && hayGrupos
          ? FloatingActionButton.extended(
              key: const Key('grupos-nuevo'),
              // Sin vuelo Hero: las ramas de las pestañas siguen montadas y
              // varios FAB con la etiqueta por defecto chocarían.
              heroTag: null,
              onPressed: crear,
              icon: const Icon(AppIcons.add),
              label: const Text('Nuevo grupo'),
            )
          : null,
      body: OfflineNoticeArea(
        child: grupos.when(
          data: (lista) {
            final visibles = _conOrdenProvisional(lista);
            if (visibles.isEmpty &&
                !(amplio && ref.watch(selectedGroupProvider) is NewGroup)) {
              return _vacio(crear);
            }
            return amplio ? _amplio(visibles) : _lista(visibles);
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

  Widget _vacio(VoidCallback? crear) => Center(
    child: SingleChildScrollView(
      child: EmptyState(
        icon: AppIcons.navGroups,
        title: 'Aún no tienes grupos',
        message:
            'Un grupo reúne tareas del mismo tema (trabajo, casa, estudios) '
            'y les da un color para distinguirlas.',
        action: FilledButton(
          onPressed: crear,
          child: const Text('Crear grupo'),
        ),
      ),
    ),
  );

  /// Lista y editor en la misma vista (lámina 14).
  Widget _amplio(List<LocalTaskGroup> grupos) {
    final seleccion = ref.watch(selectedGroupProvider);
    final elegido = switch (seleccion) {
      EditingGroup(:final id) =>
        grupos.where((g) => g.id == id).firstOrNull ?? grupos.firstOrNull,
      NewGroup() => null,
      null => grupos.firstOrNull,
    };
    final seleccionar = ref.read(selectedGroupProvider.notifier).select;
    return Align(
      alignment: Alignment.topLeft,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 360,
              child: Card(
                key: const Key('grupos-lista-panel'),
                margin: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                child: _lista(
                  grupos,
                  elegido: seleccion is NewGroup ? null : elegido?.id,
                  onElegir: (g) {
                    if (seleccion is! NewGroup && g.id == elegido?.id) return;
                    _elegirEnPanel(EditingGroup(g.id));
                  },
                  enTarjeta: true,
                ),
              ),
            ),
            const SizedBox(width: 24),
            Expanded(
              child: GroupFormScreen(
                key: ValueKey(
                  seleccion is NewGroup ? 'nuevo' : 'g-${elegido?.id}',
                ),
                grupo: seleccion is NewGroup ? null : elegido,
                panel: true,
                onCambios: (hay) => _panelConCambios = hay,
                onGuardado: (creado) {
                  if (creado != null) seleccionar(EditingGroup(creado.id));
                },
                onCerrar: () => seleccionar(null),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _lista(
    List<LocalTaskGroup> grupos, {
    String? elegido,
    void Function(LocalTaskGroup)? onElegir,
    bool enTarjeta = false,
  }) {
    final escritorio = _esEscritorio(Theme.of(context).platform);
    final tema = Theme.of(context);
    final cuentas = ref.watch(groupTaskCountsProvider).value;
    final editar = onElegir ?? widget.onEditar;
    return ReorderableListView.builder(
      key: const Key('grupos-lista'),
      buildDefaultDragHandles: false,
      shrinkWrap: enTarjeta,
      padding: EdgeInsets.fromLTRB(
        enTarjeta ? 8 : 0,
        0,
        enTarjeta ? 8 : 0,
        enTarjeta ? 8 : 88,
      ),
      // Con un solo grupo no hay nada que reordenar: sin pista.
      header: grupos.length < 2
          ? null
          : Padding(
              key: const Key('pista-reordenar'),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Text(
                escritorio
                    ? 'Arrastra para cambiar el orden (o Alt + flechas).'
                    : 'Mantén pulsado y arrastra para cambiar el orden.',
                style: tema.textTheme.bodySmall?.copyWith(
                  color: tema.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
      footer: _SinGrupo(tareas: cuentas == null ? null : cuentas[null] ?? 0),
      itemCount: grupos.length,
      onReorderItem: (de, a) => _reordenar(grupos, de, a),
      itemBuilder: (context, i) {
        final g = grupos[i];
        final fila = _Fila(
          key: ValueKey(g.id),
          grupo: g,
          tareas: cuentas == null ? null : cuentas[g.id] ?? 0,
          elegida: elegido == g.id,
          onTap: editar == null ? null : () => editar(g),
          // Teclado (Windows): Alt + flecha arriba/abajo mueve la fila.
          onMover: (delta) {
            final a = i + delta;
            if (a >= 0 && a < grupos.length) _reordenar(grupos, i, a);
          },
          asa: grupos.length < 2
              ? null
              : ReorderableDragStartListener(
                  index: i,
                  child: Tooltip(
                    message: escritorio
                        ? 'Arrastra para reordenar (o Alt + flechas)'
                        : 'Arrastra para reordenar',
                    child: const Padding(
                      padding: EdgeInsets.all(12),
                      child: Icon(AppIcons.reorder),
                    ),
                  ),
                ),
        );
        // En el móvil también se reordena manteniendo pulsada la fila.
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
    required this.tareas,
    this.elegida = false,
    this.onTap,
    this.asa,
  });

  final LocalTaskGroup grupo;
  final int? tareas;
  final bool elegida;
  final VoidCallback? onTap;
  final void Function(int delta) onMover;
  final Widget? asa;

  @override
  Widget build(BuildContext context) {
    final e = Theme.of(context).colorScheme;
    final tile = ListTile(
      onTap: onTap,
      selected: elegida,
      selectedTileColor: e.primaryContainer,
      selectedColor: e.onPrimaryContainer,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      minTileHeight: 64,
      leading: GroupSquare(grupo: grupo),
      title: Text(
        grupo.name,
        key: const Key('grupo-nombre'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w500),
      ),
      subtitle: tareas == null
          ? null
          : Text(textoDeTareas(tareas!), key: Key('grupo-tareas-${grupo.id}')),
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

/// "Sin grupo · color neutro", siempre al final y sin acciones (láminas 9 y 14).
class _SinGrupo extends StatelessWidget {
  const _SinGrupo({required this.tareas});

  final int? tareas;

  @override
  Widget build(BuildContext context) {
    final e = Theme.of(context).colorScheme;
    return Column(
      key: const Key('grupo-sin-grupo'),
      mainAxisSize: MainAxisSize.min,
      children: [
        const Divider(indent: 16, endIndent: 16),
        ListTile(
          minTileHeight: 64,
          leading: ExcludeSemantics(
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: colorSinGrupoDe(context),
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          title: Text('Sin grupo', style: TextStyle(color: e.onSurfaceVariant)),
          subtitle: Text(
            tareas == null
                ? 'color neutro'
                : '${textoDeTareas(tareas!)} · color neutro',
          ),
        ),
      ],
    );
  }
}

/// Fondo neutro del cuadrado de "Sin grupo".
Color colorSinGrupoDe(BuildContext context) =>
    Theme.of(context).colorScheme.surfaceContainerHighest;
