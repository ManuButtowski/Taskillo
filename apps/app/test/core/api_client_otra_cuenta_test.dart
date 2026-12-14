import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/core/api_client.dart';
import 'package:taskillo/core/cross_isolate_lease.dart';
import 'package:taskillo/core/token_store.dart';
import 'package:taskillo/data/generated/exports.dart';

import '../support/fake_adapter.dart';

/// Pendiente 8 de la auditoría: una petición de la cuenta A en vuelo no debe
/// reenviarse con el token de la cuenta B si A cierra sesión y B entra antes
/// de que llegue el 401.
void main() {
  test('un 401 de una petición de otra sesión no se reintenta con el token de B',
      () async {
    final storage = MemoryRefreshStorage('RA');
    final tokens = TokenStore(storage)..accessToken = 'AA';
    final gate = Completer<void>();
    var caducadas = 0;
    final adapter = FakeAdapter((o) async {
      if (o.path.endsWith('/sync/push') &&
          o.headers['Authorization'] == 'Bearer AA') {
        await gate.future; // el push de A sigue en vuelo
        return json(401, errorJson('unauthorized'));
      }
      return json(200, {'ok': true});
    });
    final dio = crearApiClient(
      baseUrl: 'http://api.test',
      tokens: tokens,
      onSesionCaducada: () => caducadas++,
      adapter: adapter,
      lease: CrossIsolateLease.none,
    );

    final pushA = dio.post<Object>('/sync/push', data: {'cuenta': 'A'});
    final fallo = expectLater(pushA, throwsA(isA<DioException>()));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(adapter.to('/sync/push').length, 1);

    // A cierra sesión y B entra en el mismo dispositivo.
    await tokens.clear();
    await tokens.save(Tokens.fromJson(tokensJson('AB', 'RB')));

    gate.complete();
    await fallo;

    final conTokenDeB = adapter.requests
        .where((r) => r.headers['Authorization'] == 'Bearer AB');
    expect(conTokenDeB, isEmpty,
        reason: 'los datos de A no deben viajar con el token de B');
    expect(adapter.to('/sync/push').length, 1);
    expect(adapter.to('/auth/refresh'), isEmpty);
    expect(tokens.accessToken, 'AB');
    expect(storage.value, 'RB');
  });

  test('cerrar la sesión cancela lo que sigue en vuelo', () async {
    final tokens = TokenStore(MemoryRefreshStorage('RA'))..accessToken = 'AA';
    final gate = Completer<void>();
    final adapter = FakeAdapter((o) async {
      await gate.future;
      return json(200, {'ok': true});
    });
    final dio = crearApiClient(
      baseUrl: 'http://api.test',
      tokens: tokens,
      onSesionCaducada: () {},
      adapter: adapter,
      lease: CrossIsolateLease.none,
    );

    final pendiente = dio.get<Object>('/me');
    final resultado = expectLater(
        pendiente,
        throwsA(isA<DioException>()
            .having((e) => e.type, 'type', DioExceptionType.cancel)));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await tokens.clear();
    await resultado;
    gate.complete();
  });

  test('una petición de la sesión nueva sí viaja con su token y se reintenta',
      () async {
    final tokens = TokenStore(MemoryRefreshStorage('RA'))..accessToken = 'AA';
    final adapter = FakeAdapter((o) async {
      if (o.path.endsWith('/auth/refresh')) {
        return json(200, {'tokens': tokensJson('AB2', 'RB2')});
      }
      return o.headers['Authorization'] == 'Bearer AB2'
          ? json(200, {'ok': true})
          : json(401, errorJson('unauthorized'));
    });
    final dio = crearApiClient(
      baseUrl: 'http://api.test',
      tokens: tokens,
      onSesionCaducada: () {},
      adapter: adapter,
      lease: CrossIsolateLease.none,
    );
    await tokens.clear();
    await tokens.save(Tokens.fromJson(tokensJson('AB', 'RB')));

    final r = await dio.get<Object>('/me');
    expect(r.statusCode, 200);
    expect(adapter.to('/me').length, 2);
  });
}
