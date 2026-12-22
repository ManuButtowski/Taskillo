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

  // Spec 009, T034 (punto 2): una renovación por URL, no por publicación.
  group('renovación de la foto caducada (una por URL)', () {
    test(
      'renovada y caducada otra vez la nueva URL: se renueva otra vez',
      () async {
        var n = 0;
        final c = contenedor((o) async {
          if (o.path.endsWith('/posts/p1')) {
            n++;
            return json(200, {
              'post': _post('p1', foto: 'https://r2.test/v$n.webp'),
            });
          }
          return json(
            200,
            _pagina([_post('p1', foto: 'https://r2.test/v0.webp')]),
          );
        });
        await valor(c, timelineProvider);
        final fuente = c.read(timelineSourceProvider('u1').notifier);
        await fuente.renewPhoto('p1');
        expect(
          c.read(timelineProvider).value!.items.single.photo!.url,
          'https://r2.test/v1.webp',
        );
        await fuente.renewPhoto('p1');
        expect(pedidas('/posts/p1'), hasLength(2));
        expect(
          c.read(timelineProvider).value!.items.single.photo!.url,
          'https://r2.test/v2.webp',
        );
      },
    );

    test('la misma URL que falla dos veces: una sola renovación', () async {
      final c = contenedor((o) async {
        if (o.path.endsWith('/posts/p1')) {
          return json(200, {
            'post': _post('p1', foto: 'https://r2.test/igual.webp'),
          });
        }
        return json(
          200,
          _pagina([_post('p1', foto: 'https://r2.test/igual.webp')]),
        );
      });
      await valor(c, timelineProvider);
      final fuente = c.read(timelineSourceProvider('u1').notifier);
      await fuente.renewPhoto('p1');
      await fuente.renewPhoto('p1');
      await fuente.renewPhoto('p1');
      expect(pedidas('/posts/p1'), hasLength(1));
    });

    test('en el detalle, la misma regla', () async {
      var n = 0;
      final c = contenedor((o) async {
        n++;
        return json(200, {
          'post': _post(
            'p1',
            foto: n <= 2
                ? 'https://r2.test/v$n.webp'
                : 'https://r2.test/v2.webp',
          ),
        });
      });
      c.listen(postProvider('p1'), (_, _) {});
      await valor(c, postProvider('p1'));
      final fuente = c.read(
        postSourceProvider((owner: 'u1', postId: 'p1')).notifier,
      );
      await fuente.renewPhoto(); // v1 → v2
      await fuente.renewPhoto(); // v2 → v2 (la misma)
      await fuente.renewPhoto(); // v2 ya renovada: nada
      expect(pedidas('/posts/p1'), hasLength(3));
    });
  });

  // Spec 009, T034 (punto 3): mientras hay un me gusta en vuelo para una
  // publicación, los toques siguientes se ignoran.
  group('me gusta serializado', () {
    test('dos toques seguidos en el timeline: una sola petición', () async {
      final respuesta = Completer<ResponseBody>();
      final c = contenedor((o) async {
        if (o.path.endsWith('/like')) return respuesta.future;
        return json(200, _pagina([_post('p1', likes: 2)]));
      });
      await valor(c, timelineProvider);
      final fuente = c.read(timelineSourceProvider('u1').notifier);
      final a = fuente.toggleLike('p1');
      final b = fuente.toggleLike('p1');
      await pumpEventQueue();
      expect(pedidas('/like'), hasLength(1));
      respuesta.complete(json(200, {'liked': true, 'likeCount': 3}));
      await Future.wait([a, b]);
      final p = c.read(timelineProvider).value!.items.single;
      expect((p.likedByMe, p.likeCount), (true, 3));
      // Terminada la petición, se puede volver a tocar.
      final otra = Completer<ResponseBody>();
      adapter.handler = (o) async => otra.future;
      final d = fuente.toggleLike('p1');
      await pumpEventQueue();
      expect(pedidas('/like'), hasLength(2));
      otra.complete(json(200, {'liked': false, 'likeCount': 2}));
      await d;
    });

    test('dos toques seguidos en el detalle: una sola petición', () async {
      final respuesta = Completer<ResponseBody>();
      final c = contenedor((o) async {
        if (o.path.endsWith('/like')) return respuesta.future;
        return json(200, {'post': _post('p1', likes: 2)});
      });
      c.listen(postProvider('p1'), (_, _) {});
      await valor(c, postProvider('p1'));
      final fuente = c.read(
        postSourceProvider((owner: 'u1', postId: 'p1')).notifier,
      );
      final a = fuente.toggleLike();
      final b = fuente.toggleLike();
      await pumpEventQueue();
      expect(pedidas('/like'), hasLength(1));
      respuesta.complete(json(200, {'liked': true, 'likeCount': 3}));
      await Future.wait([a, b]);
      final p = c.read(postProvider('p1')).value!;
      expect((p.likedByMe, p.likeCount), (true, 3));
    });
  });

  // Spec 009, T034 (punto 1): con el detalle desechado y la petición en vuelo,
  // el futuro termina (o propaga el error original), nunca UnmountedRefException.
  group('detalle desechado con la petición en vuelo', () {
    late void Function() desechar;

    Future<(ProviderContainer, Completer<ResponseBody>)> montar() async {
      final respuesta = Completer<ResponseBody>();
      final c = contenedor((o) async {
        if (o.path.endsWith('/like') || o.method == 'DELETE') {
          return respuesta.future;
        }
        if (o.path.endsWith('/comments')) {
          return json(200, {'items': <Object?>[], 'nextCursor': null});
        }
        return json(200, {'post': _post('p1')});
      });
      final sub = c.listen(postProvider('p1'), (_, _) {});
      final sub2 = c.listen(postCommentsProvider('p1'), (_, _) {});
      await valor(c, postProvider('p1'));
      await valor(c, postCommentsProvider('p1'));
      // Cerrar la pantalla: sin oyentes, las fuentes autoDispose se desechan.
      desechar = () {
        sub.close();
        sub2.close();
      };
      return (c, respuesta);
    }

    test('toggleLike con respuesta buena', () async {
      final (c, respuesta) = await montar();
      final f = c
          .read(postSourceProvider((owner: 'u1', postId: 'p1')).notifier)
          .toggleLike();
      await pumpEventQueue();
      desechar();
      await pumpEventQueue();
      expect(
        // ignore: deprecated_member_use
        c.exists(postSourceProvider((owner: 'u1', postId: 'p1'))),
        isFalse,
      );
      respuesta.complete(json(200, {'liked': true, 'likeCount': 1}));
      await expectLater(f, completes);
    });

    test('toggleLike con error: propaga el SocialException original', () async {
      final (c, respuesta) = await montar();
      final f = c
          .read(postSourceProvider((owner: 'u1', postId: 'p1')).notifier)
          .toggleLike();
      await pumpEventQueue();
      desechar();
      await pumpEventQueue();
      expect(
        // ignore: deprecated_member_use
        c.exists(postSourceProvider((owner: 'u1', postId: 'p1'))),
        isFalse,
      );
      respuesta.complete(json(429, errorJson('rate_limited')));
      await expectLater(f, throwsA(isA<SocialException>()));
    });

    test('borrar un comentario', () async {
      final (c, respuesta) = await montar();
      final f = c
          .read(
            postCommentsSourceProvider((owner: 'u1', postId: 'p1')).notifier,
          )
          .delete('c1');
      await pumpEventQueue();
      desechar();
      await pumpEventQueue();
      respuesta.complete(ResponseBody.fromString('', 204));
      await expectLater(f, completes);
    });
  });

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

    // Spec 009, T034 (punto 4): la clave se reutiliza solo para el mismo
    // texto normalizado; si el texto cambia tras un intento, otra clave.
    test('clientId: el mismo en el reintento sin editar, otro si cambia el '
        'texto', () async {
      var falla = true;
      final c = contenedor((o) async {
        if (o.method == 'POST') {
          if (falla) {
            throw DioException(
              requestOptions: o,
              type: DioExceptionType.receiveTimeout,
            );
          }
          return json(201, {
            'comment': {
              'commentId': '00000000-0000-4000-8000-0000000000c1',
              'author': {'username': 'ana', 'displayName': 'Ana', 'isMe': true},
              'body': 'Dos',
              'createdAt': '2026-12-17T09:00:00.000Z',
              'canDelete': true,
            },
          });
        }
        return json(200, {'items': <Object?>[], 'nextCursor': null});
      });
      c.listen(postCommentsProvider('p1'), (_, _) {});
      await valor(c, postCommentsProvider('p1'));
      final borradores = c.read(commentDraftsProvider.notifier);
      final fuente = c.read(
        postCommentsSourceProvider((owner: 'u1', postId: 'p1')).notifier,
      );
      List<String> claves() => [
        for (final r in pedidas('/comments').where((r) => r.method == 'POST'))
          ((r.data is String ? jsonDecode(r.data as String) : r.data)
                  as Map)['clientId']
              as String,
      ];

      borradores.setText('p1', 'Uno');
      await expectLater(fuente.send(), throwsA(isA<SocialException>()));
      await expectLater(fuente.send(), throwsA(isA<SocialException>()));
      // Solo espacios alrededor: el mismo texto normalizado.
      borradores.setText('p1', '  Uno ');
      await expectLater(fuente.send(), throwsA(isA<SocialException>()));
      borradores.setText('p1', 'Dos');
      falla = false;
      await fuente.send();
      final k = claves();
      expect(k, hasLength(4));
      expect(k[1], k[0], reason: 'reintento sin editar');
      expect(k[2], k[0], reason: 'mismo texto normalizado');
      expect(k[3], isNot(k[0]), reason: 'el texto cambió');
      // Tras enviarlo bien, el borrador siguiente lleva otra clave.
      expect(borradores.draftOf('p1').clientId, isNot(k[3]));
    });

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
