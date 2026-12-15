import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/core/cross_isolate_lease.dart';
import 'package:taskillo/core/fallo_de_red.dart';
import 'package:taskillo/sync/sync_engine.dart';
import 'package:taskillo/sync/sync_status.dart';

DioException _dio(DioExceptionType tipo, {int? status}) {
  final o = RequestOptions(path: '/sync/push');
  return DioException(
    requestOptions: o,
    type: tipo,
    response: status == null
        ? null
        : Response<Object?>(requestOptions: o, statusCode: status),
  );
}

/// Se parece a [LeaseTimeoutException] pero no lo es.
class LeaseTimeoutExceptionAjena implements Exception {
  const LeaseTimeoutExceptionAjena(this.name);
  final String name;
}

void main() {
  group('clasificarFallo', () {
    test('sin respuesta y sin red: sinRed', () {
      expect(
        clasificarFallo(_dio(DioExceptionType.connectionError), hayRed: false),
        FalloDeRed.sinRed,
      );
      expect(
        clasificarFallo(
          _dio(DioExceptionType.connectionTimeout),
          hayRed: false,
        ),
        FalloDeRed.sinRed,
      );
    });

    test('sin respuesta con red (error o tiempo agotado): sinRespuesta', () {
      for (final t in [
        DioExceptionType.connectionError,
        DioExceptionType.connectionTimeout,
        DioExceptionType.sendTimeout,
        DioExceptionType.receiveTimeout,
      ]) {
        expect(clasificarFallo(_dio(t), hayRed: true), FalloDeRed.sinRespuesta);
      }
    });

    test('429 es ocupado', () {
      expect(
        clasificarFallo(
          _dio(DioExceptionType.badResponse, status: 429),
          hayRed: true,
        ),
        FalloDeRed.ocupado,
      );
    });

    test('5xx, 413 y otros 4xx son servidor (con o sin red)', () {
      for (final s in [500, 502, 503, 413, 400, 404]) {
        for (final red in [true, false]) {
          expect(
            clasificarFallo(
              _dio(DioExceptionType.badResponse, status: s),
              hayRed: red,
            ),
            FalloDeRed.servidor,
            reason: '$s red=$red',
          );
        }
      }
    });

    test('un arrendamiento que no llega no es un fallo del servidor', () {
      expect(
        clasificarFallo(const LeaseTimeoutException('sync'), hayRed: true),
        isNull,
      );
      expect(
        clasificarFallo(const LeaseTimeoutException('sync'), hayRed: false),
        isNull,
      );
    });

    // Guardia: el caso aparte no puede esconder errores reales.
    test('todo otro fallo que no es de dio sigue siendo servidor', () {
      final errores = <Object>[
        StateError('x'),
        ArgumentError('x'),
        const FormatException('x'),
        TimeoutException('x'),
        Exception('x'),
        'texto',
        const LeaseTimeoutExceptionAjena('sync'),
      ];
      for (final e in errores) {
        expect(
          clasificarFallo(e, hayRed: true),
          FalloDeRed.servidor,
          reason: '${e.runtimeType}',
        );
      }
    });

    test('errores que no son de dio son servidor', () {
      expect(
        clasificarFallo(StateError('x'), hayRed: true),
        FalloDeRed.servidor,
      );
    });
  });

  group('texto del estado', () {
    test('usa textos fijos, sin datos del error', () {
      final t = textoDeEstado(
        const SyncStatus(
          SyncKind.error,
          pending: 0,
          fallo: FalloDeRed.servidor,
        ),
      );
      expect(t, isNot(contains('500')));
      expect(t, contains('servidor'));
    });

    test('añade los cambios pendientes en singular y plural', () {
      expect(
        textoDeEstado(const SyncStatus(SyncKind.synced, pending: 1)),
        contains('1 cambio pendiente'),
      );
      expect(
        textoDeEstado(const SyncStatus(SyncKind.offline, pending: 3)),
        contains('3 cambios pendientes'),
      );
      expect(
        textoDeEstado(const SyncStatus(SyncKind.synced, pending: 0)),
        isNot(contains('pendiente')),
      );
    });

    test('cada estado tiene un texto distinto', () {
      final textos = {
        textoDeEstado(const SyncStatus(SyncKind.synced, pending: 0)),
        textoDeEstado(const SyncStatus(SyncKind.syncing, pending: 0)),
        textoDeEstado(const SyncStatus(SyncKind.offline, pending: 0)),
        textoDeEstado(
          const SyncStatus(
            SyncKind.error,
            pending: 0,
            fallo: FalloDeRed.sinRespuesta,
          ),
        ),
      };
      expect(textos.length, 4);
    });
  });

  group('estado de sincronización', () {
    late StreamController<SyncCycleEvent> ciclos;
    late StreamController<int> cola;
    late StreamController<List<ConnectivityResult>> red;
    late ProviderContainer c;

    void montar({bool hayRed = true}) {
      ciclos = StreamController<SyncCycleEvent>.broadcast(sync: true);
      cola = StreamController<int>.broadcast(sync: true);
      red = StreamController<List<ConnectivityResult>>.broadcast(sync: true);
      c = ProviderContainer(
        overrides: [
          syncCycleEventsProvider.overrideWithValue(ciclos.stream),
          pendingCountProvider.overrideWithValue(cola.stream),
          connectivityChangesProvider.overrideWithValue(() => red.stream),
          hayRedProvider.overrideWithValue(() async => hayRed),
        ],
      );
      c.listen(syncStatusProvider, (_, _) {});
    }

    void cerrar() {
      c.dispose();
      ciclos.close();
      cola.close();
      red.close();
    }

    SyncStatus estado() => c.read(syncStatusProvider);

    test('empieza sincronizado y sin pendientes', () {
      fakeAsync((t) {
        montar();
        t.flushMicrotasks();
        expect(estado().kind, SyncKind.synced);
        expect(estado().pending, 0);
        cerrar();
      });
    });

    test('sincronizando solo se muestra si el ciclo dura más de 1 s', () {
      fakeAsync((t) {
        montar();
        ciclos.add(const SyncCycleEvent.started());
        t.elapse(const Duration(milliseconds: 999));
        expect(estado().kind, SyncKind.synced);
        t.elapse(const Duration(milliseconds: 1));
        expect(estado().kind, SyncKind.syncing);
        ciclos.add(const SyncCycleEvent.succeeded());
        expect(estado().kind, SyncKind.synced);
        cerrar();
      });
    });

    test('un ciclo corto no muestra sincronizando nunca', () {
      fakeAsync((t) {
        montar();
        final vistos = <SyncKind>[];
        c.listen(syncStatusProvider, (_, n) => vistos.add(n.kind));
        ciclos.add(const SyncCycleEvent.started());
        t.elapse(const Duration(milliseconds: 400));
        ciclos.add(const SyncCycleEvent.succeeded());
        t.elapse(const Duration(seconds: 3));
        expect(vistos, isNot(contains(SyncKind.syncing)));
        cerrar();
      });
    });

    test('refleja los cambios pendientes de la cola', () {
      fakeAsync((t) {
        montar();
        cola.add(2);
        expect(estado().pending, 2);
        cola.add(0);
        expect(estado().pending, 0);
        cerrar();
      });
    });

    test(
      'sin conexión cuando connectivity no da red y vuelve al recuperarla',
      () {
        fakeAsync((t) {
          montar();
          red.add([ConnectivityResult.none]);
          expect(estado().kind, SyncKind.offline);
          red.add([ConnectivityResult.wifi]);
          expect(estado().kind, SyncKind.synced);
          cerrar();
        });
      },
    );

    test('al empezar sin red (comprobación inicial) está sin conexión', () {
      fakeAsync((t) {
        montar(hayRed: false);
        t.flushMicrotasks();
        expect(estado().kind, SyncKind.offline);
        cerrar();
      });
    });

    test(
      'fallo con red y sin respuesta: error hasta el próximo ciclo bueno',
      () {
        fakeAsync((t) {
          montar();
          ciclos.add(const SyncCycleEvent.started());
          ciclos.add(
            SyncCycleEvent.failed(_dio(DioExceptionType.receiveTimeout)),
          );
          t.flushMicrotasks();
          expect(estado().kind, SyncKind.error);
          expect(estado().fallo, FalloDeRed.sinRespuesta);
          ciclos.add(const SyncCycleEvent.started());
          ciclos.add(const SyncCycleEvent.succeeded());
          expect(estado().kind, SyncKind.synced);
          expect(estado().fallo, isNull);
          cerrar();
        });
      },
    );

    test('fallo sin respuesta y sin red: sin conexión, no error', () {
      fakeAsync((t) {
        montar(hayRed: false);
        t.flushMicrotasks();
        ciclos.add(const SyncCycleEvent.started());
        ciclos.add(
          SyncCycleEvent.failed(_dio(DioExceptionType.connectionError)),
        );
        t.flushMicrotasks();
        expect(estado().kind, SyncKind.offline);
        cerrar();
      });
    });

    test('un arrendamiento ocupado no marca error ni habla del servidor', () {
      fakeAsync((t) {
        montar();
        t.flushMicrotasks();
        ciclos.add(const SyncCycleEvent.started());
        ciclos.add(const SyncCycleEvent.failed(LeaseTimeoutException('sync')));
        t.flushMicrotasks();
        expect(estado().kind, isNot(SyncKind.error));
        expect(estado().kind, SyncKind.synced);
        expect(estado().fallo, isNull);
        expect(textoDeEstado(estado()), isNot(contains('servidor')));
        cerrar();
      });
    });

    test('un arrendamiento ocupado no borra un error real anterior', () {
      fakeAsync((t) {
        montar();
        ciclos.add(const SyncCycleEvent.started());
        ciclos.add(
          SyncCycleEvent.failed(_dio(DioExceptionType.receiveTimeout)),
        );
        t.flushMicrotasks();
        expect(estado().fallo, FalloDeRed.sinRespuesta);
        ciclos.add(const SyncCycleEvent.started());
        ciclos.add(const SyncCycleEvent.failed(LeaseTimeoutException('sync')));
        t.flushMicrotasks();
        expect(estado().fallo, FalloDeRed.sinRespuesta);
        cerrar();
      });
    });

    test('429 y 413 se muestran como error comprensible', () {
      fakeAsync((t) {
        montar();
        ciclos.add(const SyncCycleEvent.started());
        ciclos.add(
          SyncCycleEvent.failed(
            _dio(DioExceptionType.badResponse, status: 429),
          ),
        );
        t.flushMicrotasks();
        expect(estado().kind, SyncKind.error);
        expect(estado().fallo, FalloDeRed.ocupado);
        ciclos.add(const SyncCycleEvent.started());
        ciclos.add(
          SyncCycleEvent.failed(
            _dio(DioExceptionType.badResponse, status: 413),
          ),
        );
        t.flushMicrotasks();
        expect(estado().fallo, FalloDeRed.servidor);
        cerrar();
      });
    });
  });
}
