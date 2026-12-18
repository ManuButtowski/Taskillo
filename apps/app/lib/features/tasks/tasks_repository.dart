import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../alarms/time_zones.dart';
import '../../data/generated/models/exception_kind.dart' as api;
import '../../data/generated/models/recurrence_type.dart' as api;
import '../../data/generated/models/sync_entity.dart';
import '../../data/generated/models/task_completion_input.dart';
import '../../data/generated/models/task_exception_input.dart';
import '../../data/generated/models/task_input.dart';
import '../../data/local/database.dart';
import '../../domain/clock_time.dart';
import '../../domain/cups/cups.dart';
import '../../domain/ids.dart';
import '../../domain/social/comment_text.dart';
import '../../domain/occurrences/engine.dart';
import '../../domain/occurrences/local_date.dart';
import '../../sync/outbox.dart';
import 'engine_rows.dart';

/// Un dato de la tarea no cumple las reglas de la API (research R12).
class TaskValidationException implements Exception {
  TaskValidationException(this.field, this.message);

  /// Campo del `TaskInput` (o de la excepción en `moveOnly`).
  final String field;
  final String message;

  @override
  String toString() => 'TaskValidationException($field): $message';
}

/// Máximo de caracteres del título y de las notas (como la API).
const maxTituloTarea = 200;
const maxNotasTarea = 2000;

/// Valores editables de una tarea con los tipos de la app: fechas
/// [LocalDate] y horas en minutos desde las 00:00. Una recurrente lleva
/// `scheduledDate: null`.
class TaskValues {
  const TaskValues({
    required this.title,
    this.groupId,
    this.notes,
    this.scheduledDate,
    this.startTime,
    this.durationMinutes,
    this.alarmOffsetMinutes,
    this.alarmTime,
    this.recurrenceType,
    this.recurrenceDays,
    this.recurrenceStartDate,
    this.recurrenceEndDate,
  });

  /// Valores de una fila local, para prellenar el formulario (alarma incluida:
  /// research R6-b).
  factory TaskValues.fromLocal(LocalTask t) => TaskValues(
    title: t.title,
    groupId: t.groupId,
    notes: t.notes,
    scheduledDate: parseLocalDate(t.scheduledDate),
    startTime: t.startTime,
    durationMinutes: t.durationMinutes,
    alarmOffsetMinutes: t.alarmOffsetMinutes,
    alarmTime: t.alarmTime,
    recurrenceType: parseRecurrenceType(t.recurrenceType),
    recurrenceDays: parseRecurrenceDays(t.recurrenceDays),
    recurrenceStartDate: parseLocalDate(t.recurrenceStartDate),
    recurrenceEndDate: parseLocalDate(t.recurrenceEndDate),
  );

  final String title;
  final String? groupId;
  final String? notes;
  final LocalDate? scheduledDate;

  /// Minutos desde las 00:00.
  final int? startTime;
  final int? durationMinutes;
  final int? alarmOffsetMinutes;

  /// Minutos desde las 00:00.
  final int? alarmTime;
  final RecurrenceType? recurrenceType;
  final List<int>? recurrenceDays;
  final LocalDate? recurrenceStartDate;
  final LocalDate? recurrenceEndDate;

  /// Los campos que admiten `null` se pasan como función (`() => null` vacía).
  TaskValues copyWith({
    String? title,
    String? Function()? groupId,
    String? Function()? notes,
    LocalDate? Function()? scheduledDate,
    int? Function()? startTime,
    int? Function()? durationMinutes,
    int? Function()? alarmOffsetMinutes,
    int? Function()? alarmTime,
    RecurrenceType? Function()? recurrenceType,
    List<int>? Function()? recurrenceDays,
    LocalDate? Function()? recurrenceStartDate,
    LocalDate? Function()? recurrenceEndDate,
  }) => TaskValues(
    title: title ?? this.title,
    groupId: groupId == null ? this.groupId : groupId(),
    notes: notes == null ? this.notes : notes(),
    scheduledDate: scheduledDate == null ? this.scheduledDate : scheduledDate(),
    startTime: startTime == null ? this.startTime : startTime(),
    durationMinutes: durationMinutes == null
        ? this.durationMinutes
        : durationMinutes(),
    alarmOffsetMinutes: alarmOffsetMinutes == null
        ? this.alarmOffsetMinutes
        : alarmOffsetMinutes(),
    alarmTime: alarmTime == null ? this.alarmTime : alarmTime(),
    recurrenceType: recurrenceType == null
        ? this.recurrenceType
        : recurrenceType(),
    recurrenceDays: recurrenceDays == null
        ? this.recurrenceDays
        : recurrenceDays(),
    recurrenceStartDate: recurrenceStartDate == null
        ? this.recurrenceStartDate
        : recurrenceStartDate(),
    recurrenceEndDate: recurrenceEndDate == null
        ? this.recurrenceEndDate
        : recurrenceEndDate(),
  );
}

/// Una ocurrencia con su tarea (para la lista: título, grupo, alarma).
class TaskOccurrence {
  const TaskOccurrence(this.task, this.occurrence);

  final LocalTask task;
  final Occurrence occurrence;
}

/// Una tarea de la bandeja "Sin fecha".
class UndatedTaskEntry {
  const UndatedTaskEntry(this.task, {required this.done});

  final LocalTask task;
  final bool done;
}

/// Tareas, excepciones y completados sobre la base local (data-model.md,
/// "Escrituras del repositorio"; research R5 y R6). Cada escritura guarda
/// las filas y sus entradas de la cola en **una** transacción y, si cambió
/// algo, avisa al motor con [onLocalChange].
///
/// La lógica de ocurrencias es la del motor (`domain/occurrences/engine.dart`)
/// y los ids de excepciones y completados son los derivados de
/// `domain/ids.dart`.
class TasksRepository {
  TasksRepository(
    this._db,
    this._outbox, {
    required this.onLocalChange,
    required this._today,
    required this._timeZone,
    DateTime Function()? now,
    String Function()? newId,
  }) : _now = now ?? DateTime.now,
       _newId = newId ?? (() => const Uuid().v7());

  final AppDatabase _db;
  final Outbox _outbox;
  final void Function() onLocalChange;

  /// Fecha de hoy en la zona del usuario (research R10).
  final LocalDate Function() _today;

  /// Zona IANA del perfil en caché: fija el día de copas provisional de un
  /// completado (spec 007, research R5).
  final String Function() _timeZone;
  final DateTime Function() _now;
  final String Function() _newId;

  // ---------------------------------------------------------------------------
  // Lecturas
  // ---------------------------------------------------------------------------

  Future<LocalTask?> byId(String id) => _taskById(id).getSingleOrNull();

  /// Ocurrencias de [range] calculadas con el motor; se recalculan con cada
  /// cambio de las tres tablas.
  Stream<List<TaskOccurrence>> watchOccurrences(
    DateRange range, {
    RangeMode mode = RangeMode.belongs,
  }) => _watchSnapshot().map((s) {
    final byId = {for (final t in s.tasks) t.id: t};
    return [
      for (final o in occurrences(s.input, range, mode))
        TaskOccurrence(byId[o.taskId]!, o),
    ];
  });

  /// Bandeja "Sin fecha" (sin fecha ni recurrencia), en el orden del motor.
  Stream<List<UndatedTaskEntry>> watchUndated() => _watchSnapshot().map((s) {
    final byId = {for (final t in s.tasks) t.id: t};
    return [
      for (final u in undated(s.input))
        UndatedTaskEntry(byId[u.taskId]!, done: u.done),
    ];
  });

  /// Tareas que se repiten (Plantillas, FR-015; research R12), de solo lectura: cada
  /// una con sus excepciones y completados, para calcular la próxima pendiente con el
  /// motor. Las borradas no están en la base local (el borrado quita la fila).
  Stream<List<RecurringTask>> watchRecurring() => _watchSnapshot().map(
    (s) => [
      for (final t in s.tasks)
        if (t.recurrenceType != null)
          RecurringTask(
            t,
            exceptions: [
              for (final e in s.input.exceptions)
                if (e.taskId == t.id) e,
            ],
            completions: [
              for (final c in s.input.completions)
                if (c.taskId == t.id) c,
            ],
          ),
    ],
  );

  // ---------------------------------------------------------------------------
  // Tareas
  // ---------------------------------------------------------------------------

  Future<LocalTask> create(TaskValues values) async {
    final v = _validate(values);
    final task = await _db.transaction(() async {
      final id = _newId();
      await _writeTask(id, v, localVersion: null, exists: false);
      return _taskById(id).getSingle();
    });
    onLocalChange();
    return task;
  }

  /// Edita la tarea en su sitio. En una recurrente cambia también sus
  /// ocurrencias pasadas: la pantalla solo llega aquí para cambios que no
  /// las reescriben (el grupo, que se lee de la tarea) o desde [splitFrom].
  Future<void> update(String id, TaskValues values) async {
    final v = _validate(values);
    await _db.transaction(() async {
      final actual = await _requireTask(id);
      await _writeTask(id, v, localVersion: actual.version, exists: true);
    });
    onLocalChange();
  }

  /// Borra la tarea y sus excepciones locales (las excepciones antes que la
  /// tarea). Sus completados no se tocan: el servidor también los conserva
  /// ocultos (decisiones de la 003).
  Future<void> delete(String id) async {
    final borrado = await _db.transaction(() => _deleteRows(id));
    if (borrado) onLocalChange();
  }

  /// Cuerpo de [delete], sin avisar al motor: lo reutiliza el borrado de un
  /// grupo con sus tareas. Debe correr dentro de una transacción.
  Future<bool> _deleteRows(String id) async {
    final actual = await byId(id);
    if (actual == null) return false;
    final excepciones = await _exceptionsOf(id).get();
    for (final e in excepciones) {
      await _deleteException(e);
    }
    await (_db.delete(_db.tasks)..where((t) => t.id.equals(id))).go();
    await _outbox.enqueueDelete(
      entity: SyncEntity.task,
      rowId: id,
      localVersion: actual.version,
    );
    return true;
  }

  // ---------------------------------------------------------------------------
  // Tareas de un grupo (borrado de grupo, research R7)
  // ---------------------------------------------------------------------------

  /// Id y grupo de cada tarea viva, de solo lectura (recuento "N tareas" de
  /// Grupos, T026). Emite al suscribirse y con cada cambio de la tabla.
  Stream<List<({String id, String? groupId})>> watchTaskGroups() => _db
      .select(_db.tasks)
      .watch()
      .map((filas) => [for (final t in filas) (id: t.id, groupId: t.groupId)]);

  /// Ids de las tareas vivas del grupo.
  Future<List<String>> idsOfGroup(String groupId) async {
    final filas =
        await (_db.select(_db.tasks)
              ..where((t) => t.groupId.equals(groupId))
              ..orderBy([(t) => OrderingTerm.asc(t.id)]))
            .get();
    return [for (final t in filas) t.id];
  }

  /// Deja sin grupo todas las tareas vivas del grupo: un `upsert` por tarea.
  /// Sin avisar al motor ni abrir transacción: la abre y la cierra
  /// `GroupsRepository.delete`, que escribe después el `delete` del grupo
  /// (las tareas van antes en la cola).
  Future<void> releaseGroupTasks(String groupId) async {
    final filas = await (_db.select(
      _db.tasks,
    )..where((t) => t.groupId.equals(groupId))).get();
    for (final t in filas) {
      await _writeTask(
        t.id,
        TaskValues.fromLocal(t).copyWith(groupId: () => null),
        localVersion: t.version,
        exists: true,
      );
    }
  }

  /// Borra todas las tareas vivas del grupo (con sus excepciones). Misma
  /// regla de transacción que [releaseGroupTasks].
  Future<void> deleteGroupTasks(String groupId) async {
    for (final id in await idsOfGroup(groupId)) {
      await _deleteRows(id);
    }
  }

  /// "Esta y las siguientes" desde [d] (research R6) con los [values] del
  /// formulario. Devuelve el id de la tarea que queda con los valores nuevos.
  ///
  /// - [d] anterior a hoy: [ArgumentError] (no se reescriben ocurrencias
  ///   pasadas).
  /// - [d] = inicio de la plantilla: se edita en su sitio.
  /// - Si no: la original termina en `d − 1` y se crea una tarea nueva desde
  ///   [d]; sus completados con fecha ≥ [d] pasan a la nueva.
  /// - Excepciones de la original con fecha ≥ [d]: se borran; con
  ///   [carryFutureExceptions] se copian a la nueva (R6-b).
  /// - Completados que pasan a la nueva (spec 009, T033): lo privado viaja
  ///   (el comentario en el alta y la foto pendiente, reasignada al id nuevo)
  ///   y lo público se retira: nunca `publish`; la publicación, sus me gusta y
  ///   comentarios y la foto ya subida los quita el servidor al borrar el
  ///   completado antiguo. El diálogo avisa antes (`movedSocialCompletions`).
  Future<String> splitFrom(
    LocalTask task,
    LocalDate d,
    TaskValues values, {
    bool carryFutureExceptions = false,
  }) async {
    if (d.compareTo(_today()) < 0) {
      throw ArgumentError.value(
        d,
        'd',
        '"Esta y las siguientes" solo desde hoy en adelante',
      );
    }
    final original = engineTaskOf(task);
    final start = original.recurrenceStartDate;
    if (original.recurrenceType == null || start == null) {
      throw ArgumentError.value(task.id, 'task', 'no es recurrente');
    }
    if (!isOccurrence(original, d)) {
      throw ArgumentError.value(d, 'd', 'no es una ocurrencia de la tarea');
    }
    final inPlace = d == start;
    final nuevos = values.recurrenceType == null
        ? values
        : values.copyWith(recurrenceStartDate: () => d);
    final v = _validate(nuevos);

    final id = await _db.transaction(() async {
      final actual = await _requireTask(task.id);
      final futuras =
          await (_db.select(_db.taskExceptions)
                ..where(
                  (e) =>
                      e.taskId.equals(task.id) &
                      e.occurrenceDate.isBiggerOrEqualValue(d.toString()),
                )
                ..orderBy([(e) => OrderingTerm.asc(e.occurrenceDate)]))
              .get();

      if (inPlace) {
        // Cambios de `task` antes que los de sus hijas (D18).
        await _writeTask(
          task.id,
          v,
          localVersion: actual.version,
          exists: true,
        );
        if (!carryFutureExceptions) {
          for (final e in futuras) {
            await _deleteException(e);
          }
        }
        return task.id;
      }

      final cerrada = TaskValues.fromLocal(actual)
          .copyWith(recurrenceEndDate: () => d.addDays(-1));
      await _writeTask(
        task.id,
        cerrada,
        localVersion: actual.version,
        exists: true,
      );
      final nuevaId = _newId();
      await _writeTask(nuevaId, v, localVersion: null, exists: false);

      for (final e in futuras) {
        if (carryFutureExceptions && v.recurrenceType != null) {
          await _writeException(
            taskId: nuevaId,
            occurrenceDate: LocalDate.parse(e.occurrenceDate),
            kind: e.kind,
            newDate: e.newDate,
            newStartTime: e.newStartTime,
            newDurationMinutes: e.newDurationMinutes,
          );
        }
        await _deleteException(e);
      }

      final completados =
          await (_db.select(_db.taskCompletions)
                ..where(
                  (c) =>
                      c.taskId.equals(task.id) &
                      c.occurrenceDate.isBiggerOrEqualValue(d.toString()),
                )
                ..orderBy([(c) => OrderingTerm.asc(c.occurrenceDate)]))
              .get();
      for (final c in completados) {
        final fecha = LocalDate.parse(c.occurrenceDate);
        await _writeCompletion(
          nuevaId,
          fecha,
          completedAtMs: c.completedAt,
          comment: normalizeOutgoingComment(
            c.comment,
            maxLength: kCompletionCommentMax,
          ),
        );
        // La foto pendiente pasa al completado nuevo antes de borrar el
        // antiguo (que borraría la suya); conserva su createdAt.
        await (_db.update(
          _db.pendingPhotos,
        )..where((x) => x.completionId.equals(c.id))).write(
          PendingPhotosCompanion(
            completionId: Value(completionId(nuevaId, fecha)),
          ),
        );
        await _deleteCompletion(c);
      }
      return nuevaId;
    });
    onLocalChange();
    return id;
  }

  /// ¿Partir [task] desde [d] con [splitFrom] movería algún completado
  /// publicado, con intención de publicar o con foto subida? (spec 009, T033:
  /// el diálogo avisa de que eso se retira). Partir en su sitio (`d` = inicio)
  /// no mueve nada.
  Future<bool> movesSocialCompletions(LocalTask task, LocalDate d) async {
    if (task.recurrenceStartDate == null ||
        LocalDate.parse(task.recurrenceStartDate!) == d) {
      return false;
    }
    final fila =
        await (_db.select(_db.taskCompletions)
              ..where(
                (c) =>
                    c.taskId.equals(task.id) &
                    c.occurrenceDate.isBiggerOrEqualValue(d.toString()) &
                    (c.publishedAt.isNotNull() |
                        c.publishPending.equals(true) |
                        c.hasPhoto.equals(true)),
              )
              ..limit(1))
            .getSingleOrNull();
    return fila != null;
  }

  // ---------------------------------------------------------------------------
  // Completados (research R5)
  // ---------------------------------------------------------------------------

  /// Completa una ocurrencia. En una recurrente, [occurrenceDate] es la fecha
  /// **original** de la ocurrencia (US4-2). En una no recurrente se ignora: el
  /// completado lleva su `scheduledDate` o, si es "Sin fecha", la de hoy; si
  /// ya tiene alguno, no hace nada.
  ///
  /// [comment], [publish] y [photo] solo los usa la ficha (spec 009,
  /// data-model.md "Base local drift v7"): sin ellos, el `push` lleva
  /// exactamente `taskId`, `occurrenceDate` y `completedAt`. [photo] (WebP ya
  /// comprimido) queda como foto pendiente del completado, en la misma
  /// transacción; nunca viaja en el `push`.
  Future<void> complete(
    String taskId, {
    LocalDate? occurrenceDate,
    String? comment,
    bool publish = false,
    Uint8List? photo,
  }) async {
    final escrito = await _db.transaction(() async {
      final t = engineTaskOf(await _requireTask(taskId));
      final LocalDate fecha;
      if (t.recurrenceType == null) {
        if (await _completionsOf(taskId).get().then((l) => l.isNotEmpty)) {
          return false;
        }
        fecha = t.scheduledDate ?? _today();
      } else {
        fecha = _requireOccurrence(t, occurrenceDate);
        final id = completionId(taskId, fecha);
        if (await _completionById(id).getSingleOrNull() != null) return false;
      }
      await _writeCompletion(
        taskId,
        fecha,
        completedAtMs: _now().millisecondsSinceEpoch,
        // Lo que el servidor acepta: un comentario rechazado haría rechazar
        // el completado entero (QA de los bloques 1 y 3 de la 009).
        comment: normalizeOutgoingComment(
          comment,
          maxLength: kCompletionCommentMax,
        ),
        publish: publish,
      );
      if (photo != null) {
        await _db
            .into(_db.pendingPhotos)
            .insertOnConflictUpdate(
              PendingPhotosCompanion.insert(
                completionId: completionId(taskId, fecha),
                bytes: photo,
                createdAt: _now().millisecondsSinceEpoch,
              ),
            );
      }
      return true;
    });
    if (escrito) onLocalChange();
  }

  /// ¿Desmarcar perdería algo social? (spec 009, T017): un completado
  /// publicado, con intención de publicar, con foto subida o con foto
  /// pendiente. Misma selección que [uncomplete].
  Future<bool> uncompleteLosesSocial(
    String taskId, {
    LocalDate? occurrenceDate,
  }) async {
    final t = engineTaskOf(await _requireTask(taskId));
    final List<LocalTaskCompletion> filas;
    if (t.recurrenceType == null) {
      filas = await _completionsOf(taskId).get();
    } else {
      if (occurrenceDate == null) return false;
      final c = await _completionById(completionId(taskId, occurrenceDate))
          .getSingleOrNull();
      filas = [?c];
    }
    for (final c in filas) {
      if (c.publishedAt != null || c.publishPending || c.hasPhoto) return true;
      final foto =
          await (_db.selectOnly(_db.pendingPhotos)
                ..addColumns([_db.pendingPhotos.completionId])
                ..where(_db.pendingPhotos.completionId.equals(c.id)))
              .getSingleOrNull();
      if (foto != null) return true;
    }
    return false;
  }

  /// Desmarca. En una recurrente borra el completado de [occurrenceDate]; en
  /// una no recurrente, todos sus completados vivos.
  Future<void> uncomplete(String taskId, {LocalDate? occurrenceDate}) async {
    final borrado = await _db.transaction(() async {
      final t = engineTaskOf(await _requireTask(taskId));
      final List<LocalTaskCompletion> filas;
      if (t.recurrenceType == null) {
        filas = await _completionsOf(taskId).get();
      } else {
        final fecha = _requireOccurrence(t, occurrenceDate);
        final c = await _completionById(completionId(taskId, fecha))
            .getSingleOrNull();
        filas = [?c];
      }
      for (final c in filas) {
        await _deleteCompletion(c);
      }
      return filas.isNotEmpty;
    });
    if (borrado) onLocalChange();
  }

  // ---------------------------------------------------------------------------
  // Excepciones (research R6)
  // ---------------------------------------------------------------------------

  /// Salta la ocurrencia de [occurrenceDate] (excepción `SKIP`).
  Future<void> skip(String taskId, LocalDate occurrenceDate) async {
    await _db.transaction(() async {
      final t = engineTaskOf(await _requireTask(taskId));
      _requireOccurrence(t, occurrenceDate);
      await _writeException(
        taskId: taskId,
        occurrenceDate: occurrenceDate,
        kind: api.ExceptionKind.skip.value,
      );
    });
    onLocalChange();
  }

  /// "Solo esta": la ocurrencia original [occurrenceDate] pasa a [date],
  /// [startTime] y [durationMinutes] (excepción `MOVE` con solo lo que difiere
  /// de la plantilla). Si todo vuelve a ser como en la plantilla, borra la
  /// excepción. No se puede quitar la hora ni la duración de la plantilla
  /// (`null` en la excepción = la de la plantilla; limitación de R6).
  Future<void> moveOnly(
    String taskId,
    LocalDate occurrenceDate, {
    required LocalDate date,
    required int? startTime,
    required int? durationMinutes,
  }) async {
    final cambiado = await _db.transaction(() async {
      final fila = await _requireTask(taskId);
      final t = engineTaskOf(fila);
      _requireOccurrence(t, occurrenceDate);
      if (startTime == null && t.startTime != null) {
        throw TaskValidationException(
          'newStartTime',
          'Una ocurrencia no puede quedarse sin la hora de la tarea',
        );
      }
      if (startTime != null && !_isClock(startTime)) {
        throw TaskValidationException('newStartTime', 'Hora no válida');
      }
      if (durationMinutes != null) {
        if (startTime == null) {
          throw TaskValidationException(
            'newDurationMinutes',
            'La duración exige hora de inicio',
          );
        }
        if (durationMinutes < 1 || durationMinutes > 1440) {
          throw TaskValidationException(
            'newDurationMinutes',
            'La duración debe ser de 1 a 1440 minutos',
          );
        }
      } else if (startTime != null && t.durationMinutes != null) {
        throw TaskValidationException(
          'newDurationMinutes',
          'Una ocurrencia no puede quedarse sin la duración de la tarea',
        );
      }

      final newDate = date == occurrenceDate ? null : date;
      final newStart = startTime == t.startTime ? null : startTime;
      final newDuration = durationMinutes == t.durationMinutes
          ? null
          : durationMinutes;
      if (newDate == null && newStart == null && newDuration == null) {
        return _restore(taskId, occurrenceDate);
      }
      await _writeException(
        taskId: taskId,
        occurrenceDate: occurrenceDate,
        kind: api.ExceptionKind.move.value,
        newDate: newDate?.toString(),
        newStartTime: newStart,
        newDurationMinutes: newDuration,
      );
      return true;
    });
    if (cambiado) onLocalChange();
  }

  /// Deja la ocurrencia como en la plantilla (borra su excepción): "Deshacer"
  /// de saltar y vuelta atrás de "solo esta".
  Future<void> restoreOccurrence(
    String taskId,
    LocalDate occurrenceDate,
  ) async {
    final borrado = await _db.transaction(
      () => _restore(taskId, occurrenceDate),
    );
    if (borrado) onLocalChange();
  }

  // ---------------------------------------------------------------------------
  // Internos
  // ---------------------------------------------------------------------------

  Future<bool> _restore(String taskId, LocalDate occurrenceDate) async {
    final e =
        await (_db.select(_db.taskExceptions)
              ..where((e) => e.id.equals(exceptionId(taskId, occurrenceDate))))
            .getSingleOrNull();
    if (e == null) return false;
    await _deleteException(e);
    return true;
  }

  SimpleSelectStatement<$TasksTable, LocalTask> _taskById(String id) =>
      _db.select(_db.tasks)..where((t) => t.id.equals(id));

  SimpleSelectStatement<$TaskExceptionsTable, LocalTaskException> _exceptionsOf(
    String taskId,
  ) => _db.select(_db.taskExceptions)
    ..where((e) => e.taskId.equals(taskId))
    ..orderBy([(e) => OrderingTerm.asc(e.occurrenceDate)]);

  SimpleSelectStatement<$TaskCompletionsTable, LocalTaskCompletion>
  _completionsOf(String taskId) => _db.select(_db.taskCompletions)
    ..where((c) => c.taskId.equals(taskId))
    ..orderBy([(c) => OrderingTerm.asc(c.occurrenceDate)]);

  SimpleSelectStatement<$TaskCompletionsTable, LocalTaskCompletion>
  _completionById(String id) =>
      _db.select(_db.taskCompletions)..where((c) => c.id.equals(id));

  Future<LocalTask> _requireTask(String id) async {
    final t = await byId(id);
    if (t == null) throw StateError('La tarea $id no existe');
    return t;
  }

  LocalDate _requireOccurrence(EngineTask t, LocalDate? d) {
    if (t.recurrenceType == null) {
      throw ArgumentError.value(t.id, 'taskId', 'no es recurrente');
    }
    if (d == null || !isOccurrence(t, d)) {
      throw ArgumentError.value(d, 'occurrenceDate', 'no es una ocurrencia');
    }
    return d;
  }

  /// Escribe la fila y su `upsert`. [v] ya está validada.
  Future<void> _writeTask(
    String id,
    TaskValues v, {
    required int? localVersion,
    required bool exists,
  }) async {
    final days = v.recurrenceDays;
    final companion = TasksCompanion(
      groupId: Value(v.groupId),
      title: Value(v.title),
      notes: Value(v.notes),
      scheduledDate: Value(v.scheduledDate?.toString()),
      startTime: Value(v.startTime),
      durationMinutes: Value(v.durationMinutes),
      alarmOffsetMinutes: Value(v.alarmOffsetMinutes),
      alarmTime: Value(v.alarmTime),
      recurrenceType: Value(_apiRecurrence(v.recurrenceType)?.value),
      recurrenceDays: Value(days == null ? null : jsonEncode(days)),
      recurrenceStartDate: Value(v.recurrenceStartDate?.toString()),
      recurrenceEndDate: Value(v.recurrenceEndDate?.toString()),
    );
    if (exists) {
      await (_db.update(
        _db.tasks,
      )..where((t) => t.id.equals(id))).write(companion);
    } else {
      await _db.into(_db.tasks).insert(companion.copyWith(id: Value(id)));
    }
    await _outbox.enqueueUpsert(
      entity: SyncEntity.task,
      rowId: id,
      localVersion: localVersion,
      payload: _taskInput(v).toJson(),
    );
  }

  Future<void> _writeException({
    required String taskId,
    required LocalDate occurrenceDate,
    required String kind,
    String? newDate,
    int? newStartTime,
    int? newDurationMinutes,
  }) async {
    final id = exceptionId(taskId, occurrenceDate);
    final actual = await (_db.select(
      _db.taskExceptions,
    )..where((e) => e.id.equals(id))).getSingleOrNull();
    await _db
        .into(_db.taskExceptions)
        .insertOnConflictUpdate(
          TaskExceptionsCompanion.insert(
            id: id,
            taskId: taskId,
            occurrenceDate: occurrenceDate.toString(),
            kind: kind,
            newDate: Value(newDate),
            newStartTime: Value(newStartTime),
            newDurationMinutes: Value(newDurationMinutes),
            version: Value(actual?.version),
            serverSeq: Value(actual?.serverSeq),
            updatedAt: Value(actual?.updatedAt),
          ),
        );
    await _outbox.enqueueUpsert(
      entity: SyncEntity.taskException,
      rowId: id,
      localVersion: actual?.version,
      payload: TaskExceptionInput(
        taskId: taskId,
        occurrenceDate: occurrenceDate.toString(),
        kind: api.ExceptionKind.fromJson(kind),
        newDate: newDate,
        newStartTime: newStartTime == null
            ? null
            : formatClockTime(newStartTime),
        newDurationMinutes: newDurationMinutes,
      ).toJson(),
    );
  }

  Future<void> _deleteException(LocalTaskException e) async {
    await (_db.delete(
      _db.taskExceptions,
    )..where((x) => x.id.equals(e.id))).go();
    await _outbox.enqueueDelete(
      entity: SyncEntity.taskException,
      rowId: e.id,
      localVersion: e.version,
    );
  }

  /// Completado provisional (spec 007, research R5): sin copa (`null` = la
  /// decide el servidor) y con el día de copas de [completedAtMs] en la zona
  /// del perfil. Ninguno de los dos viaja en el `push`. [comment] y [publish]
  /// (spec 009) solo viajan si los hay: sin ellos, el payload tiene las tres
  /// claves de siempre (guardia en `tasks_repository_test.dart`).
  Future<void> _writeCompletion(
    String taskId,
    LocalDate occurrenceDate, {
    required int completedAtMs,
    String? comment,
    bool publish = false,
  }) async {
    final id = completionId(taskId, occurrenceDate);
    final completedAt = DateTime.fromMillisecondsSinceEpoch(
      completedAtMs,
      isUtc: true,
    );
    await _db
        .into(_db.taskCompletions)
        .insert(
          TaskCompletionsCompanion.insert(
            id: id,
            taskId: taskId,
            occurrenceDate: occurrenceDate.toString(),
            completedAt: completedAtMs,
            pointsAwarded: const Value(null),
            cupDate: Value(
              localCupDate(completedAt, knownTimeZone(_timeZone())).toString(),
            ),
            comment: Value(comment),
            publishPending: Value(publish),
          ),
        );
    await _outbox.enqueueUpsert(
      entity: SyncEntity.taskCompletion,
      rowId: id,
      localVersion: null,
      payload: TaskCompletionInput(
        taskId: taskId,
        occurrenceDate: occurrenceDate.toString(),
        completedAt: completedAt,
        comment: comment,
        publish: publish ? true : null,
      ).toJson(),
    );
  }

  /// Borra el completado y su foto pendiente, si la hay (spec 009): un
  /// completado que ya no existe no tiene a qué subirla.
  Future<void> _deleteCompletion(LocalTaskCompletion c) async {
    await (_db.delete(
      _db.taskCompletions,
    )..where((x) => x.id.equals(c.id))).go();
    await (_db.delete(
      _db.pendingPhotos,
    )..where((x) => x.completionId.equals(c.id))).go();
    await _outbox.enqueueDelete(
      entity: SyncEntity.taskCompletion,
      rowId: c.id,
      localVersion: c.version,
    );
  }

  /// Instantánea de las tres tablas; emite al suscribirse y con cada cambio.
  Stream<_Snapshot> _watchSnapshot() => _db
      .customSelect(
        'SELECT 1',
        readsFrom: {_db.tasks, _db.taskExceptions, _db.taskCompletions},
      )
      .watch()
      .asyncMap((_) => _snapshot());

  Future<_Snapshot> _snapshot() => _db.transaction(() async {
    final tasks = await _db.select(_db.tasks).get();
    final exceptions = await _db.select(_db.taskExceptions).get();
    final completions = await _db.select(_db.taskCompletions).get();
    return _Snapshot(
      tasks,
      EngineInput(
        tasks: [for (final t in tasks) engineTaskOf(t)],
        exceptions: [for (final e in exceptions) engineExceptionOf(e)],
        completions: [for (final c in completions) engineCompletionOf(c)],
      ),
    );
  });
}

/// Una tarea que se repite con sus excepciones y completados (entradas del motor).
class RecurringTask {
  const RecurringTask(
    this.task, {
    this.exceptions = const [],
    this.completions = const [],
  });

  final LocalTask task;
  final List<EngineException> exceptions;
  final List<EngineCompletion> completions;
}

class _Snapshot {
  const _Snapshot(this.tasks, this.input);

  final List<LocalTask> tasks;
  final EngineInput input;
}

api.RecurrenceType? _apiRecurrence(RecurrenceType? t) => switch (t) {
  null => null,
  RecurrenceType.daily => api.RecurrenceType.daily,
  RecurrenceType.weekly => api.RecurrenceType.weekly,
  RecurrenceType.monthly => api.RecurrenceType.monthly,
};

TaskInput _taskInput(TaskValues v) => TaskInput(
  groupId: v.groupId,
  title: v.title,
  notes: v.notes,
  scheduledDate: v.scheduledDate?.toString(),
  startTime: v.startTime == null ? null : formatClockTime(v.startTime!),
  durationMinutes: v.durationMinutes,
  alarmOffsetMinutes: v.alarmOffsetMinutes,
  alarmTime: v.alarmTime == null ? null : formatClockTime(v.alarmTime!),
  recurrenceType: _apiRecurrence(v.recurrenceType),
  recurrenceDays: v.recurrenceDays,
  recurrenceStartDate: v.recurrenceStartDate?.toString(),
  recurrenceEndDate: v.recurrenceEndDate?.toString(),
);

bool _isClock(int minutes) => minutes >= 0 && minutes <= 1439;

/// Normaliza y valida como el `TaskInput` de la API (research R12): recorta
/// el título, notas vacías → `null`, días ordenados y sin repetir.
TaskValues _validate(TaskValues v) {
  Never bad(String field, String message) =>
      throw TaskValidationException(field, message);

  final title = v.title.trim();
  if (title.isEmpty || title.length > maxTituloTarea) {
    bad('title', 'El título debe tener de 1 a 200 caracteres');
  }
  final notes = v.notes == '' ? null : v.notes;
  if (notes != null && notes.length > maxNotasTarea) {
    bad('notes', 'Las notas admiten como mucho 2000 caracteres');
  }
  final start = v.startTime, duration = v.durationMinutes;
  final offset = v.alarmOffsetMinutes, alarmTime = v.alarmTime;
  if (start != null && !_isClock(start)) bad('startTime', 'Hora no válida');
  if (alarmTime != null && !_isClock(alarmTime)) {
    bad('alarmTime', 'Hora no válida');
  }
  if (duration != null) {
    if (duration < 1 || duration > 1440) {
      bad('durationMinutes', 'La duración debe ser de 1 a 1440 minutos');
    }
    if (start == null) {
      bad('durationMinutes', 'La duración exige hora de inicio');
    }
  }
  if (offset != null) {
    if (offset < 0 || offset > 1440) {
      bad('alarmOffsetMinutes', 'La alarma debe ser de 0 a 1440 minutos antes');
    }
    if (start == null) {
      bad('alarmOffsetMinutes', '"Minutos antes" exige hora de inicio');
    }
  }
  if (alarmTime != null && (start != null || offset != null)) {
    bad('alarmTime', 'La alarma a una hora fija es solo para tareas sin hora');
  }
  final hasClock = start != null || alarmTime != null || offset != null;
  final type = v.recurrenceType;
  if (hasClock && v.scheduledDate == null && type == null) {
    bad('scheduledDate', 'La hora y la alarma exigen fecha o repetición');
  }

  final rawDays = v.recurrenceDays;
  final days = rawDays == null ? null : (rawDays.toSet().toList()..sort());
  if (type == null) {
    if (days != null) bad('recurrenceDays', 'Sin repetición no lleva días');
    if (v.recurrenceStartDate != null) {
      bad('recurrenceStartDate', 'Sin repetición no lleva inicio');
    }
    if (v.recurrenceEndDate != null) {
      bad('recurrenceEndDate', 'Sin repetición no lleva fin');
    }
  } else {
    if (v.scheduledDate != null) {
      bad('scheduledDate', 'Una tarea que se repite no lleva fecha');
    }
    final from = v.recurrenceStartDate, to = v.recurrenceEndDate;
    if (from == null) bad('recurrenceStartDate', 'Falta la fecha de inicio');
    if (to != null && to.compareTo(from) < 0) {
      bad('recurrenceEndDate', 'El fin no puede ser anterior al inicio');
    }
    switch (type) {
      case RecurrenceType.daily:
        if (days != null) bad('recurrenceDays', 'La diaria no lleva días');
      case RecurrenceType.weekly:
        if (days == null || days.isEmpty) {
          bad('recurrenceDays', 'Elige al menos un día de la semana');
        }
        if (days.any((d) => d < 1 || d > 7)) {
          bad('recurrenceDays', 'Días de la semana entre 1 y 7');
        }
      case RecurrenceType.monthly:
        if (days == null || days.length != 1 || days[0] < 1 || days[0] > 31) {
          bad('recurrenceDays', 'La mensual lleva un día entre 1 y 31');
        }
    }
  }

  return TaskValues(
    title: title,
    groupId: v.groupId,
    notes: notes,
    scheduledDate: v.scheduledDate,
    startTime: start,
    durationMinutes: duration,
    alarmOffsetMinutes: offset,
    alarmTime: alarmTime,
    recurrenceType: type,
    recurrenceDays: days,
    recurrenceStartDate: v.recurrenceStartDate,
    recurrenceEndDate: v.recurrenceEndDate,
  );
}
