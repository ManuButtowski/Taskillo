import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/breakpoints.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/features/tasks/cup_marks.dart';
import 'package:taskillo/features/tasks/pending_deletions.dart';
import 'package:taskillo/features/tasks/task_actions.dart';
import 'package:taskillo/features/tasks/task_detail.dart';
import 'package:taskillo/features/tasks/task_tile.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';
import 'package:taskillo/shared/ui/app_icons.dart';
import 'package:taskillo/shared/ui/empty_state.dart';
import 'package:taskillo/shared/ui/top_bar.dart';
import 'package:taskillo/sync/offline_notice.dart';
import 'package:taskillo/sync/sync_indicator.dart';

/// Bandeja "Sin fecha" (FR-005; lámina 6), dentro de la rama del Calendario (flecha
/// atrás y pestaña Calendario marcada): las tareas sin fecha ni repetición en orden de
/// creación (ids UUIDv7), con su grupo o "Sin grupo" y un botón de calendario por fila
/// para darles fecha. Al dársela, la tarea sale de aquí y aparece en su día. Tocar la
/// fila abre su detalle.
class UndatedScreen extends ConsumerStatefulWidget {
  const UndatedScreen({super.key});

  @override
  ConsumerState<UndatedScreen> createState() => _UndatedScreenState();
}

class _UndatedScreenState extends ConsumerState<UndatedScreen> {
  @override
  void initState() {
    super.initState();
    // Se entra sin detalle abierto (el de una visita anterior no se reabre).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref
            .read(
              selectedOccurrenceProvider(DetailDestination.undated).notifier,
            )
            .select(null);
      }
    });
  }

  void _nueva() {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    context.push('/tareas/nueva', extra: const TaskValues(title: ''));
  }

  @override
  Widget build(BuildContext context) {
    final tareas = ref.watch(visibleUndatedProvider);
    final copas = ref.watch(cupMarksProvider).value ?? CupMarks.empty;
    final grupos = {
      for (final g
          in ref.watch(visibleGroupsProvider).value ?? const <LocalTaskGroup>[])
        g.id: g,
    };
    final elegida = windowClassOf(context) == WindowClass.compact
        ? null
        : ref.watch(selectedOccurrenceProvider(DetailDestination.undated));
    final acc = TaskActions.of(context, ref.read);
    final tema = Theme.of(context);
    final ayuda = tema.textTheme.bodyMedium?.copyWith(
      color: tema.colorScheme.onSurfaceVariant,
    );

    final List<Widget> filas = tareas.when(
      loading: () => const [SizedBox.shrink()],
      error: (_, _) => [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text('No se pudieron leer las tareas.', style: ayuda),
        ),
      ],
      data: (l) => l.isEmpty
          ? const [
              EmptyState(
                key: Key('sin-fecha-vacio'),
                icon: Symbols.inbox_rounded,
                title: 'Nada sin fecha',
                message: 'Las tareas sin fecha ni repetición aparecen aquí.',
              ),
            ]
          : [
              for (var i = 0; i < l.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                _fila(acc, l[i], grupos, elegida, copas),
              ],
            ],
    );

    return TaskDetailHost(
      destination: DetailDestination.undated,
      child: Scaffold(
        key: const Key('pantalla-sin-fecha'),
        appBar: const TopBar(
          title: 'Sin fecha',
          leading: BackButton(),
          sync: SyncIndicator(),
        ),
        floatingActionButton: FloatingActionButton(
          key: const Key('sin-fecha-nueva-tarea'),
          // Sin vuelo Hero: el armazón de debajo tiene sus propios FAB.
          heroTag: null,
          tooltip: 'Nueva tarea sin fecha',
          onPressed: _nueva,
          child: const Icon(AppIcons.add),
        ),
        body: OfflineNoticeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: anchoMaximoDeLista),
              child: ListView(
                // Hueco para que el botón flotante no tape la última fila.
                padding: const EdgeInsets.only(bottom: 88),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                    child: Text(
                      'Tareas sin fecha ni repetición. Pulsa el calendario de '
                      'una para darle fecha.',
                      style: ayuda,
                    ),
                  ),
                  const Divider(height: 1),
                  ...filas,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _fila(
    TaskActions acc,
    UndatedTaskEntry u,
    Map<String, LocalTaskGroup> grupos,
    OccurrenceKey? elegida,
    CupMarks copas,
  ) {
    final t = u.task;
    final clave = undatedKeyOf(t);
    return TaskTile(
      key: ValueKey('sin-fecha-${t.id}'),
      task: t,
      done: u.done,
      copa: copas.forOccurrence(t, null),
      grupo: grupos[t.groupId],
      showNoGroup: true,
      selected: elegida == clave,
      onToggle: () => acc.alternarHecha(t, hecha: u.done),
      onTap: () => ref
          .read(selectedOccurrenceProvider(DetailDestination.undated).notifier)
          .select(clave),
      trailing: IconButton(
        key: Key('dar-fecha-${t.id}'),
        tooltip: 'Dar fecha a «${t.title}»',
        icon: Icon(
          AppIcons.setDate,
          color: Theme.of(context).colorScheme.primary,
        ),
        onPressed: () => acc.asignarFecha(t),
      ),
      acciones: acc.acciones(t, editar: acc.editar),
    );
  }
}
