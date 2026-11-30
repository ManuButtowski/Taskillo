// Acciones sobre tareas compartidas por las vistas (Hoy, Sin fecha, Cuadrante): completar,
// saltar, borrar y editar. Vienen de la pantalla de Tareas provisional de la 003 (retirada en la 004).
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';

import 'edit_scope_dialog.dart';
import 'pending_deletions.dart';
import 'task_tile.dart';
import 'tasks_providers.dart';
import 'tasks_repository.dart';

/// Acciones de una pantalla, ligadas a su [context] (avisos y diálogos).
///
/// Se crea con [TaskActions.of] en cada `build` o al ejecutar una acción; no guarda
/// estado propio.
class TaskActions {
  TaskActions(
    this.context, {
    required this.repo,
    required this.pendientes,
    required this.hoy,
  });

  /// Desde un `ref` (de widget o de proveedor).
  factory TaskActions.of(
    BuildContext context,
    T Function<T>(ProviderListenable<T>) read,
  ) => TaskActions(
    context,
    repo: read(tasksRepositoryProvider),
    pendientes: read(pendingDeletionsProvider.notifier),
    hoy: read(todayProvider),
  );

  final BuildContext context;
  final TasksRepository repo;
  final PendingDeletions pendientes;
  final LocalDate Function() hoy;

  void aviso(String texto, {SnackBarAction? accion}) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(texto), action: accion));
  }

  /// Cierra el aviso de la lista (p. ej. "Deshacer") antes de abrir el
  /// formulario: el `ScaffoldMessenger` es global y, si no, quedaría encima de
  /// "Guardar". Ocultar un borrado pendiente no lo deshace: la escritura sigue
  /// su curso (`PendingDeletions`) y se hace a los 6 s.
  void cerrarAvisos() {
    if (context.mounted) ScaffoldMessenger.of(context).hideCurrentSnackBar();
  }

  /// Ejecuta una escritura; una tarea que ya no existe (p. ej. la borró otro
  /// dispositivo) se avisa en vez de romper.
  Future<void> escribir(Future<void> Function() accion) async {
    try {
      await accion();
    } on StateError {
      aviso('Esa tarea ya no existe.');
    } on ArgumentError {
      aviso('La lista ha cambiado; se ha actualizado.');
    }
  }

  /// Completa o desmarca una tarea de "Sin fecha" ([ocurrencia] nula) o una
  /// ocurrencia de una recurrente; las puntuales con fecha usan su propia fecha.
  Future<void> alternarHecha(
    LocalTask t, {
    required bool hecha,
    LocalDate? ocurrencia,
  }) => escribir(
    () => hecha
        ? repo.uncomplete(t.id, occurrenceDate: ocurrencia)
        : repo.complete(t.id, occurrenceDate: ocurrencia),
  );

  /// Salta una ocurrencia con "Deshacer".
  Future<void> saltar(LocalTask t, LocalDate ocurrencia) => escribir(() async {
    await repo.skip(t.id, ocurrencia);
    aviso(
      'Ocurrencia saltada.',
      accion: SnackBarAction(
        label: 'Deshacer',
        onPressed: () =>
            escribir(() => repo.restoreOccurrence(t.id, ocurrencia)),
      ),
    );
  });

  /// Borra la tarea con "Deshacer" y sin diálogo (research R7): la
  /// escritura se difiere 6 s en `PendingDeletions`.
  Future<void> borrar(LocalTask t) async {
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

  /// Abre el formulario de edición. En una recurrente pregunta antes el alcance
  /// (solo esta / esta y las siguientes); el formulario nunca edita su patrón en sitio.
  Future<void> editar(LocalTask t, Occurrence? ocurrencia) async {
    if (t.recurrenceType == null) {
      context.push('/tareas/editar', extra: t);
      return;
    }
    if (ocurrencia == null) return;
    final peticion = await pedirAlcanceDeEdicion(
      context,
      tarea: t,
      ocurrencia: ocurrencia,
      hoy: hoy(),
    );
    if (peticion != null && context.mounted) {
      context.push('/tareas/editar', extra: peticion);
    }
  }

  /// Asigna fecha a una tarea de "Sin fecha" con el selector del sistema. Se
  /// conserva todo lo demás (también una alarma "a las HH:MM", que con fecha ya
  /// es válida). Sin cambios si se cancela.
  Future<void> asignarFecha(LocalTask t) async {
    final inicio = hoy();
    final elegida = await showDatePicker(
      context: context,
      initialDate: DateTime(inicio.year, inicio.month, inicio.day),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (elegida == null) return;
    await escribir(() async {
      await repo.update(
        t.id,
        TaskValues.fromLocal(t).copyWith(
          scheduledDate: () =>
              LocalDate(elegida.year, elegida.month, elegida.day),
        ),
      );
      aviso('Fecha asignada.');
    });
  }

  /// Menú de acciones de una fila. [editar] nulo desactiva "Editar"; solo las
  /// recurrentes con [ocurrencia] se pueden saltar; [conAsignarFecha] añade
  /// "Asignar fecha" (la bandeja "Sin fecha").
  AccionesDeTarea acciones(
    LocalTask t, {
    LocalDate? ocurrencia,
    Occurrence? occ,
    void Function(LocalTask tarea, Occurrence? ocurrencia)? editar,
    bool conAsignarFecha = false,
  }) => AccionesDeTarea(
    onEditar: editar == null
        ? null
        : () {
            cerrarAvisos();
            editar(t, occ);
          },
    onSaltar: (t.recurrenceType != null && ocurrencia != null)
        ? () => saltar(t, ocurrencia)
        : null,
    onAsignarFecha: conAsignarFecha ? () => asignarFecha(t) : null,
    onBorrar: () => borrar(t),
  );
}
