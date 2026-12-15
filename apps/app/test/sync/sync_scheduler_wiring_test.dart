import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/core/fallo_de_red.dart';
import 'package:taskillo/core/token_store.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/features/auth/auth_providers.dart';
import 'package:taskillo/sync/sync_scheduler.dart';

import '../support/fake_adapter.dart';
import '../support/fakes.dart';

/// Guardia del cableado real: `syncSchedulerProvider` -> `onRedRecuperada` ->
/// `AuthRepository.revocarPendiente()`. El test del planificador solo comprueba
/// que llama al callback que recibe; este comprueba que el proveedor de la app
/// lo conecta a la revocación pendiente.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('al volver la red, el proveedor real cierra la sesión pendiente', () async {
    final pendiente = MemoryRefreshStorage('R1');
    final adapter = FakeAdapter((o) async => o.path.endsWith('/auth/refresh')
        ? json(200, {'tokens': tokensJson('A2', 'R2')})
        : ResponseBody.fromString('', 204));
    final red = StreamController<List<ConnectivityResult>>.broadcast(sync: true);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(() async {
      await red.close();
      await db.close();
    });

    final container = ProviderContainer(overrides: [
      tokenStoreProvider.overrideWithValue(TokenStore(MemoryRefreshStorage())),
      pendingRevocationStorageProvider.overrideWithValue(pendiente),
      profileCacheProvider.overrideWithValue(MemoryProfileCache()),
      pushStoreProvider.overrideWithValue(MemoryPushStore()),
      deviceInfoProvider.overrideWithValue(FakeDeviceInfo()),
      httpAdapterProvider.overrideWithValue(adapter),
      appDatabaseProvider.overrideWithValue(db),
      hayRedProvider.overrideWithValue(() async => true),
      connectivityChangesProvider.overrideWithValue(() => red.stream),
    ]);
    addTearDown(container.dispose);

    container.read(syncSchedulerProvider).start();
    await pumpEventQueue();
    expect(adapter.to('/auth/logout'), isEmpty);

    red.add([ConnectivityResult.none]);
    await pumpEventQueue();
    expect(adapter.to('/auth/logout'), isEmpty);
    expect(pendiente.value, 'R1');

    red.add([ConnectivityResult.wifi]);
    await pumpEventQueue(times: 200);

    expect(adapter.to('/auth/logout'), hasLength(1));
    expect(pendiente.value, isNull);
  });
}
