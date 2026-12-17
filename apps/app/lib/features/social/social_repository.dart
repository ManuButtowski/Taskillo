// Llamadas sociales a la API (spec 008, research R8; contracts/api.md §3 a §6).
//
// Todo lo social va por rutas de red directas, nunca por la sincronización: este repositorio no
// toca el disco. Cada respuesta se lee con los modelos generados (estrictos: un campo de más no se
// lee) y cada error se traduce con los textos de contracts/api.md §8. El token de una invitación
// solo viaja en el cuerpo de la petición: nunca en la ruta, en la consulta ni en un log.
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show debugPrint, immutable;
import 'package:taskillo/core/errores.dart';
import 'package:taskillo/core/fallo_de_red.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/auth/auth_repository.dart';

/// Error de una llamada social con el texto que se enseña (§8).
@immutable
class SocialException implements Exception {
  const SocialException(this.code, this.message, {this.status});

  /// Código de la API, `network`, `unreachable` o `unknown`.
  final String code;

  /// Texto para la interfaz; nunca lleva datos de la respuesta.
  final String message;
  final int? status;

  /// Sin red, sin respuesta, ocupado o servidor con fallos: se puede seguir
  /// con la copia local, marcada como caducada (research R6).
  bool get offline =>
      code == 'network' ||
      code == 'unreachable' ||
      code == 'rate_limited' ||
      code == 'internal_error' ||
      (status ?? 0) >= 500;

  @override
  String toString() => 'SocialException($code)';
}

/// Qué no se encontró, para el texto del 404 uniforme (§8).
enum NotFoundContext { lookup, invite, friendData, other }

/// Texto de §8 para [e] según [context].
String socialErrorText(AuthException e, NotFoundContext context) {
  if (e.code == 'network') return 'Necesitas conexión para esto.';
  if (e.code == 'unreachable') return textoDeFallo(FalloDeRed.sinRespuesta);
  if ((e.status ?? 0) >= 500 || e.code == 'internal_error') {
    return textoDeFallo(FalloDeRed.servidor);
  }
  return switch (e.code) {
    'not_found' => switch (context) {
      NotFoundContext.lookup => 'No hay nadie con ese nombre de usuario.',
      NotFoundContext.invite => 'La invitación no es válida o ha caducado.',
      NotFoundContext.friendData => 'No puedes ver esta información.',
      NotFoundContext.other => textoDeError(e),
    },
    'already_friends' => 'Ya sois amigos.',
    'blocked_by_you' =>
      'Has bloqueado a esta persona. Desbloquéala para continuar.',
    'self' => 'Ese eres tú.',
    'too_many_invites' =>
      'Ya tienes 5 invitaciones activas. Revoca alguna para crear otra.',
    'social_disabled' =>
      'Activa lo social en Privacidad para usar esta función.',
    'rate_limited' => 'Demasiados intentos. Prueba dentro de un momento.',
    _ => textoDeError(e),
  };
}

/// Resultado de enviar una solicitud.
sealed class FriendRequestOutcome {
  const FriendRequestOutcome();
}

/// Enviada (nueva, ya enviada o rechazada: el emisor no lo distingue).
class FriendRequestSent extends FriendRequestOutcome {
  const FriendRequestSent(this.outgoing);
  final OutgoingRequest outgoing;
}

/// Había una solicitud suya hacia mí: ya sois amigos (FR-004).
class FriendRequestAccepted extends FriendRequestOutcome {
  const FriendRequestAccepted(this.friend);
  final Friend friend;
}

class SocialRepository {
  SocialRepository({required this._dio, this._hayRed});

  final Dio _dio;
  final Future<bool> Function()? _hayRed;

  static String _seg(String s) => Uri.encodeComponent(s);

  // --- §3 Buscar y amigos ---------------------------------------------------

  Future<SocialUser> lookup(String username) => _call(
    NotFoundContext.lookup,
    () => _dio.post<Object?>(
      '/social/lookup',
      data: UsernameRequest(username: username).toJson(),
    ),
    (j) => SocialUserResponse.fromJson(_map(j)).user,
  );

  Future<FriendsResponse> friends() => _call(
    NotFoundContext.other,
    () => _dio.get<Object?>('/friends'),
    (j) => FriendsResponse.fromJson(_map(j)),
  );

  Future<FriendRequestOutcome> sendRequest(String username) => _call(
    NotFoundContext.lookup,
    () => _dio.post<Object?>(
      '/friends/requests',
      data: UsernameRequest(username: username).toJson(),
    ),
    (j) => switch (FriendRequestResponse.fromJson(j)) {
      FriendRequestResponseObject(:final outgoing) => FriendRequestSent(
        outgoing,
      ),
      FriendRequestResponseObject2(:final friend) => FriendRequestAccepted(
        friend,
      ),
    },
  );

  Future<Friend> acceptRequest(String userId) => _call(
    NotFoundContext.other,
    () => _dio.post<Object?>('/friends/requests/${_seg(userId)}/accept'),
    (j) => FriendResponse.fromJson(_map(j)).friend,
  );

  Future<void> declineRequest(String userId) => _call(
    NotFoundContext.other,
    () => _dio.post<Object?>('/friends/requests/${_seg(userId)}/decline'),
    (_) {},
  );

  Future<void> removeFriend(String userId) => _call(
    NotFoundContext.other,
    () => _dio.delete<Object?>('/friends/${_seg(userId)}'),
    (_) {},
  );

  // --- §4 Bloqueos ----------------------------------------------------------

  Future<List<BlockedUser>> blocks() => _call(
    NotFoundContext.other,
    () => _dio.get<Object?>('/blocks'),
    (j) => BlocksResponse.fromJson(_map(j)).blocked,
  );

  Future<void> block(String userId) => _call(
    NotFoundContext.other,
    () => _dio.post<Object?>(
      '/blocks',
      data: BlockRequest(userId: userId).toJson(),
    ),
    (_) {},
  );

  Future<void> unblock(String userId) => _call(
    NotFoundContext.other,
    () => _dio.delete<Object?>('/blocks/${_seg(userId)}'),
    (_) {},
  );

  // --- §5 Invitaciones ------------------------------------------------------

  /// Crea una invitación. El token solo llega aquí: quien llama lo enseña una
  /// vez y no lo guarda.
  Future<CreatedInvite> createInvite() => _call(
    NotFoundContext.other,
    () => _dio.post<Object?>('/invites'),
    (j) => CreateInviteResponse.fromJson(_map(j)).invite,
  );

  Future<List<ActiveInvite>> invites() => _call(
    NotFoundContext.other,
    () => _dio.get<Object?>('/invites'),
    (j) => InvitesResponse.fromJson(_map(j)).invites,
  );

  Future<void> revokeInvite(String inviteId) => _call(
    NotFoundContext.other,
    () => _dio.delete<Object?>('/invites/${_seg(inviteId)}'),
    (_) {},
  );

  Future<InvitePreviewResponse> previewInvite(String token) => _call(
    NotFoundContext.invite,
    () => _dio.post<Object?>(
      '/invites/preview',
      data: InviteTokenRequest(token: token).toJson(),
    ),
    (j) => InvitePreviewResponse.fromJson(_map(j)),
  );

  Future<Friend> acceptInvite(String token) => _call(
    NotFoundContext.invite,
    () => _dio.post<Object?>(
      '/invites/accept',
      data: InviteTokenRequest(token: token).toJson(),
    ),
    (j) => FriendResponse.fromJson(_map(j)).friend,
  );

  // --- §6 Cuadrante, ranking y desglose -------------------------------------

  /// Cuadrante del amigo en su día [date]. Nunca se guarda.
  Future<FriendScheduleResponse> schedule(String userId, LocalDate date) =>
      _call(
        NotFoundContext.friendData,
        () => _dio.get<Object?>(
          '/friends/${_seg(userId)}/schedule',
          queryParameters: {'date': date.toString()},
        ),
        (j) => FriendScheduleResponse.fromJson(_map(j)),
      );

  /// Ranking del periodo que contiene [date] (el día de la zona del perfil).
  Future<FriendRanking> ranking(RankingPeriod period, LocalDate date) => _call(
    NotFoundContext.other,
    () => _dio.get<Object?>(
      '/friends/ranking',
      queryParameters: {'period': period.value, 'date': date.toString()},
    ),
    (j) => FriendRanking.fromJson(_map(j)),
  );

  /// Desglose de copas del amigo por grupo visible. Nunca se guarda.
  Future<FriendCups> cups(
    String userId,
    RankingPeriod period,
    LocalDate date,
  ) => _call(
    NotFoundContext.friendData,
    () => _dio.get<Object?>(
      '/friends/${_seg(userId)}/cups',
      queryParameters: {'period': period.value, 'date': date.toString()},
    ),
    (j) => FriendCups.fromJson(_map(j)),
  );

  // --------------------------------------------------------------------------

  static Map<String, Object?> _map(Object? j) => j! as Map<String, Object?>;

  Future<T> _call<T>(
    NotFoundContext context,
    Future<Response<Object?>> Function() request,
    T Function(Object? body) parse,
  ) async {
    final Response<Object?> r;
    try {
      r = await request();
    } on DioException catch (e) {
      final api = await apiExceptionOf(e, _hayRed);
      throw SocialException(
        api.code,
        socialErrorText(api, context),
        status: api.status,
      );
    }
    try {
      return parse(r.data);
    } on Object catch (e) {
      // Solo el tipo: nunca el cuerpo, que trae datos de otras personas.
      debugPrint('social: respuesta ilegible (${e.runtimeType})');
      throw SocialException(
        'unknown',
        textoDeError(const AuthException('unknown', '')),
      );
    }
  }
}
