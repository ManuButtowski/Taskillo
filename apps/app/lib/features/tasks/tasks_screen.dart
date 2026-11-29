import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/sync/sync_indicator.dart';

import 'pending_deletions.dart';
import 'task_tile.dart';
import 'tasks_providers.dart';
import 'tasks_repository.dart';

const _dias = [
  'lunes',
  'martes',
  'miércoles',
  'jueves',
  'viernes',
  'sábado',
  'domingo',
];
const _meses = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];

/// Cabecera de un día de "Próximas": "Hoy", "Mañana" o "lunes 12 de abril".
String etiquetaDeDia(LocalDate d, LocalDate hoy) {
  final diff = d.epochDay - hoy.epochDay;
  if (diff == 0) return 'Hoy';
  if (diff == 1) return 'Mañana';
  return '${_dias[d.isoWeekday - 1]} ${d.day} de ${_meses[d.month - 1]}';
}

/// Pantalla de tareas, mínima (la 004 la sustituye reutilizando [TaskTile]):
/// alta rápida, "Sin fecha" y "Próximas" (hoy + 60 días, agrupadas por día).
///
/// [onEditar] y [onNueva] abren el formulario (T014); sin ellos, "Editar" queda
/// desactivado y no hay botón de nueva tarea. Borrar una tarea no pide
/// confirmación: oculta la tarea y la escribe a los 6 s (`PendingDeletions`)
/// salvo que se pulse "Deshacer".
class TasksScreen extends ConsumerStatefulWidget {
  const TasksScreen({super.key, this.onEditar, this.onNueva});

  /// Tarea y, si es una ocurrencia de una recurrente, la ocurrencia.
  final void Function(LocalTask tarea, Occurrence? ocurrencia)? onEditar;

  /// Abre el formulario de una tarea nueva, con el título del alta rápida si
  /// ya se ha escrito.
  final void Function(String titulo)? onNueva;

  @override
  ConsumerState<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends ConsumerState<TasksScreen> {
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

  void _aviso(String texto, {SnackBarAction? accion}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(texto), action: accion));
  }

  /// Cierra el aviso de la lista (p. ej. "Deshacer") antes de abrir el
  /// formulario: el `ScaffoldMessenger` es global y, si no, quedaría encima de
  /// "Guardar". Ocultar un borrado pendiente no lo deshace: la escritura sigue
  /// su curso (`PendingDeletions`) y se hace a los 6 s.
  void _cerrarAvisos() => ScaffoldMessenger.of(context).hideCurrentSnackBar();

  /// Ejecuta una escritura; una tarea que ya no existe (p. ej. la borró otro
  /// dispositivo) se avisa en vez de romper.
  Future<void> _escribir(Future<void> Function() accion) async {
    try {
      await accion();
    } on StateError {
      if (mounted) _aviso('Esa tarea ya no existe.');
    } on ArgumentError {
      if (mounted) _aviso('La lista ha cambiado; se ha actualizado.');
    }
  }

  Future<void> _alta() async {
    final titulo = _campo.text.trim();
    _foco.requestFocus();
    if (titulo.isEmpty) return;
    _campo.clear();
    try {
      await ref.read(tasksRepositoryProvider).create(TaskValues(title: titulo));
    } on TaskValidationException {
      _campo.text = titulo;
      if (mounted) _aviso('El título no es válido.');
    }
  }

  /// Borra la tarea con "Deshacer" y sin diálogo (research R7): la
  /// escritura se difiere 6 s en `PendingDeletions`.
  Future<void> _borrar(LocalTask t) async {
    final repo = ref.read(tasksRepositoryProvider);
    final pendientes = ref.read(pendingDeletionsProvider.notifier);
    final mensajes = ScaffoldMessenger.of(context);
    final token = await pendientes.programar(
      tareas: {t.id},
      escribir: () async {
        try {
          await repo.delete(t.id);
        } on StateError {
          // Ya no existía (p. ej. la borró otro dispositivo): nada que hacer.
        }
      },
    );
    avisarBorradoConDeshacer(
      mensajes,
      pendientes,
      token,
      t.recurrenceType == null
          ? 'Tarea borrada.'
          : 'Tarea borrada con todas sus repeticiones.',
    );
  }

  AccionesDeTarea _acciones(
    LocalTask t, {
    LocalDate? ocurrencia,
    Occurrence? occ,
  }) {
    final repo = ref.read(tasksRepositoryProvider);
    return AccionesDeTarea(
      onEditar: widget.onEditar == null
          ? null
          : () {
              _cerrarAvisos();
              widget.onEditar!(t, occ);
            },
      onSaltar: (t.recurrenceType != null && ocurrencia != null)
          ? () => _escribir(() async {
              await repo.skip(t.id, ocurrencia);
              if (!mounted) return;
              _aviso(
                'Ocurrencia saltada.',
                accion: SnackBarAction(
                  label: 'Deshacer',
                  onPressed: () =>
                      _escribir(() => repo.restoreOccurrence(t.id, ocurrencia)),
                ),
              );
            })
          : null,
      onBorrar: () => _borrar(t),
    );
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(tasksRepositoryProvider);
    final hoy = ref.watch(todayProvider)();
    final sinFecha = ref.watch(visibleUndatedProvider);
    final proximas = ref.watch(visibleUpcomingProvider);
    final grupos = {
      for (final g
          in ref.watch(visibleGroupsProvider).value ?? const <LocalTaskGroup>[])
        g.id: g,
    };
    final tema = Theme.of(context);

    Widget cabecera(String texto, {bool dia = false}) => Padding(
      padding: EdgeInsets.fromLTRB(16, dia ? 12 : 20, 16, 4),
      child: Semantics(
        header: true,
        child: Text(
          texto,
          style: dia ? tema.textTheme.titleSmall : tema.textTheme.titleMedium,
        ),
      ),
    );
    Widget vacio(String texto) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Text(
        texto,
        style: tema.textTheme.bodyMedium?.copyWith(
          color: tema.colorScheme.onSurfaceVariant,
        ),
      ),
    );

    final hijos = <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: TextField(
          key: const Key('alta-rapida'),
          controller: _campo,
          focusNode: _foco,
          // En el móvil el teclado taparía la lista nada más entrar.
          autofocus: !_esMovil,
          textInputAction: TextInputAction.done,
          inputFormatters: [LengthLimitingTextInputFormatter(maxTituloTarea)],
          decoration: InputDecoration(
            labelText: 'Nueva tarea',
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
      cabecera('Sin fecha'),
      ...sinFecha.when(
        data: (l) => l.isEmpty
            ? [vacio('Nada pendiente sin fecha. Escribe arriba para añadir.')]
            : [
                for (final u in l)
                  TaskTile(
                    key: ValueKey('sin-fecha-${u.task.id}'),
                    task: u.task,
                    done: u.done,
                    grupo: grupos[u.task.groupId],
                    onToggle: () => _escribir(
                      () => u.done
                          ? repo.uncomplete(u.task.id)
                          : repo.complete(u.task.id),
                    ),
                    acciones: _acciones(u.task),
                  ),
              ],
        loading: () => const [SizedBox.shrink()],
        error: (_, _) => [vacio('No se pudieron leer las tareas.')],
      ),
      cabecera('Próximas'),
      ...proximas.when(
        data: (l) {
          if (l.isEmpty) {
            return [vacio('No hay tareas en los próximos $diasProximas días.')];
          }
          final widgets = <Widget>[];
          LocalDate? dia;
          for (final o in l) {
            // Lo que empezó ayer y sigue hoy (23:00 + 2 h vista a las 00:30)
            // va bajo "Hoy": una cabecera de ayer sería un día ya pasado.
            final cuando = o.occurrence.date.compareTo(hoy) < 0
                ? hoy
                : o.occurrence.date;
            if (dia != cuando) {
              dia = cuando;
              widgets.add(cabecera(etiquetaDeDia(dia, hoy), dia: true));
            }
            final fecha = o.occurrence.occurrenceDate;
            final t = o.task;
            final recurrente = t.recurrenceType != null;
            final od = recurrente ? fecha : null;
            widgets.add(
              TaskTile(
                key: ValueKey('prox-${t.id}-$fecha'),
                task: t,
                occurrence: o.occurrence,
                hoy: hoy,
                done: o.occurrence.done,
                grupo: grupos[t.groupId],
                onToggle: () => _escribir(
                  () => o.occurrence.done
                      ? repo.uncomplete(t.id, occurrenceDate: od)
                      : repo.complete(t.id, occurrenceDate: od),
                ),
                acciones: _acciones(
                  t,
                  ocurrencia: od,
                  occ: recurrente ? o.occurrence : null,
                ),
              ),
            );
          }
          return widgets;
        },
        loading: () => const [SizedBox.shrink()],
        error: (_, _) => [vacio('No se pudieron leer las tareas.')],
      ),
      const SizedBox(height: 24),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tareas'),
        actions: [
          if (widget.onNueva != null)
            IconButton(
              key: const Key('tareas-nueva-detalle'),
              icon: const Icon(Icons.edit_calendar_outlined),
              tooltip: 'Nueva tarea con detalles',
              onPressed: () {
                final titulo = _campo.text.trim();
                _campo.clear();
                _cerrarAvisos();
                widget.onNueva!(titulo);
              },
            ),
          const SyncIndicator(),
        ],
      ),
      body: ListView(children: hijos),
    );
  }
}
