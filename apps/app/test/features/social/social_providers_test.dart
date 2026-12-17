// Providers sociales (spec 008, T018; research R6) con los providers reales: solo se sustituyen
// el adaptador HTTP, las preferencias, el reloj, la red y la sesión. Comprueban el ancla del
// ranking (hoy en la zona del perfil), la copia de la sesión actual, el uso de la copia sin red,
// su borrado y que el cuadrante y el desglose nunca llegan al disco.
import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/core/cross_isolate_lease.dart';
import 'package:taskillo/core/fallo_de_red.dart';
import 'package:taskillo/core/token_store.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/auth/auth_providers.dart';
import 'package:taskillo/features/social/social_cache.dart';
import 'package:taskillo/features/social/social_providers.dart';
import 'package:taskillo/features/social/social_navigation.dart';
import 'package:taskillo/features/social/social_repository.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';

import '../../support/fake_adapter.dart';

class _Sesion extends SessionController {
  _Sesion(this.user);

  final User user;

  @override
  SessionState build() => SessionActive(user);

  void cambiar(User u) => state = SessionActive(u);
  void salir() => state = const SessionAnonymous();
}

User _usuario(
  String id, {
  String zona = 'Pacific/Pago_Pago',
  bool social = true,
}) => User.fromJson({
  ...userJson(),
  'id': id,
  'timezone': zona,
  'socialEnabled': social,
});

Map<String, Object?> _amigos(List<String> nombres, {int entrantes = 0}) => {
  'friends': [
    for (final (i, n) in nombres.indexed)
      {
        'userId': '00000000-0000-4000-8000-00000000000$i',
        'username': n,
        'displayName': n,
        'sharesSchedule': true,
      },
  ],
  'incoming': [
    for (var i = 0; i < entrantes; i++)
      {
        'userId': '00000000-0000-4000-9000-00000000000$i',
        'username': 'e$i',
        'displayName': 'E$i',
        'sentAt': '2031-03-01T10:00:00.000Z',
      },
  ],
  'outgoing': <Object?>[],
};

Map<String, Object?> _ranking(
  String period,
  String from,
  String to, {
  int cups = 4,
}) => {
  'period': period,
  'from': from,
  'to': to,
  'lateDays': 7,
  'entries': [
    {
      'userId': '00000000-0000-4000-8000-0000000000aa',
      'username': 'ana',
      'displayName': 'Ana',
      'isMe': true,
      'position': 1,
      'cups': cups,
      'currentStreak': 1,
    },
  ],
};

const _amigo = '00000000-0000-4000-8000-000000000001';

void main() {
  setUpAll(initTimeZones);

  late SharedPreferences prefs;
  late FakeAdapter adapter;
  late DateTime ahora;
  var hayRed = true;

  // 05:00 UTC del 2 de marzo de 2031 = 18:00 del 1 de marzo en Pago Pago
  // (UTC-11): lejos de la fecha real y con un día distinto del de UTC.
  final hoyPagoPago = LocalDate(2031, 3, 1);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    ahora = DateTime.utc(2031, 3, 2, 5);
    hayRed = true;
  });

  /// Responde al refresco del token y, para lo demás, con [rutas] por
  /// sufijo de ruta (o 204 sin cuerpo).
  Handler servidor(Map<String, Object? Function(RequestOptions)> rutas) =>
      (o) async {
        if (o.path.endsWith('/auth/refresh')) {
          return json(200, {'tokens': tokensJson('A1', 'R1')});
        }
        for (final MapEntry(key: ruta, value: cuerpo) in rutas.entries) {
          if (o.path.endsWith(ruta)) {
            final c = cuerpo(o);
            if (c is ResponseBody) return c;
            return json(200, c!);
          }
        }
        return ResponseBody.fromString('', 204);
      };

  Handler sinRed() =>
      (o) async => throw DioException.connectionError(
        requestOptions: o,
        reason: 'sin red',
      );

  ProviderContainer contenedor(Handler handler, {User? usuario}) {
    adapter = FakeAdapter(handler, ajustesPorDefecto: false);
    final c = ProviderContainer(
      overrides: [
        httpAdapterProvider.overrideWithValue(adapter),
        tokenStoreProvider.overrideWithValue(
          TokenStore(MemoryRefreshStorage('R1')),
        ),
        crossIsolateLeaseProvider.overrideWithValue(CrossIsolateLease.none),
        sharedPreferencesProvider.overrideWithValue(prefs),
        clockProvider.overrideWithValue(() => ahora),
        hayRedProvider.overrideWithValue(() async => hayRed),
        sessionProvider.overrideWith(() => _Sesion(usuario ?? _usuario('u1'))),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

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

  Map<String, Object?>? copia() {
    final t = prefs.getString(kSocialCacheKey);
    return t == null ? null : jsonDecode(t) as Map<String, Object?>;
  }

  // Guardia del cableado: el ranking pide el día de hoy en la zona del perfil
  // con el reloj de la app (un "hoy" fijo, en UTC o del reloj del dispositivo
  // no pasaría), y el ancla se mueve por periodos desde ahí.
  // cableado: rankingAnchorProvider friendRankingSourceProvider currentDayProvider
  group('ancla del ranking', () {
    test('pide la fecha de hoy en la zona del perfil', () async {
      final c = contenedor(
        servidor({
          '/friends/ranking': (o) =>
              _ranking('week', '2031-02-24', '2031-03-02'),
        }),
      );

      expect(c.read(rankingAnchorProvider(RankingPeriod.week)), hoyPagoPago);
      final r = await valor(c, friendRankingProvider(RankingPeriod.week));

      expect(r.stale, isFalse);
      expect(pedidas('/friends/ranking').single.queryParameters, {
        'period': 'week',
        'date': '2031-03-01',
      });
    });

    test(
      'anterior y siguiente mueven el ancla un periodo, sin pasar de hoy',
      () {
        final c = contenedor(servidor({}));
        final semana = c.read(
          rankingOffsetProvider(RankingPeriod.week).notifier,
        );
        final mes = c.read(rankingOffsetProvider(RankingPeriod.month).notifier);
        final anio = c.read(rankingOffsetProvider(RankingPeriod.year).notifier);

        semana.previous();
        mes.previous();
        anio
          ..previous()
          ..previous();
        expect(
          c.read(rankingAnchorProvider(RankingPeriod.week)),
          LocalDate(2031, 2, 22),
        );
        expect(
          c.read(rankingAnchorProvider(RankingPeriod.month)),
          LocalDate(2031, 2, 1),
        );
        expect(
          c.read(rankingAnchorProvider(RankingPeriod.year)),
          LocalDate(2029, 1, 1),
        );

        semana
          ..next()
          ..next();
        expect(c.read(rankingOffsetProvider(RankingPeriod.week)), 0);
        expect(c.read(rankingAnchorProvider(RankingPeriod.week)), hoyPagoPago);
      },
    );

    test('el mes anterior de un 31 es el mes anterior, no dos atrás', () {
      expect(
        periodAnchor(LocalDate(2031, 3, 31), RankingPeriod.month, -1),
        LocalDate(2031, 2, 1),
      );
      expect(
        periodAnchor(LocalDate(2031, 1, 15), RankingPeriod.month, -1),
        LocalDate(2030, 12, 1),
      );
      expect(
        periodAnchor(LocalDate(2031, 1, 15), RankingPeriod.week, 0),
        LocalDate(2031, 1, 15),
      );
    });
  });

  // Guardia del cableado: la copia que se lee y se escribe es la de la sesión
  // actual y lleva la fecha del reloj de la app.
  // cableado: friendsListSourceProvider socialSessionProvider socialCacheProvider
  group('copia de la sesión actual', () {
    test(
      'con red guarda la lista de la sesión con la fecha del reloj de la app',
      () async {
        final c = contenedor(
          servidor({
            '/friends': (o) => _amigos(['bea']),
          }),
        );

        final r = await valor(c, friendsListProvider);

        expect((r.stale, r.data.friends.single.username), (false, 'bea'));
        expect(copia()!['ownerUserId'], 'u1');
        expect(
          (copia()!['friends']! as Map)['savedAt'],
          ahora.toIso8601String(),
        );
        expect(c.read(socialCacheProvider).readFriends('u1')!.savedAt, ahora);
        expect(c.read(socialSessionProvider), (userId: 'u1', enabled: true));
      },
    );

    test(
      'sin red lee la copia de esta sesión, caducada y con su fecha',
      () async {
        final c = contenedor(
          servidor({
            '/friends': (o) => _amigos(['bea']),
          }),
        );
        await valor(c, friendsListProvider);
        final guardada = ahora;
        ahora = ahora.add(const Duration(days: 2));
        hayRed = false;
        adapter.handler = sinRed();

        c.invalidate(friendsListSourceProvider);
        final r = await valor(c, friendsListProvider);

        expect(r.stale, isTrue);
        expect(r.savedAt, guardada);
        expect(r.data.friends.single.username, 'bea');
      },
    );

    test(
      'otra cuenta en el mismo equipo no ve la copia de la anterior',
      () async {
        final primera = contenedor(
          servidor({
            '/friends': (o) => _amigos(['bea']),
          }),
        );
        await valor(primera, friendsListProvider);
        expect(copia(), isNotNull);

        hayRed = false;
        final otra = contenedor(sinRed(), usuario: _usuario('u2'));
        await expectLater(
          valor(otra, friendsListProvider),
          throwsA(
            isA<SocialException>().having((e) => e.offline, 'offline', isTrue),
          ),
        );
        expect(copia(), isNull);
      },
    );

    test(
      'al cambiar de cuenta en la misma app, la lista es la de la nueva',
      () async {
        var nueva = false;
        final c = contenedor(
          servidor({
            '/friends': (o) => _amigos([if (nueva) 'carla' else 'bea']),
          }),
        );
        await valor(c, friendsListProvider);
        nueva = true;
        (c.read(sessionProvider.notifier) as _Sesion).cambiar(_usuario('u2'));

        final r = await valor(c, friendsListProvider);

        expect(r.data.friends.single.username, 'carla');
        expect(copia()!['ownerUserId'], 'u2');
      },
    );
  });

  // Guardia (QA de cierre 008, hallazgo 1): al salir de la sesión o cambiar de
  // cuenta sin reiniciar la app, nada de lo social de la cuenta anterior queda
  // a la vista, ni mientras la nueva carga ni si su petición falla (Riverpod
  // conserva el valor anterior en AsyncLoading y AsyncError). Mirar solo el
  // estado final tras cargar no lo detecta.
  // cableado: selectedFriendProvider
  group('cambio de cuenta sin reiniciar la app', () {
    late String cuenta;

    ProviderContainer montar() {
      cuenta = 'u1';
      return contenedor(
        servidor({
          '/friends/ranking': (o) => cuenta == 'u1'
              ? _ranking('week', '2031-02-24', '2031-03-02', cups: 9)
              : json(500, errorJson('internal_error')),
          '/friends': (o) => cuenta == 'u1'
              ? _amigos(['bea_de_u1'], entrantes: 3)
              : json(500, errorJson('internal_error')),
        }),
      );
    }

    /// Nada de lo social de u1 a la vista en [momento].
    void sinNadaDeU1(ProviderContainer c, String momento) {
      final lista = c.read(friendsListProvider);
      final rk = c.read(friendRankingProvider(RankingPeriod.week));
      expect(lista.value, isNull, reason: 'lista $momento: $lista');
      expect(rk.value, isNull, reason: 'ranking $momento: $rk');
      expect(c.read(incomingRequestsCountProvider), 0, reason: momento);
    }

    test(
      'tras salir, mientras la nueva carga y si su petición falla',
      () async {
        final c = montar();
        c.listen(friendsListProvider, (_, _) {});
        c.listen(incomingRequestsCountProvider, (_, _) {});
        c.listen(friendRankingProvider(RankingPeriod.week), (_, _) {});
        await valor(c, friendsListProvider);
        await valor(c, friendRankingProvider(RankingPeriod.week));
        expect(c.read(incomingRequestsCountProvider), 3);

        final s = c.read(sessionProvider.notifier) as _Sesion;
        s.salir();
        await Future<void>.delayed(Duration.zero);
        sinNadaDeU1(c, 'sin sesión');

        // La cuenta nueva espera a la red…
        cuenta = 'u2';
        final retenida = Completer<void>();
        final previo = adapter.handler;
        adapter.handler = (o) async {
          await retenida.future;
          return previo(o);
        };
        s.cambiar(_usuario('u2'));
        await Future<void>.delayed(Duration.zero);
        sinNadaDeU1(c, 'u2 cargando');

        // …y la red falla.
        retenida.complete();
        await expectLater(valor(c, friendsListProvider), throwsA(anything));
        await expectLater(
          valor(c, friendRankingProvider(RankingPeriod.week)),
          throwsA(anything),
        );
        sinNadaDeU1(c, 'u2 tras el fallo');
      },
    );

    test('el amigo abierto en la columna derecha no pasa a otra cuenta', () {
      final c = montar();
      c.read(selectedFriendProvider.notifier).select(_amigo);
      final s = c.read(sessionProvider.notifier) as _Sesion;
      s.salir();
      expect(c.read(selectedFriendProvider), isNull);
      c.read(selectedFriendProvider.notifier).select(_amigo);
      s.cambiar(_usuario('u2'));
      expect(c.read(selectedFriendProvider), isNull);
    });

    test('cambio directo de cuenta, sin pasar por anónima', () async {
      final c = montar();
      c.listen(friendsListProvider, (_, _) {});
      c.listen(friendRankingProvider(RankingPeriod.week), (_, _) {});
      await valor(c, friendsListProvider);
      await valor(c, friendRankingProvider(RankingPeriod.week));

      cuenta = 'u2';
      (c.read(sessionProvider.notifier) as _Sesion).cambiar(_usuario('u2'));
      await Future<void>.delayed(Duration.zero);
      sinNadaDeU1(c, 'u2 cargando');
      await expectLater(valor(c, friendsListProvider), throwsA(anything));
      sinNadaDeU1(c, 'u2 tras el fallo');
    });
  });

  group('ranking y copia', () {
    test(
      'sin red se ve el del periodo actual, caducado; uno anterior no',
      () async {
        final c = contenedor(
          servidor({
            '/friends/ranking': (o) =>
                _ranking('month', '2031-03-01', '2031-03-31', cups: 7),
          }),
        );
        await valor(c, friendRankingProvider(RankingPeriod.month));
        hayRed = false;
        adapter.handler = sinRed();

        c.invalidate(friendRankingSourceProvider);
        final r = await valor(c, friendRankingProvider(RankingPeriod.month));
        expect((r.stale, r.data.entries.single.cups), (true, 7));

        c.read(rankingOffsetProvider(RankingPeriod.month).notifier).previous();
        await expectLater(
          valor(c, friendRankingProvider(RankingPeriod.month)),
          throwsA(isA<SocialException>()),
        );
      },
    );

    test('un periodo anterior no se guarda en la copia', () async {
      final c = contenedor(
        servidor({
          '/friends/ranking': (o) =>
              _ranking('week', '2031-02-17', '2031-02-23'),
        }),
      );
      c.read(rankingOffsetProvider(RankingPeriod.week).notifier).previous();
      await valor(c, friendRankingProvider(RankingPeriod.week));

      expect(copia(), isNull);
    });

    test('un 403 social_disabled borra la copia', () async {
      final c = contenedor(
        servidor({
          '/friends/ranking': (o) =>
              _ranking('week', '2031-02-24', '2031-03-02'),
          '/friends': (o) => _amigos(['bea']),
        }),
      );
      await valor(c, friendsListProvider);
      await valor(c, friendRankingProvider(RankingPeriod.week));
      expect(copia(), isNotNull);

      adapter.handler = (o) async => json(403, errorJson('social_disabled'));
      c.invalidate(friendRankingSourceProvider);
      await expectLater(
        valor(c, friendRankingProvider(RankingPeriod.week)),
        throwsA(isA<SocialException>()),
      );
      expect(copia(), isNull);
    });
  });

  group('lo social apagado', () {
    // cableado: socialCacheGuardProvider
    test('al apagarlo se borra la copia y no se vuelve a escribir', () async {
      final c = contenedor(
        servidor({
          '/friends': (o) => _amigos(['bea']),
        }),
      );
      c.read(socialCacheGuardProvider);
      await valor(c, friendsListProvider);
      expect(copia(), isNotNull);

      (c.read(sessionProvider.notifier) as _Sesion).cambiar(
        _usuario('u1', social: false),
      );
      await pumpEventQueue();
      expect(copia(), isNull);

      final r = await valor(c, friendsListProvider);
      expect(r.data.friends.single.username, 'bea');
      expect(copia(), isNull);
    });

    test('el ranking no se pide y no se usa la copia', () async {
      await prefs.setString(
        kSocialCacheKey,
        jsonEncode({
          'version': 1,
          'ownerUserId': 'u1',
          'rankings': {
            'week': {
              'savedAt': ahora.toIso8601String(),
              'data': _ranking('week', '2031-02-24', '2031-03-02'),
            },
          },
        }),
      );
      final c = contenedor(
        servidor({}),
        usuario: _usuario('u1', social: false),
      );

      await expectLater(
        valor(c, friendRankingProvider(RankingPeriod.week)),
        throwsA(
          isA<SocialException>().having(
            (e) => e.code,
            'code',
            'social_disabled',
          ),
        ),
      );
      expect(pedidas('/friends/ranking'), isEmpty);
    });

    test('al salir de la sesión se borra la copia', () async {
      final c = contenedor(
        servidor({
          '/friends': (o) => _amigos(['bea']),
        }),
      );
      c.read(socialCacheGuardProvider);
      await valor(c, friendsListProvider);

      (c.read(sessionProvider.notifier) as _Sesion).salir();
      await pumpEventQueue();

      expect(copia(), isNull);
    });
  });

  test('el cuadrante y el desglose nunca se escriben en disco', () async {
    final c = contenedor(
      servidor({
        '/schedule': (o) => {
          'date': '2031-03-01',
          'items': [
            {
              'id': '9b1deb4d-3b7d-4bad-9bdd-2b0d7b3dcb6d',
              'masked': false,
              'title': 'Pádel secreto',
              'date': '2031-03-01',
              'startTime': '18:00',
              'durationMinutes': 90,
              'groupName': 'Deporte',
              'colorHex': '#22C55E',
            },
          ],
        },
        '/cups': (o) => {
          'period': 'week',
          'from': '2031-02-24',
          'to': '2031-03-02',
          'total': 5,
          'groups': [
            {'name': 'GrupoÍntimo', 'colorHex': '#22C55E', 'cups': 5},
          ],
          'others': 0,
        },
        '/friends': (o) => _amigos(['bea']),
      }),
    );
    await valor(c, friendsListProvider);
    final antes = {for (final k in prefs.getKeys()) k: prefs.get(k)};

    final s = await valor(
      c,
      friendScheduleProvider((userId: _amigo, date: hoyPagoPago)),
    );
    final d = await valor(
      c,
      friendCupsProvider((
        userId: _amigo,
        period: RankingPeriod.week,
        date: hoyPagoPago,
      )),
    );
    expect(s.items, hasLength(1));
    expect(d.total, 5);

    await prefs.reload();
    final despues = {for (final k in prefs.getKeys()) k: prefs.get(k)};
    expect(despues, antes);
    expect(prefs.getString(kSocialCacheKey), isNot(contains('Pádel secreto')));
    expect(prefs.getString(kSocialCacheKey), isNot(contains('GrupoÍntimo')));
  });

  test('número de solicitudes recibidas', () async {
    final c = contenedor(
      servidor({
        '/friends': (o) => _amigos(['bea'], entrantes: 2),
      }),
    );
    expect(c.read(incomingRequestsCountProvider), 0);

    await valor(c, friendsListProvider);

    expect(c.read(incomingRequestsCountProvider), 2);
  });

  test('refrescar vuelve a pedir la lista y los rankings', () async {
    final c = contenedor(
      servidor({
        '/friends/ranking': (o) => _ranking('week', '2031-02-24', '2031-03-02'),
        '/friends': (o) => _amigos(['bea']),
      }),
    );
    c.listen(friendsListProvider, (_, _) {});
    c.listen(friendRankingProvider(RankingPeriod.week), (_, _) {});
    await valor(c, friendsListProvider);
    await valor(c, friendRankingProvider(RankingPeriod.week));

    c.read(socialRefresherProvider)();
    await valor(c, friendsListProvider);
    await valor(c, friendRankingProvider(RankingPeriod.week));

    expect(pedidas('/friends'), hasLength(2));
    expect(pedidas('/friends/ranking'), hasLength(2));
  });

  test('invitaciones y bloqueados se piden sin copia', () async {
    final c = contenedor(
      servidor({
        '/invites': (o) => {'invites': <Object?>[]},
        '/blocks': (o) => {
          'blocked': [
            {'userId': _amigo, 'username': 'dani'},
          ],
        },
      }),
    );

    expect(await valor(c, invitesProvider), isEmpty);
    expect((await valor(c, blocksProvider)).single.username, 'dani');
    expect(copia(), isNull);
  });
}
