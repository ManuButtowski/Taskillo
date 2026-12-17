// Privacidad de un grupo desde la app (spec 008, T019; research R5; contracts/api.md §2): se
// sincroniza primero, se llama a `PATCH /groups/{id}/privacy` y la `TaskGroupRow` devuelta se
// escribe en drift. Un grupo que aún no está en el servidor no se llama. Sin confirmación del
// servidor, nada cambia en local.
import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taskillo/core/api_client.dart';
import 'package:taskillo/core/cross_isolate_lease.dart';
import 'package:taskillo/core/fallo_de_red.dart';
import 'package:taskillo/core/token_store.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/data/local/local_session.dart';
import 'package:taskillo/domain/social/classify.dart';
import 'package:taskillo/features/auth/auth_providers.dart';
import 'package:taskillo/features/social/group_privacy.dart';
import 'package:taskillo/features/social/social_repository.dart';
import 'package:taskillo/sync/outbox.dart';

import '../../support/fake_adapter.dart';

const _g = '00000000-0000-4000-8000-0000000000g1';

Map<String, Object?> _fila({
  String name = 'Deporte',
  bool visible = true,
  String modo = 'BUSY',
  int version = 3,
}) => {
  'id': _g,
  'name': name,
  'colorHex': '#22C55E',
  'icon': null,
  'sortOrder': 0,
  'isVisibleInWidget': true,
  'isVisibleToFriends': visible,
  'privateScheduleMode': modo,
  'createdAt': '2026-12-01T09:00:00.000Z',
  'updatedAt': '2026-12-16T10:00:00.000Z',
  'deletedAt': null,
  'version': version,
  'serverSeq': 40,
};

class _Sesion extends SessionController {
  @override
  SessionState build() => SessionActive(User.fromJson(userJson()));
}

void main() {
  late AppDatabase db;
  late FakeAdapter adapter;
  late GroupPrivacyRepository repo;
  late List<String> pasos;
  var hayRed = true;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await LocalSession(db).ensureOwner('u1');
    pasos = [];
    hayRed = true;
  });

  Future<void> grupo({int? version = 2, String name = 'Deporte'}) => db
      .into(db.taskGroups)
      .insert(
        TaskGroupsCompanion.insert(
          id: _g,
          name: name,
          colorHex: '#22C55E',
          sortOrder: 0,
          version: Value(version),
          serverSeq: Value(version == null ? null : 30),
        ),
      );

  Future<LocalTaskGroup> local() =>
      (db.select(db.taskGroups)..where((g) => g.id.equals(_g))).getSingle();

  void montar(Handler handler, {String? owner = 'u1'}) {
    adapter = FakeAdapter((o) async {
      if (o.path.endsWith('/auth/refresh')) {
        return json(200, {'tokens': tokensJson('A1', 'R1')});
      }
      pasos.add('${o.method} ${o.path}');
      return handler(o);
    }, ajustesPorDefecto: false);
    final dio = crearApiClient(
      baseUrl: 'http://api.test',
      tokens: TokenStore(MemoryRefreshStorage('R1')),
      onSesionCaducada: () {},
      adapter: adapter,
      lease: CrossIsolateLease.none,
    );
    repo = GroupPrivacyRepository(
      dio: dio,
      db: db,
      outbox: Outbox(db),
      sync: () async => pasos.add('sync'),
      ownerUserId: () => owner,
      hayRed: () async => hayRed,
    );
  }

  Future<SocialException> fallo(Future<Object?> Function() f) async {
    try {
      await f();
    } on SocialException catch (e) {
      return e;
    }
    fail('no lanzó SocialException');
  }

  test(
    'sincroniza, llama a PATCH con lo pedido y escribe la fila devuelta',
    () async {
      await grupo();
      montar((o) async => json(200, {'taskGroup': _fila(modo: 'HIDDEN')}));

      final g = await repo.update(
        _g,
        isVisibleToFriends: true,
        privateScheduleMode: PrivateScheduleMode.hidden,
      );

      expect(pasos, ['sync', 'PATCH /groups/$_g/privacy']);
      expect(adapter.requests.last.data, {
        'isVisibleToFriends': true,
        'privateScheduleMode': 'HIDDEN',
      });
      final l = await local();
      expect(
        (l.isVisibleToFriends, l.privateScheduleMode, l.version, l.serverSeq),
        (true, 'HIDDEN', 3, 40),
      );
      expect((g.isVisibleToFriends, g.privateScheduleMode), (true, 'HIDDEN'));
    },
  );

  test('solo manda el campo que cambia', () async {
    await grupo();
    montar((o) async => json(200, {'taskGroup': _fila(visible: false)}));

    await repo.update(_g, isVisibleToFriends: false);

    expect(adapter.requests.last.data, {'isVisibleToFriends': false});
  });

  test('un grupo que aún no está en el servidor no se llama', () async {
    await grupo(version: null);
    montar((o) async => throw StateError('no debe llamar'));

    final e = await fallo(() => repo.update(_g, isVisibleToFriends: true));

    expect(e.message, 'Sincroniza el grupo antes de compartirlo.');
    expect(pasos, ['sync']);
    expect((await local()).isVisibleToFriends, isFalse);
  });

  test('un 404 (borrado o no está en el servidor) da el mismo texto', () async {
    await grupo();
    montar((o) async => json(404, errorJson('not_found')));

    final e = await fallo(() => repo.update(_g, isVisibleToFriends: true));

    expect(e.message, 'Sincroniza el grupo antes de compartirlo.');
    expect((await local()).isVisibleToFriends, isFalse);
  });

  for (final (nombre, respuesta, texto) in [
    (
      '422',
      (RequestOptions o) async => json(422, errorJson('validation_error')),
      'Revisa los datos: alguno no es válido.',
    ),
    (
      'sin red',
      (RequestOptions o) async => throw DioException.connectionError(
        requestOptions: o,
        reason: 'sin red',
      ),
      'Necesitas conexión para esto.',
    ),
  ]) {
    test('$nombre: nada cambia en local', () async {
      hayRed = nombre != 'sin red';
      await grupo();
      montar(respuesta);

      final e = await fallo(() => repo.update(_g, isVisibleToFriends: true));

      expect(e.message, texto);
      final l = await local();
      expect(
        (l.isVisibleToFriends, l.privateScheduleMode, l.version),
        (false, 'BUSY', 2),
      );
    });
  }

  test('un fallo de la sincronización previa no impide intentarlo', () async {
    await grupo();
    montar((o) async => json(200, {'taskGroup': _fila()}));
    repo = GroupPrivacyRepository(
      dio: crearApiClient(
        baseUrl: 'http://api.test',
        tokens: TokenStore(MemoryRefreshStorage('R1')),
        onSesionCaducada: () {},
        adapter: adapter,
        lease: CrossIsolateLease.none,
      ),
      db: db,
      outbox: Outbox(db),
      sync: () async => throw StateError('servidor caído'),
      ownerUserId: () => 'u1',
    );

    await repo.update(_g, isVisibleToFriends: true);

    expect((await local()).isVisibleToFriends, isTrue);
  });

  test(
    'con un cambio local sin subir, solo se escriben los dos campos',
    () async {
      await grupo(name: 'Deporte local');
      await Outbox(db).enqueueUpsert(
        entity: SyncEntity.taskGroup,
        rowId: _g,
        localVersion: 2,
        payload: {'name': 'Deporte local'},
      );
      montar(
        (o) async => json(200, {'taskGroup': _fila(name: 'Deporte servidor')}),
      );

      await repo.update(_g, isVisibleToFriends: true);

      final l = await local();
      expect(
        (l.name, l.version, l.isVisibleToFriends),
        ('Deporte local', 2, true),
      );
    },
  );

  test('si la base cambió de dueño mientras tanto, no se escribe', () async {
    await grupo();
    montar(
      (o) async => json(200, {'taskGroup': _fila()}),
      owner: 'u2', // la sesión ya es de otra cuenta
    );

    await fallo(() => repo.update(_g, isVisibleToFriends: true));

    expect((await local()).isVisibleToFriends, isFalse);
  });

  // Con el provider real: el dueño es el de la sesión y sincroniza con el
  // motor de verdad antes del PATCH. cableado: groupPrivacyRepositoryProvider
  test(
    'el provider usa la sesión actual y el motor de sincronización',
    () async {
      await grupo();
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      adapter = FakeAdapter((o) async {
        if (o.path.endsWith('/auth/refresh')) {
          return json(200, {'tokens': tokensJson('A1', 'R1')});
        }
        pasos.add('${o.method} ${o.path}');
        if (o.path.endsWith('/sync/pull')) {
          return json(200, {
            'cursor': 1,
            'hasMore': false,
            'taskGroups': <Object?>[],
            'tasks': <Object?>[],
            'taskExceptions': <Object?>[],
            'taskCompletions': <Object?>[],
          });
        }
        return json(200, {'taskGroup': _fila()});
      }, ajustesPorDefecto: false);
      final c = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          httpAdapterProvider.overrideWithValue(adapter),
          tokenStoreProvider.overrideWithValue(
            TokenStore(MemoryRefreshStorage('R1')),
          ),
          crossIsolateLeaseProvider.overrideWithValue(CrossIsolateLease.none),
          sharedPreferencesProvider.overrideWithValue(prefs),
          hayRedProvider.overrideWithValue(() async => true),
          sessionProvider.overrideWith(_Sesion.new),
        ],
      );
      addTearDown(c.dispose);

      await c
          .read(groupPrivacyRepositoryProvider)
          .update(_g, isVisibleToFriends: true);

      expect(pasos, ['GET /sync/pull', 'PATCH /groups/$_g/privacy']);
      expect((await local()).isVisibleToFriends, isTrue);
    },
  );
}
