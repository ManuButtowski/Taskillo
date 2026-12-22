import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/fallo_de_red.dart';
import '../features/auth/auth_providers.dart';
import '../features/completions/completion_providers.dart';
import 'sync_engine.dart';

/// Periodo del sondeo mientras la ventana está visible (research.md R10: 25 s
/// y no 30 s para cumplir "menos de 30 s" de SC-001 en el peor caso).
const kPullInterval = Duration(seconds: 25);

/// Espera que agrupa varios cambios locales seguidos en un solo ciclo.
const kLocalChangeDebounce = Duration(milliseconds: 300);

/// Decide cuándo sincronizar (research.md R10): al empezar la sesión, al
/// recuperar la conexión, tras un cambio local y cada [kPullInterval] mientras
/// la ventana está visible (`resumed` o `inactive`; una ventana sin foco sigue
/// sondeando). No reintenta en bucle: tras un error espera al siguiente
/// disparador. El motor ya serializa los ciclos y nunca lanza por [requestSync].
///
/// Hasta que se llama a [start] no toca ningún plugin ni temporizador, y los
/// avisos de cambios locales se ignoran (no hay sesión).
class SyncScheduler {
  SyncScheduler({
    required this.requestSync,
    required this._connectivity,
    required this._lifecycle,
    this._hayRed,
    this.onRedRecuperada,
    this.pullInterval = kPullInterval,
    this.debounce = kLocalChangeDebounce,
  });

  final void Function() requestSync;

  /// Se llama cuando vuelve la red tras haberla perdido (p. ej. para cerrar en el
  /// servidor una sesión cuyo cierre no llegó).
  final void Function()? onRedRecuperada;
  final Duration pullInterval;
  final Duration debounce;
  final Stream<List<ConnectivityResult>> Function() _connectivity;
  final Stream<AppLifecycleState> Function() _lifecycle;
  final Future<bool> Function()? _hayRed;

  StreamSubscription<List<ConnectivityResult>>? _redSub;
  StreamSubscription<AppLifecycleState>? _cicloSub;
  Timer? _poll;
  Timer? _debounceTimer;
  bool _started = false;
  bool _online = true;
  bool _visible = true;
  // Ya llegó un aviso de conectividad: manda sobre la lectura inicial.
  bool _avisoDeRed = false;

  /// Empieza a vigilar (sesión activa) y hace un ciclo. Si ya está en marcha,
  /// no hace nada.
  void start() {
    if (_started) return;
    _started = true;
    _online = true;
    _visible = true;
    _avisoDeRed = false;
    _redSub = _connectivity().listen(_onConnectivity);
    _leerRedInicial();
    _cicloSub = _lifecycle().listen(_onLifecycle);
    _startPolling();
    requestSync();
  }

  /// Para todo (fin de sesión): sondeo, espera de cambios y suscripciones.
  void stop() {
    _started = false;
    _poll?.cancel();
    _poll = null;
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _redSub?.cancel();
    _redSub = null;
    _cicloSub?.cancel();
    _cicloSub = null;
  }

  /// Aviso de una escritura local: un ciclo tras [debounce] sin más cambios.
  void notifyLocalChange() {
    if (!_started) return;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(debounce, () {
      _debounceTimer = null;
      if (_started) requestSync();
    });
  }

  void _startPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(pullInterval, (_) {
      if (_online) requestSync();
    });
  }

  /// Los avisos de conectividad solo llegan con cambios: si la sesión empieza
  /// sin red, hay que saberlo para que recuperarla cuente como recuperación.
  /// Una sola lectura al empezar; no añade pasos al ciclo ni cambia el sondeo.
  void _leerRedInicial() {
    final leer = _hayRed;
    if (leer == null) return;
    leer().then((hay) {
      if (_started && !_avisoDeRed) _online = hay;
    }, onError: (Object _) {});
  }

  void _onConnectivity(List<ConnectivityResult> r) {
    _avisoDeRed = true;
    final online = r.any((c) => c != ConnectivityResult.none);
    final recuperada = online && !_online;
    _online = online;
    if (recuperada) {
      requestSync();
      onRedRecuperada?.call();
    }
  }

  void _onLifecycle(AppLifecycleState s) {
    final visible =
        s == AppLifecycleState.resumed || s == AppLifecycleState.inactive;
    if (visible == _visible) return;
    _visible = visible;
    if (visible) {
      _startPolling();
      requestSync();
    } else {
      _poll?.cancel();
      _poll = null;
    }
  }
}

/// Reenvía los cambios de ciclo de vida de la ventana a un flujo.
class _LifecycleBridge with WidgetsBindingObserver {
  final _controller = StreamController<AppLifecycleState>.broadcast(sync: true);

  Stream<AppLifecycleState> get stream {
    WidgetsBinding.instance.addObserver(this);
    _controller.onCancel = () {
      if (!_controller.hasListener) {
        WidgetsBinding.instance.removeObserver(this);
      }
    };
    return _controller.stream;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      _controller.add(state);
}

/// El programador de la app. El arranque (`start`) y la parada (`stop`) los
/// hace la integración con la sesión (T015).
final syncSchedulerProvider = Provider<SyncScheduler>((ref) {
  final bridge = _LifecycleBridge();
  final scheduler = SyncScheduler(
    // Lectura perezosa: el motor (base, dio) solo se crea al sincronizar. El
    // vigilante del completado social (spec 009) se crea con el primer ciclo:
    // tras cada uno con éxito sube las fotos pendientes y avisa.
    requestSync: () {
      ref.read(completionSyncWatcherProvider);
      ref.read(syncEngineProvider).requestSync();
    },
    onRedRecuperada: () =>
        unawaited(ref.read(authRepositoryProvider).revocarPendiente()),
    connectivity: ref.read(connectivityChangesProvider),
    hayRed: ref.read(hayRedProvider),
    lifecycle: () => bridge.stream,
  );
  ref.onDispose(scheduler.stop);
  return scheduler;
});
