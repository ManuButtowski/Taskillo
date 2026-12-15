import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'cross_isolate_lease.dart';

/// Por qué falla una llamada de red, a efectos de lo que ve la persona
/// (research.md R11).
enum FalloDeRed {
  /// El dispositivo no tiene conexión.
  sinRed,

  /// Hay conexión, pero el servidor no responde (o tarda demasiado).
  sinRespuesta,

  /// El servidor pide esperar (429).
  ocupado,

  /// El servidor respondió con un error (5xx, 413 u otro 4xx inesperado).
  servidor,
}

/// Clasifica un error de una llamada de red. [hayRed] es lo que dice la
/// conectividad del dispositivo; solo importa cuando no hay respuesta.
/// Nunca mira el contenido de la respuesta.
///
/// Devuelve `null` cuando el ciclo ni siquiera se ejecutó porque otro motor tenía
/// el arrendamiento ([LeaseTimeoutException]): no es un fallo del servidor ni de
/// la red, no hay nada que enseñar y el siguiente disparador lo reintenta. Todo
/// lo demás que no sea de dio sigue siendo [FalloDeRed.servidor].
FalloDeRed? clasificarFallo(Object error, {required bool hayRed}) {
  if (error is LeaseTimeoutException) return null;
  if (error is DioException) {
    final status = error.response?.statusCode;
    if (status == null) {
      return hayRed ? FalloDeRed.sinRespuesta : FalloDeRed.sinRed;
    }
    if (status == 429) return FalloDeRed.ocupado;
  }
  return FalloDeRed.servidor;
}

/// `true` si alguna de las conexiones del resultado no es "ninguna".
bool hayRedEn(List<ConnectivityResult> r) =>
    r.any((c) => c != ConnectivityResult.none);

/// Comprobación puntual de la red del dispositivo. Si el plugin no responde,
/// se da por buena (el fallo se atribuirá al servidor).
final hayRedProvider = Provider<Future<bool> Function()>(
  (ref) => () async {
    try {
      return hayRedEn(await Connectivity().checkConnectivity());
    } catch (_) {
      return true;
    }
  },
);

/// Cambios de conectividad del dispositivo.
final connectivityChangesProvider =
    Provider<Stream<List<ConnectivityResult>> Function()>(
      (ref) =>
          () => Connectivity().onConnectivityChanged,
    );
