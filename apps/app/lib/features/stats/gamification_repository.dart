// Ajustes de gamificación en la app (spec 007, research R4; data-model.md
// `GamificationSettings`): el tope diario de copas y el historial de la meta diaria.
//
// Vienen de `GET /me/gamification` y se guardan en una copia local (`SharedPreferences`, clave
// `gamificacion`), como el perfil, para calcular copas y rachas sin red. Se refrescan al iniciar
// sesión, al volver a primer plano y al abrir las estadísticas, y se borran al cerrar sesión.
// Cambiar la meta exige conexión: la copia solo cambia con la respuesta del servidor.
import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show debugPrint, listEquals;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taskillo/core/fallo_de_red.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/domain/cups/streaks.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/auth/auth_providers.dart';
import 'package:taskillo/features/auth/auth_repository.dart';

/// Clave de la copia local en `SharedPreferences`.
const kGamificationKey = 'gamificacion';

/// Tope diario de copas sin copia de `GET /me/gamification`.
const kDefaultDailyCupCap = 20;

/// Tope diario y meta diaria vigentes para este usuario.
@immutable
class GamificationSettings {
  const GamificationSettings({
    required this.dailyCupCap,
    required this.streakGoals,
  });

  /// Sin copia: tope 20 y sin historial (meta 1 desde siempre).
  static const defaults = GamificationSettings(
    dailyCupCap: kDefaultDailyCupCap,
    streakGoals: [],
  );

  /// Del cuerpo de la API. Lanza [FormatException] si una fecha no es válida.
  factory GamificationSettings.fromApi(Gamification g) => GamificationSettings(
    dailyCupCap: g.dailyCupCap,
    streakGoals: List.unmodifiable([
      for (final p in g.streakGoals)
        StreakGoal(
          effectiveFrom: LocalDate.parse(p.effectiveFrom),
          goal: p.goal,
        ),
    ]),
  );

  final int dailyCupCap;

  /// Historial en orden ascendente de `effectiveFrom` (para `goalFor` y
  /// `computeStreak`).
  final List<StreakGoal> streakGoals;

  @override
  bool operator ==(Object other) =>
      other is GamificationSettings &&
      other.dailyCupCap == dailyCupCap &&
      listEquals(other.streakGoals, streakGoals);

  @override
  int get hashCode => Object.hash(dailyCupCap, Object.hashAll(streakGoals));
}

/// Llamadas de gamificación a la API y su copia local.
class GamificationRepository {
  GamificationRepository({
    required this._dio,
    required this._prefs,
    this._hayRed,
  });

  final Dio _dio;
  final SharedPreferences _prefs;
  final Future<bool> Function()? _hayRed;

  /// Sube con cada cambio de la copia que no viene de un refresco (al empezar
  /// y al terminar de guardar una meta, al borrar): un refresco que empezó
  /// antes no la pisa.
  var _epoca = 0;

  /// La copia local, o [GamificationSettings.defaults] sin ella. No toca la
  /// red. Una copia corrupta se descarta.
  GamificationSettings readLocal() {
    final texto = _prefs.getString(kGamificationKey);
    if (texto == null) return GamificationSettings.defaults;
    try {
      return GamificationSettings.fromApi(
        Gamification.fromJson(jsonDecode(texto) as Map<String, Object?>),
      );
    } on Object {
      unawaited(_prefs.remove(kGamificationKey));
      return GamificationSettings.defaults;
    }
  }

  /// `GET /me/gamification` y guarda la copia. Si mientras tanto se guardó
  /// una meta o se cerró la sesión, no escribe y devuelve la copia vigente.
  /// Lanza [AuthException] si falla; la copia no cambia.
  Future<GamificationSettings> refresh() async {
    final epoca = _epoca;
    final g = await _llamar(() async {
      final r = await _dio.get<Map<String, Object?>>('/me/gamification');
      return r.data!;
    });
    if (epoca != _epoca) return readLocal();
    return _guardar(g);
  }

  /// `PUT /me/gamification/streak-goal`: la meta rige desde mañana en la zona
  /// del perfil (lo decide el servidor). Solo cambia la copia con la
  /// respuesta del servidor; sin red o con error lanza [AuthException] y no
  /// toca nada.
  Future<GamificationSettings> updateStreakGoal(int goal) async {
    final epoca = ++_epoca;
    final g = await _llamar(() async {
      final r = await _dio.put<Map<String, Object?>>(
        '/me/gamification/streak-goal',
        data: UpdateStreakGoalRequest(goal: goal).toJson(),
      );
      return r.data!;
    });
    // Se cerró la sesión mientras tanto (la copia ya no es de este usuario)
    // o se guardó otra meta después: no se escribe.
    if (epoca != _epoca) return readLocal();
    // Un refresco que empezó durante el `PUT` trae la meta anterior: al
    // terminar se sube la época para que no la escriba (QA del bloque 3).
    _epoca++;
    return _guardar(g);
  }

  /// Borra la copia (cerrar sesión, sesión caducada) y lo avisa por
  /// [cleared].
  Future<void> clear() async {
    _epoca++;
    await _prefs.remove(kGamificationKey);
    _cleared.add(null);
  }

  final _cleared = StreamController<void>.broadcast(sync: true);

  /// Avisa cada vez que se borra la copia.
  Stream<void> get cleared => _cleared.stream;

  void dispose() => unawaited(_cleared.close());

  /// Valida el cuerpo antes de escribirlo: si no es un `Gamification` válido,
  /// la copia no cambia.
  Future<GamificationSettings> _guardar(Map<String, Object?> cuerpo) async {
    final GamificationSettings s;
    final Gamification g;
    try {
      g = Gamification.fromJson(cuerpo);
      s = GamificationSettings.fromApi(g);
    } on Object {
      throw const AuthException('unknown', 'Ha ocurrido un error.');
    }
    await _prefs.setString(kGamificationKey, jsonEncode(g.toJson()));
    return s;
  }

  Future<T> _llamar<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on DioException catch (e) {
      throw await apiExceptionOf(e, _hayRed);
    }
  }
}

final gamificationRepositoryProvider = Provider<GamificationRepository>((ref) {
  final repo = GamificationRepository(
    dio: ref.watch(dioProvider),
    prefs: ref.watch(sharedPreferencesProvider),
    hayRed: ref.watch(hayRedProvider),
  );
  ref.onDispose(repo.dispose);
  return repo;
});

/// Ajustes vigentes: la copia local, que se relee al cambiar de usuario y se
/// actualiza con cada refresco o meta guardada.
final gamificationSettingsProvider =
    NotifierProvider<GamificationSettingsController, GamificationSettings>(
      GamificationSettingsController.new,
    );

class GamificationSettingsController extends Notifier<GamificationSettings> {
  @override
  GamificationSettings build() {
    final repo = ref.watch(gamificationRepositoryProvider);
    // Al cerrar sesión (o caducar) la copia se borra: el estado vuelve a lo de
    // por defecto. No se vigila `sessionProvider`: la sesión usa este
    // provider al entrar y sería una dependencia circular.
    final sub = repo.cleared.listen((_) => state = repo.readLocal());
    ref.onDispose(sub.cancel);
    return repo.readLocal();
  }

  /// `true` si el provider sigue vivo y la sesión es de [owner].
  bool _esDe(String owner) =>
      ref.mounted && sessionUserIdOf(ref.read(sessionProvider)) == owner;

  /// Refresca desde el servidor si hay sesión de [owner]. Nunca lanza: sin red
  /// o con error se sigue con la copia. Si la sesión cambia mientras tanto, la
  /// respuesta no se aplica (spec 009, T031).
  Future<void> refresh(String owner) async {
    if (!_esDe(owner)) return;
    try {
      // Sin sesión no se pide nada (sin token, el servidor diría 401).
      if (await ref.read(tokenStoreProvider).refreshToken() == null) return;
      final s = await ref.read(gamificationRepositoryProvider).refresh();
      if (_esDe(owner)) state = s;
    } catch (e) {
      debugPrint('gamificación: no se pudo refrescar (${e.runtimeType})');
    }
  }

  /// Guarda la meta diaria (rige desde mañana) de [owner]. Lanza
  /// [AuthException] sin red o con error; la pantalla lo traduce con
  /// `textoDeError` y nada cambia. Sin sesión de [owner] no hace nada.
  Future<void> updateStreakGoal(String owner, int goal) async {
    if (!_esDe(owner)) return;
    final s = await ref
        .read(gamificationRepositoryProvider)
        .updateStreakGoal(goal);
    if (_esDe(owner)) state = s;
  }
}

/// Refresca los ajustes al volver a primer plano. Lo vigila `TaskilloApp`.
final gamificationRefreshWatcherProvider = Provider<void>((ref) {
  final observador = _AlVolver(() {
    final yo = sessionUserIdOf(ref.read(sessionProvider));
    if (yo == null) return;
    unawaited(ref.read(gamificationSettingsProvider.notifier).refresh(yo));
  });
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
