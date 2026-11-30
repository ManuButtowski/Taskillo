import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/tasks/pending_deletions.dart';
import 'package:taskillo/features/tasks/task_actions.dart';
import 'package:taskillo/features/tasks/task_tile.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';

import 'schedule_providers.dart';

/// Ancho máximo del contenido en ventanas anchas (punto 19 b de la 003).
const anchoMaximoDeLista = 720.0;

/// Lista del día (FR-001): alta rápida, las ocurrencias de hoy en el orden del
/// motor (con hora, luego sin hora; las completadas se quedan en su sitio,
/// tachadas), acceso a "Sin fecha" y un único botón "Nueva tarea".
///
/// Lee de la base local (`watch()`), así que se actualiza sola al llegar cambios
/// por sincronización y al pasar la medianoche, y nunca espera a la red.
class TodayScreen extends ConsumerStatefulWidget {
  const TodayScreen({super.key});

  @override
  ConsumerState<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends ConsumerState<TodayScreen> {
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

  /// Alta rápida (R9): la tarea es para hoy. Devuelve el foco al campo (H4 de la 003).
  Future<void> _alta() async {
    final titulo = _campo.text.trim();
    _foco.requestFocus();
    if (titulo.isEmpty) return;
    _campo.clear();
    try {
      await ref
          .read(tasksRepositoryProvider)
          .create(
            TaskValues(title: titulo, scheduledDate: ref.read(todayProvider)()),
          );
    } on TaskValidationException {
      _campo.text = titulo;
      if (mounted) _acc.aviso('El título no es válido.');
    }
  }

  void _nueva() {
    _acc.cerrarAvisos();
    final titulo = _campo.text.trim();
    _campo.clear();
    context.push(
      '/tareas/nueva',
      extra: TaskValues(
        title: titulo,
        scheduledDate: ref.read(todayProvider)(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hoy = ref.watch(todayProvider)();
    final ocurrencias = ref.watch(dayOccurrencesProvider(hoy));
    final pendientesSinFecha = ref.watch(
      visibleUndatedProvider.select(
        (a) => a.value?.where((u) => !u.done).length ?? 0,
      ),
    );
    final grupos = {
      for (final g
          in ref.watch(visibleGroupsProvider).value ?? const <LocalTaskGroup>[])
        g.id: g,
    };
    final tema = Theme.of(context);

    Widget aviso(String texto) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Text(
        texto,
        style: tema.textTheme.bodyMedium?.copyWith(
          color: tema.colorScheme.onSurfaceVariant,
        ),
      ),
    );

    final lista = ocurrencias.when(
      data: (l) {
        if (l.isEmpty) return [_VacioDeHoy(onNueva: _nueva)];
        return [
          for (final o in l)
            _fila(o, hoy, grupos),
        ];
      },
      loading: () => const <Widget>[SizedBox.shrink()],
      error: (_, _) => [aviso('No se pudieron leer las tareas.')],
    );

    return Scaffold(
      key: const Key('pantalla-hoy'),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('hoy-nueva-tarea'),
        onPressed: _nueva,
        icon: const Icon(Icons.add),
        label: const Text('Nueva tarea'),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: anchoMaximoDeLista),
          child: ListView(
            // Hueco para que el botón flotante no tape la última fila.
            padding: const EdgeInsets.only(bottom: 88),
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
                    labelText: 'Nueva tarea para hoy',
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
              ListTile(
                key: const Key('acceso-sin-fecha'),
                leading: const Icon(Icons.inbox_outlined),
                title: Text('Sin fecha ($pendientesSinFecha)'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/sin-fecha'),
              ),
              ...lista,
            ],
          ),
        ),
      ),
    );
  }

  Widget _fila(
    TaskOccurrence o,
    LocalDate hoy,
    Map<String, LocalTaskGroup> grupos,
  ) {
    final t = o.task;
    final fecha = o.occurrence.occurrenceDate;
    final recurrente = t.recurrenceType != null;
    final od = recurrente ? fecha : null;
    return TaskTile(
      key: ValueKey('hoy-${t.id}-$fecha'),
      task: t,
      occurrence: o.occurrence,
      hoy: hoy,
      done: o.occurrence.done,
      grupo: grupos[t.groupId],
      onToggle: () =>
          _acc.alternarHecha(t, hecha: o.occurrence.done, ocurrencia: od),
      acciones: _acc.acciones(
        t,
        ocurrencia: od,
        occ: recurrente ? o.occurrence : null,
        editar: _acc.editar,
      ),
    );
  }
}

class _VacioDeHoy extends StatelessWidget {
  const _VacioDeHoy({required this.onNueva});

  final VoidCallback onNueva;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Padding(
      key: const Key('hoy-vacio'),
      padding: const EdgeInsets.all(32),
      child: Column(
        children: [
          Icon(
            Icons.task_alt,
            size: 48,
            color: tema.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text('Nada para hoy', style: tema.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            'Escribe arriba para añadir una tarea o créala con detalles.',
            textAlign: TextAlign.center,
            style: tema.textTheme.bodyMedium?.copyWith(
              color: tema.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const Key('hoy-vacio-crear'),
            onPressed: onNueva,
            icon: const Icon(Icons.add),
            label: const Text('Crear tarea'),
          ),
        ],
      ),
    );
  }
}
