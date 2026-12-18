// Providers de lo social en la app (spec 008, research R6, R8 y R9).
//
// - Lista de amigos y ranking de cada periodo: de la red y, si no hay (o el servidor falla), de la
//   copia local de la sesión actual, marcada como caducada con su fecha. Solo se usa y se escribe
//   la copia con lo social encendido.
// - Cuadrante, desglose, invitaciones y bloqueados: solo de la red, nunca en disco.
// - El ranking se ancla en "hoy" en la zona del perfil (`currentDayProvider`) y se mueve por
//   periodos con anterior/siguiente.
// - La copia se borra al salir de la sesión, al apagar lo social y con un 403 `social_disabled`
//   (`socialCacheGuardProvider`; cerrar y perder la sesión también la borran en
//   `AuthRepository.clearLocal` y en `endLostSession`).
// - Se refresca al abrir Social (`socialRefresherProvider`) y al volver a primer plano
//   (`socialRefreshWatcherProvider`).
// - Dueño en la clave (QA de cierre, hallazgo 1): cada dato de la red sale de una fuente
//   `…SourceProvider` autoDispose cuya clave lleva el usuario de la sesión, y las vistas leen el
//   provider público, que solo mira la fuente de la sesión actual. Al salir o cambiar de cuenta la
//   fuente anterior se queda sin oyentes y se desecha: la cuenta nueva empieza sin valor (ni
//   cargando ni con error enseña datos de otra) y no queda nada de la anterior en memoria. Para
//   refrescar se invalida la fuente, no el provider público.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:taskillo/features/timeline/timeline_providers.dart';
import 'package:taskillo/core/fallo_de_red.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/auth/auth_providers.dart';
import 'package:taskillo/features/social/social_cache.dart';
import 'package:taskillo/features/social/social_repository.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';

/// Lo social no se reintenta solo: un 403 o un 404 no cambian por insistir y
/// cada intento cuenta para el límite de peticiones.
Duration? _noRetry(int retryCount, Object error) => null;

/// Datos sociales con su procedencia: de la red ([savedAt] nulo) o de la copia
/// local, caducados y con la fecha en que se guardaron.
@immutable
class SocialSnapshot<T> {
  const SocialSnapshot.fresh(this.data) : savedAt = null;
  const SocialSnapshot.stale(this.data, DateTime this.savedAt);

  final T data;
  final DateTime? savedAt;

  /// Viene de la copia: se enseña "Actualizado el …".
  bool get stale => savedAt != null;
}

/// Sesión vista desde lo social: quién es y si tiene lo social encendido.
typedef SocialSession = ({String userId, bool enabled});

final socialSessionProvider = Provider<SocialSession?>((ref) {
  final s = ref.watch(sessionProvider);
  if (s is! SessionActive) return null;
  return (userId: s.user.id, enabled: s.user.socialEnabled);
});

final socialCacheProvider = Provider<SocialCache>((ref) {
  final cache = SocialCache(
    ref.watch(sharedPreferencesProvider),
    now: ref.watch(clockProvider),
  );
  ref.onDispose(cache.dispose);
  return cache;
});

final socialRepositoryProvider = Provider<SocialRepository>(
  (ref) => SocialRepository(
    dio: ref.watch(dioProvider),
    hayRed: ref.watch(hayRedProvider),
  ),
);

const _sinSesion = SocialException(
  'unauthorized',
  'Tu sesión ha caducado. Inicia sesión de nuevo.',
  status: 401,
);

const _socialApagado = SocialException(
  'social_disabled',
  'Activa lo social en Privacidad para usar esta función.',
  status: 403,
);

/// Un 403 `social_disabled`: lo social se apagó (quizá en otro dispositivo) y
/// la copia ya no se debe enseñar.
Future<void> _siApagado(Ref ref, SocialException e) async {
  if (e.code == 'social_disabled') {
    await ref.read(socialCacheProvider).clear();
  }
}

/// Estado de la fuente del usuario de la sesión actual; sin sesión, el error
/// de sesión sin valor. Nunca mira la fuente de otro usuario.
AsyncValue<T> _deLaSesion<T>(
  Ref ref,
  ProviderListenable<AsyncValue<T>> Function(String owner) source,
) {
  final owner = ref.watch(socialSessionProvider.select((s) => s?.userId));
  if (owner == null) return AsyncError<T>(_sinSesion, StackTrace.empty);
  return ref.watch(source(owner));
}

/// Sesión actual si es la de [owner]; si no, la fuente ya no vale.
SocialSession _sesionDe(Ref ref, String owner) {
  final session = ref.watch(socialSessionProvider);
  if (session == null || session.userId != owner) throw _sinSesion;
  return session;
}

// --- Lista de amigos ---------------------------------------------------------

/// Lista de amigos de la sesión actual (vistas e insignia).
final friendsListProvider =
    Provider<AsyncValue<SocialSnapshot<FriendsResponse>>>(
      (ref) => _deLaSesion(ref, friendsListSourceProvider.call),
    );

/// Fuente de la lista de [owner]; se invalida para refrescar.
final friendsListSourceProvider = FutureProvider.autoDispose
    .family<SocialSnapshot<FriendsResponse>, String>((ref, owner) async {
      final session = _sesionDe(ref, owner);
      final cache = ref.watch(socialCacheProvider);
      final repo = ref.watch(socialRepositoryProvider);
      final epoch = cache.epoch;
      try {
        final data = await repo.friends();
        if (session.enabled) {
          await cache.saveFriends(session.userId, data, epoch: epoch);
        }
        return SocialSnapshot.fresh(data);
      } on SocialException catch (e) {
        if (e.offline && session.enabled) {
          final c = cache.readFriends(session.userId);
          if (c != null) return SocialSnapshot.stale(c.data, c.savedAt);
        }
        await _siApagado(ref, e);
        rethrow;
      }
    }, retry: _noRetry);

/// Solicitudes recibidas pendientes (insignia de la pestaña Social).
final incomingRequestsCountProvider = Provider<int>(
  (ref) => ref.watch(friendsListProvider).value?.data.incoming.length ?? 0,
);

// --- Ranking -----------------------------------------------------------------

/// Fecha que se pide para el periodo [period] desplazado [offset] periodos
/// desde [today]: el propio día en el actual; el mismo día de otra semana; el
/// día 1 de otro mes o de otro año (así no se salta un mes corto).
LocalDate periodAnchor(LocalDate today, RankingPeriod period, int offset) {
  if (offset == 0) return today;
  return switch (period) {
    RankingPeriod.week => today.addDays(7 * offset),
    RankingPeriod.month => () {
      final m = today.year * 12 + (today.month - 1) + offset;
      return LocalDate(m ~/ 12, m % 12 + 1, 1);
    }(),
    RankingPeriod.year => LocalDate(today.year + offset, 1, 1),
  };
}

/// Periodos hacia atrás desde el actual que se están viendo (0 = actual).
final rankingOffsetProvider =
    NotifierProvider.family<RankingOffset, int, RankingPeriod>(
      RankingOffset.new,
    );

class RankingOffset extends Notifier<int> {
  RankingOffset(this.period);

  final RankingPeriod period;

  @override
  int build() => 0;

  void previous() => state = state - 1;

  /// Hasta el periodo actual; no hay ranking del futuro.
  void next() {
    if (state < 0) state = state + 1;
  }

  void reset() => state = 0;
}

/// Fecha del periodo que se ve: hoy en la zona del perfil, movido por
/// [rankingOffsetProvider].
final rankingAnchorProvider = Provider.family<LocalDate, RankingPeriod>(
  (ref, period) => periodAnchor(
    ref.watch(currentDayProvider),
    period,
    ref.watch(rankingOffsetProvider(period)),
  ),
);

/// Ranking del periodo [RankingPeriod] para la sesión actual.
final friendRankingProvider =
    Provider.family<AsyncValue<SocialSnapshot<FriendRanking>>, RankingPeriod>(
      (ref, period) => _deLaSesion(
        ref,
        (owner) => friendRankingSourceProvider((owner: owner, period: period)),
      ),
    );

typedef FriendRankingKey = ({String owner, RankingPeriod period});

/// Fuente del ranking de un dueño y periodo; se invalida para refrescar.
final friendRankingSourceProvider = FutureProvider.autoDispose
    .family<SocialSnapshot<FriendRanking>, FriendRankingKey>((ref, k) async {
      final period = k.period;
      final session = _sesionDe(ref, k.owner);
      final today = ref.watch(currentDayProvider);
      final anchor = ref.watch(rankingAnchorProvider(period));
      final cache = ref.watch(socialCacheProvider);
      final repo = ref.watch(socialRepositoryProvider);
      if (!session.enabled) throw _socialApagado;
      final epoch = cache.epoch;
      try {
        final data = await repo.ranking(period, anchor);
        // La copia solo guarda el periodo que contiene hoy.
        await cache.saveRanking(
          session.userId,
          data,
          today: today,
          epoch: epoch,
        );
        return SocialSnapshot.fresh(data);
      } on SocialException catch (e) {
        if (e.offline && anchor == today) {
          final c = cache.readRanking(session.userId, period, today: today);
          if (c != null) return SocialSnapshot.stale(c.data, c.savedAt);
        }
        await _siApagado(ref, e);
        rethrow;
      }
    }, retry: _noRetry);

// --- Solo de la red ----------------------------------------------------------

typedef FriendCupsQuery = ({
  String userId,
  RankingPeriod period,
  LocalDate date,
});

/// Desglose de copas de un amigo para la sesión actual. Nunca se guarda.
final friendCupsProvider = Provider.autoDispose
    .family<AsyncValue<FriendCups>, FriendCupsQuery>(
      (ref, q) => _deLaSesion(
        ref,
        (owner) => friendCupsSourceProvider((owner: owner, query: q)),
      ),
    );

final friendCupsSourceProvider = FutureProvider.autoDispose
    .family<FriendCups, ({String owner, FriendCupsQuery query})>((
      ref,
      k,
    ) async {
      _sesionDe(ref, k.owner);
      final q = k.query;
      try {
        return await ref
            .watch(socialRepositoryProvider)
            .cups(q.userId, q.period, q.date);
      } on SocialException catch (e) {
        await _siApagado(ref, e);
        rethrow;
      }
    }, retry: _noRetry);

typedef FriendScheduleQuery = ({String userId, LocalDate date});

/// Cuadrante de un amigo en su día para la sesión actual. Nunca se guarda.
final friendScheduleProvider = Provider.autoDispose
    .family<AsyncValue<FriendScheduleResponse>, FriendScheduleQuery>(
      (ref, q) => _deLaSesion(
        ref,
        (owner) => friendScheduleSourceProvider((owner: owner, query: q)),
      ),
    );

final friendScheduleSourceProvider = FutureProvider.autoDispose
    .family<
      FriendScheduleResponse,
      ({String owner, FriendScheduleQuery query})
    >((ref, k) async {
      _sesionDe(ref, k.owner);
      final q = k.query;
      try {
        return await ref
            .watch(socialRepositoryProvider)
            .schedule(q.userId, q.date);
      } on SocialException catch (e) {
        await _siApagado(ref, e);
        rethrow;
      }
    }, retry: _noRetry);

/// Invitaciones activas (sin token) de la sesión actual.
final invitesProvider = Provider.autoDispose<AsyncValue<List<ActiveInvite>>>(
  (ref) => _deLaSesion(ref, invitesSourceProvider.call),
);

final invitesSourceProvider = FutureProvider.autoDispose
    .family<List<ActiveInvite>, String>((ref, owner) {
      _sesionDe(ref, owner);
      return ref.watch(socialRepositoryProvider).invites();
    }, retry: _noRetry);

/// Personas bloqueadas por la sesión actual.
final blocksProvider = Provider.autoDispose<AsyncValue<List<BlockedUser>>>(
  (ref) => _deLaSesion(ref, blocksSourceProvider.call),
);

final blocksSourceProvider = FutureProvider.autoDispose
    .family<List<BlockedUser>, String>((ref, owner) {
      _sesionDe(ref, owner);
      return ref.watch(socialRepositoryProvider).blocks();
    }, retry: _noRetry);

// --- Borrado y refresco ------------------------------------------------------

/// Borra la copia al salir de la sesión y al apagar lo social (también cuando
/// el cambio llega de otro dispositivo con el perfil). Lo vigila `TaskilloApp`.
final socialCacheGuardProvider = Provider<void>((ref) {
  ref.listen<SessionState>(sessionProvider, (_, s) {
    final apagado = s is SessionActive && !s.user.socialEnabled;
    if (apagado || s is SessionAnonymous) {
      unawaited(ref.read(socialCacheProvider).clear());
    }
  }, fireImmediately: true);
});

/// Vuelve a pedir la lista y los rankings (al abrir Social).
final socialRefresherProvider = Provider<void Function()>(
  (ref) => () {
    ref.invalidate(friendsListSourceProvider);
    ref.invalidate(friendRankingSourceProvider);
    // El timeline (spec 009, T019): al abrir Social y al volver a primer plano.
    ref.invalidate(timelineSourceProvider);
  },
);

/// Refresca lo social al volver a primer plano, con sesión y lo social
/// encendido. Lo vigila `TaskilloApp`.
final socialRefreshWatcherProvider = Provider<void>((ref) {
  final observador = _AlVolver(() {
    if (ref.read(socialSessionProvider)?.enabled ?? false) {
      ref.read(socialRefresherProvider)();
    }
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
