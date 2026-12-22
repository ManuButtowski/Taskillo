import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taskillo/alarms/alarm_providers.dart';
import 'package:taskillo/background/background_tasks.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/core/token_store.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/data/local/local_session.dart';
import 'package:taskillo/features/auth/auth_providers.dart';
import 'package:taskillo/features/auth/auth_repository.dart';
import 'package:taskillo/features/social/social_cache.dart';
import 'package:taskillo/features/stats/gamification_repository.dart';
import 'package:taskillo/features/tasks/cup_marks.dart';
import 'package:taskillo/features/tasks/pending_deletions.dart';
import 'package:taskillo/data/generated/models/sync_entity.dart';
import 'package:taskillo/data/generated/models/user.dart';
import 'package:taskillo/sync/sync_engine.dart';
import 'package:taskillo/sync/sync_rejections.dart';
import 'package:taskillo/sync/sync_scheduler.dart';

import 'package:taskillo/features/auth/session_lost_notice.dart';
import 'package:taskillo/features/today_widget/today_providers.dart';
import 'package:taskillo/features/today_widget/today_surface.dart';

import '../../support/fake_adapter.dart';
import '../../support/fake_today_surface.dart';
import '../../support/fake_alarm_scheduler.dart';
import '../../support/fakes.dart';

/// Anota si el perfil seguía en el almacén al cancelar las alarmas.
class _AlarmasVigilantes extends FakeScheduler {
  _AlarmasVigilantes(this.alCancelar);
  final void Function() alCancelar;

  @override
  Future<void> cancelAll() async {
    alCancelar();
    await super.cancelAll();
  }
}

class _RenovacionFalsa implements AlarmRenewal {
  final llamadas = <String>[];
  bool falla = false;

  @override
  Future<void> register() async {
    llamadas.add('register');
    if (falla) throw StateError('sin workmanager');
  }

  @override
  Future<void> cancel() async {
    llamadas.add('cancel');
    if (falla) throw StateError('sin workmanager');
  }
}

void main() {
  // El borrado diferido registra un observador del ciclo de vida de la app.
  TestWidgetsFlutterBinding.ensureInitialized();

  late MemoryRefreshStorage storage;
  late MemoryProfileCache cache;
  late FakeAdapter adapter;
  late ProviderContainer container;

  /// Espera (como mucho 5 s) a que la sesión cumpla [cumple].
  Future<void> esperarEstado(bool Function(SessionState) cumple) {
    final listo = Completer<void>();
    final sub = container.listen<SessionState>(sessionProvider, (_, s) {
      if (cumple(s) && !listo.isCompleted) listo.complete();
    }, fireImmediately: true);
    return listo.future
        .timeout(const Duration(seconds: 5))
        .whenComplete(sub.close);
  }
  late AppDatabase db;
  late SchedulerDePrueba programador;
  late FakeScheduler alarmas;
  late _RenovacionFalsa renovacion;
  late SharedPreferences prefs;

  void montar(
    Handler handler, {
    LocalSession? local,
    TodaySurface? superficie,
    MemoryRefreshStorage? pendiente,
    bool ajustesPorDefecto = true,
  }) {
    adapter = FakeAdapter(handler, ajustesPorDefecto: ajustesPorDefecto);
    container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(TokenStore(storage)),
        pendingRevocationStorageProvider
            .overrideWithValue(pendiente ?? MemoryRefreshStorage()),
        profileCacheProvider.overrideWithValue(cache),
        deviceInfoProvider.overrideWithValue(FakeDeviceInfo()),
        httpAdapterProvider.overrideWithValue(adapter),
        appDatabaseProvider.overrideWithValue(db),
        if (local != null) localSessionProvider.overrideWithValue(local),
        syncSchedulerProvider.overrideWithValue(programador.scheduler),
        alarmSchedulerProvider.overrideWithValue(alarmas),
        alarmRenewalProvider.overrideWithValue(renovacion),
        sharedPreferencesProvider.overrideWithValue(prefs),
        if (superficie != null) todaySurfaceProvider.overrideWithValue(superficie),
      ],
    );
    addTearDown(container.dispose);
  }

  SessionState estado() => container.read(sessionProvider);
  SessionController ctl() => container.read(sessionProvider.notifier);
  String yo() => sessionUserIdOf(container.read(sessionProvider))!;

  setUp(() async {
    initTimeZones();
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    alarmas = FakeScheduler();
    renovacion = _RenovacionFalsa();
    storage = MemoryRefreshStorage();
    cache = MemoryProfileCache();
    db = AppDatabase(NativeDatabase.memory());
    programador = SchedulerDePrueba();
  });

  tearDown(() => db.close());

  test('arranca en estado de carga', () {
    montar((o) async => json(200, {}));
    expect(estado(), isA<SessionLoading>());
  });

  test('arranque sin sesión guardada: anónimo', () async {
    montar((o) async => throw StateError('no debe haber red'));
    await ctl().iniciar();
    expect(estado(), isA<SessionAnonymous>());
  });

  test('arranque con sesión guardada y sin conexión: activa sin esperar al servidor', () async {
    storage.value = 'R1';
    cache.user = usuarioEjemplo();
    montar(
      (o) async => throw DioException.connectionError(
        requestOptions: o,
        reason: 'sin red',
      ),
    );
    await ctl().iniciar();
    final s = estado();
    expect(s, isA<SessionActive>());
    expect((s as SessionActive).user.username, 'ana');
    expect(adapter.requests, isEmpty);
  });

  test('login correcto deja la sesión activa', () async {
    montar(
      (o) async =>
          json(200, {'user': userJson(), 'tokens': tokensJson('A1', 'R1')}),
    );
    await ctl().iniciarSesion('ana@ejemplo.com', 'x');
    expect(estado(), isA<SessionActive>());
    expect(storage.value, 'R1');
  });

  // Pulido tras la 006, T006: la revocación pendiente se reintenta al abrir la
  // app y tras entrar con una cuenta (no solo en el arranque en frío).
  group('revocación pendiente de un cierre sin red', () {
    Handler servidor(List<String> llamadas) => (o) async {
          llamadas.add(o.path);
          if (o.path.endsWith('/auth/refresh')) {
            return json(200, {'tokens': tokensJson('A2', 'R2')});
          }
          if (o.path.endsWith('/auth/login')) {
            return json(200, {'user': userJson(), 'tokens': tokensJson('A3', 'R3')});
          }
          return ResponseBody.fromString('', 204);
        };

    test('iniciar() cierra en el servidor la sesión pendiente y vacía el apunte', () async {
      final pendiente = MemoryRefreshStorage('R1');
      final llamadas = <String>[];
      montar(servidor(llamadas), pendiente: pendiente);
      await ctl().iniciar();
      await pumpEventQueue();
      expect(llamadas.where((p) => p.endsWith('/auth/logout')), hasLength(1));
      expect(pendiente.value, isNull);
    });

    test('tras iniciar sesión también se reintenta', () async {
      final pendiente = MemoryRefreshStorage('R1');
      final llamadas = <String>[];
      montar(servidor(llamadas), pendiente: pendiente);
      await ctl().iniciarSesion('ana@ejemplo.com', 'x');
      await pumpEventQueue();
      expect(llamadas.where((p) => p.endsWith('/auth/logout')), hasLength(1));
      expect(pendiente.value, isNull);
    });
  });

  test('login fallido deja anónimo y propaga el error', () async {
    montar((o) async => json(401, errorJson('invalid_credentials')));
    await ctl().iniciar();
    await expectLater(
      ctl().iniciarSesion('a@b.com', 'mal'),
      throwsA(isA<AuthException>()),
    );
    expect(estado(), isA<SessionAnonymous>());
  });

  test('completar el registro inicia la sesión', () async {
    montar(
      (o) async => o.path.endsWith('/auth/register')
          ? json(202, {})
          : json(201, {'user': userJson(), 'tokens': tokensJson('A1', 'R1')}),
    );
    await ctl().pedirCodigo('ana@ejemplo.com');
    expect(estado(), isNot(isA<SessionActive>()));
    await ctl().completarRegistro(
      email: 'ana@ejemplo.com',
      code: 'ABCD-EFGH',
      username: 'ana',
      displayName: 'Ana',
      password: 'una-clave-larga-1',
    );
    expect(estado(), isA<SessionActive>());
  });

  test('cerrar sesión borra tokens y perfil y pasa a anónimo', () async {
    storage.value = 'R1';
    cache.user = usuarioEjemplo();
    montar((o) async => ResponseBody.fromString('', 204));
    await ctl().iniciar();
    expect(estado(), isA<SessionActive>());
    await ctl().cerrarSesion();
    expect(estado(), isA<SessionAnonymous>());
    expect(storage.value, isNull);
    expect(cache.user, isNull);
  });

  test(
    'si la renovación falla definitivamente, la sesión pasa a anónima',
    () async {
      storage.value = 'R1';
      cache.user = usuarioEjemplo();
      montar(
        (o) async => o.path.endsWith('/auth/refresh')
            ? json(401, errorJson('invalid_refresh_token'))
            : json(401, errorJson('unauthorized')),
      );
      await ctl().iniciar();
      await expectLater(
        container.read(dioProvider).get<Object>('/me'),
        throwsA(isA<DioException>()),
      );
      // La notificación es asíncrona (borra el perfil cacheado): se espera al
      // estado, no un tiempo fijo (con carga, 20 ms no bastaban; QA de cierre
      // de la 008, hallazgo 7).
      await esperarEstado((s) => s is SessionAnonymous);
      expect(cache.user, isNull);
      expect(storage.value, isNull);
    },
  );

  // Guardia (QA de cierre de la 008, hallazgo 7): si el contenedor se desecha
  // a mitad de sesionCaducada (fin de un test, cierre de la app), no se usa el
  // Ref desechado ("Cannot use the Ref … after it has been disposed").
  test('sesionCaducada con el contenedor desechado a mitad no usa el Ref', () async {
    storage.value = 'R1';
    cache.user = usuarioEjemplo();
    montar((o) async => json(200, {}));
    await ctl().iniciar();
    final errores = <Object>[];
    final hecho = Completer<void>();
    runZonedGuarded(() async {
      try {
        final caducar = ctl().sesionCaducada();
        container.dispose();
        await caducar;
      } finally {
        hecho.complete();
      }
    }, (e, _) => errores.add(e));
    await hecho.future.timeout(const Duration(seconds: 5));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(errores, isEmpty);
  });

  test('un fallo de red al renovar no cierra la sesión', () async {
    storage.value = 'R1';
    cache.user = usuarioEjemplo();
    montar(
      (o) async => o.path.endsWith('/auth/refresh')
          ? throw DioException.connectionError(
              requestOptions: o,
              reason: 'sin red',
            )
          : json(401, errorJson('unauthorized')),
    );
    await ctl().iniciar();
    await expectLater(
      container.read(dioProvider).get<Object>('/me'),
      throwsA(isA<DioException>()),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(estado(), isA<SessionActive>());
    expect(storage.value, 'R1');
  });

  test(
    'arranque con refresh 5xx: la sesión sigue y un login de otra cuenta '
    'persiste tokens y perfil',
    () async {
      storage.value = 'R1';
      cache.user = usuarioEjemplo();
      montar((o) async {
        if (o.path.endsWith('/auth/login')) {
          return json(200, {
            'user': {...userJson(), 'id': 'u2', 'username': 'bea'},
            'tokens': tokensJson('A9', 'R9'),
          });
        }
        return o.path.endsWith('/auth/refresh')
            ? json(503, errorJson('unavailable'))
            : json(401, errorJson('unauthorized'));
      });
      await ctl().iniciar();
      await expectLater(
        container.read(dioProvider).get<Object>('/me'),
        throwsA(isA<DioException>()),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      // Un 5xx al renovar no cierra la sesión ni borra nada.
      expect(estado(), isA<SessionActive>());
      expect(storage.value, 'R1');
      expect(cache.user, isNotNull);

      await ctl().iniciarSesion('bea@ejemplo.com', 'x');
      expect((estado() as SessionActive).user.username, 'bea');
      expect(storage.value, 'R9');
      expect(cache.user?.username, 'bea');
    },
  );

  test(
    'un refresh lento que acaba en 401 invalid_refresh_token mientras termina '
    'iniciarSesion de otra cuenta conserva la sesión nueva',
    () async {
      storage.value = 'R1';
      cache.user = usuarioEjemplo();
      final refrescoLento = Completer<void>();
      final refrescoEmpezado = Completer<void>();
      montar((o) async {
        if (o.path.endsWith('/auth/login')) {
          return json(200, {
            'user': {...userJson(), 'id': 'u2', 'username': 'bea'},
            'tokens': tokensJson('A9', 'R9'),
          });
        }
        if (o.path.endsWith('/auth/refresh')) {
          refrescoEmpezado.complete();
          await refrescoLento.future;
          return json(401, errorJson('invalid_refresh_token'));
        }
        return json(401, errorJson('unauthorized'));
      });
      await ctl().iniciar();
      final peticion = container.read(dioProvider).get<Object>('/me');
      final resultado = expectLater(peticion, throwsA(isA<DioException>()));
      await refrescoEmpezado.future;

      // Mientras el refresh viejo sigue en vuelo, entra otra cuenta.
      await ctl().iniciarSesion('bea@ejemplo.com', 'x');
      expect(storage.value, 'R9');

      refrescoLento.complete();
      await resultado;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(estado(), isA<SessionActive>());
      expect((estado() as SessionActive).user.username, 'bea');
      expect(storage.value, 'R9');
      expect(cache.user?.username, 'bea');
    },
  );

  test(
    'un refresh lento que acaba en 200 mientras entra otra cuenta no pisa '
    'la sesión nueva',
    () async {
      storage.value = 'R1';
      cache.user = usuarioEjemplo();
      final refrescoLento = Completer<void>();
      final refrescoEmpezado = Completer<void>();
      montar((o) async {
        if (o.path.endsWith('/auth/login')) {
          return json(200, {
            'user': {...userJson(), 'id': 'u2', 'username': 'bea'},
            'tokens': tokensJson('A9', 'R9'),
          });
        }
        if (o.path.endsWith('/auth/refresh')) {
          refrescoEmpezado.complete();
          await refrescoLento.future;
          return json(200, {'tokens': tokensJson('A2', 'R2')});
        }
        return json(401, errorJson('unauthorized'));
      });
      await ctl().iniciar();
      final peticion = container.read(dioProvider).get<Object>('/me');
      final resultado = expectLater(peticion, throwsA(isA<DioException>()));
      await refrescoEmpezado.future;

      await ctl().iniciarSesion('bea@ejemplo.com', 'x');
      expect(storage.value, 'R9');

      refrescoLento.complete();
      await resultado;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(estado(), isA<SessionActive>());
      expect((estado() as SessionActive).user.username, 'bea');
      expect(storage.value, 'R9');
      expect(container.read(tokenStoreProvider).accessToken, 'A9');
      expect(cache.user?.username, 'bea');
    },
  );

  Future<void> grupo(String id) => db
      .into(db.taskGroups)
      .insert(
        TaskGroupsCompanion.insert(
          id: id,
          name: id,
          colorHex: '#3B82F6',
          sortOrder: 0,
        ),
      );

  Future<void> enCola(String rowId) => db
      .into(db.syncOutbox)
      .insert(
        SyncOutboxCompanion.insert(
          changeId: 'c-$rowId',
          entity: 'taskGroup',
          rowId: rowId,
          op: 'delete',
          baseVersion: const Value(1),
          createdAt: 1,
        ),
      );

  Future<List<String>> ids() async =>
      (await db.select(db.taskGroups).get()).map((g) => g.id).toList();

  Future<String?> dueno() async =>
      (await db.select(db.syncState).getSingleOrNull())?.ownerUserId;

  Future<ResponseBody> loginOk(RequestOptions o) async =>
      json(200, {'user': userJson(), 'tokens': tokensJson('A1', 'R1')});

  Future<ResponseBody> sinRed(RequestOptions o) async =>
      throw DioException.connectionError(requestOptions: o, reason: 'sin red');

  group('base local y sincronización ligadas a la sesión', () {
    test(
      'iniciar sesión como otro usuario borra los datos del anterior',
      () async {
        montar(loginOk);
        await LocalSession(db).ensureOwner('otro');
        await grupo('a');
        await enCola('a');
        await ctl().iniciarSesion('ana@ejemplo.com', 'x');
        expect(await ids(), isEmpty);
        expect(await db.select(db.syncOutbox).get(), isEmpty);
        expect(await dueno(), 'u1');
      },
    );

    test(
      'iniciar sesión como el mismo usuario conserva filas y cola',
      () async {
        montar(loginOk);
        await LocalSession(db).ensureOwner('u1');
        await grupo('a');
        await enCola('a');
        await ctl().iniciarSesion('ana@ejemplo.com', 'x');
        expect(await ids(), ['a']);
        expect(await db.select(db.syncOutbox).get(), hasLength(1));
      },
    );

    test('el dueño queda fijado antes de que la sesión esté activa', () async {
      montar(loginOk);
      await LocalSession(db).ensureOwner('otro');
      await grupo('a');
      final lecturas = <Future<List<LocalTaskGroup>>>[];
      container.listen(sessionProvider, (_, s) {
        if (s is SessionActive) lecturas.add(db.select(db.taskGroups).get());
      });
      await ctl().iniciarSesion('ana@ejemplo.com', 'x');
      expect(lecturas, hasLength(1));
      expect(
        await lecturas.single,
        isEmpty,
        reason: 'al activarse la sesión ya no había datos del otro usuario',
      );
    });

    test('restaurar la sesión guardada también comprueba el dueño', () async {
      storage.value = 'R1';
      cache.user = usuarioEjemplo();
      montar((o) async => ResponseBody.fromString('', 204));
      await LocalSession(db).ensureOwner('otro');
      await grupo('a');
      await ctl().iniciar();
      expect(estado(), isA<SessionActive>());
      expect(await ids(), isEmpty);
      expect(await dueno(), 'u1');
    });

    test(
      'el programador arranca al quedar la sesión activa y no antes',
      () async {
        montar(loginOk);
        await ctl().iniciar();
        expect(programador.enMarcha, isFalse);
        await ctl().iniciarSesion('ana@ejemplo.com', 'x');
        expect(programador.enMarcha, isTrue);
        expect(programador.ciclos, 1);
      },
    );

    test('un inicio de sesión fallido no arranca el programador', () async {
      montar((o) async => json(401, errorJson('invalid_credentials')));
      await expectLater(
        ctl().iniciarSesion('a@b.com', 'mal'),
        throwsA(isA<AuthException>()),
      );
      expect(programador.enMarcha, isFalse);
    });

    test('restaurar la sesión arranca el programador', () async {
      storage.value = 'R1';
      cache.user = usuarioEjemplo();
      montar((o) async => ResponseBody.fromString('', 204));
      await ctl().iniciar();
      expect(programador.enMarcha, isTrue);
    });

    test('iniciar o restaurar sesión registra la renovación diaria; cerrar la cancela',
        () async {
      montar(
        (o) async => o.path.endsWith('/auth/login')
            ? loginOk(o)
            : ResponseBody.fromString('', 204),
      );
      await ctl().iniciarSesion('ana@ejemplo.com', 'x');
      expect(renovacion.llamadas, ['register']);
      await ctl().cerrarSesion();
      expect(renovacion.llamadas, ['register', 'cancel']);
    });

    test('si la renovación diaria falla, la sesión se activa igualmente', () async {
      renovacion.falla = true;
      storage.value = 'R1';
      cache.user = usuarioEjemplo();
      montar((o) async => ResponseBody.fromString('', 204));
      await ctl().iniciar();
      expect(estado(), isA<SessionActive>());
    });

    test('cerrar sesión para el programador y borra la base local', () async {
      montar(
        (o) async => o.path.endsWith('/auth/login')
            ? loginOk(o)
            : ResponseBody.fromString('', 204),
      );
      await ctl().iniciarSesion('ana@ejemplo.com', 'x');
      await grupo('a');
      await enCola('a');
      await ctl().cerrarSesion();
      expect(estado(), isA<SessionAnonymous>());
      expect(programador.enMarcha, isFalse);
      expect(await ids(), isEmpty);
      expect(await db.select(db.syncOutbox).get(), isEmpty);
      expect(await db.select(db.syncState).get(), isEmpty);
    });

    test(
      'cerrar en todos con red para el programador y borra la base',
      () async {
        storage.value = 'R1';
        cache.user = usuarioEjemplo();
        montar((o) async => ResponseBody.fromString('', 204));
        await ctl().iniciar();
        await grupo('a');
        await ctl().cerrarSesionEnTodos();
        expect(estado(), isA<SessionAnonymous>());
        expect(programador.enMarcha, isFalse);
        expect(await ids(), isEmpty);
      },
    );

    test(
      'cerrar en todos sin red falla y no toca ni la sesión ni la base',
      () async {
        storage.value = 'R1';
        cache.user = usuarioEjemplo();
        montar(sinRed);
        await ctl().iniciar();
        await grupo('a');
        await expectLater(
          ctl().cerrarSesionEnTodos(),
          throwsA(isA<AuthException>()),
        );
        expect(estado(), isA<SessionActive>());
        expect(programador.enMarcha, isTrue);
        expect(await ids(), ['a']);
      },
    );

    test(
      'sesión caducada: para el programador y conserva la base local',
      () async {
        storage.value = 'R1';
        cache.user = usuarioEjemplo();
        montar((o) async => ResponseBody.fromString('', 204));
        await ctl().iniciar();
        await grupo('a');
        await enCola('a');
        await ctl().sesionCaducada();
        final s = estado();
        expect(s, isA<SessionAnonymous>());
        expect((s as SessionAnonymous).caducada, isTrue);
        expect(programador.enMarcha, isFalse);
        expect(await ids(), ['a']);
        expect(await db.select(db.syncOutbox).get(), hasLength(1));
        expect(await dueno(), 'u1');
      },
    );

    // Guardia del orden (pulido tras la 006, T007): el perfil se borra antes de
    // cancelar y de publicar, para que un motor que lo relea no vuelva a programar.
    test('sesionCaducada borra el perfil antes de cancelar alarmas y de publicar', () async {
      final perfilAlCancelar = <bool>[];
      final perfilAlPublicar = <bool>[];
      alarmas = _AlarmasVigilantes(() => perfilAlCancelar.add(cache.user != null));
      final superficie = FakeTodaySurface()
        ..alPublicar = (_) async => perfilAlPublicar.add(cache.user != null);
      storage.value = 'R1';
      cache.user = usuarioEjemplo();
      montar((o) async => ResponseBody.fromString('', 204), superficie: superficie);
      await ctl().iniciar();
      perfilAlPublicar.clear();
      perfilAlCancelar.clear();

      await ctl().sesionCaducada();

      expect(perfilAlCancelar, [false], reason: 'cancelAll con el perfil ya borrado');
      expect(perfilAlPublicar, isNotEmpty);
      expect(perfilAlPublicar, everyElement(isFalse));
      expect(superficie.ultima['state'], 'signedOut');
    });

    test('un aviso de sesión perdida en segundo plano se da al abrir, una sola vez', () async {
      await markSessionLost(prefs);
      montar((o) async => ResponseBody.fromString('', 204));
      await ctl().iniciar();
      expect((estado() as SessionAnonymous).caducada, isTrue);

      montar((o) async => ResponseBody.fromString('', 204));
      await ctl().iniciar();
      expect((estado() as SessionAnonymous).caducada, isFalse);
    });

    test('sin marca de sesión perdida, abrir sin sesión no avisa', () async {
      montar((o) async => ResponseBody.fromString('', 204));
      await ctl().iniciar();
      expect((estado() as SessionAnonymous).caducada, isFalse);
    });

    test(
      'volver a entrar tras caducar con el mismo usuario conserva la cola',
      () async {
        storage.value = 'R1';
        cache.user = usuarioEjemplo();
        montar(loginOk);
        await ctl().iniciar();
        await enCola('a');
        await ctl().sesionCaducada();
        await ctl().iniciarSesion('ana@ejemplo.com', 'x');
        expect(await db.select(db.syncOutbox).get(), hasLength(1));
      },
    );

    test(
      'una caducidad tardía tras cerrar sesión no la marca como caducada',
      () async {
        storage.value = 'R1';
        cache.user = usuarioEjemplo();
        montar((o) async => ResponseBody.fromString('', 204));
        await ctl().iniciar();
        await ctl().cerrarSesion();
        await ctl().sesionCaducada();
        expect((estado() as SessionAnonymous).caducada, isFalse);
      },
    );

    test(
      'sincronizarAntesDeCerrar devuelve 0 si el ciclo vacía la cola',
      () async {
        storage.value = 'R1';
        cache.user = usuarioEjemplo();
        montar(
          (o) async => json(200, {
            'cursor': 0,
            'hasMore': false,
            'taskGroups': <Object>[],
            'tasks': <Object>[],
            'taskExceptions': <Object>[],
            'taskCompletions': <Object>[],
          }),
        );
        await ctl().iniciar();
        expect(await ctl().sincronizarAntesDeCerrar(), 0);
        expect(adapter.to('/sync/pull'), isNotEmpty);
      },
    );

    test(
      'sincronizarAntesDeCerrar devuelve cuántos cambios quedan sin subir',
      () async {
        storage.value = 'R1';
        cache.user = usuarioEjemplo();
        montar(sinRed);
        await ctl().iniciar();
        await enCola('a');
        await enCola('b');
        expect(await ctl().sincronizarAntesDeCerrar(), 2);
        expect(await db.select(db.syncOutbox).get(), hasLength(2));
      },
    );

    test('sincronizarAntesDeCerrar no espera más del límite', () async {
      storage.value = 'R1';
      cache.user = usuarioEjemplo();
      montar((o) => Completer<ResponseBody>().future);
      await ctl().iniciar();
      await enCola('a');
      final t = Stopwatch()..start();
      final n = await ctl().sincronizarAntesDeCerrar(
        limite: const Duration(milliseconds: 100),
      );
      expect(n, 1);
      expect(t.elapsedMilliseconds, lessThan(2000));
    });
  });

  group('borrado diferido con "Deshacer" (T016, research R7)', () {
    PendingDeletions pendientes() =>
        container.read(pendingDeletionsProvider.notifier);

    test('sincronizarAntesDeCerrar lo escribe antes de su ciclo', () async {
      storage.value = 'R1';
      cache.user = usuarioEjemplo();
      final orden = <String>[];
      montar((o) async {
        orden.add('red');
        throw DioException.connectionError(requestOptions: o, reason: 'sin red');
      });
      await ctl().iniciar();
      orden.clear();
      await pendientes().programar(
        grupos: {'a'},
        escribir: () async => orden.add('escritura'),
      );
      await ctl().sincronizarAntesDeCerrar();
      expect(orden.first, 'escritura');
      expect(orden, contains('red'));
      expect(pendientes().hayPendiente, isFalse);
    });

    test('cerrar sesión descarta lo pendiente sin escribirlo', () async {
      storage.value = 'R1';
      cache.user = usuarioEjemplo();
      montar((o) async => ResponseBody.fromString('', 204));
      await ctl().iniciar();
      var escrito = false;
      await pendientes().programar(
        grupos: {'a'},
        tareas: {'t'},
        escribir: () async => escrito = true,
      );
      await ctl().cerrarSesion();
      expect(escrito, isFalse);
      expect(pendientes().hayPendiente, isFalse);
      expect(container.read(pendingDeletionsProvider).vacio, isTrue);
    });

    test('cerrar en todos los dispositivos también lo descarta', () async {
      storage.value = 'R1';
      cache.user = usuarioEjemplo();
      montar((o) async => ResponseBody.fromString('', 204));
      await ctl().iniciar();
      var escrito = false;
      await pendientes().programar(
        grupos: {'a'},
        escribir: () async => escrito = true,
      );
      await ctl().cerrarSesionEnTodos();
      expect(escrito, isFalse);
      expect(container.read(pendingDeletionsProvider).vacio, isTrue);
    });

    test('al entrar otra cuenta no queda nada pendiente ni oculto de la '
        'anterior', () async {
      montar(loginOk);
      await LocalSession(db).ensureOwner('otro');
      var escrito = false;
      await pendientes().programar(
        grupos: {'a'},
        escribir: () async => escrito = true,
      );
      await ctl().iniciarSesion('ana@ejemplo.com', 'x');
      expect(escrito, isFalse);
      expect(pendientes().hayPendiente, isFalse);
      expect(container.read(pendingDeletionsProvider).vacio, isTrue);
    });

    test('sesión caducada: lo escribe (la base se conserva)', () async {
      storage.value = 'R1';
      cache.user = usuarioEjemplo();
      montar((o) async => ResponseBody.fromString('', 204));
      await ctl().iniciar();
      var escrito = false;
      await pendientes().programar(
        grupos: {'a'},
        escribir: () async => escrito = true,
      );
      await ctl().sesionCaducada();
      expect(escrito, isTrue);
      expect(pendientes().hayPendiente, isFalse);
    });
  });

  test('un ciclo en vuelo no escribe en la base de una sesión nueva del mismo '
      'usuario (cerrar sesión y volver a entrar)', () async {
    final puerta = Completer<void>();
    final enVuelo = Completer<void>();
    montar((o) async {
      if (o.path.endsWith('/auth/login')) return loginOk(o);
      if (o.path.endsWith('/sync/pull')) {
        if (!enVuelo.isCompleted) enVuelo.complete();
        await puerta.future;
        return json(200, {
          'cursor': 10,
          'hasMore': false,
          'tasks': <Object>[],
          'taskExceptions': <Object>[],
          'taskCompletions': <Object>[],
          'taskGroups': [
            {
              'id': 'a',
              'name': 'Tardía',
              'colorHex': '#3B82F6',
              'icon': null,
              'sortOrder': 0,
              'isVisibleInWidget': true,
              'isVisibleToFriends': false,
              'privateScheduleMode': 'BUSY',
              'createdAt': '2026-11-27T09:00:00.000Z',
              'updatedAt': '2026-11-27T10:00:00.000Z',
              'deletedAt': null,
              'version': 1,
              'serverSeq': 10,
            },
          ],
        });
      }
      return ResponseBody.fromString('', 204);
    });
    await ctl().iniciarSesion('ana@ejemplo.com', 'x');
    final ciclo = container.read(syncEngineProvider).sync();
    final cancelado = expectLater(ciclo, throwsA(anything));
    await enVuelo.future;

    await ctl().cerrarSesion();
    await ctl().iniciarSesion('ana@ejemplo.com', 'x');
    puerta.complete();

    // Al cerrar sesión la petición en vuelo se cancela (DioException); el
    // guardián del motor (StateError) queda como segunda barrera.
    await cancelado;
    expect(await ids(), isEmpty);
    final st = await db.select(db.syncState).getSingle();
    expect(st.ownerUserId, 'u1');
    expect(st.cursor, 0, reason: 'el cursor tardío no avanza la base nueva');
  });

  group('la base local no se puede preparar (ensureOwner falla)', () {
    final errorBaseLocal = isA<AuthException>().having(
      (e) => e.code,
      'code',
      'local_db',
    );

    test(
      'al restaurar: iniciar no lanza, la sesión queda anónima y sin tokens',
      () async {
        storage.value = 'R1';
        cache.user = usuarioEjemplo();
        final local = LocalSessionQueFalla(db);
        montar((o) async => ResponseBody.fromString('', 204), local: local);
        final activas = <SessionState>[];
        container.listen(sessionProvider, (_, s) {
          if (s is SessionActive) activas.add(s);
        });
        await ctl().iniciar();
        expect(local.intentos, 1);
        expect(estado(), isA<SessionAnonymous>());
        expect(activas, isEmpty, reason: 'nunca se activa sin dueño fijado');
        expect(
          storage.value,
          isNull,
          reason: 'el siguiente arranque no repite',
        );
        expect(cache.user, isNull);
        expect(programador.enMarcha, isFalse);
      },
    );

    test(
      'al iniciar sesión: error local_db, sin activar y sin tokens',
      () async {
        montar(
          (o) async => o.path.endsWith('/auth/login')
              ? loginOk(o)
              : ResponseBody.fromString('', 204),
          local: LocalSessionQueFalla(db),
        );
        await ctl().iniciar();
        await expectLater(
          ctl().iniciarSesion('ana@ejemplo.com', 'x'),
          throwsA(errorBaseLocal),
        );
        expect(estado(), isA<SessionAnonymous>());
        expect(storage.value, isNull);
        expect(cache.user, isNull);
        expect(programador.enMarcha, isFalse);
        expect(
          adapter.to('/auth/logout'),
          hasLength(1),
          reason: 'la sesión recién abierta en el servidor se cierra',
        );
      },
    );

    test(
      'al iniciar sesión sin poder avisar al servidor: igualmente limpia',
      () async {
        montar(
          (o) async => o.path.endsWith('/auth/login') ? loginOk(o) : sinRed(o),
          local: LocalSessionQueFalla(db),
        );
        await ctl().iniciar();
        await expectLater(
          ctl().iniciarSesion('ana@ejemplo.com', 'x'),
          throwsA(errorBaseLocal),
        );
        expect(estado(), isA<SessionAnonymous>());
        expect(storage.value, isNull);
      },
    );

    test('al completar el registro: error local_db y sin activar', () async {
      montar(
        (o) async => o.path.endsWith('/auth/register/complete')
            ? json(201, {'user': userJson(), 'tokens': tokensJson('A1', 'R1')})
            : ResponseBody.fromString('', 204),
        local: LocalSessionQueFalla(db),
      );
      await ctl().iniciar();
      await expectLater(
        ctl().completarRegistro(
          email: 'ana@ejemplo.com',
          code: 'ABCD-EFGH',
          username: 'ana',
          displayName: 'Ana',
          password: 'una-clave-larga-1',
        ),
        throwsA(errorBaseLocal),
      );
      expect(estado(), isA<SessionAnonymous>());
      expect(storage.value, isNull);
    });
  });

  group('alarmas y rechazos al cambiar de cuenta (T019, privacidad)', () {
    Map<String, Object> usuario(String id) => {
      ...userJson(),
      'id': id,
      'email': '$id@ejemplo.com',
      'username': id,
    };

    Future<ResponseBody> como(String id, RequestOptions o) async =>
        o.path.endsWith('/auth/login')
        ? json(200, {'user': usuario(id), 'tokens': tokensJson('A1', 'R1')})
        : ResponseBody.fromString('', 204);

    const rechazo = SyncRejection(
      entity: SyncEntity.task,
      code: 'validation_error',
      label: 'Cita médica de A',
    );

    Future<void> tareaConAlarma(String id) =>
        db.into(db.tasks).insert(
          TasksCompanion.insert(
            id: id,
            title: 'Cita médica de A',
            scheduledDate: Value(
              localDateIn('Europe/Madrid', DateTime.now()).addDays(2).toString(),
            ),
            startTime: const Value(600),
            alarmOffsetMinutes: const Value(10),
          ),
        );

    test('cuenta A con un rechazo pendiente cierra sesión, entra B y no ve nada de A', () async {
      var quien = 'ua';
      montar((o) => como(quien, o));
      await ctl().iniciarSesion('ua@ejemplo.com', 'x');
      container.read(syncRejectionsProvider.notifier).add('ua', rechazo);
      expect(container.read(syncRejectionsProvider), hasLength(1));

      await ctl().cerrarSesion();
      expect(container.read(syncRejectionsProvider), isEmpty);

      quien = 'ub';
      await ctl().iniciarSesion('ub@ejemplo.com', 'x');
      expect(container.read(syncRejectionsProvider), isEmpty);
    });

    test('entrar con otra cuenta sin cerrar sesión (caducada) también vacía los rechazos', () async {
      var quien = 'ua';
      montar((o) => como(quien, o));
      await ctl().iniciarSesion('ua@ejemplo.com', 'x');
      container.read(syncRejectionsProvider.notifier).add('ua', rechazo);
      await ctl().sesionCaducada();

      quien = 'ub';
      await ctl().iniciarSesion('ub@ejemplo.com', 'x');

      expect(container.read(syncRejectionsProvider), isEmpty);
    });

    test('cerrar sesión cancela las alarmas de A y vacía scheduled_alarms', () async {
      montar((o) => como('ua', o));
      await ctl().iniciarSesion('ua@ejemplo.com', 'x');
      await tareaConAlarma('t-a');
      await container.read(alarmServiceProvider).reconcile();
      expect(alarmas.scheduled, hasLength(1));
      alarmas.calls.clear();

      await ctl().cerrarSesion();

      expect(alarmas.calls, contains('cancelAll'));
      expect(alarmas.scheduled, isEmpty);
      expect(await db.select(db.scheduledAlarms).get(), isEmpty);
      expect(alarmas.started, isFalse);
    });

    test('cerrar sesión normal cancela las alarmas una sola vez (por wipeAll, sin duplicar)', () async {
      montar((o) => como('ua', o));
      await ctl().iniciarSesion('ua@ejemplo.com', 'x');
      await tareaConAlarma('t-a');
      await container.read(alarmServiceProvider).reconcile();
      alarmas.calls.clear();

      await ctl().cerrarSesion();

      expect(alarmas.calls.where((c) => c == 'cancelAll'), hasLength(1));
    });

    test('entrar como B cancela las alarmas de A aunque A no cerrara sesión', () async {
      var quien = 'ua';
      montar((o) => como(quien, o));
      await ctl().iniciarSesion('ua@ejemplo.com', 'x');
      await tareaConAlarma('t-a');
      await container.read(alarmServiceProvider).reconcile();
      expect(alarmas.scheduled, hasLength(1));
      await ctl().sesionCaducada();
      // La sesión caducada cancela las alarmas (T017): nada de A suena.
      expect(alarmas.scheduled, isEmpty);

      quien = 'ub';
      await ctl().iniciarSesion('ub@ejemplo.com', 'x');
      await container.read(alarmServiceProvider).reconcile();

      expect(alarmas.scheduled, isEmpty);
      expect(await db.select(db.scheduledAlarms).get(), isEmpty);
      expect(await db.select(db.tasks).get(), isEmpty);
    });

    test('volver a entrar tras caducar con el mismo usuario reprograma sus alarmas', () async {
      montar((o) => como('ua', o));
      await ctl().iniciarSesion('ua@ejemplo.com', 'x');
      await tareaConAlarma('t-a');
      await container.read(alarmServiceProvider).reconcile();
      await ctl().sesionCaducada();
      alarmas.calls.clear();

      await ctl().iniciarSesion('ua@ejemplo.com', 'x');
      await container.read(alarmServiceProvider).reconcile();

      expect(alarmas.calls, isNot(contains('cancelAll')));
      expect(alarmas.scheduled, hasLength(1));
    });

    test('la sesión caducada cancela las alarmas, vacía scheduled_alarms y cancela la renovación (T017)', () async {
      montar((o) => como('ua', o));
      await ctl().iniciarSesion('ua@ejemplo.com', 'x');
      await tareaConAlarma('t-a');
      await container.read(alarmServiceProvider).reconcile();
      expect(alarmas.scheduled, hasLength(1));
      alarmas.calls.clear();
      renovacion.llamadas.clear();

      await ctl().sesionCaducada();

      expect(alarmas.calls, contains('cancelAll'));
      expect(alarmas.scheduled, isEmpty);
      expect(await db.select(db.scheduledAlarms).get(), isEmpty);
      expect(renovacion.llamadas, contains('cancel'));
      // Los datos de la cuenta se conservan (la cola subirá al volver).
      expect(await db.select(db.tasks).get(), hasLength(1));
      expect((estado() as SessionAnonymous).caducada, isTrue);
    });

    test('si el sistema no cancela las alarmas, la sesión caduca igualmente', () async {
      montar((o) => como('ua', o));
      await ctl().iniciarSesion('ua@ejemplo.com', 'x');
      renovacion.falla = true;
      alarmas.cancelAllFalla = true;

      await ctl().sesionCaducada();

      expect(estado(), isA<SessionAnonymous>());
      expect((estado() as SessionAnonymous).caducada, isTrue);
      expect(renovacion.llamadas, contains('cancel'));
    });

    test('la sesión caducada para el servicio de alarmas hasta que vuelve a entrar alguien', () async {
      montar((o) => como('ua', o));
      await ctl().iniciarSesion('ua@ejemplo.com', 'x');
      await tareaConAlarma('t-a');
      await container.read(alarmServiceProvider).reconcile();
      expect(alarmas.started, isTrue);

      await ctl().sesionCaducada();

      // Sin temporizador ni alarmas: en un PC compartido no saldrían títulos
      // de A. Los datos se conservan.
      expect(alarmas.started, isFalse);
      expect(alarmas.scheduled, isEmpty);
      expect(await db.select(db.tasks).get(), hasLength(1));

      await ctl().iniciarSesion('ua@ejemplo.com', 'x');
      expect(alarmas.started, isTrue);
    });

    test('la sesión activa arranca el servicio de alarmas', () async {
      montar((o) => como('ua', o));
      await ctl().iniciarSesion('ua@ejemplo.com', 'x');
      expect(alarmas.started, isTrue);
    });
  });

  // Spec 007, T012 (research R4): copia local de `GET /me/gamification` ligada
  // a la sesión, con los providers reales (guardia del cableado).
  // cableado: sessionProvider (refresca los ajustes al entrar)
  // Spec 008, T018 (research R6): la copia social sigue a la sesión.
  group('copia social', () {
    const copia =
        '{"version": 1, "ownerUserId": "u1", "friends": {"savedAt": '
        '"2026-12-16T09:00:00.000Z", "data": {"friends": [], "incoming": [], '
        '"outgoing": []}}}';

    Handler servidor() => (o) async {
          if (o.path.endsWith('/auth/login')) {
            return json(200, {'user': userJson(), 'tokens': tokensJson('A1', 'R1')});
          }
          return ResponseBody.fromString('', 204);
        };

    test('cerrar sesión la borra', () async {
      montar(servidor());
      await ctl().iniciarSesion('ana@ejemplo.com', 'x');
      await prefs.setString(kSocialCacheKey, copia);

      await ctl().cerrarSesion();

      expect(prefs.containsKey(kSocialCacheKey), isFalse);
    });

    test('cerrar sesión en todos los dispositivos la borra', () async {
      montar(servidor());
      await ctl().iniciarSesion('ana@ejemplo.com', 'x');
      await prefs.setString(kSocialCacheKey, copia);

      await ctl().cerrarSesionEnTodos();

      expect(prefs.containsKey(kSocialCacheKey), isFalse);
    });

    test('la sesión caducada la borra (la base local se conserva)', () async {
      montar(servidor());
      await ctl().iniciarSesion('ana@ejemplo.com', 'x');
      await prefs.setString(kSocialCacheKey, copia);

      await ctl().sesionCaducada();

      expect(prefs.containsKey(kSocialCacheKey), isFalse);
    });
  });

  // Spec 008, T019 (research R5, R12): lo social y compartir el cuadrante.
  group('ajustes sociales del perfil', () {
    const copia = '{"version": 1, "ownerUserId": "u1"}';

    Handler servidor(
      ResponseBody Function(RequestOptions o) alPatch, {
      Future<void> Function()? antesDelPatch,
    }) =>
        (o) async {
          if (o.path.endsWith('/auth/login')) {
            return json(200, {
              'user': {...userJson(), 'socialEnabled': true},
              'tokens': tokensJson('A1', 'R1'),
            });
          }
          if (o.method == 'PATCH' && o.path.endsWith('/me')) {
            await antesDelPatch?.call();
            return alPatch(o);
          }
          return ResponseBody.fromString('', 204);
        };

    User usuario() => (estado() as SessionActive).user;

    test('confirmado: la sesión y la copia del perfil cambian; al apagar lo '
        'social se borra la copia social', () async {
      montar(servidor((o) => json(200, {
        'user': {...userJson(), 'socialEnabled': false, 'shareSchedule': true},
      })));
      await ctl().iniciarSesion('ana@ejemplo.com', 'x');
      await prefs.setString(kSocialCacheKey, copia);

      await ctl().cambiarAjustesSociales(
        socialEnabled: false,
        shareSchedule: true,
      );

      final patch = adapter.requests.lastWhere((r) => r.method == 'PATCH');
      expect(patch.data, {'socialEnabled': false, 'shareSchedule': true});
      expect((usuario().socialEnabled, usuario().shareSchedule), (false, true));
      expect((cache.user!.socialEnabled, cache.user!.shareSchedule), (false, true));
      expect(prefs.containsKey(kSocialCacheKey), isFalse);
    });

    test('encender compartir el cuadrante no borra la copia social', () async {
      montar(servidor((o) => json(200, {
        'user': {...userJson(), 'socialEnabled': true, 'shareSchedule': true},
      })));
      await ctl().iniciarSesion('ana@ejemplo.com', 'x');
      await prefs.setString(kSocialCacheKey, copia);

      await ctl().cambiarAjustesSociales(shareSchedule: true);

      final patch = adapter.requests.lastWhere((r) => r.method == 'PATCH');
      expect(patch.data, {'shareSchedule': true});
      expect(usuario().shareSchedule, isTrue);
      expect(prefs.getString(kSocialCacheKey), copia);
    });

    for (final (nombre, respuesta) in [
      ('422', (RequestOptions o) => json(422, errorJson('validation_error'))),
      (
        'sin red',
        (RequestOptions o) => throw DioException.connectionError(
          requestOptions: o,
          reason: 'sin red',
        ),
      ),
    ]) {
      test('$nombre: lanza y nada cambia en local', () async {
        montar(servidor(respuesta));
        await ctl().iniciarSesion('ana@ejemplo.com', 'x');
        await prefs.setString(kSocialCacheKey, copia);
        final antes = cache.user;

        await expectLater(
          ctl().cambiarAjustesSociales(socialEnabled: false),
          throwsA(isA<AuthException>()),
        );

        expect(usuario().socialEnabled, isTrue);
        expect(cache.user, antes);
        expect(prefs.getString(kSocialCacheKey), copia);
      });
    }

    // Guardia (QA de cierre de la 008, hallazgo 6, y segunda revisión): un
    // PATCH /me que vuelve después de perder la sesión no la reabre ni escribe
    // el perfil (`_mismaSesion`). Se pierde con sesionCaducada porque cerrar
    // sesión ya cancela las peticiones en vuelo y no llegaría a probarse.
    for (final (nombre, cambiar) in <(String, Future<void> Function())>[
      ('nombre', () => ctl().cambiarNombre('Ana B')),
      ('zona horaria', () => ctl().cambiarZonaHoraria('Europe/Lisbon')),
      ('ajustes sociales', () => ctl().cambiarAjustesSociales(shareSchedule: true)),
    ]) {
      test('$nombre: el PATCH que vuelve tras perder la sesión no la reabre', () async {
        final suelta = Completer<void>();
        montar(servidor(
          (o) => json(200, {
            'user': {...userJson(), 'socialEnabled': true, 'shareSchedule': true},
          }),
          antesDelPatch: () => suelta.future,
        ));
        await ctl().iniciarSesion('ana@ejemplo.com', 'x');

        final enVuelo = cambiar();
        await Future<void>.delayed(Duration.zero);
        await ctl().sesionCaducada();
        expect(cache.user, isNull);

        suelta.complete();
        await enVuelo;

        expect(cache.user, isNull, reason: 'perfil en disco tras perder la sesión');
        expect(estado(), isA<SessionAnonymous>());
      });
    }

    test('refrescar el perfil trae el cambio hecho en otro dispositivo', () async {
      montar((o) async {
        if (o.path.endsWith('/auth/login')) {
          return json(200, {'user': userJson(), 'tokens': tokensJson('A1', 'R1')});
        }
        if (o.method == 'GET' && o.path.endsWith('/me')) {
          return json(200, {
            'user': {...userJson(), 'socialEnabled': true, 'displayName': 'Ana B'},
          });
        }
        return ResponseBody.fromString('', 204);
      });
      await ctl().iniciarSesion('ana@ejemplo.com', 'x');
      expect(usuario().socialEnabled, isFalse);

      await ctl().refrescarPerfil();

      expect((usuario().socialEnabled, usuario().displayName), (true, 'Ana B'));
      expect(cache.user!.socialEnabled, isTrue);
    });

    test('refrescar el perfil sin red o sin sesión no cambia nada ni lanza', () async {
      montar((o) async {
        if (o.path.endsWith('/auth/login')) {
          return json(200, {'user': userJson(), 'tokens': tokensJson('A1', 'R1')});
        }
        throw DioException.connectionError(requestOptions: o, reason: 'sin red');
      });
      await ctl().refrescarPerfil(); // sin sesión
      expect(adapter.requests.where((r) => r.path.endsWith('/me')), isEmpty);

      await ctl().iniciarSesion('ana@ejemplo.com', 'x');
      await ctl().refrescarPerfil();
      expect(usuario().displayName, 'Ana');
    });

    test('un perfil de otra cuenta (la sesión cambió mientras tanto) no se aplica', () async {
      montar((o) async {
        if (o.path.endsWith('/auth/login')) {
          return json(200, {'user': userJson(), 'tokens': tokensJson('A1', 'R1')});
        }
        if (o.method == 'GET' && o.path.endsWith('/me')) {
          return json(200, {
            'user': {...userJson(), 'id': 'u9', 'username': 'otro'},
          });
        }
        return ResponseBody.fromString('', 204);
      });
      await ctl().iniciarSesion('ana@ejemplo.com', 'x');

      await ctl().refrescarPerfil();

      expect(usuario().id, 'u1');
      expect(cache.user!.id, 'u1');
    });
  });

  group('ajustes de gamificación', () {
    Handler servidor({int tope = 15}) => (o) async {
          if (o.path.endsWith('/auth/login')) {
            return json(200, {'user': userJson(), 'tokens': tokensJson('A1', 'R1')});
          }
          if (o.path.endsWith('/me/gamification')) {
            return json(200, {
              'dailyCupCap': tope,
              'streakGoals': [
                {'effectiveFrom': '2026-12-16', 'goal': 3},
              ],
            });
          }
          return ResponseBody.fromString('', 204);
        };

    test('iniciar sesión refresca la copia y el tope de copas la usa', () async {
      montar(servidor(), ajustesPorDefecto: false);
      expect(container.read(dailyCupCapProvider), 20);

      await ctl().iniciarSesion('ana@ejemplo.com', 'x');
      await pumpEventQueue();

      expect(adapter.to('/me/gamification'), hasLength(1));
      expect(prefs.getString(kGamificationKey), isNotNull);
      expect(container.read(gamificationSettingsProvider).streakGoals.single.goal, 3);
      expect(container.read(dailyCupCapProvider), 15);
    });

    test('restaurar la sesión sin red usa la copia sin pedir nada', () async {
      await prefs.setString(
        kGamificationKey,
        '{"dailyCupCap": 12, "streakGoals": []}',
      );
      storage.value = 'R1';
      cache.user = usuarioEjemplo();
      montar((o) async => throw StateError('no debe haber red'));

      await ctl().iniciar();
      await pumpEventQueue();

      expect(container.read(dailyCupCapProvider), 12);
      expect(adapter.to('/me/gamification'), isEmpty);
    });

    test('cerrar sesión borra la copia y vuelve el tope por defecto', () async {
      montar(servidor(), ajustesPorDefecto: false);
      await ctl().iniciarSesion('ana@ejemplo.com', 'x');
      await pumpEventQueue();
      expect(container.read(dailyCupCapProvider), 15);

      await ctl().cerrarSesion();

      expect(prefs.containsKey(kGamificationKey), isFalse);
      expect(container.read(dailyCupCapProvider), 20);
      expect(container.read(gamificationSettingsProvider).streakGoals, isEmpty);
    });

    test('la sesión caducada también borra la copia', () async {
      montar(servidor(), ajustesPorDefecto: false);
      await ctl().iniciarSesion('ana@ejemplo.com', 'x');
      await pumpEventQueue();

      await ctl().sesionCaducada();

      expect(prefs.containsKey(kGamificationKey), isFalse);
      expect(container.read(dailyCupCapProvider), 20);
    });

    test('cambiar la meta actualiza el estado; sin red no cambia nada', () async {
      montar(servidor(), ajustesPorDefecto: false);
      await ctl().iniciarSesion('ana@ejemplo.com', 'x');
      await pumpEventQueue();

      adapter.handler = (o) async => json(200, {
            'dailyCupCap': 15,
            'streakGoals': [
              {'effectiveFrom': '2026-12-16', 'goal': 5},
            ],
          });
      await container
          .read(gamificationSettingsProvider.notifier)
          .updateStreakGoal(yo(), 5);
      expect(container.read(gamificationSettingsProvider).streakGoals.single.goal, 5);

      adapter.handler = (o) async => throw DioException.connectionError(
            requestOptions: o,
            reason: 'sin red',
          );
      await expectLater(
        container
            .read(gamificationSettingsProvider.notifier)
            .updateStreakGoal(yo(), 7),
        throwsA(isA<AuthException>()),
      );
      expect(container.read(gamificationSettingsProvider).streakGoals.single.goal, 5);
    });

    test('refrescar o guardar la meta para otra cuenta no pide ni cambia nada', () async {
      montar(servidor(), ajustesPorDefecto: false);
      await ctl().iniciarSesion('ana@ejemplo.com', 'x');
      await pumpEventQueue();
      final antes = adapter.to('/me/gamification').length;

      await container.read(gamificationSettingsProvider.notifier).refresh('otra');
      await container
          .read(gamificationSettingsProvider.notifier)
          .updateStreakGoal('otra', 9);

      expect(adapter.to('/me/gamification'), hasLength(antes));
      expect(container.read(gamificationSettingsProvider).streakGoals.single.goal, 3);
    });

    test('si la sesión caduca mientras refresca, la respuesta no se aplica', () async {
      montar(servidor(), ajustesPorDefecto: false);
      await ctl().iniciarSesion('ana@ejemplo.com', 'x');
      await pumpEventQueue();
      final enVuelo = Completer<void>();
      final base = adapter.handler;
      adapter.handler = (o) async {
        if (o.path.endsWith('/me/gamification')) await enVuelo.future;
        return base(o);
      };
      final refresco = container
          .read(gamificationSettingsProvider.notifier)
          .refresh(yo());
      await pumpEventQueue();
      // La sesión caduca con la petición de la cuenta en vuelo.
      await ctl().sesionCaducada();
      enVuelo.complete();
      await refresco;

      expect(container.read(gamificationSettingsProvider).streakGoals, isEmpty);
    });

    test('refrescar sin sesión no pide nada', () async {
      montar((o) async => throw StateError('no debe haber red'));
      await ctl().iniciar();

      await container.read(gamificationSettingsProvider.notifier).refresh('u1');

      expect(adapter.requests, isEmpty);
    });
  });
}
