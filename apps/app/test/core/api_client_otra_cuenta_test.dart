import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/core/api_client.dart';
import 'package:taskillo/core/token_store.dart';
import 'package:taskillo/data/generated/exports.dart';

import '../support/fake_adapter.dart';

/// Pendiente 8 de la auditoría: una petición de la cuenta A en vuelo no debe
/// reenviarse con el token de la cuenta B si A cierra sesión y B entra antes
/// de que llegue el 401.
void main() {
  // Reproducido en T009: sin el arreglo el reintento sale con el token de B.
  // Se salta para no dejar la rama en rojo; T010 quita el skip.
  test('un 401 de una petición de otra sesión no se reintenta con el token de B',
      skip: 'carrera confirmada en T009; la corrige T010',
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
    );

    final pushA = dio.post<Object>('/sync/push', data: {'cuenta': 'A'});
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(adapter.to('/sync/push').length, 1);

    // A cierra sesión y B entra en el mismo dispositivo.
    await tokens.clear();
    await tokens.save(Tokens.fromJson(tokensJson('AB', 'RB')));

    gate.complete();
    await expectLater(pushA, throwsA(isA<DioException>()));

    final conTokenDeB = adapter.requests
        .where((r) => r.headers['Authorization'] == 'Bearer AB');
    expect(conTokenDeB, isEmpty,
        reason: 'los datos de A no deben viajar con el token de B');
    expect(adapter.to('/sync/push').length, 1);
    expect(adapter.to('/auth/refresh'), isEmpty);
    expect(tokens.accessToken, 'AB');
    expect(storage.value, 'RB');
  });
}
