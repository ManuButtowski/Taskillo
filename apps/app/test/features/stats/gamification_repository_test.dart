// Ajustes de gamificación en la app (spec 007, T012; research R4, data-model.md
// `GamificationSettings`): copia local de `GET /me/gamification` y cambio de la meta diaria.
import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taskillo/core/api_client.dart';
import 'package:taskillo/core/cross_isolate_lease.dart';
import 'package:taskillo/core/token_store.dart';
import 'package:taskillo/data/generated/models/user.dart';
import 'package:taskillo/domain/cups/streaks.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/auth/auth_providers.dart';
import 'package:taskillo/features/auth/auth_repository.dart';
import 'package:taskillo/features/stats/gamification_repository.dart';

import '../../support/fake_adapter.dart';

Map<String, Object> _cuerpo(int tope, List<(String, int)> metas) => {
  'dailyCupCap': tope,
  'streakGoals': [
    for (final (desde, meta) in metas) {'effectiveFrom': desde, 'goal': meta},
  ],
};

/// Repositorio que no responde hasta que se completa [enVuelo] (sin época:
/// solo el controlador puede descartar la respuesta).
class _RepoLento extends GamificationRepository {
  _RepoLento(SharedPreferences prefs) : super(dio: Dio(), prefs: prefs);

  final enVuelo = Completer<void>();
  static const respuesta = GamificationSettings(
    dailyCupCap: 9,
    streakGoals: [],
  );

  @override
  Future<GamificationSettings> refresh() async {
    await enVuelo.future;
    return respuesta;
  }

  @override
  Future<GamificationSettings> updateStreakGoal(int goal) async {
    await enVuelo.future;
    return respuesta;
  }
}

class _Sesion extends SessionController {
  @override
  SessionState build() => SessionActive(_usuario('u1'));

  void cambiar(String id) => state = SessionActive(_usuario(id));
}

User _usuario(String id) => User.fromJson({...userJson(), 'id': id});

void main() {
  late SharedPreferences prefs;
  late FakeAdapter adapter;
  late GamificationRepository repo;

  void montar(Handler handler, {bool hayRed = true}) {
    adapter = FakeAdapter(handler, ajustesPorDefecto: false);
    final dio = crearApiClient(
      baseUrl: 'http://api.test',
      tokens: TokenStore(MemoryRefreshStorage('R1')),
      onSesionCaducada: () {},
      adapter: adapter,
      lease: CrossIsolateLease.none,
    );
    repo = GamificationRepository(
      dio: dio,
      prefs: prefs,
      hayRed: () async => hayRed,
    );
  }

  Future<void> guardarCopia(Map<String, Object> cuerpo) =>
      prefs.setString(kGamificationKey, jsonEncode(cuerpo));

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  test('sin copia: tope 20 y sin metas (meta 1)', () {
    montar((o) async => throw StateError('no debe haber red'));
    final s = repo.readLocal();
    expect(s.dailyCupCap, 20);
    expect(s.streakGoals, isEmpty);
    expect(adapter.requests, isEmpty);
  });

  test('la copia corrupta se descarta y vale lo de por defecto', () {
    prefs.setString(kGamificationKey, '{no es json');
    montar((o) async => throw StateError('no debe haber red'));
    expect(repo.readLocal(), GamificationSettings.defaults);
    expect(prefs.containsKey(kGamificationKey), isFalse);
  });

  test('refrescar pide GET /me/gamification y guarda la copia', () async {
    montar(
      (o) async =>
          json(200, _cuerpo(15, [('2026-12-10', 2), ('2026-12-16', 3)])),
    );

    final s = await repo.refresh();

    final r = adapter.requests.single;
    expect(r.method, 'GET');
    expect(r.path, '/me/gamification');
    expect(s.dailyCupCap, 15);
    expect(s.streakGoals, [
      StreakGoal(effectiveFrom: LocalDate(2026, 12, 10), goal: 2),
      StreakGoal(effectiveFrom: LocalDate(2026, 12, 16), goal: 3),
    ]);
    // Otra instancia (otro arranque) lee la misma copia sin red.
    montar((o) async => throw StateError('no debe haber red'));
    expect(repo.readLocal(), s);
  });

  test('sin red: refrescar falla y se sigue usando la copia', () async {
    await guardarCopia(_cuerpo(20, [('2026-12-01', 4)]));
    montar(
      (o) async => throw DioException.connectionError(
        requestOptions: o,
        reason: 'sin red',
      ),
      hayRed: false,
    );

    await expectLater(
      repo.refresh(),
      throwsA(isA<AuthException>().having((e) => e.code, 'code', 'network')),
    );
    expect(repo.readLocal().streakGoals.single.goal, 4);
  });

  group('cambiar la meta', () {
    test('PUT con la meta y la copia pasa a ser la respuesta', () async {
      await guardarCopia(_cuerpo(20, [('2026-12-01', 4)]));
      montar(
        (o) async =>
            json(200, _cuerpo(20, [('2026-12-01', 4), ('2026-12-16', 3)])),
      );

      final s = await repo.updateStreakGoal(3);

      final r = adapter.requests.single;
      expect(r.method, 'PUT');
      expect(r.path, '/me/gamification/streak-goal');
      expect(r.data, {'goal': 3});
      expect(s.streakGoals.last.goal, 3);
      expect(repo.readLocal(), s);
    });

    test('un 422 no toca la copia', () async {
      await guardarCopia(_cuerpo(20, [('2026-12-01', 4)]));
      final antes = prefs.getString(kGamificationKey);
      montar((o) async => json(422, errorJson('validation_error')));

      await expectLater(
        repo.updateStreakGoal(21),
        throwsA(
          isA<AuthException>()
              .having((e) => e.code, 'code', 'validation_error')
              .having((e) => e.status, 'status', 422),
        ),
      );
      expect(prefs.getString(kGamificationKey), antes);
    });

    test('sin red falla con network y no toca la copia', () async {
      await guardarCopia(_cuerpo(20, [('2026-12-01', 4)]));
      final antes = prefs.getString(kGamificationKey);
      montar(
        (o) async => throw DioException.connectionError(
          requestOptions: o,
          reason: 'sin red',
        ),
        hayRed: false,
      );

      await expectLater(
        repo.updateStreakGoal(3),
        throwsA(isA<AuthException>().having((e) => e.code, 'code', 'network')),
      );
      expect(prefs.getString(kGamificationKey), antes);
    });

    test('con red pero sin servidor falla con unreachable', () async {
      montar(
        (o) async => throw DioException.connectionTimeout(
          requestOptions: o,
          timeout: const Duration(seconds: 1),
        ),
      );
      await expectLater(
        repo.updateStreakGoal(3),
        throwsA(
          isA<AuthException>().having((e) => e.code, 'code', 'unreachable'),
        ),
      );
      expect(prefs.containsKey(kGamificationKey), isFalse);
    });

    test(
      'una respuesta 200 que no es el cuerpo esperado no toca la copia',
      () async {
        await guardarCopia(_cuerpo(20, [('2026-12-01', 4)]));
        final antes = prefs.getString(kGamificationKey);
        montar((o) async => json(200, {'ok': true}));

        await expectLater(
          repo.updateStreakGoal(3),
          throwsA(isA<AuthException>()),
        );
        expect(prefs.getString(kGamificationKey), antes);
      },
    );
  });

  test('borrar quita la copia', () async {
    await guardarCopia(_cuerpo(12, [('2026-12-01', 4)]));
    montar((o) async => throw StateError('no debe haber red'));

    await repo.clear();

    expect(prefs.containsKey(kGamificationKey), isFalse);
    expect(repo.readLocal(), GamificationSettings.defaults);
  });

  test('un refresco que termina tras cerrar sesión no deja copia', () async {
    final respuesta = Completer<ResponseBody>();
    montar((o) => respuesta.future);

    final refresco = repo.refresh();
    await Future<void>.delayed(Duration.zero);
    await repo.clear();
    respuesta.complete(json(200, _cuerpo(15, [('2026-12-01', 4)])));
    await refresco;

    expect(prefs.containsKey(kGamificationKey), isFalse);
  });

  // QA del bloque 3 de la 007, hallazgo 3.
  test('un refresco que empieza durante el PUT y acaba después no pisa la '
      'meta nueva', () async {
    final put = Completer<ResponseBody>();
    final get = Completer<ResponseBody>();
    montar((o) => o.method == 'PUT' ? put.future : get.future);

    final guardado = repo.updateStreakGoal(5);
    await Future<void>.delayed(Duration.zero);
    final refresco = repo.refresh();
    await Future<void>.delayed(Duration.zero);
    put.complete(json(200, _cuerpo(20, [('2026-12-16', 5)])));
    await guardado;
    get.complete(json(200, _cuerpo(20, const [])));
    final s = await refresco;

    expect(repo.readLocal().streakGoals.single.goal, 5);
    expect(s.streakGoals.single.goal, 5);
  });

  test('un refresco lento no pisa una meta guardada después', () async {
    final respuestaGet = Completer<ResponseBody>();
    montar(
      (o) => o.method == 'GET'
          ? respuestaGet.future
          : Future.value(json(200, _cuerpo(20, [('2026-12-16', 3)]))),
    );

    final refresco = repo.refresh();
    await Future<void>.delayed(Duration.zero);
    await repo.updateStreakGoal(3);
    respuestaGet.complete(json(200, _cuerpo(20, const [])));
    await refresco;

    expect(repo.readLocal().streakGoals.single.goal, 3);
  });

  group('el controlador descarta lo de otra cuenta (spec 009, T031)', () {
    late ProviderContainer c;
    late _RepoLento lento;

    setUp(() {
      lento = _RepoLento(prefs);
      c = ProviderContainer(
        overrides: [
          sessionProvider.overrideWith(_Sesion.new),
          gamificationRepositoryProvider.overrideWithValue(lento),
          tokenStoreProvider.overrideWithValue(
            TokenStore(MemoryRefreshStorage('R1')),
          ),
        ],
      );
      addTearDown(c.dispose);
      c.listen(gamificationSettingsProvider, (_, _) {});
    });

    test(
      'si la sesión cambia de cuenta mientras refresca, no se aplica',
      () async {
        final refresco = c
            .read(gamificationSettingsProvider.notifier)
            .refresh('u1');
        await pumpEventQueue();
        (c.read(sessionProvider.notifier) as _Sesion).cambiar('u2');
        lento.enVuelo.complete();
        await refresco;
        expect(c.read(gamificationSettingsProvider).dailyCupCap, isNot(9));
      },
    );

    test('ni mientras guarda la meta', () async {
      final guardado = c
          .read(gamificationSettingsProvider.notifier)
          .updateStreakGoal('u1', 4);
      await pumpEventQueue();
      (c.read(sessionProvider.notifier) as _Sesion).cambiar('u2');
      lento.enVuelo.complete();
      await guardado;
      expect(c.read(gamificationSettingsProvider).dailyCupCap, isNot(9));
    });

    test('con la misma cuenta, sí', () async {
      final refresco = c
          .read(gamificationSettingsProvider.notifier)
          .refresh('u1');
      lento.enVuelo.complete();
      await refresco;
      expect(c.read(gamificationSettingsProvider).dailyCupCap, 9);
    });
  });
}
