import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taskillo/alarms/alarm_providers.dart';
import 'package:taskillo/background/background_tasks.dart';
import 'package:taskillo/app.dart';
import 'package:taskillo/core/fallo_de_red.dart';
import 'package:taskillo/core/token_store.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/data/local/local_session.dart';
import 'package:taskillo/features/auth/auth_providers.dart';
import 'package:taskillo/features/auth/profile_cache.dart';
import 'package:taskillo/features/today_widget/today_providers.dart';
import 'package:taskillo/features/today_widget/today_surface.dart';
import 'package:taskillo/features/today_widget/widget_launch.dart';
import 'package:taskillo/push/push_channel.dart';
import 'package:taskillo/push/push_providers.dart';
import 'package:taskillo/sync/sync_scheduler.dart';

import 'fake_adapter.dart';
import 'fake_alarm_scheduler.dart';
import 'fakes.dart';

/// App montada con todo simulado (red, almacén seguro, perfil).
class AppDePrueba {
  AppDePrueba(
    this.adapter,
    this.storage,
    this.cache,
    this.container,
    this.programador,
    this.db,
  );

  final FakeAdapter adapter;
  final MemoryRefreshStorage storage;
  final MemoryProfileCache cache;
  final ProviderContainer container;
  final SchedulerDePrueba programador;

  /// Base local en memoria de la app.
  final AppDatabase db;
}

/// Responde por ruta (`'POST /auth/login'`) con el manejador indicado.
/// Cualquier ruta no declarada falla el test.
Handler rutas(Map<String, Handler> mapa) => (o) async {
      final clave = '${o.method} ${o.path}';
      final h = mapa[clave];
      if (h == null) throw StateError('Petición no prevista: $clave');
      return h(o);
    };

Future<AppDePrueba> montarApp(
  WidgetTester tester, {
  Handler? handler,
  User? usuario,
  String? refresh,
  bool hayRed = false,
  LocalSession Function(AppDatabase db)? localSession,
  List<Override> overrides = const [],
  // Sin widget ni notificación salvo que el test los pida.
  TodaySurface superficie = TodaySurface.noop,
  // Sin enlaces del widget salvo que el test los pida.
  WidgetLaunchSource enlaces = WidgetLaunchSource.noop,
  // Sin canal de avisos salvo que el test lo pida.
  PushChannel avisos = PushChannel.noop,
  // El perfil en las preferencias reales (con su caché en memoria, como en
  // producción) en vez de en `MemoryProfileCache`: para los tests en los que
  // otro motor de Flutter lo borra del almacén compartido.
  bool perfilEnPreferencias = false,
  // `GET /me/gamification` lo responde el adaptador salvo que el test lo ejerza.
  bool ajustesPorDefecto = true,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final perfil = SharedPreferencesProfileCache(prefs);
  if (perfilEnPreferencias && usuario != null) await perfil.write(usuario);
  // Pantalla de escritorio: así no hace falta desplazar para tocar botones.
  tester.view.physicalSize = const Size(1000, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final storage = MemoryRefreshStorage(refresh ?? (usuario != null ? 'R0' : null));
  final cache = MemoryProfileCache(usuario);
  final adapter = FakeAdapter(
    handler ?? (o) async => throw StateError('Sin red simulada: ${o.path}'),
    ajustesPorDefecto: ajustesPorDefecto,
  );
  final programador = SchedulerDePrueba();
  // Sin esto el sondeo de 25 s queda pendiente al acabar el test.
  addTearDown(programador.scheduler.stop);
  // Las consultas vigiladas se cierran al momento: con el temporizador de
  // drift (Timer.run) pendiente al salir de una pantalla, `db.close` del
  // tearDown esperaría para siempre fuera del reloj simulado del test.
  final db = AppDatabase(
    DatabaseConnection(
      NativeDatabase.memory(),
      closeStreamsSynchronously: true,
    ),
  );
  addTearDown(db.close);
  final container = ProviderContainer(overrides: [
    sharedPreferencesProvider.overrideWithValue(prefs),
    tokenStoreProvider.overrideWithValue(TokenStore(storage)),
    pendingRevocationStorageProvider.overrideWithValue(MemoryRefreshStorage()),
    profileCacheProvider.overrideWithValue(
      perfilEnPreferencias ? perfil : cache,
    ),
    deviceInfoProvider.overrideWithValue(FakeDeviceInfo()),
    httpAdapterProvider.overrideWithValue(adapter),
    // Sin plugins nativos: base en memoria y conectividad simulada (por
    // defecto sin red, que es lo que simulan los tests de conexión caída).
    appDatabaseProvider.overrideWithValue(db),
    if (localSession != null)
      localSessionProvider.overrideWithValue(localSession(db)),
    syncSchedulerProvider.overrideWithValue(programador.scheduler),
    // Sin notificaciones del sistema: el programador de alarmas es falso.
    alarmSchedulerProvider.overrideWithValue(FakeScheduler()),
    alarmRenewalProvider.overrideWithValue(const NoopAlarmRenewal()),
    todaySurfaceProvider.overrideWithValue(superficie),
    widgetLaunchSourceProvider.overrideWithValue(enlaces),
    pushChannelProvider.overrideWithValue(avisos),
    ...overrides,
    hayRedProvider.overrideWithValue(() async => hayRed),
    connectivityChangesProvider
        .overrideWithValue(() => const Stream<List<ConnectivityResult>>.empty()),
  ]);
  addTearDown(container.dispose);

  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: const TaskilloApp(),
  ));
  await container.read(sessionProvider.notifier).iniciar();
  await tester.pumpAndSettle();
  return AppDePrueba(adapter, storage, cache, container, programador, db);
}

Future<void> escribir(WidgetTester tester, String clave, String texto) async {
  await tester.enterText(find.byKey(Key(clave)), texto);
}

Future<void> tocar(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// Toca una pestaña de la navegación ("Calendario", "Cuadrante", "Grupos",
/// "Social" o "Perfil"), en el raíl o en la barra inferior según el ancho. Con
/// [asentar] falso solo avanza un fotograma tras tocarla.
Future<void> irAPestana(
  WidgetTester tester,
  String destino, {
  bool asentar = true,
}) async {
  final rail = find.byKey(const Key('nav-rail'));
  final nav = rail.evaluate().isNotEmpty
      ? rail
      : find.byKey(const Key('nav-bar'));
  await tester.tap(find.descendant(of: nav, matching: find.text(destino)));
  if (asentar) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}
