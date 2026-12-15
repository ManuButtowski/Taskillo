import 'dart:async';
import 'dart:ui' show AppLifecycleState;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/sync/sync_scheduler.dart';

class _Entorno {
  _Entorno({Future<bool> Function()? hayRed}) {
    scheduler = SyncScheduler(
      hayRed: hayRed,
      requestSync: () => ciclos++,
      onRedRecuperada: () => recuperaciones++,
      connectivity: () => red.stream,
      lifecycle: () => ciclo.stream,
    );
  }

  final red = StreamController<List<ConnectivityResult>>.broadcast();
  final ciclo = StreamController<AppLifecycleState>.broadcast();
  int ciclos = 0;
  int recuperaciones = 0;
  late final SyncScheduler scheduler;
}

void main() {
  test('kPullInterval es de 25 s y la agrupación de 300 ms', () {
    expect(kPullInterval, const Duration(seconds: 25));
    expect(kLocalChangeDebounce, const Duration(milliseconds: 300));
  });

  test('al empezar la sesión hace un ciclo', () {
    fakeAsync((t) {
      final e = _Entorno();
      e.scheduler.start();
      t.flushMicrotasks();
      expect(e.ciclos, 1);
      e.scheduler.stop();
    });
  });

  test('sondea cada 25 s', () {
    fakeAsync((t) {
      final e = _Entorno();
      e.scheduler.start();
      t.elapse(const Duration(seconds: 24));
      expect(e.ciclos, 1);
      t.elapse(const Duration(seconds: 1));
      expect(e.ciclos, 2);
      t.elapse(const Duration(seconds: 50));
      expect(e.ciclos, 4);
      e.scheduler.stop();
    });
  });

  test('al pasar de sin red a red hace un ciclo; con red constante no', () {
    fakeAsync((t) {
      final e = _Entorno();
      e.scheduler.start();
      t.flushMicrotasks();
      e.red.add([ConnectivityResult.wifi]);
      t.flushMicrotasks();
      expect(e.ciclos, 1, reason: 'wifi tras wifi no es recuperar');
      e.red.add([ConnectivityResult.none]);
      t.flushMicrotasks();
      expect(e.ciclos, 1);
      e.red.add([ConnectivityResult.mobile]);
      t.flushMicrotasks();
      expect(e.ciclos, 2);
      e.scheduler.stop();
    });
  });

  test('sin red no sondea', () {
    fakeAsync((t) {
      final e = _Entorno();
      e.scheduler.start();
      e.red.add([ConnectivityResult.none]);
      t.elapse(const Duration(seconds: 80));
      expect(e.ciclos, 1);
      e.scheduler.stop();
    });
  });

  test('los cambios locales se agrupan en un solo ciclo tras 300 ms', () {
    fakeAsync((t) {
      final e = _Entorno();
      e.scheduler.start();
      t.flushMicrotasks();
      e.scheduler.notifyLocalChange();
      t.elapse(const Duration(milliseconds: 200));
      e.scheduler.notifyLocalChange();
      t.elapse(const Duration(milliseconds: 200));
      expect(e.ciclos, 1, reason: 'cada cambio reinicia la espera');
      t.elapse(const Duration(milliseconds: 100));
      expect(e.ciclos, 2);
      e.scheduler.stop();
    });
  });

  test('un cambio local sin sesión (sin start) no hace nada', () {
    fakeAsync((t) {
      final e = _Entorno();
      e.scheduler.notifyLocalChange();
      t.elapse(const Duration(seconds: 1));
      expect(e.ciclos, 0);
    });
  });

  test('en hidden y paused se para el sondeo; al volver, ciclo y sondeo', () {
    fakeAsync((t) {
      final e = _Entorno();
      e.scheduler.start();
      t.flushMicrotasks();
      e.ciclo.add(AppLifecycleState.hidden);
      t.elapse(const Duration(seconds: 100));
      expect(e.ciclos, 1);
      e.ciclo.add(AppLifecycleState.paused);
      t.elapse(const Duration(seconds: 100));
      expect(e.ciclos, 1);
      e.ciclo.add(AppLifecycleState.resumed);
      t.flushMicrotasks();
      expect(e.ciclos, 2);
      t.elapse(const Duration(seconds: 25));
      expect(e.ciclos, 3);
      e.scheduler.stop();
    });
  });

  test('una ventana sin foco (inactive) sigue sondeando', () {
    fakeAsync((t) {
      final e = _Entorno();
      e.scheduler.start();
      t.flushMicrotasks();
      e.ciclo.add(AppLifecycleState.inactive);
      t.elapse(const Duration(seconds: 75));
      expect(e.ciclos, 4);
      e.scheduler.stop();
    });
  });

  test('inactive tras resumed no dispara un ciclo extra', () {
    fakeAsync((t) {
      final e = _Entorno();
      e.scheduler.start();
      t.flushMicrotasks();
      e.ciclo.add(AppLifecycleState.inactive);
      e.ciclo.add(AppLifecycleState.resumed);
      t.flushMicrotasks();
      expect(e.ciclos, 1);
      e.scheduler.stop();
    });
  });

  test('stop cancela sondeo, espera pendiente y suscripciones', () {
    fakeAsync((t) {
      final e = _Entorno();
      e.scheduler.start();
      t.flushMicrotasks();
      e.scheduler.notifyLocalChange();
      e.scheduler.stop();
      t.elapse(const Duration(minutes: 2));
      e.red.add([ConnectivityResult.none]);
      e.red.add([ConnectivityResult.wifi]);
      e.ciclo.add(AppLifecycleState.resumed);
      e.scheduler.notifyLocalChange();
      t.elapse(const Duration(minutes: 2));
      expect(e.ciclos, 1);
      expect(e.red.hasListener, isFalse);
      expect(e.ciclo.hasListener, isFalse);
    });
  });

  test('start dos veces no duplica temporizadores', () {
    fakeAsync((t) {
      final e = _Entorno();
      e.scheduler.start();
      e.scheduler.start();
      t.elapse(const Duration(seconds: 25));
      expect(e.ciclos, 2, reason: 'el segundo start no hace nada');
      e.scheduler.stop();
    });
  });

  test('se puede reiniciar tras stop (otra sesión)', () {
    fakeAsync((t) {
      final e = _Entorno();
      e.scheduler.start();
      e.scheduler.stop();
      e.scheduler.start();
      t.elapse(const Duration(seconds: 25));
      expect(e.ciclos, 3);
      e.scheduler.stop();
    });
  });

  group('arrancar sin red (T022)', () {
    test('si al empezar no hay red, recuperarla hace un ciclo sin esperar al '
        'sondeo', () {
      fakeAsync((t) {
        final e = _Entorno(hayRed: () async => false);
        e.scheduler.start();
        t.flushMicrotasks();
        expect(e.ciclos, 1, reason: 'el ciclo de arranque');

        e.red.add([ConnectivityResult.wifi]);
        t.flushMicrotasks();

        expect(e.ciclos, 2);
        e.scheduler.stop();
      });
    });

    test('sin red desde el arranque no sondea, como con red perdida', () {
      fakeAsync((t) {
        final e = _Entorno(hayRed: () async => false);
        e.scheduler.start();
        t.flushMicrotasks();
        t.elapse(const Duration(seconds: 80));
        expect(e.ciclos, 1);
        e.scheduler.stop();
      });
    });

    test('si al empezar hay red, un aviso de red no hace ciclo extra', () {
      fakeAsync((t) {
        final e = _Entorno(hayRed: () async => true);
        e.scheduler.start();
        t.flushMicrotasks();
        e.red.add([ConnectivityResult.wifi]);
        t.flushMicrotasks();
        expect(e.ciclos, 1);
        e.scheduler.stop();
      });
    });

    test('un aviso de red anterior a la comprobación inicial manda sobre ella', () {
      fakeAsync((t) {
        final respuesta = Completer<bool>();
        final e = _Entorno(hayRed: () => respuesta.future);
        e.scheduler.start();
        e.red.add([ConnectivityResult.wifi]);
        t.flushMicrotasks();
        respuesta.complete(false); // lectura vieja: ya hay red
        t.flushMicrotasks();

        e.red.add([ConnectivityResult.none]);
        e.red.add([ConnectivityResult.wifi]);
        t.flushMicrotasks();
        expect(e.ciclos, 2, reason: 'solo la recuperación posterior');
        t.elapse(const Duration(seconds: 25));
        expect(e.ciclos, 3);
        e.scheduler.stop();
      });
    });

    test('si la comprobación falla se da la red por buena', () {
      fakeAsync((t) {
        final e = _Entorno(hayRed: () async => throw StateError('plugin'));
        e.scheduler.start();
        t.flushMicrotasks();
        t.elapse(const Duration(seconds: 25));
        expect(e.ciclos, 2);
        e.scheduler.stop();
      });
    });
  });

  test('al recuperar la red avisa a quien quiera reintentar pendientes (T006)', () {
    fakeAsync((t) {
      final e = _Entorno();
      e.scheduler.start();
      t.flushMicrotasks();
      expect(e.recuperaciones, 0);
      e.red.add([ConnectivityResult.none]);
      e.red.add([ConnectivityResult.wifi]);
      t.flushMicrotasks();
      expect(e.recuperaciones, 1);
      e.scheduler.stop();
    });
  });
}
