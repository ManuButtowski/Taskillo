// Composición de los servicios en un aislado de segundo plano de Android
// (spec 006, research R8). Sin Riverpod: el motor de `workmanager` no tiene
// `ProviderContainer`. Todas las piezas comparten un solo arrendamiento sobre
// la base que abren (research R4); no se puede pasar otro desde fuera.
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../alarms/alarm_scheduler.dart';
import '../alarms/alarm_service.dart';
import '../alarms/time_zones.dart';
import '../core/api_client.dart';
import '../core/config.dart';
import '../core/cross_isolate_lease.dart';
import '../core/token_store.dart';
import '../data/generated/exports.dart' show User;
import '../data/local/database.dart';
import '../features/auth/profile_cache.dart';
import '../features/auth/session_lost_notice.dart';
import '../features/auth/stored_session.dart';
import '../features/social/social_cache.dart' show kSocialCacheKey;
import '../features/stats/gamification_repository.dart' show kGamificationKey;
import '../features/tasks/tasks_repository.dart';
import '../features/timeline/image_caches.dart';
import '../features/today_widget/today_publisher.dart';
import '../features/today_widget/today_surface.dart';
import '../push/push_registration.dart';
import '../push/push_store.dart';
import '../sync/outbox.dart';
import '../sync/sync_engine.dart';
import 'sync_queue.dart';

class BackgroundServices {
  BackgroundServices._({
    required this.db,
    required this.user,
    required this.profile,
    required this.syncQueue,
    required RefreshTokenStorage refreshStorage,
    required AlarmScheduler scheduler,
    required TodaySurface surface,
    required SharedPreferences prefs,
    required HttpClientAdapter? httpAdapter,
    required String baseUrl,
    required DateTime Function() now,
  }) : lease = SqliteCrossIsolateLease(db),
       tokens = TokenStore(refreshStorage),
       pushStore = SharedPreferencesPushStore(prefs),
       _prefs = prefs,
       outbox = Outbox(db) {
    final zona = user?.timezone ?? kZonaPorDefecto;
    dio = crearApiClient(
      baseUrl: baseUrl,
      tokens: tokens,
      adapter: httpAdapter,
      onSesionCaducada: () => _sessionLost = true,
      lease: lease,
    );
    sync = SyncEngine(db: db, outbox: outbox, dio: dio, lease: lease);
    tasks = TasksRepository(
      db,
      outbox,
      // Quien escribe en segundo plano encola él mismo la sincronización.
      onLocalChange: () {},
      today: () => localDateIn(zona, now()),
      timeZone: () => zona,
      now: now,
    );
    alarms = AlarmService(
      db: db,
      scheduler: scheduler,
      prefs: () => prefs,
      now: now,
      zone: () => zona,
      // La misma sesión que al abrir: la app pudo cerrarla o caducarla después.
      sessionActive: () async {
        final abierta = user;
        if (abierta == null) return false;
        return (await storedSessionUser(db, profile))?.id == abierta.id;
      },
      lease: lease,
      askPermissions: false,
    );
    today = TodayPublisher(
      db: db,
      surface: surface,
      lease: lease,
      readProfile: profile.readFresh,
      now: now,
    );
    push = PushRegistration(
      dio: dio,
      store: pushStore,
      lease: lease,
      sessionActive: () async {
        final abierta = user;
        if (abierta == null) return false;
        return (await storedSessionUser(db, profile))?.id == abierta.id;
      },
    );
  }

  /// Abre la base y lee la sesión guardada. Los parámetros solo sustituyen, en
  /// los tests, lo que en producción son la base real, el almacén seguro, las
  /// preferencias, la red, las notificaciones, el widget y `workmanager`.
  static Future<BackgroundServices> open({
    AppDatabase Function()? openDb,
    RefreshTokenStorage? refreshStorage,
    Future<SharedPreferences> Function()? getPrefs,
    HttpClientAdapter? httpAdapter,
    AlarmScheduler? scheduler,
    TodaySurface? surface,
    SyncQueue? syncQueue,
    DateTime Function()? now,
    String baseUrl = apiBaseUrl,
  }) async {
    // Falla antes de enviar ninguna credencial, como en la app.
    validarApiBaseUrl(baseUrl, release: kReleaseMode);
    final db = (openDb ?? AppDatabase.enSegundoPlano)();
    try {
      final prefs = await (getPrefs ?? SharedPreferences.getInstance)();
      final profile = SharedPreferencesProfileCache(prefs);
      return BackgroundServices._(
        db: db,
        // Releído: otro motor de Flutter pudo escribirlo o borrarlo después de
        // crearse la caché. Sin sesión o con la base de otro usuario no se toca
        // nada (no deben sonar ni verse tareas ajenas).
        user: await storedSessionUser(db, profile),
        profile: profile,
        refreshStorage: refreshStorage ?? SecureRefreshTokenStorage(),
        scheduler:
            scheduler ?? AndroidAlarmScheduler(FlutterLocalNotificationsPlugin()),
        surface: surface ?? _surfaceOfPlatform(),
        syncQueue: syncQueue ?? _syncQueueOfPlatform(),
        prefs: prefs,
        httpAdapter: httpAdapter,
        baseUrl: baseUrl,
        now: now ?? DateTime.now,
      );
    } catch (_) {
      await db.close();
      rethrow;
    }
  }

  static bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static TodaySurface _surfaceOfPlatform() =>
      _android ? const HomeWidgetTodaySurface() : TodaySurface.noop;

  static SyncQueue _syncQueueOfPlatform() =>
      _android ? const WorkmanagerSyncQueue() : const NoopSyncQueue();

  final AppDatabase db;

  /// Usuario de la sesión guardada; `null` = sin sesión o base de otro.
  final User? user;
  final ProfileCache profile;

  /// Encola la sincronización de lo que se escriba en segundo plano.
  final SyncQueue syncQueue;
  final CrossIsolateLease lease;
  final TokenStore tokens;
  final Outbox outbox;
  final PushStore pushStore;
  final SharedPreferences _prefs;
  late final PushRegistration push;
  late final Dio dio;
  late final SyncEngine sync;
  late final TasksRepository tasks;
  late final AlarmService alarms;
  late final TodayPublisher today;

  bool _sessionLost = false;

  /// La renovación de la sesión falló de forma definitiva (refresh inválido o
  /// reutilizado); el cliente ya ha borrado los tokens.
  bool get sessionLost => _sessionLost;

  /// Sesión perdida en segundo plano (research R8): sin sesión no suena nada ni
  /// se ve nada fuera de la app. Se borra el perfil, como en la app, para que la
  /// renovación diaria no vuelva a programar alarmas. La base se conserva: si
  /// vuelve el mismo usuario, la cola sube; si entra otro, la app la vacía.
  ///
  /// El perfil se borra **antes** de cancelar y de publicar: la app, si está
  /// viva, lo relee bajo los mismos arrendamientos y deja de programar alarmas
  /// y de publicar tareas (QA 006, bloque 5, hallazgo 1).
  Future<void> endLostSession() async {
    try {
      // El cliente ya borró el token de la sesión perdida (`clearIfRefresh`). Si
      // hay uno ahora, es de una sesión nueva iniciada en el hueco: ni su token,
      // ni su perfil, ni sus alarmas son de la sesión que se perdió.
      if (await tokens.refreshToken() != null) return;
      // La marca, antes de borrar nada: si el proceso muere a medias, el aviso
      // de sesión caducada se da igualmente al abrir la app.
      await markSessionLost(_prefs);
      await profile.clear();
      // Las copias de gamificación (spec 007) y social (spec 008) van con el
      // perfil.
      await _prefs.remove(kGamificationKey);
      await _prefs.remove(kSocialCacheKey);
      await pushStore.clear();
    } on Object catch (e) {
      debugPrint('segundo plano: no se pudo borrar la sesión (${e.runtimeType})');
    }
    // Fotos del timeline (spec 009): si este motor pinta (la app), su caché de
    // imágenes; en un aislado de segundo plano no hay nada que vaciar.
    clearImageCaches();
    try {
      await alarms.cancelAll();
    } on Object catch (e) {
      debugPrint('segundo plano: no se pudieron cancelar las alarmas (${e.runtimeType})');
    }
    await today.publishSignedOut();
  }

  /// Libera los recursos; [closeDb] falso solo en los tests (base en memoria).
  Future<void> close({bool closeDb = true}) async {
    alarms.dispose();
    dio.close(force: true);
    if (closeDb) await db.close();
  }
}
