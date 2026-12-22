// Acciones sobre tareas compartidas por las vistas (Hoy, Sin fecha, Cuadrante): completar,
// saltar, borrar y editar. Vienen de la pantalla de Tareas provisional de la 003 (retirada en la 004).
import 'package:flutter/foundation.dart' show Uint8List;
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/clock_time.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';

import 'edit_scope_dialog.dart';
import 'uncomplete_dialog.dart';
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

  /// Muestra un aviso. Con [accion] (p. ej. "Deshacer") dura
  /// [kVentanaDeshacer] y se cierra solo: `material_ui` deja en pantalla un
  /// `SnackBar` con acción salvo `persist: false` (QA del bloque 3 de la 005).
  /// Sin acción, los 4 s por defecto de `SnackBar`.
  void aviso(String texto, {SnackBarAction? accion}) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(texto),
          action: accion,
          duration: accion == null
              ? const Duration(milliseconds: 4000)
              : kVentanaDeshacer,
          persist: false,
        ),
      );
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
  ///
  /// Desmarcar un completado publicado, con intención de publicar o con foto
  /// pide confirmación con lo que se perderá (spec 009, T017; §6).
  Future<void> alternarHecha(
    LocalTask t, {
    required bool hecha,
    LocalDate? ocurrencia,
  }) => escribir(() async {
    if (!hecha) return repo.complete(t.id, occurrenceDate: ocurrencia);
    if (await repo.uncompleteLosesSocial(t.id, occurrenceDate: ocurrencia)) {
      if (!context.mounted || !await confirmarDesmarcar(context, t.title)) {
        return;
      }
    }
    await repo.uncomplete(t.id, occurrenceDate: ocurrencia);
  });

  /// Completa desde la ficha con comentario, foto y "Publicar en el timeline"
  /// (spec 009, T017). Sin extras es igual que [alternarHecha].
  Future<void> completarDesdeLaFicha(
    LocalTask t, {
    LocalDate? ocurrencia,
    String? comentario,
    bool publicar = false,
    Uint8List? foto,
  }) => escribir(
    () => repo.complete(
      t.id,
      occurrenceDate: ocurrencia,
      comment: comentario,
      publish: publicar,
      photo: foto,
    ),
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

  /// Aviso del diálogo de alcance si partir [t] desde [d] retiraría
  /// publicaciones (spec 009, T033); `null` si no se mueve nada social o no se
  /// puede leer la base (no impide editar).
  Future<String?> avisoAlPartir(LocalTask t, LocalDate d) async {
    try {
      return await repo.movesSocialCompletions(t, d)
          ? kSplitSocialWarning
          : null;
    } on Object catch (e) {
      debugPrint(
        'partir: no se pudo comprobar lo publicado (${e.runtimeType})',
      );
      return null;
    }
  }

  /// Abre el formulario de edición. En una recurrente pregunta antes el alcance
  /// (solo esta / esta y las siguientes); el formulario nunca edita su patrón en sitio.
  Future<void> editar(LocalTask t, Occurrence? ocurrencia) async {
    if (t.recurrenceType == null) {
      context.push('/tareas/editar', extra: t);
      return;
    }
    if (ocurrencia == null) return;
    final aviso = ocurrencia.occurrenceDate.compareTo(hoy()) >= 0
        ? await avisoAlPartir(t, ocurrencia.occurrenceDate)
        : null;
    if (!context.mounted) return;
    final peticion = await pedirAlcanceDeEdicion(
      context,
      tarea: t,
      ocurrencia: ocurrencia,
      hoy: hoy(),
      avisoSiguientes: aviso,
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

  /// Una ocurrencia se puede colocar en el cuadrante si está pendiente y no tiene hora
  /// (las hechas no se arrastran, FR-008).
  static bool puedeAsignarHora(TaskOccurrence o) =>
      !o.occurrence.done && o.occurrence.startTime == null;

  /// Asigna [minuto] como hora de inicio de una ocurrencia sin hora (research R7). Una
  /// puntual se edita en su sitio; en una recurrente se pregunta el alcance: "solo esta"
  /// o "esta y las siguientes" (solo si la ocurrencia es de hoy o posterior).
  ///
  /// Con [fecha] distinta del día de la ocurrencia (soltarla en otro día del Cuadrante
  /// semanal, research R11 de la 005) también la cambia de día; en una recurrente solo
  /// se puede mover esa ocurrencia ("Solo esta"): cambiar de día las siguientes es
  /// cambiar la regla, y eso se hace desde el formulario.
  Future<void> assignStartTime(
    TaskOccurrence o,
    int minuto, {
    LocalDate? fecha,
  }) async {
    if (!puedeAsignarHora(o)) return;
    final otroDia = fecha != null && fecha != o.occurrence.date;
    final destino = otroDia ? fecha : null;
    if (o.task.recurrenceType == null) {
      return writeStartTime(o, minuto, null, dia: destino);
    }
    final permiteSiguientes =
        !otroDia && o.occurrence.occurrenceDate.compareTo(hoy()) >= 0;
    final aviso = permiteSiguientes
        ? await avisoAlPartir(o.task, o.occurrence.occurrenceDate)
        : null;
    if (!context.mounted) return;
    final alcance = await showEditScopeDialog(
      context,
      tarea: o.task,
      avisoSiguientes: aviso,
      permiteSiguientes: permiteSiguientes,
      titulo: '¿A cuáles asignar la hora?',
      sinSiguientes: otroDia
          ? 'Al cambiarla de día solo se mueve esta. Para cambiar el día de las '
                'siguientes, edita la tarea.'
          : null,
    );
    if (alcance == null) return;
    await writeStartTime(o, minuto, alcance, dia: destino);
  }

  /// Escribe la hora de [assignStartTime] con el [alcance] ya elegido (nulo en una
  /// puntual). El esquema prohíbe una hora fija de aviso junto a una hora de inicio: en
  /// "esta y las siguientes" y en una puntual se convierte en "0 minutos antes" y se avisa;
  /// en "solo esta" la excepción no la toca. Sin "Deshacer": se puede volver a mover.
  /// Con [dia], la ocurrencia (o la puntual) pasa también a ese día.
  Future<void> writeStartTime(
    TaskOccurrence o,
    int minuto,
    EditScope? alcance, {
    LocalDate? dia,
  }) => escribir(() async {
    // Se relee la fila ahora: la sincronización pudo cambiarla desde que se vio
    // (y si ya no existe, `escribir` lo avisa).
    final t =
        await repo.byId(o.task.id) ?? (throw StateError('La tarea no existe'));
    final fecha = o.occurrence.occurrenceDate;
    try {
      if (t.recurrenceType != null && alcance == EditScope.soloEsta) {
        await repo.moveOnly(
          t.id,
          fecha,
          date: dia ?? o.occurrence.date,
          startTime: minuto,
          durationMinutes: null,
        );
        final fijaDeLaTarea = t.alarmTime;
        if (fijaDeLaTarea != null) {
          aviso(
            'La alarma sigue sonando a las ${formatClockTime(fijaDeLaTarea)}, '
            'no a la hora nueva.',
          );
        }
        return;
      }
      final base = TaskValues.fromLocal(t);
      final fija = base.alarmTime;
      final valores = base.copyWith(
        // Solo una puntual cambia de día aquí (una recurrente, con "Solo esta").
        scheduledDate: dia == null || t.recurrenceType != null
            ? null
            : () => dia,
        startTime: () => minuto,
        alarmTime: fija == null ? null : () => null,
        alarmOffsetMinutes: fija == null ? null : () => 0,
      );
      if (t.recurrenceType == null) {
        await repo.update(t.id, valores);
      } else {
        await repo.splitFrom(t, fecha, valores);
      }
      if (fija != null) {
        aviso(
          'La alarma de las ${formatClockTime(fija)} ahora suena a la hora de '
          'inicio (0 minutos antes).',
        );
      }
    } on TaskValidationException catch (e) {
      aviso(e.message);
    }
  });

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
