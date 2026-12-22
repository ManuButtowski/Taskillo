import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:taskillo/core/token_store.dart';

typedef Handler = Future<ResponseBody> Function(RequestOptions options);

/// Adaptador de dio simulado: registra las peticiones y responde con [handler].
class FakeAdapter implements HttpClientAdapter {
  /// [ajustesPorDefecto]: tras iniciar sesión la app pide `GET /me/gamification`
  /// (spec 007); si el test no lo ejerce, el adaptador contesta un cuerpo válido
  /// (tope 20, sin metas) para no dejar errores en el registro. Los tests que
  /// prueban esa ruta pasan `false` y la responden ellos.
  FakeAdapter(this.handler, {this.ajustesPorDefecto = true});

  Handler handler;
  final bool ajustesPorDefecto;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    requests.add(options);
    if (ajustesPorDefecto &&
        options.method == 'GET' &&
        options.path.endsWith('/me/gamification')) {
      return Future.value(
        json(200, {'dailyCupCap': 20, 'streakGoals': <Object?>[]}),
      );
    }
    return handler(options);
  }

  @override
  void close({bool force = false}) {}

  Iterable<RequestOptions> to(String path) =>
      requests.where((r) => r.path.endsWith(path));
}

ResponseBody json(int status, Object body) => ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );

Map<String, Object> tokensJson(String access, String refresh) => {
      'accessToken': access,
      'refreshToken': refresh,
      'expiresIn': 900,
    };

Map<String, Object> errorJson(String code) => {
      'error': {'code': code, 'message': 'msg'},
    };

Map<String, Object> userJson() => {
      'id': 'u1',
      'email': 'ana@ejemplo.com',
      'username': 'ana',
      'displayName': 'Ana',
      'timezone': 'Europe/Madrid',
      'socialEnabled': false,
      'shareSchedule': false,
      'photosEnabled': false,
    };

class MemoryRefreshStorage implements RefreshTokenStorage {
  MemoryRefreshStorage([this.value]);
  String? value;

  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String token) async => value = token;
  @override
  Future<void> delete() async => value = null;
}
