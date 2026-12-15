import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taskillo/core/cross_isolate_lease.dart';
import 'package:taskillo/push/push_registration.dart';
import 'package:taskillo/push/push_store.dart';

import '../support/fake_adapter.dart';

void main() {
  late FakeAdapter red;
  late PushStore store;
  late bool conSesion;
  late int status;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = SharedPreferencesPushStore(await SharedPreferences.getInstance());
    conSesion = true;
    status = 204;
    red = FakeAdapter((o) async {
      if (status == 204) return ResponseBody.fromString('', 204);
      if (status == 0) {
        throw DioException.connectionError(requestOptions: o, reason: 'x');
      }
      return json(status, errorJson('error'));
    });
  });

  PushRegistration registro({CrossIsolateLease? lease}) => PushRegistration(
    dio: Dio(BaseOptions(baseUrl: 'http://api'))..httpClientAdapter = red,
    store: store,
    lease: lease ?? CrossIsolateLease.none,
    sessionActive: () async => conSesion,
  );

  Future<String?> Function() token(String? valor) =>
      () async => valor;

  test('registra el token con PUT /me/push-token', () async {
    await store.setDeviceId('d1');

    expect(await registro().register(token('t1')), isTrue);

    expect(red.requests.single.method, 'PUT');
    expect(red.requests.single.path, '/me/push-token');
    expect(red.requests.single.data, {'token': 't1'});
    expect(await store.registered(), (token: 't1', deviceId: 'd1'));
  });

  test('no repite con el mismo token y dispositivo', () async {
    await store.setDeviceId('d1');
    await registro().register(token('t1'));

    await registro().register(token('t1'));

    expect(red.requests, hasLength(1));
  });

  test('repite si cambia el token o el dispositivo (otra sesión)', () async {
    await store.setDeviceId('d1');
    await registro().register(token('t1'));

    await registro().register(token('t2'));
    await store.setDeviceId('d2');
    await registro().register(token('t2'));

    expect(red.requests, hasLength(3));
    expect(await store.registered(), (token: 't2', deviceId: 'd2'));
  });

  test('sin token no llama a la API', () async {
    for (final sinToken in [null, '']) {
      expect(await registro().register(token(sinToken)), isTrue);
    }

    expect(red.requests, isEmpty);
  });

  test('sin sesión no hace nada, ni siquiera pide el token', () async {
    conSesion = false;
    var pedido = false;

    await registro().register(() async {
      pedido = true;
      return 't1';
    });

    expect(pedido, isFalse);
    expect(red.requests, isEmpty);
  });

  test('409: el dispositivo no admite avisos y no se reintenta', () async {
    status = 409;

    expect(await registro().register(token('t1')), isTrue);
    expect(await registro().register(token('t1')), isTrue);

    expect(red.requests, hasLength(1));
  });

  test('422: no se reintenta ya, pero tampoco se da por registrado', () async {
    status = 422;

    expect(await registro().register(token('t1')), isTrue);

    expect(await store.registered(), isNull);
  });

  test('sin red, 401, 429 o 500 pide reintento y no lo da por hecho', () async {
    for (final fallo in [0, 401, 429, 500]) {
      status = fallo;
      expect(await registro().register(token('t1')), isFalse, reason: '$fallo');
      expect(await store.registered(), isNull);
    }

    status = 204;
    expect(await registro().register(token('t1')), isTrue);
    expect(await store.registered(), isNotNull);
  });

  test('si el arrendamiento no llega pide reintento sin llamar', () async {
    final ok = await registro(lease: _Ocupado()).register(token('t1'));

    expect(ok, isFalse);
    expect(red.requests, isEmpty);
  });

  test('un fallo al pedir el token no se propaga', () async {
    final ok = await registro().register(() async => throw StateError('x'));

    expect(ok, isFalse);
  });

  test('clear olvida el dispositivo y lo registrado', () async {
    await store.setDeviceId('d1');
    await registro().register(token('t1'));

    await store.clear();

    expect(await store.deviceId(), isEmpty);
    expect(await store.registered(), isNull);
  });
}

class _Ocupado implements CrossIsolateLease {
  @override
  Future<T> run<T>(String name, Future<T> Function() body) async =>
      throw LeaseTimeoutException(name);
}
