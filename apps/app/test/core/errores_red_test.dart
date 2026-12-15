import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/core/api_client.dart';
import 'package:taskillo/core/cross_isolate_lease.dart';
import 'package:taskillo/core/errores.dart';
import 'package:taskillo/core/token_store.dart';
import 'package:taskillo/features/auth/auth_repository.dart';

import '../support/fake_adapter.dart';
import '../support/fakes.dart';

AuthRepository _repo(Handler h, {required bool? hayRed}) {
  final dio = crearApiClient(
    baseUrl: 'http://api.test',
    tokens: TokenStore(MemoryRefreshStorage()),
    onSesionCaducada: () {},
    adapter: FakeAdapter(h),
    lease: CrossIsolateLease.none,
  );
  return AuthRepository(
    dio: dio,
    tokens: TokenStore(MemoryRefreshStorage()),
    cache: MemoryProfileCache(),
    device: FakeDeviceInfo(),
    push: MemoryPushStore(),
    hayRed: hayRed == null ? null : () async => hayRed,
  );
}

void main() {
  group('textos de red (deuda 11 de la 001)', () {
    test('sin red y servidor que no responde tienen textos distintos', () {
      final sinRed = textoDeError(const AuthException('network', 'x'));
      final sinRespuesta = textoDeError(const AuthException('unreachable', 'x'));
      expect(sinRed, 'No hay conexión a internet.');
      expect(sinRespuesta, 'No se puede contactar con el servidor.');
    });

    test('ambos son reintentables', () {
      expect(esReintentable(const AuthException('network', 'x')), isTrue);
      expect(esReintentable(const AuthException('unreachable', 'x')), isTrue);
    });
  });

  group('AuthRepository distingue sin red de servidor que no responde', () {
    Handler caida(DioExceptionType tipo) => (o) async =>
        throw DioException(requestOptions: o, type: tipo);

    test('sin respuesta y sin red: network', () async {
      final repo = _repo(
        caida(DioExceptionType.connectionError),
        hayRed: false,
      );
      await expectLater(
        repo.login(email: 'a@b.com', password: 'x'),
        throwsA(isA<AuthException>().having((e) => e.code, 'code', 'network')),
      );
    });

    test('sin respuesta y con red: unreachable', () async {
      for (final t in [
        DioExceptionType.connectionError,
        DioExceptionType.connectionTimeout,
        DioExceptionType.receiveTimeout,
      ]) {
        final repo = _repo(caida(t), hayRed: true);
        await expectLater(
          repo.login(email: 'a@b.com', password: 'x'),
          throwsA(
            isA<AuthException>().having((e) => e.code, 'code', 'unreachable'),
          ),
          reason: '$t',
        );
      }
    });

    test('sin comprobador de red se queda en network', () async {
      final repo = _repo(caida(DioExceptionType.connectionError), hayRed: null);
      await expectLater(
        repo.login(email: 'a@b.com', password: 'x'),
        throwsA(isA<AuthException>().having((e) => e.code, 'code', 'network')),
      );
    });
  });
}
