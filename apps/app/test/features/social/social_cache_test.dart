// Copia social en la app (spec 008, T018; research R6, data-model.md "Copia social"): la lista de
// amigos y el ranking del periodo actual en `SharedPreferences` (`social_cache`), sustituidos
// enteros, caducados sin red, descartados a los 7 días y borrados al terminar la sesión, al apagar
// lo social o si el dueño no coincide. Nunca cuadrantes ni desgloses.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/social/social_cache.dart';

FriendsResponse amigos(List<String> nombres, {int entrantes = 0}) =>
    FriendsResponse.fromJson({
      'friends': [
        for (final (i, n) in nombres.indexed)
          {
            'userId': '00000000-0000-4000-8000-00000000000$i',
            'username': n,
            'displayName': n.toUpperCase(),
            'sharesSchedule': i.isEven,
          },
      ],
      'incoming': [
        for (var i = 0; i < entrantes; i++)
          {
            'userId': '00000000-0000-4000-9000-00000000000$i',
            'username': 'entrante$i',
            'displayName': 'Entrante $i',
            'sentAt': '2026-12-15T10:00:00.000Z',
          },
      ],
      'outgoing': <Object?>[],
    });

FriendRanking ranking(String period, String from, String to, {int cups = 3}) =>
    FriendRanking.fromJson({
      'period': period,
      'from': from,
      'to': to,
      'lateDays': 7,
      'entries': [
        {
          'userId': '00000000-0000-4000-8000-0000000000aa',
          'username': 'yo',
          'displayName': 'Yo',
          'isMe': true,
          'position': 1,
          'cups': cups,
          'currentStreak': 2,
        },
      ],
    });

void main() {
  late SharedPreferences prefs;
  late DateTime ahora;
  late SocialCache cache;

  final hoy = LocalDate(2026, 12, 16); // miércoles

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    ahora = DateTime.utc(2026, 12, 16, 9);
    cache = SocialCache(prefs, now: () => ahora);
  });

  Map<String, Object?> enDisco() =>
      jsonDecode(prefs.getString(kSocialCacheKey)!) as Map<String, Object?>;

  test(
    'guarda la lista con su dueño, versión y fecha y la lee igual',
    () async {
      await cache.saveFriends('u1', amigos(['ana', 'bea']), epoch: cache.epoch);

      final leida = cache.readFriends('u1')!;
      expect(leida.data.friends.map((f) => f.username), ['ana', 'bea']);
      expect(leida.savedAt, ahora);
      final d = enDisco();
      expect((d['version'], d['ownerUserId']), (1, 'u1'));
    },
  );

  test('se sustituye entera: un amigo que ya no viene desaparece', () async {
    await cache.saveFriends('u1', amigos(['ana', 'bea']), epoch: cache.epoch);
    await cache.saveFriends('u1', amigos(['bea']), epoch: cache.epoch);

    expect(cache.readFriends('u1')!.data.friends.map((f) => f.username), [
      'bea',
    ]);
    expect(prefs.getString(kSocialCacheKey), isNot(contains('ana')));
  });

  test('la lista y cada periodo del ranking se guardan por separado', () async {
    await cache.saveFriends('u1', amigos(['ana']), epoch: cache.epoch);
    await cache.saveRanking(
      'u1',
      ranking('week', '2026-12-14', '2026-12-20'),
      today: hoy,
      epoch: cache.epoch,
    );
    await cache.saveRanking(
      'u1',
      ranking('month', '2026-12-01', '2026-12-31', cups: 9),
      today: hoy,
      epoch: cache.epoch,
    );

    expect(cache.readFriends('u1'), isNotNull);
    expect(
      cache
          .readRanking('u1', RankingPeriod.week, today: hoy)!
          .data
          .entries
          .single
          .cups,
      3,
    );
    expect(
      cache
          .readRanking('u1', RankingPeriod.month, today: hoy)!
          .data
          .entries
          .single
          .cups,
      9,
    );
    expect(cache.readRanking('u1', RankingPeriod.year, today: hoy), isNull);
  });

  group('solo el periodo actual', () {
    test('un ranking de otro periodo (anterior) no se guarda', () async {
      await cache.saveRanking(
        'u1',
        ranking('week', '2026-12-07', '2026-12-13'),
        today: hoy,
        epoch: cache.epoch,
      );

      expect(cache.readRanking('u1', RankingPeriod.week, today: hoy), isNull);
      expect(prefs.getString(kSocialCacheKey), isNull);
    });

    test(
      'al cambiar de periodo, el guardado deja de valer y se borra',
      () async {
        await cache.saveRanking(
          'u1',
          ranking('week', '2026-12-14', '2026-12-20'),
          today: hoy,
          epoch: cache.epoch,
        );
        final lunes = LocalDate(2026, 12, 21);

        expect(
          cache.readRanking('u1', RankingPeriod.week, today: lunes),
          isNull,
        );
        expect(prefs.getString(kSocialCacheKey), isNot(contains('2026-12-14')));
      },
    );

    test(
      'guardar el periodo actual sustituye al anterior del mismo tipo',
      () async {
        await cache.saveRanking(
          'u1',
          ranking('week', '2026-12-14', '2026-12-20'),
          today: hoy,
          epoch: cache.epoch,
        );
        final lunes = LocalDate(2026, 12, 21);
        await cache.saveRanking(
          'u1',
          ranking('week', '2026-12-21', '2026-12-27', cups: 1),
          today: lunes,
          epoch: cache.epoch,
        );

        expect(prefs.getString(kSocialCacheKey), isNot(contains('2026-12-14')));
        expect(
          cache.readRanking('u1', RankingPeriod.week, today: lunes)!.data.from,
          '2026-12-21',
        );
      },
    );
  });

  group('caducidad', () {
    test('con menos de 7 días se lee con la fecha en que se guardó', () async {
      await cache.saveFriends('u1', amigos(['ana']), epoch: cache.epoch);
      final guardada = ahora;
      ahora = ahora.add(const Duration(days: 6, hours: 23));

      expect(cache.readFriends('u1')!.savedAt, guardada);
    });

    test('con más de 7 días se descarta y se borra del disco', () async {
      await cache.saveFriends('u1', amigos(['ana']), epoch: cache.epoch);
      await cache.saveRanking(
        'u1',
        ranking('year', '2026-01-01', '2026-12-31'),
        today: hoy,
        epoch: cache.epoch,
      );
      ahora = ahora.add(const Duration(days: 7, minutes: 1));

      expect(cache.readFriends('u1'), isNull);
      expect(cache.readRanking('u1', RankingPeriod.year, today: hoy), isNull);
      expect(prefs.getString(kSocialCacheKey), isNot(contains('ana')));
    });
  });

  group('dueño', () {
    test(
      'otra cuenta en el mismo equipo no ve nada y la copia se borra',
      () async {
        await cache.saveFriends('u1', amigos(['ana']), epoch: cache.epoch);
        await cache.saveRanking(
          'u1',
          ranking('week', '2026-12-14', '2026-12-20'),
          today: hoy,
          epoch: cache.epoch,
        );

        expect(cache.readRanking('u2', RankingPeriod.week, today: hoy), isNull);
        expect(prefs.getString(kSocialCacheKey), isNull);
        expect(cache.readFriends('u1'), isNull);
      },
    );

    test(
      'guardar con otro dueño empieza una copia nueva sin lo del anterior',
      () async {
        await cache.saveFriends('u1', amigos(['ana']), epoch: cache.epoch);
        await cache.saveRanking(
          'u2',
          ranking('week', '2026-12-14', '2026-12-20'),
          today: hoy,
          epoch: cache.epoch,
        );

        expect(enDisco()['ownerUserId'], 'u2');
        expect(prefs.getString(kSocialCacheKey), isNot(contains('ana')));
        expect(cache.readFriends('u2'), isNull);
      },
    );
  });

  group('borrado', () {
    test('clear borra la clave y lo avisa', () async {
      await cache.saveFriends('u1', amigos(['ana']), epoch: cache.epoch);
      var avisos = 0;
      final sub = cache.cleared.listen((_) => avisos++);
      addTearDown(sub.cancel);

      await cache.clear();

      expect(prefs.containsKey(kSocialCacheKey), isFalse);
      expect(avisos, 1);
    });

    test(
      'un refresco que empezó antes de borrar no escribe al terminar',
      () async {
        final epoca = cache.epoch;
        await cache.clear(); // cerrar sesión con la petición en vuelo

        await cache.saveFriends('u1', amigos(['ana']), epoch: epoca);
        await cache.saveRanking(
          'u1',
          ranking('week', '2026-12-14', '2026-12-20'),
          today: hoy,
          epoch: epoca,
        );

        expect(prefs.containsKey(kSocialCacheKey), isFalse);
      },
    );

    test('una copia corrupta, de otra versión o con datos que no se leen se '
        'descarta', () async {
      for (final texto in [
        '{no es json',
        jsonEncode({'version': 2, 'ownerUserId': 'u1'}),
        jsonEncode({
          'version': 1,
          'ownerUserId': 'u1',
          'friends': {
            'savedAt': ahora.toIso8601String(),
            'data': {'friends': 'x'},
          },
        }),
        jsonEncode({
          'version': 1,
          'ownerUserId': 'u1',
          'friends': {
            'savedAt': ahora.toIso8601String(),
            // Un campo de más: los modelos generados no lo leen.
            'data': {
              'friends': <Object?>[],
              'incoming': <Object?>[],
              'outgoing': <Object?>[],
              'schedule': <Object?>[],
            },
          },
        }),
      ]) {
        await prefs.setString(kSocialCacheKey, texto);
        expect(cache.readFriends('u1'), isNull, reason: texto);
        expect(prefs.containsKey(kSocialCacheKey), isFalse, reason: texto);
      }
    });
  });

  test(
    'la copia no tiene forma de guardar un cuadrante ni un desglose',
    () async {
      // La API de la copia solo admite la lista y el ranking (tipos de la
      // firma); lo que se escribe solo tiene esas claves.
      await cache.saveFriends(
        'u1',
        amigos(['ana'], entrantes: 1),
        epoch: cache.epoch,
      );
      await cache.saveRanking(
        'u1',
        ranking('week', '2026-12-14', '2026-12-20'),
        today: hoy,
        epoch: cache.epoch,
      );
      expect(enDisco().keys.toSet(), {
        'version',
        'ownerUserId',
        'friends',
        'rankings',
      });
      expect((enDisco()['rankings']! as Map).keys, ['week']);
    },
  );
}
