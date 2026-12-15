// Servicio de alarmas (research R9, puntos 2, 4, 5 y 6): compara las alarmas deseadas del
// planificador con la tabla local `scheduled_alarms` y solo cancela o programa las diferencias.
// Corre fuera del ciclo de sincronización (D4): escucha la base local.
import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/cross_isolate_lease.dart';
import '../data/local/database.dart';
import '../features/tasks/engine_rows.dart';
import 'alarm_planner.dart';
import 'alarm_scheduler.dart';

/// Preferencia local: ya se pidieron los permisos de avisos y alarmas (una sola vez).
const kAlarmPermissionsAskedKey = 'alarm_permissions_asked';

/// Preferencia local: hay alarmas programadas sin el permiso de alarmas exactas
/// (inexactas); al concederse, se reprograman todas en modo exacto.
const kAlarmInexactPendingKey = 'alarm_inexact_pending';

/// Nombre del arrendamiento entre motores de las alarmas.
const kAlarmsLease = 'alarms';

/// Si una reconciliación se abandona porque el arrendamiento no llegó, se
/// reintenta pasado este plazo: lo que tarda en caducar la fila de un motor que
/// murió (60 s) más un margen. Sin él, esperaría al siguiente cambio o a las 6 h.
const kAlarmLeaseRetry = Duration(seconds: 70);

/// Agrupa los cambios de la base antes de reconciliar.
const kAlarmReconcileDebounce = Duration(seconds: 1);

/// La ventana de 14 días avanza: se reconcilia aunque no cambie nada.
const kAlarmRenewEvery = Duration(hours: 6);

class AlarmService {
  AlarmService({
    required this._db,
    required this._scheduler,
    required this._prefs,
    required this._now,
    required this._zone,
    required this._sessionActive,
    required this._lease,
    this.askPermissions = true,
    this.explainExactAlarms,
    this.debounce = kAlarmReconcileDebounce,
    this.renewEvery = kAlarmRenewEvery,
    this.leaseRetry = kAlarmLeaseRetry,
  });

  final AppDatabase _db;
  final AlarmScheduler _scheduler;
  final SharedPreferences Function() _prefs;
  final DateTime Function() _now;
  final String Function() _zone;

  /// La sesión guardada sigue y la base es suya (`storedSessionUser`). Se mira
  /// antes de programar nada, dentro del arrendamiento `alarms`: otro motor de
  /// Flutter pudo perderla o cerrarla y cancelar las alarmas sin que este se
  /// entere (QA 006, bloque 5, hallazgo 1).
  final Future<bool> Function() _sessionActive;

  /// Arrendamiento `alarms` entre motores (research R4): una reconciliación de
  /// un motor no se cruza con la cancelación de otro. Quien cierra o pierde la
  /// sesión borra el perfil **antes** de [cancelAll]; así, la reconciliación que
  /// llegue después ya no ve sesión y no vuelve a programar nada.
  final CrossIsolateLease _lease;

  /// Falso en segundo plano (T020): no hay pantalla donde pedir permisos.
  final bool askPermissions;

  /// Diálogo "Alarmas a la hora exacta" (FR-022) que se muestra antes de abrir
  /// los ajustes de alarmas exactas; sin él no se abren.
  final Future<bool> Function()? explainExactAlarms;
  final Duration debounce;
  final Duration renewEvery;
  final Duration leaseRetry;

  StreamSubscription<Object?>? _cambios;
  Timer? _espera;
  Timer? _renovacion;
  Timer? _reintento;
  bool _reintentoReprograma = false;
  bool _iniciado = false;
  bool _cerrado = false;
  Future<void> _cola = Future.value();

  Future<T> _enCola<T>(Future<T> Function() tarea) {
    final r = _cola.then((_) => tarea());
    _cola = r.then<void>((_) {}, onError: (_) {});
    return r;
  }

  /// Arranca con la sesión: temporizador de escritorio, escucha de las tres
  /// tablas, renovación cada 6 h y una primera reconciliación que además
  /// reprograma las filas futuras (T018). Idempotente.
  Future<void> start() async {
    if (_iniciado || _cerrado) return;
    _iniciado = true;
    try {
      await _scheduler.start();
    } on Object catch (e) {
      debugPrint('alarmas: no se pudo arrancar el programador (${e.runtimeType})');
    }
    _cambios = _db
        .tableUpdates(
          TableUpdateQuery.onAllTables([
            _db.tasks,
            _db.taskExceptions,
            _db.taskCompletions,
          ]),
        )
        .listen((_) => requestReconcile());
    _renovacion = Timer.periodic(renewEvery, (_) => requestReconcile());
    unawaited(reconcile(reprogramar: true));
  }

  /// Vuelve a pedir al sistema las alarmas futuras de `scheduled_alarms` (al
  /// volver la app a primer plano): el sistema pudo perderlas (reinicio,
  /// permiso revocado, datos limpiados) sin que la tabla cambie. Idempotente:
  /// una alarma con el mismo id sustituye a la anterior.
  Future<void> reprogramarFuturas() async {
    if (_cerrado || !_iniciado) return;
    await reconcile(reprogramar: true);
  }

  /// Fin de sesión: deja de escuchar y para el temporizador. No cancela las
  /// alarmas (de eso se encarga [cancelAll]).
  Future<void> stop() async {
    _iniciado = false;
    _espera?.cancel();
    _espera = null;
    _renovacion?.cancel();
    _renovacion = null;
    _reintento?.cancel();
    _reintento = null;
    final c = _cambios;
    _cambios = null;
    if (c != null) unawaited(c.cancel());
    try {
      await _scheduler.stop();
    } on Object catch (e) {
      debugPrint('alarmas: no se pudo parar el programador (${e.runtimeType})');
    }
  }

  /// Cierra el servicio para siempre (fin del contenedor de providers).
  void dispose() {
    _cerrado = true;
    unawaited(stop());
  }

  /// Pide una reconciliación tras [debounce] sin más peticiones: cambios de la
  /// base, cambio de zona horaria.
  void requestReconcile() {
    // Parado (sin sesión, sesión caducada o cuenta cambiando): la base puede ser
    // de otro dueño y no debe programarse nada hasta que `start` la dé por buena.
    if (_cerrado || !_iniciado) return;
    _espera?.cancel();
    _espera = Timer(debounce, () {
      _espera = null;
      unawaited(reconcile());
    });
  }

  /// Cancela todas las notificaciones y vacía `scheduled_alarms` (cierre de
  /// sesión o cambio de cuenta; nunca con la sesión caducada). Lanza si el
  /// sistema no consigue cancelarlas: quien llama no debe seguir adelante.
  ///
  /// Antes de cancelar **para** el servicio (escucha, renovación y temporizador):
  /// entre este borrado y el cambio de dueño de la base no puede colarse una
  /// reconciliación que vuelva a programar las alarmas de la cuenta anterior.
  /// Quien abre la siguiente sesión lo arranca con [start].
  ///
  /// Va bajo el arrendamiento `alarms`, pero si no llega se cancela igual.
  Future<void> cancelAll() async {
    await stop();
    await _enCola(() async {
      Future<void> cancelar() async {
        await _scheduler.cancelAll();
        if (!_cerrado) await _db.delete(_db.scheduledAlarms).go();
      }

      try {
        await _lease.run(kAlarmsLease, cancelar);
      } on LeaseTimeoutException {
        debugPrint('alarmas: cancelación sin arrendamiento');
        await cancelar();
      }
    });
  }

  /// Ejecuta [tarea] bajo el arrendamiento `alarms` y solo si la sesión
  /// guardada sigue. Lanza [LeaseTimeoutException] si el arrendamiento no llega.
  Future<void> _conSesion(Future<void> Function() tarea) =>
      _lease.run(kAlarmsLease, () async {
        if (!await _sessionActive()) return;
        await tarea();
      });

  /// Deja `scheduled_alarms` y las notificaciones como pide el planificador.
  /// Las reconciliaciones se encadenan; un fallo se registra y no se propaga.
  ///
  /// Con [reprogramar], además vuelve a programar en el sistema las filas
  /// vigentes y futuras que no han cambiado (la reconciliación por diferencias
  /// no las tocaría).
  Future<void> reconcile({bool reprogramar = false}) => _enCola(() async {
    if (_cerrado) return;
    try {
      await _conSesion(() => _reconcile(reprogramar: reprogramar));
    } on LeaseTimeoutException {
      debugPrint('alarmas: arrendamiento ocupado; se reintenta en ${leaseRetry.inSeconds} s');
      _programarReintento(reprogramar);
    } on Object catch (e) {
      debugPrint('alarmas: no se pudo reconciliar (${e.runtimeType})');
    }
  });

  /// Un solo reintento pendiente; si alguno pedía reprogramar, el siguiente también.
  void _programarReintento(bool reprogramar) {
    if (_cerrado || !_iniciado) return;
    _reintentoReprograma = _reintentoReprograma || reprogramar;
    _reintento?.cancel();
    _reintento = Timer(leaseRetry, () {
      _reintento = null;
      final r = _reintentoReprograma;
      _reintentoReprograma = false;
      unawaited(reconcile(reprogramar: r));
    });
  }

  Future<void> _reconcile({bool reprogramar = false}) async {
    final tareas = await _db.select(_db.tasks).get();
    final excepciones = await _db.select(_db.taskExceptions).get();
    final completados = await _db.select(_db.taskCompletions).get();
    final filas = await _db.select(_db.scheduledAlarms).get();

    final deseadas = planAlarms(
      tasks: [
        for (final t in tareas)
          AlarmTask(
            task: engineTaskOf(t),
            title: t.title,
            alarmOffsetMinutes: t.alarmOffsetMinutes,
            alarmTime: t.alarmTime,
          ),
      ],
      exceptions: [for (final e in excepciones) engineExceptionOf(e)],
      completions: [for (final c in completados) engineCompletionOf(c)],
      // En escritorio las vencidas hace poco aún se muestran.
      now: _now().subtract(_scheduler.catchUpWindow),
      userZone: _zone(),
    );

    String clave(String taskId, String fecha) => '$taskId|$fecha';
    final porClave = {
      for (final f in filas) clave(f.taskId, f.occurrenceDate): f,
    };
    var programadas = 0;
    final claves = {
      for (final a in deseadas) clave(a.taskId, a.occurrenceDate.toString()),
    };

    for (final f in filas) {
      if (claves.contains(clave(f.taskId, f.occurrenceDate))) continue;
      await _quitar(f.notificationId);
    }

    for (final a in deseadas) {
      final k = clave(a.taskId, a.occurrenceDate.toString());
      final f = porClave[k];
      final ms = a.fireAt.millisecondsSinceEpoch;
      final ahora = _now().millisecondsSinceEpoch;
      if (f == null) {
        final id = await _db
            .into(_db.scheduledAlarms)
            .insert(
              ScheduledAlarmsCompanion.insert(
                taskId: a.taskId,
                occurrenceDate: a.occurrenceDate.toString(),
                fireAt: ms,
                title: a.title,
                body: a.body,
              ),
            );
        programadas++;
        await _programar(ScheduledAlarm(
          notificationId: id,
          fireAt: a.fireAt,
          title: a.title,
          body: a.body,
        ));
      } else if (f.fireAt != ms || f.title != a.title || f.body != a.body) {
        // Mismo id; vuelve a quedar pendiente de mostrar en escritorio.
        await (_db.update(_db.scheduledAlarms)
              ..where((r) => r.notificationId.equals(f.notificationId)))
            .write(
              ScheduledAlarmsCompanion(
                fireAt: Value(ms),
                title: Value(a.title),
                body: Value(a.body),
                firedAt: const Value(null),
              ),
            );
        programadas++;
        await _programar(ScheduledAlarm(
          notificationId: f.notificationId,
          fireAt: a.fireAt,
          title: a.title,
          body: a.body,
        ));
      } else if (reprogramar && f.fireAt > ahora) {
        await _programar(ScheduledAlarm(
          notificationId: f.notificationId,
          fireAt: a.fireAt,
          title: a.title,
          body: a.body,
        ));
      }
    }

    await _ajustarExactas(programadas);
    if (askPermissions && deseadas.isNotEmpty) _pedirPermisosUnaVez();
  }

  /// Vuelve a comprobar el permiso de alarmas exactas y, si se concedió tras
  /// programar alarmas inexactas, las reprograma. Barato si no hay nada
  /// pendiente: se llama al volver la app a primer plano (los ajustes del
  /// sistema donde se concede el permiso no avisan).
  Future<void> recheckExactAlarms() => _enCola(() async {
    if (_cerrado || !_iniciado) return;
    try {
      await _conSesion(() => _ajustarExactas(0));
    } on Object catch (e) {
      debugPrint('alarmas: no se pudo comprobar el permiso exacto (${e.runtimeType})');
    }
  });

  /// Se relee del almacén antes de mirar: el isolate de segundo plano de
  /// workmanager escribe esta marca con su propia instancia y la caché en
  /// memoria de la del isolate principal no se entera.
  Future<bool> _inexactasPendientes() async {
    try {
      final prefs = _prefs();
      await prefs.reload();
      return prefs.getBool(kAlarmInexactPendingKey) ?? false;
    } on Object {
      return false;
    }
  }

  Future<void> _marcarInexactas(bool valor) async {
    try {
      await _prefs().setBool(kAlarmInexactPendingKey, valor);
    } on Object catch (e) {
      debugPrint('alarmas: sin preferencias locales (${e.runtimeType})');
    }
  }

  /// [programadas]: alarmas programadas en esta pasada. Sin permiso exacto las
  /// que se programen quedan inexactas y se anota; con permiso y alarmas
  /// anotadas, se reprograman todas las vigentes (la reconciliación por
  /// diferencias no tocaría las filas que no han cambiado).
  Future<void> _ajustarExactas(int programadas) async {
    final bool exacta;
    try {
      exacta = await _scheduler.canScheduleExact();
    } on Object catch (e) {
      debugPrint('alarmas: no se pudo leer el permiso exacto (${e.runtimeType})');
      return;
    }
    final pendiente = await _inexactasPendientes();
    if (!exacta) {
      if (programadas > 0 && !pendiente) await _marcarInexactas(true);
      return;
    }
    if (!pendiente) return;
    final ahora = _now().millisecondsSinceEpoch;
    final filas = await (_db.select(
      _db.scheduledAlarms,
    )..where((r) => r.fireAt.isBiggerThanValue(ahora))).get();
    for (final f in filas) {
      await _programar(ScheduledAlarm(
        notificationId: f.notificationId,
        fireAt: DateTime.fromMillisecondsSinceEpoch(f.fireAt, isUtc: true),
        title: f.title,
        body: f.body,
      ));
    }
    await _marcarInexactas(false);
  }

  Future<void> _quitar(int id) async {
    try {
      await _scheduler.cancel(id);
    } on Object catch (e) {
      debugPrint('alarmas: no se pudo cancelar (${e.runtimeType})');
    }
    await (_db.delete(_db.scheduledAlarms)
          ..where((r) => r.notificationId.equals(id)))
        .go();
  }

  /// Si el sistema no acepta la alarma, se borra su fila: la siguiente pasada la
  /// vuelve a intentar en lugar de darla por programada.
  Future<void> _programar(ScheduledAlarm alarma) async {
    try {
      await _scheduler.schedule(alarma);
    } on Object catch (e) {
      debugPrint('alarmas: no se pudo programar (${e.runtimeType})');
      await (_db.delete(_db.scheduledAlarms)
            ..where((r) => r.notificationId.equals(alarma.notificationId)))
          .go();
    }
  }

  /// US5-3 (research R9, punto 5): se piden al haber la primera alarma y nunca
  /// más. Sin esperar: negarlo o no contestar no bloquea nada.
  void _pedirPermisosUnaVez() {
    try {
      final prefs = _prefs();
      if (prefs.getBool(kAlarmPermissionsAskedKey) ?? false) return;
      unawaited(prefs.setBool(kAlarmPermissionsAskedKey, true));
    } on Object catch (e) {
      debugPrint('alarmas: sin preferencias locales (${e.runtimeType})');
      return;
    }
    unawaited(
      _scheduler
          .requestPermissions(beforeExactSettings: explainExactAlarms)
          .catchError((Object e) {
            debugPrint('alarmas: permisos no concedidos (${e.runtimeType})');
          })
          .then((_) => recheckExactAlarms()),
    );
  }
}
