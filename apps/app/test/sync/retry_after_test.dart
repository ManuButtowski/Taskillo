import 'dart:io' show HttpDate;

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/sync/retry_after.dart';

DioException _error(int status, {String? retryAfter}) {
  final o = RequestOptions(path: '/sync/pull');
  return DioException(
    requestOptions: o,
    response: Response(
      requestOptions: o,
      statusCode: status,
      headers: Headers.fromMap({
        if (retryAfter != null) 'retry-after': [retryAfter],
      }),
    ),
  );
}

void main() {
  final ahora = DateTime.utc(2027, 3, 10, 12);

  test('segundos enteros', () {
    expect(
      esperaDeRetryAfter(_error(429, retryAfter: '30'), ahora),
      const Duration(seconds: 30),
    );
  });

  test('fecha HTTP en el futuro', () {
    final f = HttpDate.format(ahora.add(const Duration(seconds: 90)));
    expect(
      esperaDeRetryAfter(_error(429, retryAfter: f), ahora),
      const Duration(seconds: 90),
    );
  });

  test('tope de $kRetryAfterMaximo', () {
    expect(
      esperaDeRetryAfter(_error(429, retryAfter: '99999'), ahora),
      kRetryAfterMaximo,
    );
    final f = HttpDate.format(ahora.add(const Duration(days: 2)));
    expect(
      esperaDeRetryAfter(_error(429, retryAfter: f), ahora),
      kRetryAfterMaximo,
    );
  });

  test('un valor numérico enorme se queda en el tope sin desbordar', () {
    for (final v in [
      '301',
      '9223372036854775807',
      '9223372036854775808',
      '99999999999999999999999999',
    ]) {
      expect(
        esperaDeRetryAfter(_error(429, retryAfter: v), ahora),
        kRetryAfterMaximo,
        reason: v,
      );
    }
  });

  test('sin espera útil: sin cabecera, 0, negativa, fecha pasada o texto', () {
    final pasada = HttpDate.format(ahora.subtract(const Duration(minutes: 1)));
    for (final v in [null, '', '0', '-3', 'pronto', pasada]) {
      expect(
        esperaDeRetryAfter(_error(429, retryAfter: v), ahora),
        isNull,
        reason: '$v',
      );
    }
  });

  test('solo cuenta en un 429 de dio', () {
    expect(esperaDeRetryAfter(_error(503, retryAfter: '30'), ahora), isNull);
    expect(esperaDeRetryAfter(StateError('x'), ahora), isNull);
  });

  // Spec 009, T032: la sincronización sigue topada en 5 min; la subida de
  // fotos pasa su propio máximo.
  test('con otro máximo (fotos: 24 h)', () {
    expect(
      esperaDeRetryAfter(_error(429, retryAfter: '3600'), ahora),
      kRetryAfterMaximo,
    );
    expect(
      esperaDeRetryAfter(
        _error(429, retryAfter: '3600'),
        ahora,
        maximo: kPhotoRetryAfterMaximo,
      ),
      const Duration(hours: 1),
    );
    expect(
      esperaDeRetryAfter(
        _error(429, retryAfter: '200000'),
        ahora,
        maximo: kPhotoRetryAfterMaximo,
      ),
      const Duration(hours: 24),
    );
    final f = HttpDate.format(ahora.add(const Duration(days: 3)));
    expect(
      esperaDeRetryAfter(
        _error(429, retryAfter: f),
        ahora,
        maximo: kPhotoRetryAfterMaximo,
      ),
      const Duration(hours: 24),
    );
  });
}
