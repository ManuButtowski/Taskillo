import 'dart:io' show HttpDate;

import 'package:dio/dio.dart';

/// Tope de la espera que pide el servidor con `Retry-After`: una cabecera
/// exagerada (o un reloj descuadrado) no deja la sincronización parada horas.
const kRetryAfterMaximo = Duration(minutes: 5);

/// Tope para la subida de fotos (spec 009, T032): la ventana de la cuota
/// diaria; el servidor nunca pide más.
const kPhotoRetryAfterMaximo = Duration(hours: 24);

/// Espera que pide una respuesta `429` con `Retry-After` (segundos enteros o
/// fecha HTTP), acotada a [maximo] ([kRetryAfterMaximo] por defecto). `null` si el error no es un 429
/// o no trae una cabecera válida con una espera positiva: entonces se mantiene
/// el comportamiento de siempre (esperar al siguiente disparador).
///
/// [ahora] solo se usa con la forma de fecha. Nunca mira el cuerpo. [estados]:
/// los códigos HTTP en los que se lee la cabecera (la subida de fotos de la
/// spec 009 también la lee en un `503`).
Duration? esperaDeRetryAfter(
  Object error,
  DateTime ahora, {
  Set<int> estados = const {429},
  Duration maximo = kRetryAfterMaximo,
}) {
  if (error is! DioException || !estados.contains(error.response?.statusCode)) {
    return null;
  }
  final valor = error.response?.headers.value('retry-after')?.trim();
  if (valor == null || valor.isEmpty) return null;
  Duration? espera;
  // BigInt: un número mayor que 2^63 no cabe en int ni en Duration; cualquier
  // valor numérico por encima del tope se queda en el tope.
  final segundos = BigInt.tryParse(valor);
  if (segundos != null) {
    if (segundos > BigInt.from(maximo.inSeconds)) return maximo;
    espera = Duration(seconds: segundos.toInt());
  } else {
    try {
      espera = HttpDate.parse(valor).difference(ahora);
    } catch (_) {
      return null;
    }
  }
  if (espera <= Duration.zero) return null;
  return espera > maximo ? maximo : espera;
}
