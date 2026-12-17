import 'dart:async';
import 'dart:ui' show AppLifecycleState;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/data/local/local_session.dart';
import 'package:taskillo/features/auth/device_info.dart';
import 'package:taskillo/features/auth/profile_cache.dart';
import 'package:taskillo/push/push_store.dart';
import 'package:taskillo/sync/sync_scheduler.dart';

class FakeDeviceInfo implements DeviceInfoProvider {
  @override
  Future<DeviceDescriptor> describe() async => const DeviceDescriptor(
        platform: DevicePlatform.windows,
        name: 'PC de Ana',
        timezone: 'Europe/Madrid',
      );
}

class MemoryProfileCache implements ProfileCache {
  MemoryProfileCache([this.user]);
  User? user;

  @override
  Future<User?> read() async => user;
  @override
  Future<User?> readFresh() async => user;
  @override
  Future<void> write(User u) async => user = u;
  @override
  Future<void> clear() async => user = null;
}

class MemoryPushStore implements PushStore {
  String device = '';
  PushPair? par;

  @override
  Future<void> setDeviceId(String id) async => device = id;
  @override
  Future<String> deviceId() async => device;
  @override
  Future<PushPair?> registered() async => par;
  @override
  Future<void> markRegistered(PushPair p) async => par = p;
  @override
  Future<void> clear() async {
    device = '';
    par = null;
  }
}

User usuarioEjemplo() => User.fromJson({
      'id': 'u1',
      'email': 'ana@ejemplo.com',
      'username': 'ana',
      'displayName': 'Ana',
      'timezone': 'Europe/Madrid',
      'socialEnabled': false,
      'shareSchedule': false,
      'photosEnabled': false,
    });

/// Programador de sincronización con flujos propios: cuenta los ciclos que
/// pide y deja ver si está en marcha (suscrito a la red) sin plugins ni
/// temporizadores reales.
class SchedulerDePrueba {
  SchedulerDePrueba() {
    scheduler = SyncScheduler(
      requestSync: () => ciclos++,
      connectivity: () => red.stream,
      lifecycle: () => ciclo.stream,
    );
  }

  final red = StreamController<List<ConnectivityResult>>.broadcast();
  final ciclo = StreamController<AppLifecycleState>.broadcast();
  int ciclos = 0;
  late final SyncScheduler scheduler;

  /// true entre start y stop.
  bool get enMarcha => red.hasListener;
}

/// Base local que no se puede preparar (cerrada o corrupta): `ensureOwner`
/// lanza siempre.
class LocalSessionQueFalla extends LocalSession {
  LocalSessionQueFalla(super.db);

  int intentos = 0;

  @override
  Future<void> ensureOwner(String userId) async {
    intentos++;
    throw StateError('base local no disponible');
  }
}
