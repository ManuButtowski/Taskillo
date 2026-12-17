// Repositorio social (spec 008, T018; contracts/api.md §3 a §6 y §8): cada ruta con su método,
// ruta y cuerpo, las respuestas con los modelos generados y los errores con los textos de §8.
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/core/api_client.dart';
import 'package:taskillo/core/cross_isolate_lease.dart';
import 'package:taskillo/core/token_store.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/social/social_repository.dart';

import '../../support/fake_adapter.dart';

const _ana = '00000000-0000-4000-8000-000000000001';
const _token = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQ'; // 43

Map<String, Object?> _friend() => {
  'userId': _ana,
  'username': 'ana',
  'displayName': 'Ana',
  'sharesSchedule': true,
};

void main() {
  late FakeAdapter adapter;
  late SocialRepository repo;
  var hayRed = true;

  void montar(Handler handler) {
    adapter = FakeAdapter(handler, ajustesPorDefecto: false);
    final dio = crearApiClient(
      baseUrl: 'http://api.test',
      tokens: TokenStore(MemoryRefreshStorage('R1')),
      onSesionCaducada: () {},
      adapter: adapter,
      lease: CrossIsolateLease.none,
    );
    repo = SocialRepository(dio: dio, hayRed: () async => hayRed);
  }

  setUp(() => hayRed = true);

  RequestOptions ultima() =>
      adapter.requests.lastWhere((r) => !r.path.endsWith('/auth/refresh'));

  /// Responde 200 con [cuerpo] (o 204 sin él) a cualquier ruta.
  Handler ok([Object? cuerpo]) => (o) async {
    if (o.path.endsWith('/auth/refresh')) {
      return json(200, {'tokens': tokensJson('A1', 'R1')});
    }
    return cuerpo == null
        ? ResponseBody.fromString('', 204)
        : json(
            o.method == 'POST' && o.path.endsWith('/invites') ? 201 : 200,
            cuerpo,
          );
  };

  group('rutas', () {
    test('buscar por nombre: POST /social/lookup', () async {
      montar(
        ok({
          'user': {'username': 'ana', 'displayName': 'Ana', 'relation': 'none'},
        }),
      );
      final u = await repo.lookup('ana');
      expect(u.relation, SocialUserRelation.none);
      expect((ultima().method, ultima().path), ('POST', '/social/lookup'));
      expect(ultima().data, {'username': 'ana'});
    });

    test('lista de amigos: GET /friends', () async {
      montar(
        ok({
          'friends': [_friend()],
          'incoming': <Object?>[],
          'outgoing': <Object?>[],
        }),
      );
      final r = await repo.friends();
      expect(r.friends.single.username, 'ana');
      expect((ultima().method, ultima().path), ('GET', '/friends'));
    });

    test('enviar solicitud: enviada o aceptada (cruzadas)', () async {
      montar(
        ok({
          'result': 'sent',
          'outgoing': {
            'userId': _ana,
            'username': 'ana',
            'sentAt': '2026-12-16T09:00:00.000Z',
          },
        }),
      );
      final enviada = await repo.sendRequest('ana');
      expect(enviada, isA<FriendRequestSent>());
      expect(ultima().data, {'username': 'ana'});
      expect(ultima().path, '/friends/requests');

      adapter.handler = ok({'result': 'accepted', 'friend': _friend()});
      final aceptada = await repo.sendRequest('ana');
      expect((aceptada as FriendRequestAccepted).friend.username, 'ana');
    });

    test('aceptar, rechazar y eliminar', () async {
      montar(ok({'friend': _friend()}));
      expect((await repo.acceptRequest(_ana)).username, 'ana');
      expect(
        (ultima().method, ultima().path),
        ('POST', '/friends/requests/$_ana/accept'),
      );

      adapter.handler = ok();
      await repo.declineRequest(_ana);
      expect(
        (ultima().method, ultima().path),
        ('POST', '/friends/requests/$_ana/decline'),
      );
      await repo.removeFriend(_ana);
      expect((ultima().method, ultima().path), ('DELETE', '/friends/$_ana'));
    });

    test('bloqueos', () async {
      montar(
        ok({
          'blocked': [
            {'userId': _ana, 'username': 'ana'},
          ],
        }),
      );
      expect((await repo.blocks()).single.username, 'ana');
      expect((ultima().method, ultima().path), ('GET', '/blocks'));

      adapter.handler = ok();
      await repo.block(_ana);
      expect((ultima().method, ultima().path), ('POST', '/blocks'));
      expect(ultima().data, {'userId': _ana});
      await repo.unblock(_ana);
      expect((ultima().method, ultima().path), ('DELETE', '/blocks/$_ana'));
    });

    test('invitaciones: crear, listar, revocar, ver y aceptar', () async {
      montar(
        ok({
          'invite': {
            'id': _ana,
            'url': 'https://taskillo.test/invitacion#$_token',
            'token': _token,
            'expiresAt': '2026-12-23T09:00:00.000Z',
          },
        }),
      );
      expect((await repo.createInvite()).token, _token);
      expect((ultima().method, ultima().path), ('POST', '/invites'));

      adapter.handler = ok({
        'invites': [
          {
            'id': _ana,
            'createdAt': '2026-12-16T09:00:00.000Z',
            'expiresAt': '2026-12-23T09:00:00.000Z',
          },
        ],
      });
      expect(await repo.invites(), hasLength(1));
      expect((ultima().method, ultima().path), ('GET', '/invites'));

      adapter.handler = ok();
      await repo.revokeInvite(_ana);
      expect((ultima().method, ultima().path), ('DELETE', '/invites/$_ana'));

      adapter.handler = ok({
        'inviter': {'username': 'ana', 'displayName': 'Ana'},
        'relation': 'none',
      });
      final vista = await repo.previewInvite(_token);
      expect(vista.inviter.displayName, 'Ana');
      expect(ultima().path, '/invites/preview');
      expect(ultima().data, {'token': _token});

      adapter.handler = ok({'friend': _friend()});
      expect((await repo.acceptInvite(_token)).username, 'ana');
      expect(ultima().path, '/invites/accept');
      expect(ultima().data, {'token': _token});
    });

    test('cuadrante, ranking y desglose con su periodo y su fecha', () async {
      montar(ok({'date': '2026-12-16', 'items': <Object?>[]}));
      await repo.schedule(_ana, LocalDate(2026, 12, 16));
      expect(ultima().path, '/friends/$_ana/schedule');
      expect(ultima().queryParameters, {'date': '2026-12-16'});

      adapter.handler = ok({
        'period': 'month',
        'from': '2026-12-01',
        'to': '2026-12-31',
        'lateDays': 7,
        'entries': <Object?>[],
      });
      final r = await repo.ranking(
        RankingPeriod.month,
        LocalDate(2026, 12, 16),
      );
      expect(r.from, '2026-12-01');
      expect(ultima().path, '/friends/ranking');
      expect(ultima().queryParameters, {
        'period': 'month',
        'date': '2026-12-16',
      });

      adapter.handler = ok({
        'period': 'year',
        'from': '2026-01-01',
        'to': '2026-12-31',
        'total': 3,
        'groups': <Object?>[],
        'others': 3,
      });
      final c = await repo.cups(
        _ana,
        RankingPeriod.year,
        LocalDate(2026, 12, 16),
      );
      expect(c.total, 3);
      expect(ultima().path, '/friends/$_ana/cups');
      expect(ultima().queryParameters, {
        'period': 'year',
        'date': '2026-12-16',
      });
    });

    test('los segmentos de ruta van codificados', () async {
      montar(ok());
      await repo.removeFriend('a/b?c');
      expect(ultima().path, '/friends/a%2Fb%3Fc');
    });
  });

  group('errores (contracts/api.md §8)', () {
    Handler error(int status, String code) =>
        (o) async => json(status, errorJson(code));

    Future<SocialException> fallo(Future<Object?> Function() f) async {
      try {
        await f();
      } on SocialException catch (e) {
        return e;
      }
      fail('no lanzó SocialException');
    }

    test('el 404 dice lo que toca según de dónde viene', () async {
      montar(error(404, 'not_found'));
      final d = LocalDate(2026, 12, 16);
      expect(
        (await fallo(() => repo.lookup('ana'))).message,
        'No hay nadie con ese nombre de usuario.',
      );
      expect(
        (await fallo(() => repo.sendRequest('ana'))).message,
        'No hay nadie con ese nombre de usuario.',
      );
      expect(
        (await fallo(() => repo.previewInvite(_token))).message,
        'La invitación no es válida o ha caducado.',
      );
      expect(
        (await fallo(() => repo.acceptInvite(_token))).message,
        'La invitación no es válida o ha caducado.',
      );
      expect(
        (await fallo(() => repo.schedule(_ana, d))).message,
        'No puedes ver esta información.',
      );
      expect(
        (await fallo(() => repo.cups(_ana, RankingPeriod.week, d))).message,
        'No puedes ver esta información.',
      );
      final e = await fallo(() => repo.acceptRequest(_ana));
      expect((e.code, e.status), ('not_found', 404));
    });

    test('los códigos con texto propio', () async {
      for (final (status, code, texto) in [
        (409, 'already_friends', 'Ya sois amigos.'),
        (
          409,
          'blocked_by_you',
          'Has bloqueado a esta persona. Desbloquéala para continuar.',
        ),
        (422, 'self', 'Ese eres tú.'),
        (
          409,
          'too_many_invites',
          'Ya tienes 5 invitaciones activas. Revoca alguna para crear otra.',
        ),
        (
          403,
          'social_disabled',
          'Activa lo social en Privacidad para usar esta función.',
        ),
        (
          429,
          'rate_limited',
          'Demasiados intentos. Prueba dentro de un momento.',
        ),
      ]) {
        montar(error(status, code));
        final e = await fallo(() => repo.sendRequest('ana'));
        expect((e.code, e.message), (code, texto), reason: code);
      }
    });

    test(
      'sin red: "Necesitas conexión para esto." y se puede usar la copia',
      () async {
        hayRed = false;
        montar(
          (o) async => throw DioException.connectionError(
            requestOptions: o,
            reason: 'sin red',
          ),
        );
        final e = await fallo(repo.friends);
        expect(
          (e.code, e.message),
          ('network', 'Necesitas conexión para esto.'),
        );
        expect(e.offline, isTrue);
      },
    );

    test(
      'el servidor caído también deja usar la copia; un 404 o un 403 no',
      () async {
        montar((o) async => json(503, errorJson('internal_error')));
        expect((await fallo(repo.friends)).offline, isTrue);
        montar(error(404, 'not_found'));
        expect((await fallo(repo.friends)).offline, isFalse);
        montar(error(403, 'social_disabled'));
        expect((await fallo(repo.friends)).offline, isFalse);
      },
    );

    test(
      'una respuesta que no se lee (campo de más) es un error genérico',
      () async {
        montar(
          ok({
            'friends': <Object?>[],
            'incoming': <Object?>[],
            'outgoing': <Object?>[],
            'schedule': <Object?>[],
          }),
        );
        final e = await fallo(repo.friends);
        expect(e.code, 'unknown');
        expect(e.message, isNot(contains('schedule')));
      },
    );
  });
}
