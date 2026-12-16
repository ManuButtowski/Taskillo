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
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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

// --- Lista de amigos ---------------------------------------------------------

final friendsListProvider = FutureProvider<SocialSnapshot<FriendsResponse>>((
  ref,
) async {
  final session = ref.watch(socialSessionProvider);
  final cache = ref.watch(socialCacheProvider);
  final repo = ref.watch(socialRepositoryProvider);
  if (session == null) throw _sinSesion;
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

final friendRankingProvider =
    FutureProvider.family<SocialSnapshot<FriendRanking>, RankingPeriod>((
      ref,
      period,
    ) async {
      final session = ref.watch(socialSessionProvider);
      final today = ref.watch(currentDayProvider);
      final anchor = ref.watch(rankingAnchorProvider(period));
      final cache = ref.watch(socialCacheProvider);
      final repo = ref.watch(socialRepositoryProvider);
      if (session == null) throw _sinSesion;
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

/// Desglose de copas de un amigo. Nunca se guarda.
final friendCupsProvider = FutureProvider.autoDispose
    .family<FriendCups, FriendCupsQuery>((ref, q) async {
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

/// Cuadrante de un amigo en su día. Nunca se guarda.
final friendScheduleProvider = FutureProvider.autoDispose
    .family<FriendScheduleResponse, FriendScheduleQuery>((ref, q) async {
      try {
        return await ref
            .watch(socialRepositoryProvider)
            .schedule(q.userId, q.date);
      } on SocialException catch (e) {
        await _siApagado(ref, e);
        rethrow;
      }
    }, retry: _noRetry);

/// Invitaciones activas (sin token).
final invitesProvider = FutureProvider.autoDispose<List<ActiveInvite>>(
  (ref) => ref.watch(socialRepositoryProvider).invites(),
  retry: _noRetry,
);

/// Personas bloqueadas.
final blocksProvider = FutureProvider.autoDispose<List<BlockedUser>>(
  (ref) => ref.watch(socialRepositoryProvider).blocks(),
  retry: _noRetry,
);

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
    ref.invalidate(friendsListProvider);
    ref.invalidate(friendRankingProvider);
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
