import 'dart:io' show HttpDate;

import 'package:dio/dio.dart';

/// Tope de la espera que pide el servidor con `Retry-After`: una cabecera
/// exagerada (o un reloj descuadrado) no deja la sincronización parada horas.
const kRetryAfterMaximo = Duration(minutes: 5);

/// Espera que pide una respuesta `429` con `Retry-After` (segundos enteros o
/// fecha HTTP), acotada a [kRetryAfterMaximo]. `null` si el error no es un 429
/// o no trae una cabecera válida con una espera positiva: entonces se mantiene
/// el comportamiento de siempre (esperar al siguiente disparador).
///
/// [ahora] solo se usa con la forma de fecha. Nunca mira el cuerpo.
Duration? esperaDeRetryAfter(Object error, DateTime ahora) {
  if (error is! DioException || error.response?.statusCode != 429) return null;
  final valor = error.response?.headers.value('retry-after')?.trim();
  if (valor == null || valor.isEmpty) return null;
  Duration? espera;
  // BigInt: un número mayor que 2^63 no cabe en int ni en Duration; cualquier
  // valor numérico por encima del tope se queda en el tope.
  final segundos = BigInt.tryParse(valor);
  if (segundos != null) {
    if (segundos > BigInt.from(kRetryAfterMaximo.inSeconds)) {
      return kRetryAfterMaximo;
    }
    espera = Duration(seconds: segundos.toInt());
  } else {
    try {
      espera = HttpDate.parse(valor).difference(ahora);
    } catch (_) {
      return null;
    }
  }
  if (espera <= Duration.zero) return null;
  return espera > kRetryAfterMaximo ? kRetryAfterMaximo : espera;
}
