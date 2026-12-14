import 'dart:ui' show IsolateNameServer;

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/core/token_store.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/data/local/db_change_signal.dart';
import 'package:taskillo/data/local/local_session.dart';
import 'package:taskillo/features/auth/auth_providers.dart';
import 'package:taskillo/features/today_widget/today_providers.dart';
import 'package:taskillo/sync/sync_engine.dart';

import '../support/app_harness.dart';
import '../support/fake_adapter.dart';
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
  });

  // Si alguien quita `ref.watch(dbChangeSignalProvider)` de `TaskilloApp`, lo
  // escrito desde el widget no refrescaría la app abierta.
  testWidgets('la app registra el puerto de cambios de la base', (tester) async {
    IsolateNameServer.removePortNameMapping(kDbChangedPortName);

    await montarApp(tester);

    expect(IsolateNameServer.lookupPortByName(kDbChangedPortName), isNotNull);
  });
}
