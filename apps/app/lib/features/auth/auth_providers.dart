import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taskillo/core/api_client.dart';
import 'package:taskillo/core/config.dart';
import 'package:taskillo/core/cross_isolate_lease.dart';
import 'package:taskillo/core/fallo_de_red.dart';
import 'package:taskillo/core/token_store.dart';
import 'package:taskillo/alarms/alarm_providers.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/data/local/local_session.dart';
import 'package:taskillo/features/social/social_providers.dart';
import 'package:taskillo/features/stats/gamification_repository.dart';
import 'package:taskillo/features/tasks/pending_deletions.dart';
import 'package:taskillo/features/today_widget/today_providers.dart';
import 'package:taskillo/push/push_store.dart';
import 'package:taskillo/sync/outbox.dart';
import 'package:taskillo/sync/sync_engine.dart';
import 'package:taskillo/sync/sync_rejections.dart';
import 'package:taskillo/sync/sync_scheduler.dart';

import 'auth_repository.dart';
import 'session_lost_notice.dart';
import 'device_info.dart';
import 'profile_cache.dart';

/// Estado de la sesión de la app.
sealed class SessionState {
  const SessionState();
}

/// Arrancando: aún no se ha leído lo guardado.
class SessionLoading extends SessionState {
  const SessionLoading();
}

class SessionAnonymous extends SessionState {
  /// [caducada]: la sesión se cerró porque ya no valía (no por voluntad del
  /// usuario); el login lo explica.
  ///
  /// [baseLocalFallida]: la sesión no se pudo activar porque la base local no
  /// se pudo preparar ([LocalSession.ensureOwner] falló); el login lo explica.
  const SessionAnonymous({this.caducada = false, this.baseLocalFallida = false});
  final bool caducada;
  final bool baseLocalFallida;
}

/// Código de [AuthException] cuando la sesión se abrió en el servidor pero la
/// base local no se pudo preparar.
const kErrorBaseLocal = 'local_db';

class SessionActive extends SessionState {
  const SessionActive(this.user);
  final User user;
}

/// Id del usuario de [s], o `null` sin sesión activa. Para comprobar el
/// `owner` de lo que se publica en un estado de sesión (spec 009, T031).
String? sessionUserIdOf(SessionState s) => switch (s) {
  SessionActive(:final user) => user.id,
  _ => null,
};

/// Tiempo máximo que espera el ciclo de sincronización previo al cierre de
/// sesión (data-model.md, "Ciclo de vida de la base local").
const kCierreSyncLimite = Duration(seconds: 5);

/// Se sobrescribe en `main` con la instancia ya cargada.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('sharedPreferencesProvider sin valor'),
);

final tokenStoreProvider = Provider<TokenStore>(
  (ref) => TokenStore(SecureRefreshTokenStorage()),
);

/// Dónde espera su cierre una sesión que no llegó al servidor (T006 del pulido).
final pendingRevocationStorageProvider = Provider<RefreshTokenStorage>(
  (ref) => SecureRefreshTokenStorage(
    null,
    SecureRefreshTokenStorage.clavePendiente,
  ),
);

final profileCacheProvider = Provider<ProfileCache>(
  (ref) => SharedPreferencesProfileCache(ref.watch(sharedPreferencesProvider)),
);

final pushStoreProvider = Provider<PushStore>(
  (ref) => SharedPreferencesPushStore(ref.watch(sharedPreferencesProvider)),
);

final deviceInfoProvider = Provider<DeviceInfoProvider>(
  (ref) => const SystemDeviceInfoProvider(),
);

/// Adaptador HTTP opcional (los tests inyectan uno simulado).
final httpAdapterProvider = Provider<HttpClientAdapter?>((ref) => null);

/// `true` mientras el cliente renueva la sesión en segundo plano.
final renovandoSesionProvider =
    NotifierProvider<_Renovando, bool>(_Renovando.new);

class _Renovando extends Notifier<bool> {
  @override
  bool build() => false;
  void fijar(bool valor) => state = valor;
}

final dioProvider = Provider<Dio>((ref) {
  // Falla al construir el cliente, antes de enviar ninguna credencial.
  validarApiBaseUrl(apiBaseUrl, release: kReleaseMode);
  return crearApiClient(
    baseUrl: apiBaseUrl,
    tokens: ref.watch(tokenStoreProvider),
    adapter: ref.watch(httpAdapterProvider),
    onSesionCaducada: () =>
        ref.read(sessionProvider.notifier).sesionCaducada(),
    onRenovando: (v) => ref.read(renovandoSesionProvider.notifier).fijar(v),
    lease: ref.watch(crossIsolateLeaseProvider),
  );
});

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(
    dio: ref.watch(dioProvider),
    tokens: ref.watch(tokenStoreProvider),
    cache: ref.watch(profileCacheProvider),
    device: ref.watch(deviceInfoProvider),
    push: ref.watch(pushStoreProvider),
    hayRed: ref.watch(hayRedProvider),
    pendingRevocation: ref.watch(pendingRevocationStorageProvider),
    // Perezoso: el repositorio de cuenta no necesita las preferencias hasta
    // borrar lo local.
    clearGamification: () => ref.read(gamificationRepositoryProvider).clear(),
    clearSocial: () => ref.read(socialCacheProvider).clear(),
  ),
);

final sessionProvider =
    NotifierProvider<SessionController, SessionState>(SessionController.new);

class SessionController extends Notifier<SessionState> {
  @override
  SessionState build() => const SessionLoading();

  AuthRepository get _repo => ref.read(authRepositoryProvider);

  /// Lee la sesión guardada sin esperar al servidor. No lanza si la base local
  /// falla: la sesión queda anónima y el login lo explica.
  Future<void> iniciar() async {
    // Un cierre de sesión anterior sin red se completa ahora, sin esperar.
    unawaited(_repo.revocarPendiente());
    final user = await _repo.restore();
    // Una tarea de segundo plano pudo perder la sesión: se avisa una vez.
    final perdida = await _consumirAvisoPerdida();
    if (user == null) {
      state = SessionAnonymous(caducada: perdida);
      return;
    }
    try {
      await _activar(user, restaurada: true);
    } on AuthException catch (e) {
      if (e.code != kErrorBaseLocal) rethrow;
    }
  }

  Future<bool> _consumirAvisoPerdida() async {
    try {
      return await consumeSessionLost(ref.read(sharedPreferencesProvider));
    } catch (e) {
      debugPrint('sesión: no se pudo leer el aviso de sesión perdida (${e.runtimeType})');
      return false;
    }
  }

  /// Deja la sesión activa: antes de que nada lea la base local se fija su
  /// dueño (otro usuario: se borra todo) y después arranca el programador.
  ///
  /// Si no se puede fijar el dueño, la sesión **no** se activa (se leerían
  /// datos de otro dueño): se borran tokens y perfil locales, queda anónima
  /// con aviso y lanza [kErrorBaseLocal]. Tras un login o un registro también
  /// se cierra en el servidor la sesión recién abierta (hay red); al
  /// [restaurada] no se toca la red, para salir de la carga al momento.
  Future<void> _activar(User user, {bool restaurada = false}) async {
    // Red de seguridad: nada pendiente de otra sesión debe escribirse en la
    // base de esta (pasa por `descartar` al cerrar; aquí por si acaso).
    await ref.read(pendingDeletionsProvider.notifier).descartar();
    // Los rechazos de sincronización (con títulos) son de la cuenta anterior.
    ref.read(syncRejectionsProvider.notifier).clear();
    try {
      await ref.read(localSessionProvider).ensureOwner(user.id);
    } catch (e) {
      // Solo el tipo de error: nunca datos del usuario ni de la base.
      debugPrint('sesión: no se pudo preparar la base local (${e.runtimeType})');
      try {
        await (restaurada ? _repo.clearLocal() : _repo.logout());
      } catch (_) {
        // Si tampoco se pueden borrar los tokens, el siguiente arranque vuelve
        // a intentarlo y acaba igual en el login.
      }
      state = const SessionAnonymous(baseLocalFallida: true);
      throw const AuthException(
        kErrorBaseLocal,
        'No se ha podido preparar la base local.',
      );
    }
    state = SessionActive(user);
    // Tras entrar hay red: se cierra en el servidor lo que quedara de cierres
    // anteriores sin red (no solo en el arranque en frío).
    if (!restaurada) unawaited(_repo.revocarPendiente());
    // Tope y meta diaria de la cuenta que entra (spec 007, research R4). Al
    // restaurar se usa la copia, sin red; se refresca al volver a primer plano
    // y al abrir las estadísticas.
    if (!restaurada) {
      unawaited(
        ref.read(gamificationSettingsProvider.notifier).refresh(user.id),
      );
    }
    ref.read(syncSchedulerProvider).start();
    // Alarmas: tras fijar el dueño, nunca antes (research R9, punto 6).
    await ref.read(alarmServiceProvider).start();
    // Renovación diaria en Android; si el sistema la rechaza, el temporizador de
    // 6 h con la app abierta sigue cubriendo la ventana.
    try {
      await ref.read(alarmRenewalProvider).register();
    } catch (e) {
      debugPrint('alarmas: no se pudo registrar la renovación (${e.runtimeType})');
    }
  }

  /// Borra la base local y deja la sesión anónima. Los tokens y el perfil ya
  /// los ha limpiado el repositorio.
  Future<void> _terminar() async {
    // La base se vacía: un borrado diferido no se escribe (research R7).
    await ref.read(pendingDeletionsProvider.notifier).descartar();
    ref.read(syncRejectionsProvider.notifier).clear();
    // Para el temporizador y la escucha; `wipeAll` cancela las notificaciones.
    await ref.read(alarmServiceProvider).stop();
    try {
      await ref.read(alarmRenewalProvider).cancel();
    } catch (e) {
      debugPrint('alarmas: no se pudo cancelar la renovación (${e.runtimeType})');
    }
    // El widget y la notificación dejan de enseñar tareas antes de vaciar la
    // base: si el proceso muriera a medias, no quedarían a la vista.
    await ref.read(todayPublisherProvider).publishSignedOut();
    await ref.read(localSessionProvider).wipeAll();
    state = const SessionAnonymous();
  }

  /// Intenta un ciclo de sincronización (máximo [limite]) antes de cerrar la
  /// sesión y devuelve cuántos cambios siguen sin subir. Nunca lanza: un fallo
  /// de red solo deja la cola como estaba.
  Future<int> sincronizarAntesDeCerrar({
    Duration limite = kCierreSyncLimite,
  }) async {
    // Un borrado dentro de su ventana de "Deshacer" se escribe ya, para que
    // suba en este ciclo (research R7).
    await ref.read(pendingDeletionsProvider.notifier).confirmar();
    try {
      await ref.read(syncEngineProvider).sync().timeout(limite);
    } catch (_) {
      // Sin red, servidor caído o tiempo agotado: se cuenta lo que queda.
    }
    return ref.read(outboxProvider).count();
  }

  Future<void> pedirCodigo(String email) =>
      _repo.requestRegistrationCode(email);

  Future<void> completarRegistro({
    required String email,
    required String code,
    required String username,
    required String displayName,
    required String password,
  }) async {
    final user = await _repo.completeRegistration(
      email: email,
      code: code,
      username: username,
      displayName: displayName,
      password: password,
    );
    await _activar(user);
  }

  Future<void> iniciarSesion(String email, String password) async {
    final user = await _repo.login(email: email, password: password);
    await _activar(user);
  }

  /// Cierra la sesión en este dispositivo y borra la base local. Quien llama
  /// ya ha ofrecido [sincronizarAntesDeCerrar] y, si quedaba cola, ha pedido
  /// confirmación.
  Future<void> cerrarSesion() async {
    ref.read(syncSchedulerProvider).stop();
    await _repo.logout();
    await _terminar();
  }

  /// Cambia el nombre visible; la pantalla principal lo refleja al instante.
  Future<void> cambiarNombre(String displayName) async {
    final antes = state;
    final user = await _repo.updateDisplayName(displayName);
    if (_mismaSesion(antes, user)) state = SessionActive(user);
  }

  /// Cambia la zona horaria. Si falla, la sesión y la copia del perfil no
  /// cambian; si va bien, las alarmas se reprograman (`alarmZoneWatcherProvider`).
  Future<void> cambiarZonaHoraria(String timezone) async {
    final antes = state;
    final user = await _repo.updateTimezone(timezone);
    if (_mismaSesion(antes, user)) state = SessionActive(user);
  }

  /// Cambia lo social y compartir el cuadrante (spec 008). Si falla (sin red,
  /// 422...) lanza [AuthException] y nada cambia en local; si va bien, la
  /// sesión y la copia del perfil llevan la respuesta del servidor.
  Future<void> cambiarAjustesSociales({
    bool? socialEnabled,
    bool? shareSchedule,
  }) async {
    final antes = state;
    final user = await _repo.updateSocialSettings(
      socialEnabled: socialEnabled,
      shareSchedule: shareSchedule,
    );
    if (_mismaSesion(antes, user)) state = SessionActive(user);
  }

  /// Relee el perfil del servidor (al volver a primer plano): un cambio de
  /// los ajustes hecho en otro dispositivo se ve aquí. Nunca lanza; sin
  /// sesión no pide nada y un perfil de otra cuenta no se aplica.
  Future<void> refrescarPerfil() async {
    final antes = state;
    if (antes is! SessionActive) return;
    try {
      final user = await _repo.fetchMe();
      if (!_mismaSesion(antes, user) || !identical(state, antes)) return;
      await ref.read(profileCacheProvider).write(user);
      if (identical(state, antes)) state = SessionActive(user);
    } catch (e) {
      debugPrint('sesión: no se pudo refrescar el perfil (${e.runtimeType})');
    }
  }

  bool _mismaSesion(SessionState antes, User user) =>
      antes is SessionActive &&
      antes.user.id == user.id &&
      state is SessionActive &&
      (state as SessionActive).user.id == user.id;

  /// Cierra la sesión en todos los dispositivos. Si no hay red, falla y la
  /// sesión local sigue abierta.
  Future<void> cerrarSesionEnTodos() async {
    await _repo.logoutAll();
    ref.read(syncSchedulerProvider).stop();
    await _terminar();
  }

  /// Llamado por el cliente de API cuando la renovación falla de forma
  /// definitiva: los tokens ya están borrados; se limpia también el perfil.
  ///
  /// Se para la sincronización pero **no** se borra la base local: si vuelve a
  /// entrar el mismo usuario, la cola pendiente sube; si entra otro, se borra
  /// al fijar el dueño. Si la sesión ya se cerró a propósito, no hace nada.
  ///
  /// Tras cada espera se comprueba `ref.mounted`: si el contenedor se desechó
  /// a mitad (cierre de la app, fin de un test), no se usa el Ref (QA de cierre
  /// de la 008, hallazgo 7).
  Future<void> sesionCaducada() async {
    if (state is SessionAnonymous) return;
    await _consumirAvisoPerdida();
    if (!ref.mounted) return;
    ref.read(syncSchedulerProvider).stop();
    // Tokens y perfil, lo primero: una tarea de segundo plano ya abierta relee
    // el perfil bajo los arrendamientos `alarms` y `today` y, sin él, no vuelve
    // a programar ni a publicar lo que se cancela aquí (QA 006, bloque 5).
    try {
      await _repo.clearLocal();
    } catch (e) {
      debugPrint('sesión: no se pudo borrar la sesión local (${e.runtimeType})');
    }
    if (!ref.mounted) return;
    // Sin sesión no debe sonar nada: ni en Android (alarmas ya programadas del
    // sistema) ni en un PC compartido, donde saldrían títulos de la cuenta
    // anterior. Se cancelan las alarmas, se vacía `scheduled_alarms` y se para
    // la renovación diaria; los datos de la cuenta se conservan y, si vuelve a
    // entrar el mismo usuario, `_activar` las reprograma. Un fallo del sistema
    // no impide caducar la sesión.
    try {
      await ref.read(alarmServiceProvider).cancelAll();
    } catch (e) {
      debugPrint('alarmas: no se pudieron cancelar al caducar (${e.runtimeType})');
    }
    if (!ref.mounted) return;
    try {
      await ref.read(alarmRenewalProvider).cancel();
    } catch (e) {
      debugPrint('alarmas: no se pudo cancelar la renovación (${e.runtimeType})');
    }
    if (!ref.mounted) return;
    // La base se conserva (mismo usuario: la cola sube al volver a entrar):
    // el borrado pendiente se escribe ahora, no se pierde ni se escribe luego
    // en la base de otra cuenta.
    await ref.read(pendingDeletionsProvider.notifier).confirmar();
    if (!ref.mounted) return;
    // La base se conserva, pero sin sesión sus tareas no se enseñan fuera.
    await ref.read(todayPublisherProvider).publishSignedOut();
    if (!ref.mounted) return;
    state = const SessionAnonymous(caducada: true);
  }

  /// Una tarea de segundo plano pudo perder la sesión (`endLostSession`) con la
  /// app viva: borró tokens y perfil, pero aquí la sesión sigue activa. Al
  /// volver a primer plano se relee el perfil y, si ya no está, la sesión
  /// caduca también aquí (QA 006, bloque 5, hallazgo 1).
  Future<void> comprobarSesionGuardada() async {
    if (state is! SessionActive) return;
    final User? guardado;
    try {
      guardado = await ref.read(profileCacheProvider).readFresh();
    } catch (e) {
      debugPrint('sesión: no se pudo releer el perfil (${e.runtimeType})');
      return;
    }
    if (guardado == null && state is SessionActive) await sesionCaducada();
  }
}

/// Al volver a primer plano relee el perfil del servidor
/// ([SessionController.refrescarPerfil]; spec 008: los ajustes de privacidad
/// cambiados en otro dispositivo). Lo vigila `TaskilloApp`.
final profileRefreshWatcherProvider = Provider<void>((ref) {
  final observador = _AlVolver(
    () => unawaited(ref.read(sessionProvider.notifier).refrescarPerfil()),
  );
  WidgetsBinding.instance.addObserver(observador);
  ref.onDispose(() => WidgetsBinding.instance.removeObserver(observador));
});

/// Al volver a primer plano comprueba que la sesión guardada sigue
/// ([SessionController.comprobarSesionGuardada]). Lo vigila `TaskilloApp`.
final storedSessionWatcherProvider = Provider<void>((ref) {
  final observador = _AlVolver(
    () => unawaited(
      ref.read(sessionProvider.notifier).comprobarSesionGuardada(),
    ),
  );
  WidgetsBinding.instance.addObserver(observador);
  ref.onDispose(() => WidgetsBinding.instance.removeObserver(observador));
});

class _AlVolver with WidgetsBindingObserver {
  _AlVolver(this._alVolver);

  final void Function() _alVolver;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _alVolver();
  }
}
