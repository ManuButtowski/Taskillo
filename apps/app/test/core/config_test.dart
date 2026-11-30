import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/core/config.dart';

void main() {
  group('validarApiBaseUrl en release', () {
    void acepta(String url) =>
        expect(() => validarApiBaseUrl(url, release: true), returnsNormally,
            reason: url);
    void rechaza(String url) => expect(
        () => validarApiBaseUrl(url, release: true), throwsA(isA<StateError>()),
        reason: url);

    test('acepta https en cualquier host', () {
      acepta('https://api.taskillo.app');
      acepta('https://api.taskillo.app:8443');
    });

    test('acepta http solo contra localhost y 127.0.0.1', () {
      acepta('http://localhost:3000');
      acepta('http://127.0.0.1:3000');
    });

    test('esquema y host sin distinguir mayúsculas (Uri los normaliza)', () {
      acepta('HTTP://LOCALHOST:3000');
      acepta('HTTPS://API.TASKILLO.APP');
    });

    test('rechaza http contra cualquier otro host, 10.0.2.2 incluido', () {
      rechaza('http://api.taskillo.app');
      rechaza('http://10.0.2.2:3000');
      rechaza('http://192.168.1.20:3000');
      // Un host que solo empieza como uno permitido no vale.
      rechaza('http://localhost.evil.com');
      rechaza('http://127.0.0.1.evil.com');
      rechaza('http://localhost@evil.com');
    });

    test('rechaza otros esquemas y URLs sin host', () {
      rechaza('ftp://api.taskillo.app');
      rechaza('api.taskillo.app');
      rechaza('');
    });

    test('el mensaje explica qué hacer y no incluye la URL', () {
      try {
        validarApiBaseUrl('http://usuario:secreto@api.taskillo.app',
            release: true);
        fail('debía lanzar');
      } on StateError catch (e) {
        expect(e.message, contains('API_BASE_URL'));
        expect(e.message, contains('https'));
        expect(e.message, isNot(contains('secreto')));
      }
    });
  });

  group('validarApiBaseUrl en debug', () {
    void acepta(String url) =>
        expect(() => validarApiBaseUrl(url, release: false), returnsNormally,
            reason: url);

    test('acepta http contra localhost, 127.0.0.1 y 10.0.2.2 (emulador)', () {
      acepta('http://localhost:3000');
      acepta('http://127.0.0.1:3000');
      acepta('http://10.0.2.2:3000');
    });

    test('acepta https', () => acepta('https://api.taskillo.app'));

    test('sigue rechazando una URL sin esquema válido', () {
      expect(() => validarApiBaseUrl('api.taskillo.app', release: false),
          throwsA(isA<StateError>()));
    });
  });
}
