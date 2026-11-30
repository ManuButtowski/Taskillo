import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/features/tasks/pending_deletions.dart';
import 'package:taskillo/features/tasks/task_actions.dart';
import 'package:taskillo/features/tasks/task_tile.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';
import 'package:taskillo/sync/sync_indicator.dart';

import 'today_screen.dart' show anchoMaximoDeLista;

/// Bandeja "Sin fecha" (FR-002): las tareas sin fecha ni repetición, en orden
/// de creación (ids UUIDv7), con alta rápida sin fecha y la acción "Asignar
/// fecha" en cada fila. Al asignarla, la tarea sale de aquí y aparece en su día.
class UndatedScreen extends ConsumerStatefulWidget {
  const UndatedScreen({super.key});

  @override
  ConsumerState<UndatedScreen> createState() => _UndatedScreenState();
}

class _UndatedScreenState extends ConsumerState<UndatedScreen> {
  final _campo = TextEditingController();
  final _foco = FocusNode();

  bool get _esMovil =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  @override
  void dispose() {
    _campo.dispose();
    _foco.dispose();
    super.dispose();
  }

  TaskActions get _acc => TaskActions.of(context, ref.read);

  /// Alta rápida sin fecha: la tarea queda en esta bandeja.
  Future<void> _alta() async {
    final titulo = _campo.text.trim();
    _foco.requestFocus();
    if (titulo.isEmpty) return;
    _campo.clear();
    try {
      await ref.read(tasksRepositoryProvider).create(TaskValues(title: titulo));
    } on TaskValidationException {
      _campo.text = titulo;
      if (mounted) _acc.aviso('El título no es válido.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final tareas = ref.watch(visibleUndatedProvider);
    final grupos = {
      for (final g
          in ref.watch(visibleGroupsProvider).value ?? const <LocalTaskGroup>[])
        g.id: g,
    };
    final tema = Theme.of(context);

    Widget texto(String t) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Text(
        t,
        style: tema.textTheme.bodyMedium?.copyWith(
          color: tema.colorScheme.onSurfaceVariant,
        ),
      ),
    );

    final filas = tareas.when(
      data: (l) => l.isEmpty
          ? [
              Padding(
                key: const Key('sin-fecha-vacio'),
                padding: const EdgeInsets.all(32),
                child: Center(
                  child: Text(
                    'Nada pendiente sin fecha. Escribe arriba para añadir.',
                    textAlign: TextAlign.center,
                    style: tema.textTheme.bodyMedium?.copyWith(
                      color: tema.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ]
          : [
              for (final u in l)
                TaskTile(
                  key: ValueKey('sin-fecha-${u.task.id}'),
                  task: u.task,
                  done: u.done,
                  grupo: grupos[u.task.groupId],
                  onToggle: () => _acc.alternarHecha(u.task, hecha: u.done),
                  acciones: _acc.acciones(
                    u.task,
                    editar: _acc.editar,
                    conAsignarFecha: true,
                  ),
                ),
            ],
      loading: () => const <Widget>[SizedBox.shrink()],
      error: (_, _) => [texto('No se pudieron leer las tareas.')],
    );

    return Scaffold(
      key: const Key('pantalla-sin-fecha'),
      appBar: AppBar(
        title: const Text('Sin fecha'),
        actions: const [SyncIndicator()],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: anchoMaximoDeLista),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: TextField(
                  key: const Key('alta-rapida'),
                  controller: _campo,
                  focusNode: _foco,
                  // En el móvil el teclado taparía la lista nada más entrar.
                  autofocus: !_esMovil,
                  textInputAction: TextInputAction.done,
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(maxTituloTarea),
                  ],
                  decoration: InputDecoration(
                    labelText: 'Nueva tarea sin fecha',
                    hintText: 'Escribe y pulsa Intro',
                    suffixIcon: IconButton(
                      tooltip: 'Añadir tarea',
                      icon: const Icon(Icons.add),
                      onPressed: _alta,
                    ),
                  ),
                  onSubmitted: (_) => _alta(),
                ),
              ),
              ...filas,
            ],
          ),
        ),
      ),
    );
  }
}
