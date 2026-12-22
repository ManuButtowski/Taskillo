import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/cross_isolate_lease.dart';
import '../data/generated/models/pull_response.dart';
import '../data/generated/models/push_request.dart';
import '../data/generated/models/push_response.dart';
import '../data/generated/models/push_status.dart';
import '../data/generated/models/sync_entity.dart';
import '../data/local/database.dart';
import '../features/auth/auth_providers.dart';
import 'outbox.dart';
import 'retry_after.dart';
import 'sync_entities.dart';
import 'sync_rejections.dart';

/// Tiempo máximo de cada petición del ciclo (research.md R11). Si el servidor
/// no responde en este plazo, el ciclo falla y el indicador pasa a `error`.
const kSyncRequestTimeout = Duration(seconds: 15);

/// Tipo de aviso que emite el motor sobre su ciclo.
enum SyncCycleEventKind { started, succeeded, failed }

/// Aviso del motor para el indicador de estado. Solo lleva el error de un
/// ciclo fallido, nunca datos de las filas.
class SyncCycleEvent {
  const SyncCycleEvent.started()
    : kind = SyncCycleEventKind.started,
      error = null;
  const SyncCycleEvent.succeeded()
    : kind = SyncCycleEventKind.succeeded,
      error = null;
  const SyncCycleEvent.failed(Object this.error)
    : kind = SyncCycleEventKind.failed;

  final SyncCycleEventKind kind;
  final Object? error;
}

/// Motor de sincronización del cliente (research.md R7–R9 y data-model.md,
/// "Aplicar filas del servidor").
///
/// Un ciclo sube la cola en lotes y después baja páginas hasta
/// `hasMore = false`. Solo corre un ciclo a la vez: si se pide otro mientras
/// tanto, se hace uno más al acabar (las peticiones se agrupan).
///
/// Garantías:
/// - Una entrada se marca como enviada **antes** de enviarla y ya no cambia.
/// - Si el `push` falla, el ciclo para sin hacer `pull`; la cola sigue igual.
/// - Filas y cursor de cada página se guardan en la misma transacción.
/// - Ni el `pull` ni las respuestas del `push` pisan una fila con entradas en
///   la cola.
/// - `410 resync_required`: borra las filas sin cambios pendientes, pone el
///   cursor a 0 y baja todo; lo pendiente se conserva y sube en el ciclo
///   siguiente.
/// - Si la base cambia de dueño o se vacía durante el ciclo (cierre de
///   sesión, aunque vuelva a entrar el mismo usuario), no se guarda nada de
///   lo que llegue: se comprueban dueño y generación en cada transacción.
class SyncEngine {
  SyncEngine({
    required this._db,
    required this._outbox,
    required this._dio,
    List<SyncEntityAdapter> adapters = defaultSyncAdapters,
    void Function(String message)? log,
    int Function()? nowMs,
    this._onRejected,
    required this._lease,
  }) : _adapters = {for (final a in adapters) a.entity.value: a},
       _log = log ?? ((m) => debugPrint(m)),
       _nowMs = nowMs ?? (() => DateTime.now().millisecondsSinceEpoch);

  static const pushBatchSize = 100;
  static const maxPullPages = 50;

  final AppDatabase _db;
  final Outbox _outbox;
  final Dio _dio;
  final Map<String, SyncEntityAdapter> _adapters;
  final void Function(String message) _log;
  final int Function() _nowMs;

  /// Recibe la cuenta dueña del ciclo con cada rechazo (spec 009, T031).
  final void Function(String owner, SyncRejection rechazo)? _onRejected;

  /// Un solo ciclo a la vez entre todos los motores de Flutter que comparten
  /// la base (spec 006, research R4); dentro del aislado ya lo garantiza
  /// [_current].
  final CrossIsolateLease _lease;

  Future<void>? _current;
  Future<void>? _queued;
  // Instante (ms) hasta el que el servidor pidió esperar (429 + Retry-After): los
  // avisos automáticos de [requestSync] no lanzan ciclos antes. 0 = sin espera.
  int _noAntesDeMs = 0;
  // El ciclo en cola lo pidió solo [requestSync] (si lo pide además un [sync]
  // explícito, se hace igualmente).
  bool _colaAutomatica = false;
  final _events = StreamController<SyncCycleEvent>.broadcast(sync: true);

  static final _opciones = Options(
    sendTimeout: kSyncRequestTimeout,
    receiveTimeout: kSyncRequestTimeout,
  );

  /// Avisos del ciclo (empieza, acaba bien, falla) para el indicador.
  Stream<SyncCycleEvent> get events => _events.stream;

  /// Hace un ciclo. Si ya hay uno en curso, devuelve un ciclo nuevo que
  /// empieza al acabar el actual (todas las peticiones de mientras comparten
  /// ese ciclo). Termina con el error del ciclo si falla.
  Future<void> sync() => _sync(automatico: false);

  Future<void> _sync({required bool automatico}) {
    final current = _current;
    if (current == null) return _launch();
    // Un `sync()` explícito que se suma a la cola le quita el carácter
    // automático: se hará aunque el servidor haya pedido esperar.
    _colaAutomatica = _queued == null
        ? automatico
        : _colaAutomatica && automatico;
    return _queued ??= current.then<void>((_) {}, onError: (Object _) {}).then((
      _,
    ) {
      _queued = null;
      if (_colaAutomatica && _enEspera) return null;
      return _sync(automatico: false);
    });
  }

  bool get _enEspera => _nowMs() < _noAntesDeMs;

  /// Como [sync], pero nunca lanza: el error se registra. Para avisos de
  /// escrituras locales y disparadores del programador (un fallo de red no es
  /// un error de quien escribe). Si el servidor pidió esperar (429 con
  /// `Retry-After`), no lanza ciclos hasta que pase la espera: el sondeo sigue
  /// con su ritmo y el siguiente aviso tras la espera sincroniza.
  void requestSync() {
    if (_enEspera) {
      _log('sync: en espera por Retry-After');
      return;
    }
    _sync(automatico: true).catchError((Object e) {
      _log('sync: ciclo fallido (${_describir(e)})');
    });
  }

  Future<void> _launch() {
    late final Future<void> f;
    f = _cicloConAvisos().whenComplete(() {
      if (identical(_current, f)) _current = null;
    });
    _current = f;
    return f;
  }

  Future<void> _cicloConAvisos() async {
    _events.add(const SyncCycleEvent.started());
    try {
      await _cycle();
    } catch (e) {
      _anotarEspera(e);
      _events.add(SyncCycleEvent.failed(e));
      rethrow;
    }
    _noAntesDeMs = 0;
    _events.add(const SyncCycleEvent.succeeded());
  }

  /// Si el ciclo falló con un 429 y `Retry-After`, apunta hasta cuándo esperar.
  void _anotarEspera(Object e) {
    final ahora = _nowMs();
    final espera = esperaDeRetryAfter(
      e,
      DateTime.fromMillisecondsSinceEpoch(ahora, isUtc: true),
    );
    if (espera != null) _noAntesDeMs = ahora + espera.inMilliseconds;
  }

  /// Si el arrendamiento no llega, lanza [LeaseTimeoutException] antes de tocar
  /// la cola: el ciclo falla como cualquier fallo transitorio y el siguiente
  /// aviso lo vuelve a intentar.
  Future<void> _cycle() => _lease.run('sync', _cycleConArrendamiento);

  Future<void> _cycleConArrendamiento() async {
    final owner = _duenoDe(await _estado());
    await _push(owner);
    await _pull(owner);
    await _db.transaction(() async {
      await _comprobarDueno(owner);
      await _escribirEstado(SyncStateCompanion(lastSyncAt: Value(_nowMs())));
    });
  }

  // --- push ---------------------------------------------------------------

  Future<void> _push(_Dueno owner) async {
    while (true) {
      final lote = await _outbox.pending(pushBatchSize);
      if (lote.isEmpty) return;
      final cambios = [for (final e in lote) _adapter(e.entity).buildChange(e)];

      await _outbox.markSent(lote.map((e) => e.seq));
      final r = await _dio.post<Map<String, Object?>>(
        '/sync/push',
        data: PushRequest(changes: cambios).toJson(),
        options: _opciones,
      );
      await _aplicarResultados(owner, lote, PushResponse.fromJson(r.data!));

      if (lote.length < pushBatchSize) return;
    }
  }

  Future<void> _aplicarResultados(
    _Dueno owner,
    List<SyncOutboxData> lote,
    PushResponse respuesta,
  ) async {
    final resultados = respuesta.results;
    if (resultados.length != lote.length) {
      throw StateError(
        'push: ${resultados.length} resultados para ${lote.length} cambios',
      );
    }
    final rechazos = <String>[];
    final avisos = <SyncRejection>[];
    await _db.transaction(() async {
      await _comprobarDueno(owner);
      for (var i = 0; i < lote.length; i++) {
        final e = lote[i];
        final res = resultados[i];
        if (res.changeId != e.changeId) {
          throw StateError('push: resultado $i fuera de orden');
        }
        await (_db.delete(
          _db.syncOutbox,
        )..where((o) => o.seq.equals(e.seq))).go();
        if (res.status == PushStatus.rejected) {
          // Solo entidad, id y código: nunca el contenido de la fila.
          rechazos.add(
            'sync: cambio rechazado ${e.entity} ${e.rowId} '
            '(${res.error?.code ?? 'sin código'})',
          );
          // Para el aviso en pantalla: la etiqueta solo va a memoria.
          avisos.add(
            SyncRejection(
              entity: SyncEntity.fromJson(e.entity),
              label: etiquetaDePayload(e.payload),
              code: res.error?.code,
            ),
          );
        }
        if (await _outbox.hasPending(SyncEntity.fromJson(e.entity), e.rowId)) {
          continue;
        }
        await _adapter(e.entity).applyPushResult(_db, e.rowId, res);
      }
    });
    rechazos.forEach(_log);
    final dueno = owner.userId;
    final aviso = _onRejected;
    if (dueno != null && aviso != null) {
      for (final a in avisos) {
        aviso(dueno, a);
      }
    }
  }

  // --- pull ---------------------------------------------------------------

  Future<void> _pull(_Dueno owner) async {
    var cursor = (await _estado()).cursor;
    var resincronizado = false;
    var paginas = 0;
    while (paginas < maxPullPages) {
      final PullResponse pagina;
      try {
        final r = await _dio.get<Map<String, Object?>>(
          '/sync/pull',
          queryParameters: {'since': cursor},
          options: _opciones,
        );
        pagina = PullResponse.fromJson(r.data!);
      } on DioException catch (e) {
        if (e.response?.statusCode == 410 && cursor > 0 && !resincronizado) {
          resincronizado = true;
          await _resincronizar(owner);
          cursor = 0;
          paginas = 0;
          continue;
        }
        rethrow;
      }
      paginas++;

      await _db.transaction(() async {
        await _comprobarDueno(owner);
        for (final a in _adapters.values) {
          await a.applyPullPage(
            _db,
            pagina,
            await _pendientes(a.entity),
            log: _log,
          );
        }
        await _escribirEstado(SyncStateCompanion(cursor: Value(pagina.cursor)));
      });
      cursor = pagina.cursor;
      if (!pagina.hasMore) return;
    }
  }

  Future<void> _resincronizar(_Dueno owner) => _db.transaction(() async {
    await _comprobarDueno(owner);
    for (final a in _adapters.values) {
      await a.deleteAllNotPending(_db);
    }
    await _escribirEstado(const SyncStateCompanion(cursor: Value(0)));
  });

  // --- utilidades ---------------------------------------------------------

  Future<Set<String>> _pendientes(SyncEntity entity) async {
    final q = _db.selectOnly(_db.syncOutbox, distinct: true)
      ..addColumns([_db.syncOutbox.rowId])
      ..where(_db.syncOutbox.entity.equals(entity.value));
    return (await q.map((r) => r.read(_db.syncOutbox.rowId)!).get()).toSet();
  }

  Future<SyncStateData> _estado() async {
    final e = await (_db.select(
      _db.syncState,
    )..where((s) => s.id.equals(1))).getSingleOrNull();
    if (e == null) {
      throw StateError('sync: la base local no tiene dueño (ensureOwner)');
    }
    return e;
  }

  Future<void> _comprobarDueno(_Dueno owner) async {
    final e = await (_db.select(
      _db.syncState,
    )..where((s) => s.id.equals(1))).getSingleOrNull();
    if (e == null || _duenoDe(e) != owner) {
      throw StateError('sync: la base local cambió de dueño durante el ciclo');
    }
  }

  Future<void> _escribirEstado(SyncStateCompanion c) =>
      (_db.update(_db.syncState)..where((s) => s.id.equals(1))).write(c);

  SyncEntityAdapter _adapter(String entity) =>
      _adapters[entity] ??
      (throw StateError('sync: entidad sin adaptador: $entity'));

  static String _describir(Object e) => switch (e) {
    DioException(:final type, :final response) =>
      'red: ${type.name}${response == null ? '' : ' ${response.statusCode}'}',
    StateError(:final message) => message,
    _ => e.runtimeType.toString(),
  };
}

/// Dueño y generación de la base local al empezar un ciclo. Si al escribir no
/// coinciden los dos, la base se ha vaciado (cierre de sesión, otro dueño o
/// cambio de versión) y lo que llega pertenece a un ciclo anterior.
typedef _Dueno = ({String? userId, String? generation});

_Dueno _duenoDe(SyncStateData e) =>
    (userId: e.ownerUserId, generation: e.generation);

final syncEngineProvider = Provider<SyncEngine>(
  (ref) => SyncEngine(
    db: ref.watch(appDatabaseProvider),
    outbox: ref.watch(outboxProvider),
    dio: ref.watch(dioProvider),
    onRejected: (owner, r) =>
        ref.read(syncRejectionsProvider.notifier).add(owner, r),
    lease: ref.watch(crossIsolateLeaseProvider),
  ),
);
