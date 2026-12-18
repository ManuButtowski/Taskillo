// Providers del timeline (spec 009, T016; research R9; FR-013) con los providers reales: solo se
// sustituyen el adaptador HTTP, las preferencias, la base, la red y la sesión. Comprueba el cambio de
// cuenta sin reiniciar (con la anterior cargada, la nueva cargando y la nueva en error: nada de la
// anterior), sin red (error y ningún dato antiguo), que nada llega al disco, el me gusta optimista, la
// renovación de la foto (una vez), el borrador por publicación y la publicación elegida.
import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taskillo/core/cross_isolate_lease.dart';
import 'package:taskillo/core/fallo_de_red.dart';
import 'package:taskillo/core/token_store.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/features/auth/auth_providers.dart';
import 'package:taskillo/features/social/social_repository.dart';
import 'package:taskillo/features/timeline/timeline_providers.dart';

import '../../support/fake_adapter.dart';

class _Sesion extends SessionController {
  _Sesion(this.user);
  final User user;

  @override
  SessionState build() => SessionActive(user);

  void cambiar(User u) => state = SessionActive(u);
  void salir() => state = const SessionAnonymous();
}

User _usuario(String id) =>
    User.fromJson({...userJson(), 'id': id, 'socialEnabled': true});

Map<String, Object?> _post(
  String id, {
  String autor = 'beto',
  int likes = 0,
  bool liked = false,
  String? foto,
}) => {
  'postId': id,
  'author': {
    'userId': '00000000-0000-4000-8000-0000000000b0',
    'username': autor,
    'displayName': autor,
  },
  'taskTitle': 'Tarea de $autor',
  'groupName': 'Deporte',
  'colorHex': '#22C55E',
  'completedAt': '2026-12-17T07:42:10.123Z',
  'completedOn': '2026-12-17',
  'publishedAt': '2026-12-17T07:42:12.000Z',
  'comment': null,
  'photo': foto == null
      ? null
      : {'url': foto, 'expiresAt': '2026-12-17T08:47:12.000Z'},
  'likeCount': likes,
  'likedByMe': liked,
  'commentCount': 0,
  'isMine': false,
};

Map<String, Object?> _pagina(
  List<Map<String, Object?>> items, {
  String? next,
}) => {'items': items, 'nextCursor': next};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeAdapter adapter;
  late SharedPreferences prefs;
  late AppDatabase db;
  var hayRed = true;

  setUp(() async {
    SharedPreferences.setMockInitialValues({'otra': 'cosa'});
    prefs = await SharedPreferences.getInstance();
    db = AppDatabase(NativeDatabase.memory());
    hayRed = true;
  });
  tearDown(() => db.close());

  ProviderContainer contenedor(Handler handler, {String usuario = 'u1'}) {
    adapter = FakeAdapter(handler, ajustesPorDefecto: false);
    final c = ProviderContainer(
      overrides: [
        httpAdapterProvider.overrideWithValue(adapter),
        tokenStoreProvider.overrideWithValue(
          TokenStore(MemoryRefreshStorage('R1')),
        ),
        crossIsolateLeaseProvider.overrideWithValue(CrossIsolateLease.none),
        sharedPreferencesProvider.overrideWithValue(prefs),
        appDatabaseProvider.overrideWithValue(db),
        hayRedProvider.overrideWithValue(() async => hayRed),
        sessionProvider.overrideWith(() => _Sesion(_usuario(usuario))),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  _Sesion sesion(ProviderContainer c) =>
      c.read(sessionProvider.notifier) as _Sesion;

  Future<T> valor<T>(ProviderContainer c, ProviderListenable<AsyncValue<T>> p) {
    final listo = Completer<T>();
    final sub = c.listen<AsyncValue<T>>(p, (_, v) {
      if (listo.isCompleted) return;
      if (v.hasError && !v.isLoading) {
        listo.completeError(v.error!);
      } else if (v.hasValue && !v.isLoading) {
        listo.complete(v.value as T);
      }
    }, fireImmediately: true);
    return listo.future
        .timeout(const Duration(seconds: 5))
        .whenComplete(sub.close);
  }

  Iterable<RequestOptions> pedidas(String ruta) =>
      adapter.requests.where((r) => r.path.endsWith(ruta));

  test('carga la primera página y acumula la siguiente', () async {
    final c = contenedor((o) async {
      final cursor = o.queryParameters['cursor'];
      return json(
        200,
        cursor == null
            ? _pagina([_post('p1'), _post('p2')], next: 'c2')
            : _pagina([_post('p2'), _post('p3')]),
      );
    });
    final primera = await valor(c, timelineProvider);
    expect(primera.items.map((p) => p.postId), ['p1', 'p2']);
    expect(primera.hasMore, isTrue);

    await c.read(timelineSourceProvider('u1').notifier).loadMore();
    final todo = c.read(timelineProvider).value!;
    expect(todo.items.map((p) => p.postId), ['p1', 'p2', 'p3']);
    expect(todo.hasMore, isFalse);
    expect(pedidas('/timeline').last.queryParameters['cursor'], 'c2');
  });

  group('cambio de cuenta sin reiniciar: nada de la anterior', () {
    test('con la nueva cargando', () async {
      final espera = Completer<void>();
      final c = contenedor((o) async {
        final n = adapter.requests.length;
        if (n > 1) await espera.future;
        return json(200, _pagina([_post(n == 1 ? 'de-u1' : 'de-u2')]));
      });
      expect((await valor(c, timelineProvider)).items.single.postId, 'de-u1');

      sesion(c).cambiar(_usuario('u2'));
      final v = c.read(timelineProvider);
      expect(v.isLoading, isTrue);
      expect(v.hasValue, isFalse, reason: 'ni un dato de u1 mientras carga u2');
      await pumpEventQueue();
      expect(
        // ignore: deprecated_member_use
        c.exists(timelineSourceProvider('u1')),
        isFalse,
        reason: 'la fuente de u1 se desecha',
      );
      expect(c.read(timelineProvider).hasValue, isFalse);

      espera.complete();
      expect((await valor(c, timelineProvider)).items.single.postId, 'de-u2');
    });

    test('con la nueva en error', () async {
      var n = 0;
      final c = contenedor((o) async {
        n++;
        return n == 1
            ? json(200, _pagina([_post('de-u1')]))
            : json(403, errorJson('social_disabled'));
      });
      await valor(c, timelineProvider);

      sesion(c).cambiar(_usuario('u2'));
      await expectLater(
        valor(c, timelineProvider),
        throwsA(isA<SocialException>()),
      );
      final v = c.read(timelineProvider);
      expect(v.hasValue, isFalse);
    });

    test('al cerrar la sesión: error de sesión sin datos', () async {
      final c = contenedor((o) async => json(200, _pagina([_post('de-u1')])));
      await valor(c, timelineProvider);
      sesion(c).salir();
      final v = c.read(timelineProvider);
      expect((v.hasError, v.hasValue), (true, false));
    });
  });

  test(
    'sin red: error con el texto del timeline y ningún dato antiguo',
    () async {
      var red = true;
      final c = contenedor((o) async {
        if (!red) {
          throw DioException(
            requestOptions: o,
            type: DioExceptionType.connectionError,
          );
        }
        return json(200, _pagina([_post('p1')]));
      });
      await valor(c, timelineProvider);
      red = false;
      hayRed = false;
      c.invalidate(timelineSourceProvider('u1'));
      await expectLater(
        valor(c, timelineProvider),
        throwsA(
          isA<SocialException>().having(
            (e) => e.message,
            'message',
            'Sin conexión. El timeline no se guarda en el dispositivo.',
          ),
        ),
      );
      expect(c.read(timelineProvider).hasValue, isFalse);
    },
  );

  test('nada se escribe en SharedPreferences ni en drift', () async {
    Future<Map<String, int>> filas() async => {
      for (final t in db.allTables)
        t.actualTableName: (await db.select(t).get()).length,
    };
    final prefsAntes = {for (final k in prefs.getKeys()) k: prefs.get(k)};
    final filasAntes = await filas();

    final c = contenedor((o) async {
      if (o.path.endsWith('/like')) {
        return json(200, {'liked': true, 'likeCount': 1});
      }
      if (o.path.endsWith('/comments') && o.method == 'POST') {
        return json(201, {
          'comment': {
            'commentId': '00000000-0000-4000-8000-0000000000c1',
            'author': {'username': 'ana', 'displayName': 'Ana', 'isMe': true},
            'body': 'Bien',
            'createdAt': '2026-12-17T09:00:00.000Z',
            'canDelete': true,
          },
        });
      }
      if (o.path.endsWith('/comments')) {
        return json(200, {'items': <Object?>[], 'nextCursor': null});
      }
      if (o.path.endsWith('/posts/p1')) return json(200, {'post': _post('p1')});
      return json(200, _pagina([_post('p1')]));
    });
    await valor(c, timelineProvider);
    await c.read(timelineSourceProvider('u1').notifier).toggleLike('p1');
    c.listen(postProvider('p1'), (_, _) {});
    c.listen(postCommentsProvider('p1'), (_, _) {});
    await valor(c, postProvider('p1'));
    await valor(c, postCommentsProvider('p1'));
    c.read(commentDraftsProvider.notifier).setText('p1', 'Bien');
    await c
        .read(postCommentsSourceProvider((owner: 'u1', postId: 'p1')).notifier)
        .send();

    await prefs.reload();
    expect({for (final k in prefs.getKeys()) k: prefs.get(k)}, prefsAntes);
    expect(await filas(), filasAntes);
  });

  group('me gusta optimista', () {
    test('se ve al instante y se corrige con la respuesta', () async {
      final respuesta = Completer<ResponseBody>();
      final c = contenedor((o) async {
        if (o.path.endsWith('/like')) return respuesta.future;
        return json(200, _pagina([_post('p1', likes: 2)]));
      });
      await valor(c, timelineProvider);
      final f = c.read(timelineSourceProvider('u1').notifier).toggleLike('p1');
      var p = c.read(timelineProvider).value!.items.single;
      expect((p.likedByMe, p.likeCount), (true, 3));
      await pumpEventQueue();
      expect(pedidas('/like').single.method, 'PUT');

      respuesta.complete(json(200, {'liked': true, 'likeCount': 7}));
      await f;
      p = c.read(timelineProvider).value!.items.single;
      expect((p.likedByMe, p.likeCount), (true, 7));
    });

    test('si falla, se deshace', () async {
      final c = contenedor((o) async {
        if (o.path.endsWith('/like')) {
          return json(429, errorJson('rate_limited'));
        }
        return json(200, _pagina([_post('p1', likes: 2, liked: true)]));
      });
      await valor(c, timelineProvider);
      await expectLater(
        c.read(timelineSourceProvider('u1').notifier).toggleLike('p1'),
        throwsA(isA<SocialException>()),
      );
      final p = c.read(timelineProvider).value!.items.single;
      expect((p.likedByMe, p.likeCount), (true, 2));
      expect(pedidas('/like').single.method, 'DELETE');
    });

    test('un 404 quita la publicación', () async {
      final c = contenedor((o) async {
        if (o.path.endsWith('/like')) return json(404, errorJson('not_found'));
        return json(200, _pagina([_post('p1'), _post('p2')]));
      });
      await valor(c, timelineProvider);
      await expectLater(
        c.read(timelineSourceProvider('u1').notifier).toggleLike('p1'),
        throwsA(isA<SocialException>()),
      );
      expect(c.read(timelineProvider).value!.items.map((p) => p.postId), [
        'p2',
      ]);
    });
  });

  test(
    'una foto caducada se renueva una sola vez con GET /posts/{id}',
    () async {
      final c = contenedor((o) async {
        if (o.path.endsWith('/posts/p1')) {
          return json(200, {
            'post': _post('p1', foto: 'https://r2.test/nueva.webp'),
          });
        }
        return json(
          200,
          _pagina([_post('p1', foto: 'https://r2.test/vieja.webp')]),
        );
      });
      await valor(c, timelineProvider);
      final fuente = c.read(timelineSourceProvider('u1').notifier);
      await fuente.renewPhoto('p1');
      await fuente.renewPhoto('p1');
      expect(pedidas('/posts/p1'), hasLength(1));
      expect(
        c.read(timelineProvider).value!.items.single.photo!.url,
        'https://r2.test/nueva.webp',
      );
    },
  );

  group('borrador de comentario por publicación', () {
    test(
      'se conserva si falla, con la misma clave, y se vacía al publicar',
      () async {
        var falla = true;
        final c = contenedor((o) async {
          if (o.method == 'POST') {
            if (falla) return json(503, errorJson('internal_error'));
            return json(201, {
              'comment': {
                'commentId': '00000000-0000-4000-8000-0000000000c1',
                'author': {
                  'username': 'ana',
                  'displayName': 'Ana',
                  'isMe': true,
                },
                'body': 'Uno\nDos',
                'createdAt': '2026-12-17T09:00:00.000Z',
                'canDelete': true,
              },
            });
          }
          return json(200, {'items': <Object?>[], 'nextCursor': null});
        });
        final clave = (owner: 'u1', postId: 'p1');
        c.listen(postCommentsProvider('p1'), (_, _) {});
        await valor(c, postCommentsProvider('p1'));
        final borradores = c.read(commentDraftsProvider.notifier);
        borradores.setText('p1', 'Uno\r\nDos');
        borradores.setText('p2', 'otro');
        final fuente = c.read(postCommentsSourceProvider(clave).notifier);

        await expectLater(fuente.send(), throwsA(isA<SocialException>()));
        expect(c.read(commentDraftsProvider)['p1']!.text, 'Uno\r\nDos');

        falla = false;
        await fuente.send();
        final posts = pedidas('/comments')
            .where((r) => r.method == 'POST')
            .toList();
        final cuerpos = [
          for (final r in posts)
            (r.data is String ? jsonDecode(r.data as String) : r.data) as Map,
        ];
        expect(cuerpos[0]['clientId'], cuerpos[1]['clientId']);
        expect(cuerpos[1]['body'], 'Uno\nDos');
        expect(c.read(commentDraftsProvider).containsKey('p1'), isFalse);
        expect(c.read(commentDraftsProvider)['p2']!.text, 'otro');
        expect(c.read(postCommentsProvider('p1')).value!.items, hasLength(1));
      },
    );

    test('se pierde al cambiar de sesión', () async {
      final c = contenedor((o) async => json(200, _pagina([])));
      c.read(commentDraftsProvider.notifier).setText('p1', 'hola');
      sesion(c).cambiar(_usuario('u2'));
      expect(c.read(commentDraftsProvider), isEmpty);
    });
  });

  test('la publicación elegida vuelve a null al cambiar de sesión', () async {
    final c = contenedor((o) async => json(200, _pagina([])));
    c.read(selectedPostProvider.notifier).select('p1');
    expect(c.read(selectedPostProvider), 'p1');
    sesion(c).cambiar(_usuario('u2'));
    expect(c.read(selectedPostProvider), isNull);
  });
}
