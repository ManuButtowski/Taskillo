// Repositorio del timeline (spec 009, T016; contracts/api.md §3, §4 y §6): rutas, cuerpo del
// comentario normalizado con su clave, textos de error y respuestas ilegibles sin volcar el cuerpo.
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/features/social/social_repository.dart';
import 'package:taskillo/features/timeline/timeline_repository.dart';

import '../../support/fake_adapter.dart';

void main() {
  late FakeAdapter adapter;
  late TimelineRepository repo;
  var hayRed = true;

  void preparar(Handler h) {
    adapter = FakeAdapter(h, ajustesPorDefecto: false);
    final dio = Dio(BaseOptions(baseUrl: 'http://api.test/api/v1'))
      ..httpClientAdapter = adapter;
    repo = TimelineRepository(dio: dio, hayRed: () async => hayRed);
  }

  setUp(() => hayRed = true);

  Matcher error(String code, String message) => isA<SocialException>()
      .having((e) => e.code, 'code', code)
      .having((e) => e.message, 'message', message);

  test('rutas de me gusta, comentarios, ocultar y borrar', () async {
    preparar((o) async {
      if (o.path.endsWith('/like')) {
        return json(200, {'liked': o.method == 'PUT', 'likeCount': 1});
      }
      return ResponseBody.fromString('', 204);
    });
    await repo.setLike('p/1', liked: true);
    await repo.setLike('p1', liked: false);
    await repo.hide('p1');
    await repo.deleteComment('p1', 'c1');
    expect(
      [for (final r in adapter.requests) '${r.method} ${r.path}'],
      [
        'PUT /posts/p%2F1/like',
        'DELETE /posts/p1/like',
        'POST /posts/p1/hide',
        'DELETE /posts/p1/comments/c1',
      ],
    );
  });

  test('el comentario va normalizado y con su clave', () async {
    preparar(
      (o) async => json(201, {
        'comment': {
          'commentId': 'c1',
          'author': {'username': 'ana', 'displayName': 'Ana', 'isMe': true},
          'body': 'a\nb',
          'createdAt': '2026-12-17T09:00:00.000Z',
          'canDelete': true,
        },
      }),
    );
    await repo.addComment('p1', clientId: 'k1', body: '  a\r\nb\u202E  ');
    final r = adapter.requests.single;
    final cuerpo =
        (r.data is String ? jsonDecode(r.data as String) : r.data) as Map;
    expect(cuerpo, {'clientId': 'k1', 'body': 'a\nb'});
  });

  test('un comentario sin nada visible no llama a la API', () async {
    preparar((o) async => fail('no debe llamar'));
    await expectLater(
      repo.addComment('p1', clientId: 'k1', body: ' \u200B\r\n '),
      throwsA(
        error(
          'validation_error',
          'El comentario debe tener entre 1 y 500 caracteres.',
        ),
      ),
    );
    expect(adapter.requests, isEmpty);
  });

  group('textos de §6', () {
    test('404: la publicación ya no está', () async {
      preparar((o) async => json(404, errorJson('not_found')));
      await expectLater(
        repo.post('p1'),
        throwsA(error('not_found', 'Esta publicación ya no está disponible.')),
      );
    });

    test('lo social apagado', () async {
      preparar((o) async => json(403, errorJson('social_disabled')));
      await expectLater(
        repo.timeline(),
        throwsA(
          error(
            'social_disabled',
            'Activa lo social en Privacidad para usar esta función.',
          ),
        ),
      );
    });

    test('muchos comentarios seguidos', () async {
      preparar((o) async => json(429, errorJson('rate_limited')));
      await expectLater(
        repo.addComment('p1', clientId: 'k', body: 'hola'),
        throwsA(
          error(
            'rate_limited',
            'Has escrito muchos comentarios seguidos. Espera un momento.',
          ),
        ),
      );
    });

    test('sin red: leer y actuar tienen textos distintos', () async {
      hayRed = false;
      preparar(
        (o) async => throw DioException(
          requestOptions: o,
          type: DioExceptionType.connectionError,
        ),
      );
      await expectLater(
        repo.timeline(),
        throwsA(
          error(
            'network',
            'Sin conexión. El timeline no se guarda en el dispositivo.',
          ),
        ),
      );
      await expectLater(
        repo.setLike('p1', liked: true),
        throwsA(error('network', 'Necesitas conexión para esto.')),
      );
    });
  });

  // Guardia del modelo generado: `photo` es anulable (antes salía obligatorio y
  // no nulo por un `allOf` del contrato; lo vigila también contrato.test.ts).
  test('una publicación sin foto se lee (photo null)', () async {
    preparar(
      (o) async => json(200, {
        'post': {
          'postId': 'p1',
          'author': {'userId': 'u', 'username': 'beto', 'displayName': 'Beto'},
          'taskTitle': 'Correr',
          'groupName': null,
          'colorHex': null,
          'completedAt': '2026-12-17T07:42:10.123Z',
          'completedOn': '2026-12-17',
          'publishedAt': '2026-12-17T07:42:12.000Z',
          'comment': null,
          'photo': null,
          'likeCount': 0,
          'likedByMe': false,
          'commentCount': 0,
          'isMine': true,
        },
      }),
    );
    final post = await repo.post('p1');
    expect(post.photo, isNull);
  });

  test(
    'una respuesta con un campo de más es un error genérico, no un fallo',
    () async {
      preparar(
        (o) async =>
            json(200, {'items': <Object?>[], 'nextCursor': null, 'nota': 'x'}),
      );
      await expectLater(
        repo.timeline(),
        throwsA(
          isA<SocialException>().having((e) => e.code, 'code', 'unknown'),
        ),
      );
    },
  );
}
