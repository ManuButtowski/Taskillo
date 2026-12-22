import 'dart:async';
import 'dart:ui' show AppLifecycleState, IsolateNameServer;

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taskillo/alarms/alarm_providers.dart';
import 'package:taskillo/alarms/alarm_scheduler.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/background/background_services.dart';
import 'package:taskillo/background/background_tasks.dart';
import 'package:taskillo/background/sync_queue.dart';
import 'package:taskillo/core/token_store.dart';
import 'package:taskillo/data/generated/models/user.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/data/local/db_change_signal.dart';
import 'package:taskillo/data/local/local_session.dart';
import 'package:taskillo/features/social/social_cache.dart';
import 'package:taskillo/features/social/social_providers.dart';
import 'package:taskillo/features/stats/gamification_repository.dart';
import 'package:taskillo/features/auth/auth_providers.dart';
import 'package:taskillo/features/auth/profile_cache.dart';
import 'package:taskillo/features/tasks/cup_marks.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/features/timeline/image_cache_guard.dart';
import 'package:taskillo/features/today_widget/today_providers.dart';
import 'package:taskillo/push/push_providers.dart';
import 'package:taskillo/sync/sync_engine.dart';

import '../support/app_harness.dart';
import '../support/fake_adapter.dart';
import '../support/fake_alarm_scheduler.dart';
import '../support/fake_today_surface.dart';
import '../support/fakes.dart';

/// Cableado de las piezas compartidas entre motores de Flutter (spec 006,
/// research R4 y R5): el resto de tests las montan a mano y no notarían que la
/// app dejara de conectarlas.
void main() {
  group('los providers usan el arrendamiento real sobre la base local', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
    });

    /// Quién tiene ahora el arrendamiento [name] en la base de la app.
    Future<String?> dueno(String name) async => (await (db.select(
      db.crossIsolateLeases,
    )..where((l) => l.name.equals(name))).getSingleOrNull())?.holder;

    /// Contenedor con los providers reales; solo se simulan la red, el almacén
    /// seguro y el fichero de la base.
    ProviderContainer contenedor(Handler handler) {
      final c = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          tokenStoreProvider.overrideWithValue(
            TokenStore(MemoryRefreshStorage('R1'))..accessToken = 'A1',
          ),
          pendingRevocationStorageProvider.overrideWithValue(
            MemoryRefreshStorage(),
          ),
          httpAdapterProvider.overrideWithValue(FakeAdapter(handler)),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('dioProvider renueva la sesión con "refresh" tomado', () async {
      String? alRenovar;
      final c = contenedor((o) async {
        if (o.path.endsWith('/auth/refresh')) {
          alRenovar = await dueno('refresh');
          return json(200, {'tokens': tokensJson('A2', 'R2')});
        }
        return o.headers['Authorization'] == 'Bearer A2'
            ? json(200, {'ok': true})
            : json(401, errorJson('unauthorized'));
      });

      await c.read(dioProvider).get<Object>('/me');

      expect(alRenovar, isNotNull);
      expect(await dueno('refresh'), isNull, reason: 'se libera al acabar');
    });

    test('syncEngineProvider sincroniza con "sync" tomado', () async {
      String? alBajar;
      final c = contenedor((o) async {
        alBajar = await dueno('sync');
        return json(200, {
          'cursor': 0,
          'hasMore': false,
          'taskGroups': <Object?>[],
          'tasks': <Object?>[],
          'taskExceptions': <Object?>[],
          'taskCompletions': <Object?>[],
        });
      });
      await LocalSession(db).ensureOwner('u1');

      await c.read(syncEngineProvider).sync();

      expect(alBajar, isNotNull);
      expect(await dueno('sync'), isNull, reason: 'se libera al acabar');
    });

    test('todayPublisherProvider publica con "today" tomado', () async {
      final alPublicar = <String?>[];
      final superficie = FakeTodaySurface()
        ..alPublicar = (_) async => alPublicar.add(await dueno('today'));
      final c = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          todaySurfaceProvider.overrideWithValue(superficie),
          profileCacheProvider.overrideWithValue(MemoryProfileCache()),
        ],
      );
      addTearDown(c.dispose);

      await c.read(todayPublisherProvider).publish();
      await c.read(todayPublisherProvider).publishSignedOut();

      expect(alPublicar, [isNotNull, isNotNull]);
      expect(await dueno('today'), isNull, reason: 'se libera al acabar');
    });

    // QA 006 bloque 5, hallazgo 1: sin el arrendamiento, la reconciliación de un
    // motor se colaría entre el borrado del perfil y la cancelación de otro.
    test(
      'alarmServiceProvider reconcilia y cancela con "alarms" tomado',
      () async {
        initTimeZones();
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final alLlamar = <String?>[];
        final programador = _ProgramadorEspia(
          () async => alLlamar.add(await dueno('alarms')),
        );
        final c = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            sharedPreferencesProvider.overrideWithValue(prefs),
            profileCacheProvider.overrideWithValue(
              MemoryProfileCache(usuarioEjemplo()),
            ),
            alarmSchedulerProvider.overrideWithValue(programador),
            clockProvider.overrideWithValue(() => DateTime.utc(2027, 1, 10, 8)),
          ],
        );
        addTearDown(c.dispose);
        await LocalSession(db).ensureOwner('u1');
        await _tareaConAlarma(db);

        await c.read(alarmServiceProvider).reconcile();
        await c.read(alarmServiceProvider).cancelAll();

        expect(programador.calls, [startsWith('schedule'), 'cancelAll']);
        expect(alLlamar, [isNotNull, isNotNull]);
        expect(await dueno('alarms'), isNull, reason: 'se libera al acabar');
      },
    );

    // Guardia del cableado (QA del bloque 3 de la 007): las alarmas suenan a
    // la hora de reloj de la zona del perfil, no de una fija.
    // cableado: alarmServiceProvider
    test('alarmServiceProvider programa con la zona del perfil y el reloj de '
        'la app', () async {
      initTimeZones();
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final programador = FakeScheduler();
      final c = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          sharedPreferencesProvider.overrideWithValue(prefs),
          profileCacheProvider.overrideWithValue(
            MemoryProfileCache(usuarioEjemplo()),
          ),
          sessionProvider.overrideWith(
            () => _SesionEnZona('Pacific/Pago_Pago'),
          ),
          alarmSchedulerProvider.overrideWithValue(programador),
          clockProvider.overrideWithValue(() => DateTime.utc(2027, 1, 10, 8)),
        ],
      );
      addTearDown(c.dispose);
      await LocalSession(db).ensureOwner('u1');
      await _tareaConAlarma(db);

      await c.read(alarmServiceProvider).reconcile();

      // 09:50 del 11-1 en Pago Pago (UTC-11) = 20:50 UTC.
      expect(
        programador.scheduled.values.single.fireAt,
        DateTime.utc(2027, 1, 11, 20, 50),
      );
    });
  });

  group('el registro de avisos usa su arrendamiento', () {
    test('en la app y en el segundo plano, con "push" tomado', () async {
      initTimeZones();
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      Future<String?> dueno() async => (await (db.select(
        db.crossIsolateLeases,
      )..where((l) => l.name.equals('push'))).getSingleOrNull())?.holder;
      await SharedPreferencesProfileCache(prefs).write(usuarioEjemplo());
      await LocalSession(db).ensureOwner('u1');
      final alEnviar = <String?>[];
      final red = FakeAdapter((o) async {
        if (o.path.endsWith('/me/push-token')) alEnviar.add(await dueno());
        return ResponseBody.fromString('', 204);
      });
      final c = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          sharedPreferencesProvider.overrideWithValue(prefs),
          tokenStoreProvider.overrideWithValue(
            TokenStore(MemoryRefreshStorage('R1'))..accessToken = 'A1',
          ),
          pendingRevocationStorageProvider.overrideWithValue(
            MemoryRefreshStorage(),
          ),
          httpAdapterProvider.overrideWithValue(red),
          sessionProvider.overrideWith(_SesionActiva.new),
        ],
      );
      addTearDown(c.dispose);

      await c.read(pushRegistrationProvider).register(() async => 'app');
      await runBackgroundTask(
        kPushTokenTask,
        input: {'token': 'fondo'},
        open: () => BackgroundServices.open(
          openDb: () => db,
          refreshStorage: MemoryRefreshStorage('R1'),
          getPrefs: () async => prefs,
          httpAdapter: red,
          scheduler: FakeScheduler(),
          surface: FakeTodaySurface(),
        ),
        closeDb: false,
      );

      expect(alEnviar, [isNotNull, isNotNull]);
      expect(await dueno(), isNull, reason: 'se libera al acabar');
    });
  });

  // `BackgroundServices` compone sin Riverpod: nada impediría pasarle
  // `CrossIsolateLease.none` o un arrendamiento sobre otra base. Se comprueba en
  // la base que abre que cada pieza toma el suyo.
  test('el segundo plano renueva, sincroniza y publica con los arrendamientos '
      'de su base', () async {
    initTimeZones();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    Future<String?> dueno(String name) async => (await (db.select(
      db.crossIsolateLeases,
    )..where((l) => l.name.equals(name))).getSingleOrNull())?.holder;
    await SharedPreferencesProfileCache(prefs).write(usuarioEjemplo());
    await LocalSession(db).ensureOwner('u1');

    await _tareaConAlarma(db);

    String? alRenovar;
    String? alBajar;
    final alPublicar = <String?>[];
    final alProgramar = <String?>[];
    final red = FakeAdapter((o) async {
      if (o.path.endsWith('/auth/refresh')) {
        alRenovar = await dueno('refresh');
        return json(200, {'tokens': tokensJson('A1', 'R2')});
      }
      if (o.headers['Authorization'] != 'Bearer A1') {
        return json(401, errorJson('unauthorized'));
      }
      alBajar = await dueno('sync');
      return json(200, {
        'cursor': 0,
        'hasMore': false,
        'taskGroups': <Object?>[],
        'tasks': <Object?>[],
        'taskExceptions': <Object?>[],
        'taskCompletions': <Object?>[],
      });
    });
    final superficie = FakeTodaySurface()
      ..alPublicar = (_) async => alPublicar.add(await dueno('today'));

    final ok = await runBackgroundTask(
      kSyncTask,
      open: () => BackgroundServices.open(
        openDb: () => db,
        refreshStorage: MemoryRefreshStorage('R1'),
        getPrefs: () async => prefs,
        httpAdapter: red,
        scheduler: _ProgramadorEspia(
          () async => alProgramar.add(await dueno('alarms')),
        ),
        surface: superficie,
        now: () => DateTime.utc(2027, 1, 10, 8),
      ),
      closeDb: false,
    );

    expect(ok, isTrue);
    expect(alRenovar, isNotNull);
    expect(alBajar, isNotNull);
    expect(alPublicar, [isNotNull]);
    expect(alProgramar, [isNotNull]);
    for (final nombre in ['refresh', 'sync', 'today', 'alarms']) {
      expect(await dueno(nombre), isNull, reason: '$nombre se libera');
    }
  });

  // Sin esto, lo completado desde el widget no subiría hasta abrir la app.
  test('el segundo plano encola la subida con `workmanager` en Android y con '
      'nada en el resto', () async {
    SharedPreferences.setMockInitialValues({});
    Future<SyncQueue> cola(TargetPlatform plataforma) async {
      debugDefaultTargetPlatformOverride = plataforma;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final s = await BackgroundServices.open(
        openDb: () => AppDatabase(NativeDatabase.memory()),
        refreshStorage: MemoryRefreshStorage(),
        scheduler: FakeScheduler(),
        surface: FakeTodaySurface(),
      );
      await s.close();
      debugDefaultTargetPlatformOverride = null;
      return s.syncQueue;
    }

    expect(await cola(TargetPlatform.android), isA<WorkmanagerSyncQueue>());
    expect(await cola(TargetPlatform.windows), isA<NoopSyncQueue>());
  });

  // Si alguien quita `ref.watch(dbChangeSignalProvider)` de `TaskilloApp`, lo
  // escrito desde el widget no refrescaría la app abierta.
  testWidgets('la app registra el puerto de cambios de la base', (
    tester,
  ) async {
    IsolateNameServer.removePortNameMapping(kDbChangedPortName);

    await montarApp(tester);

    expect(IsolateNameServer.lookupPortByName(kDbChangedPortName), isNotNull);
  });

  // QA del bloque 3 de la 007, hallazgo 2: si alguien quita
  // `ref.watch(gamificationRefreshWatcherProvider)` de `TaskilloApp`, el tope y
  // la meta cambiados en otro dispositivo no llegarían hasta la siguiente
  // sesión. cableado: gamificationRefreshWatcherProvider
  group(
    'al volver a primer plano se refrescan los ajustes de gamificación',
    () {
      Future<void> volverAPrimerPlano(WidgetTester tester) async {
        for (final estado in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(estado);
        }
        await tester.pumpAndSettle();
      }

      ResponseBody ajustes() =>
          json(200, {'dailyCupCap': 12, 'streakGoals': <Object?>[]});

      testWidgets('con sesión: pide GET /me/gamification y aplica el tope', (
        tester,
      ) async {
        final app = await montarApp(
          tester,
          usuario: usuarioEjemplo(),
          ajustesPorDefecto: false,
          handler: (o) async =>
              o.method == 'GET' && o.path == '/me/gamification'
              ? ajustes()
              : ResponseBody.fromString('', 204),
        );
        expect(app.adapter.to('/me/gamification'), isEmpty);

        // La app mantiene vivo el observador (si deja de vigilarlo, falla).
        // ignore: deprecated_member_use
        final vivo = app.container.exists(gamificationRefreshWatcherProvider);
        expect(vivo, isTrue);
        await volverAPrimerPlano(tester);

        expect(
          app.adapter.requests.where(
            (r) => r.method == 'GET' && r.path == '/me/gamification',
          ),
          hasLength(1),
        );
        expect(app.container.read(dailyCupCapProvider), 12);
      });

      testWidgets('sin sesión: no pide nada', (tester) async {
        final app = await montarApp(
          tester,
          ajustesPorDefecto: false,
          handler: (o) async => ajustes(),
        );

        await volverAPrimerPlano(tester);

        expect(app.adapter.to('/me/gamification'), isEmpty);
      });
    },
  );

  // Spec 009, T016 (research R9): las fotos del timeline viven en la caché de
  // imágenes del motor; si la app deja de vigilar la sesión, la cuenta
  // siguiente podría ver en memoria las de la anterior.
  // cableado: imageCacheSessionGuardProvider
  for (final (nombre, salir)
      in <(String, Future<void> Function(SessionController))>[
        ('cerrar la sesión', (s) => s.cerrarSesion()),
        ('sesión caducada', (s) => s.sesionCaducada()),
      ]) {
    testWidgets('al salir ($nombre) se vacía la caché de imágenes', (
      tester,
    ) async {
      final app = await montarApp(
        tester,
        usuario: usuarioEjemplo(),
        handler: (o) async => ResponseBody.fromString('', 204),
      );
      // ignore: deprecated_member_use
      expect(app.container.exists(imageCacheSessionGuardProvider), isTrue);
      final cache = PaintingBinding.instance.imageCache;
      cache.putIfAbsent(
        'foto-de-la-cuenta',
        () => OneFrameImageStreamCompleter(Completer<ImageInfo>().future),
      );
      expect(cache.containsKey('foto-de-la-cuenta'), isTrue);

      // El cierre toca la base: necesita que el reloj simulado avance.
      final cierre = salir(app.container.read(sessionProvider.notifier));
      await tester.pumpAndSettle();
      await cierre;

      expect(app.container.read(sessionProvider), isA<SessionAnonymous>());
      expect(cache.containsKey('foto-de-la-cuenta'), isFalse);
    });
  }

  // Spec 008, T018 (research R6): si alguien quita los vigilantes sociales de
  // `TaskilloApp`, lo social no se refrescaría al volver a primer plano o la
  // copia seguiría en disco tras apagar lo social desde otra pantalla.
  // cableado: socialRefreshWatcherProvider socialCacheGuardProvider
  group('lo social en la app montada', () {
    final conSocial = User.fromJson({
      ...usuarioEjemplo().toJson(),
      'socialEnabled': true,
    });

    ResponseBody amigos() => json(200, {
      'friends': <Object?>[],
      'incoming': <Object?>[],
      'outgoing': <Object?>[],
    });

    Future<void> volverAPrimerPlano(WidgetTester tester) async {
      for (final estado in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(estado);
      }
      await tester.pumpAndSettle();
    }

    for (final (social, pedidas) in [(true, 2), (false, 1)]) {
      testWidgets('al volver a primer plano vuelve a pedir la lista solo con '
          'lo social encendido ($social)', (tester) async {
        final app = await montarApp(
          tester,
          usuario: social ? conSocial : usuarioEjemplo(),
          handler: (o) async => o.path == '/friends'
              ? amigos()
              : ResponseBody.fromString('', 204),
        );
        app.container.listen(friendsListProvider, (_, _) {});
        // La app mantiene vivos los vigilantes (si deja de vigilarlos, falla).
        // ignore: deprecated_member_use
        expect(app.container.exists(socialRefreshWatcherProvider), isTrue);
        // ignore: deprecated_member_use
        expect(app.container.exists(socialCacheGuardProvider), isTrue);
        await tester.pumpAndSettle();
        expect(app.adapter.to('/friends'), hasLength(1));

        await volverAPrimerPlano(tester);

        expect(app.adapter.to('/friends'), hasLength(pedidas));
      });
    }

    // Spec 008, T019: lo social encendido o apagado en otro dispositivo se ve
    // al volver a primer plano. cableado: profileRefreshWatcherProvider
    testWidgets('al volver a primer plano se relee el perfil (GET /me)', (
      tester,
    ) async {
      final app = await montarApp(
        tester,
        usuario: usuarioEjemplo(),
        handler: (o) async => o.method == 'GET' && o.path == '/me'
            ? json(200, {'user': conSocial.toJson()})
            : ResponseBody.fromString('', 204),
      );
      // ignore: deprecated_member_use
      expect(app.container.exists(profileRefreshWatcherProvider), isTrue);
      expect(app.adapter.requests.where((r) => r.path == '/me'), isEmpty);

      await volverAPrimerPlano(tester);

      expect(
        app.adapter.requests.where((r) => r.method == 'GET' && r.path == '/me'),
        hasLength(1),
      );
      final s = app.container.read(sessionProvider) as SessionActive;
      expect(s.user.socialEnabled, isTrue);
      // Con lo social encendido, la insignia de Social pide las solicitudes
      // (spec 008, T022): se deja terminar la petición.
      await tester.pumpAndSettle();
      expect(
        app.adapter.requests.where((r) => r.path == '/friends'),
        isNotEmpty,
      );
    });

    testWidgets('sin sesión, volver a primer plano no pide el perfil', (
      tester,
    ) async {
      final app = await montarApp(
        tester,
        handler: (o) async => ResponseBody.fromString('', 204),
      );

      await volverAPrimerPlano(tester);

      expect(app.adapter.requests.where((r) => r.path == '/me'), isEmpty);
    });

    testWidgets('apagar lo social (el perfil vuelve sin él) borra la copia', (
      tester,
    ) async {
      final app = await montarApp(
        tester,
        usuario: conSocial,
        handler: (o) async => o.method == 'PATCH' && o.path == '/me'
            ? json(200, {
                'user': {...usuarioEjemplo().toJson(), 'displayName': 'Ana B'},
              })
            : ResponseBody.fromString('', 204),
      );
      final prefs = app.container.read(sharedPreferencesProvider);
      await prefs.setString(
        kSocialCacheKey,
        '{"version": 1, "ownerUserId": "u1"}',
      );

      // Sin await: la petición avanza con el reloj simulado del test.
      final cambio = app.container
          .read(sessionProvider.notifier)
          .cambiarNombre('Ana B');
      await tester.pumpAndSettle();
      await cambio;

      expect(prefs.containsKey(kSocialCacheKey), isFalse);
    });
  });
}

class _SesionActiva extends SessionController {
  @override
  SessionState build() => SessionActive(usuarioEjemplo());
}

/// Una tarea con alarma el 2027-01-11 a las 09:50 de Madrid.
Future<void> _tareaConAlarma(AppDatabase db) => db
    .into(db.tasks)
    .insert(
      TasksCompanion.insert(
        id: 't1',
        title: 'Dentista',
        scheduledDate: const Value('2027-01-11'),
        startTime: const Value(600),
        alarmOffsetMinutes: const Value(10),
      ),
    );

/// Programador que, al programar o cancelar todo, llama a [_alLlamar].
class _ProgramadorEspia extends FakeScheduler {
  _ProgramadorEspia(this._alLlamar);

  final Future<void> Function() _alLlamar;

  @override
  Future<void> schedule(ScheduledAlarm a) async {
    await _alLlamar();
    await super.schedule(a);
  }

  @override
  Future<void> cancelAll() async {
    await _alLlamar();
    await super.cancelAll();
  }
}

class _SesionEnZona extends SessionController {
  _SesionEnZona(this.zona);

  final String zona;

  @override
  SessionState build() => SessionActive(
    User.fromJson({...usuarioEjemplo().toJson(), 'timezone': zona}),
  );
}
