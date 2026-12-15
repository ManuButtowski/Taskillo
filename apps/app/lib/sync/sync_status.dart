import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/errores.dart';
import '../core/fallo_de_red.dart';
import 'outbox.dart';
import 'sync_engine.dart';

/// Lo que el ciclo de sincronización tiene que durar para que se muestre
/// "sincronizando" (research.md R11: sin parpadeo en ciclos cortos).
const kSyncingDelay = Duration(seconds: 1);

enum SyncKind { synced, syncing, offline, error }

/// Estado de sincronización que ve la persona (FR-013).
class SyncStatus {
  const SyncStatus(this.kind, {required this.pending, this.fallo});

  final SyncKind kind;

  /// Cambios locales que aún no han subido.
  final int pending;

  /// Solo con [SyncKind.error]: por qué falló el último ciclo.
  final FalloDeRed? fallo;

  @override
  bool operator ==(Object other) =>
      other is SyncStatus &&
      other.kind == kind &&
      other.pending == pending &&
      other.fallo == fallo;

  @override
  int get hashCode => Object.hash(kind, pending, fallo);
}

/// Texto del indicador (tooltip y etiqueta semántica). Fijo: no incluye
/// nada del error ni de las filas.
String textoDeEstado(SyncStatus s) {
  final base = switch (s.kind) {
    SyncKind.synced => 'Sincronizado',
    SyncKind.syncing => 'Sincronizando…',
    SyncKind.offline => 'Sin conexión',
    SyncKind.error => _sinPunto(textoDeFallo(s.fallo ?? FalloDeRed.servidor)),
  };
  if (s.pending <= 0) return base;
  final n = s.pending == 1
      ? '1 cambio pendiente'
      : '${s.pending} cambios pendientes';
  return '$base · $n';
}

String _sinPunto(String t) =>
    t.endsWith('.') ? t.substring(0, t.length - 1) : t;

// Puntos de unión sustituibles en los tests.

final syncCycleEventsProvider = Provider<Stream<SyncCycleEvent>>(
  (ref) => ref.watch(syncEngineProvider).events,
);

final pendingCountProvider = Provider<Stream<int>>(
  (ref) => ref.watch(outboxProvider).watchPendingCount(),
);

/// Combina los avisos del motor, la cola y la conectividad en un estado.
class SyncStatusNotifier extends Notifier<SyncStatus> {
  bool _online = true;
  bool _running = false;
  bool _showSyncing = false;
  bool _disposed = false;
  FalloDeRed? _fallo;
  int _pending = 0;
  Timer? _timer;

  @override
  SyncStatus build() {
    _disposed = false;
    final subs = <StreamSubscription<Object?>>[
      ref.read(syncCycleEventsProvider).listen(_onCycle),
      ref.read(pendingCountProvider).listen((n) {
        _pending = n;
        _emit();
      }),
      ref.read(connectivityChangesProvider)().listen(_onConnectivity),
    ];
    ref.onDispose(() {
      _disposed = true;
      _timer?.cancel();
      for (final s in subs) {
        s.cancel();
      }
    });
    ref.read(hayRedProvider)().then((v) {
      _online = v;
      _emit();
    });
    return const SyncStatus(SyncKind.synced, pending: 0);
  }

  void _onConnectivity(List<ConnectivityResult> r) {
    _online = hayRedEn(r);
    _emit();
  }

  void _onCycle(SyncCycleEvent e) {
    switch (e.kind) {
      case SyncCycleEventKind.started:
        _running = true;
        _timer?.cancel();
        _timer = Timer(kSyncingDelay, () {
          if (!_running) return;
          _showSyncing = true;
          _emit();
        });
      case SyncCycleEventKind.succeeded:
        _termina();
        _fallo = null;
        _emit();
      case SyncCycleEventKind.failed:
        _termina();
        _clasificar(e.error!);
    }
  }

  Future<void> _clasificar(Object error) async {
    final hayRed = await ref.read(hayRedProvider)();
    if (_disposed) return;
    _online = hayRed;
    // `null`: el ciclo no se ejecutó (arrendamiento ocupado); se conserva lo que
    // hubiera, que no dice nada nuevo del servidor.
    _fallo = clasificarFallo(error, hayRed: hayRed) ?? _fallo;
    _emit();
  }

  void _termina() {
    _running = false;
    _showSyncing = false;
    _timer?.cancel();
    _timer = null;
  }

  void _emit() {
    if (_disposed) return;
    final kind = !_online
        ? SyncKind.offline
        : _showSyncing
        ? SyncKind.syncing
        : _fallo != null
        ? SyncKind.error
        : SyncKind.synced;
    state = SyncStatus(
      kind,
      pending: _pending,
      fallo: kind == SyncKind.error ? _fallo : null,
    );
  }
}

final syncStatusProvider = NotifierProvider<SyncStatusNotifier, SyncStatus>(
  SyncStatusNotifier.new,
);
