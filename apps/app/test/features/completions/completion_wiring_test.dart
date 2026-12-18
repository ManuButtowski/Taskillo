// Cableado del completado social (spec 009, T015) con los providers reales: solo se sustituyen el
// adaptador HTTP, la base, la sesión, el reloj y la red. Comprueba que el planificador de
// sincronización lanza la subida de las fotos pendientes tras un ciclo con éxito, el aviso "no se
// publicó", que los avisos no pasan de una sesión a otra y que el reloj llega al repositorio y a la
// subida (marca `cableado:` de test/core/cableado_test.dart).
import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpDate;

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/core/cross_isolate_lease.dart';
import 'package:taskillo/core/fallo_de_red.dart';
import 'package:taskillo/core/token_store.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/features/auth/auth_providers.dart';
import 'package:taskillo/features/completions/completion_providers.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/sync/sync_scheduler.dart';

import '../../support/fake_adapter.dart';
import 'completion_support.dart';

class _Sesion extends SessionController {
  _Sesion(this.user);
  final User user;

  @override
  SessionState build() => SessionActive(user);

  void cambiar(User u) => state = SessionActive(u);
  void salir() => state = const SessionAnonymous();
}

User _usuario(String id) => User.fromJson({...userJson(), 'id': id});

Map<String, Object?> _paginaVacia() => {
  'cursor': 0,
  'hasMore': false,
  'taskGroups': <Object?>[],
  'tasks': <Object?>[],
  'taskExceptions': <Object?>[],
  'taskCompletions': <Object?>[],
};

Map<String, Object?> _cuerpo(RequestOptions o) =>
    (o.data is String ? jsonDecode(o.data as String) : o.data)
        as Map<String, Object?>;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late FakeAdapter adapter;
  late DateTime ahora;
  final webp = Uint8List.fromList([82, 73, 70, 70]);

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    ahora = DateTime.utc(2026, 12, 17, 9);
    await sembrar(db);
  });
  tearDown(() => db.close());

  ProviderContainer contenedor(Handler handler) {
    adapter = FakeAdapter((o) async {
      if (o.path.endsWith('/sync/pull')) return json(200, _paginaVacia());
      return handler(o);
    });
    final c = ProviderContainer(
      overrides: [
        httpAdapterProvider.overrideWithValue(adapter),
        tokenStoreProvider.overrideWithValue(
          TokenStore(MemoryRefreshStorage('R1')),
        ),
        appDatabaseProvider.overrideWithValue(db),
        crossIsolateLeaseProvider.overrideWithValue(CrossIsolateLease.none),
        hayRedProvider.overrideWithValue(() async => true),
        clockProvider.overrideWithValue(() => ahora),
        sessionProvider.overrideWith(() => _Sesion(_usuario('u1'))),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  Iterable<RequestOptions> subidas() =>
      adapter.requests.where((r) => r.path.endsWith('/photo'));

  test(
    'el planificador real lanza la subida tras un ciclo con éxito',
    () async {
      final c = contenedor(
        (o) async =>
            json(200, {'taskCompletion': filaServidor(hasPhoto: true)}),
      );
      await c.read(pendingPhotoUploaderProvider).save(completadoId, webp);

      c.read(syncSchedulerProvider).requestSync();
      await pumpEventQueue(times: 200);

      expect(subidas(), hasLength(1));
      expect(subidas().single.data, webp);
      expect(await db.select(db.pendingPhotos).get(), isEmpty);
      expect((await completado(db)).hasPhoto, isTrue);
    },
  );

  test(
    'una intención de publicar que vuelve sin publicar deja el aviso',
    () async {
      await db
          .update(db.taskCompletions)
          .write(
            const TaskCompletionsCompanion(
              version: Value(null),
              publishPending: Value(true),
            ),
          );
      await db
          .into(db.syncOutbox)
          .insert(
            SyncOutboxCompanion.insert(
              changeId: 'cambio-c',
              entity: 'taskCompletion',
              rowId: completadoId,
              op: 'upsert',
              payload: Value(
                jsonEncode({
                  'taskId': tareaId,
                  'occurrenceDate': '2026-12-17',
                  'completedAt': '2026-12-17T07:00:00.000Z',
                  'publish': true,
                }),
              ),
              createdAt: 1,
            ),
          );
      final c = contenedor((o) async {
        if (o.path.endsWith('/sync/push')) {
          final cambio = (_cuerpo(o)['changes']! as List).single as Map;
          return json(200, {
            'results': [
              {
                'changeId': cambio['changeId'],
                'status': 'applied',
                'taskCompletion': filaServidor(version: 1),
              },
            ],
          });
        }
        return json(404, errorJson('not_found'));
      });

      c.read(syncSchedulerProvider).requestSync();
      await pumpEventQueue(times: 200);

      expect(c.read(completionNoticesProvider), [
        '«Correr» no se publicó: su grupo ya no es visible para tus amigos.',
      ]);
      expect((await completado(db)).publishPending, isFalse);
    },
  );

  // Spec 009, T030: desmarcar y volver a completar con la casilla sin red deja
  // `[delete, upsert{publish}]`; la fila vuelve publicada con un `postId`
  // nuevo y no sale el aviso "no se publicó".
  test('[delete, upsert] que vuelve publicado no deja el aviso', () async {
    await db
        .update(db.taskCompletions)
        .write(
          const TaskCompletionsCompanion(
            version: Value(null),
            publishPending: Value(true),
          ),
        );
    for (final (i, op, payload) in [
      (1, 'delete', null),
      (
        2,
        'upsert',
        jsonEncode({
          'taskId': tareaId,
          'occurrenceDate': '2026-12-17',
          'completedAt': '2026-12-17T07:00:00.000Z',
          'publish': true,
        }),
      ),
    ]) {
      await db
          .into(db.syncOutbox)
          .insert(
            SyncOutboxCompanion.insert(
              changeId: 'cambio-$i',
              entity: 'taskCompletion',
              rowId: completadoId,
              op: op,
              baseVersion: Value(op == 'delete' ? 4 : null),
              payload: Value(payload),
              createdAt: i,
            ),
          );
    }
    final c = contenedor((o) async {
      if (o.path.endsWith('/sync/push')) {
        final cs = (_cuerpo(o)['changes']! as List).cast<Map>();
        expect(cs.map((x) => x['op']), ['delete', 'upsert']);
        return json(200, {
          'results': [
            {
              'changeId': cs[0]['changeId'],
              'status': 'applied',
              'taskCompletion': {
                ...filaServidor(version: 5),
                'deletedAt': '2026-12-17T08:00:00.000Z',
              },
            },
            {
              'changeId': cs[1]['changeId'],
              'status': 'conflict',
              'taskCompletion': filaServidor(
                version: 6,
                publishedAt: '2026-12-17T08:00:01.000Z',
                postId: '0193a0a0-0000-4000-8000-0000000000b2',
              ),
            },
          ],
        });
      }
      return json(404, errorJson('not_found'));
    });

    c.read(syncSchedulerProvider).requestSync();
    await pumpEventQueue(times: 200);

    final fila = await completado(db);
    expect(
      (fila.postId, fila.publishPending, fila.version),
      ('0193a0a0-0000-4000-8000-0000000000b2', false, 6),
    );
    expect(c.read(completionNoticesProvider), isEmpty);
  });

  // Spec 009, T031 (QA del bloque 4, hallazgo 2, repetido del hallazgo 6 de
  // la 008): una pasada en vuelo que termina tras cambiar de cuenta no deja
  // sus avisos en la sesión nueva.
  group('avisos con dueño (T031)', () {
    late Completer<ResponseBody> subida;

    Future<ProviderContainer> preparar() async {
      await db
          .update(db.taskCompletions)
          .write(
            const TaskCompletionsCompanion(
              version: Value(null),
              publishPending: Value(true),
            ),
          );
      await db
          .into(db.syncOutbox)
          .insert(
            SyncOutboxCompanion.insert(
              changeId: 'cambio-c',
              entity: 'taskCompletion',
              rowId: completadoId,
              op: 'upsert',
              payload: Value(
                jsonEncode({
                  'taskId': tareaId,
                  'occurrenceDate': '2026-12-17',
                  'completedAt': '2026-12-17T07:00:00.000Z',
                  'publish': true,
                }),
              ),
              createdAt: 1,
            ),
          );
      subida = Completer<ResponseBody>();
      final c = contenedor((o) async {
        if (o.path.endsWith('/sync/push')) {
          final cambio = (_cuerpo(o)['changes']! as List).single as Map;
          return json(200, {
            'results': [
              {
                'changeId': cambio['changeId'],
                'status': 'applied',
                'taskCompletion': filaServidor(version: 1),
              },
            ],
          });
        }
        if (o.path.endsWith('/photo')) return subida.future;
        return json(404, errorJson('not_found'));
      });
      await c.read(pendingPhotoUploaderProvider).save(completadoId, webp);
      return c;
    }

    test('el aviso de u1 no sale en la sesión de u2', () async {
      final c = await preparar();
      c.read(syncSchedulerProvider).requestSync();
      await pumpEventQueue(times: 200);
      expect(subidas(), hasLength(1), reason: 'la subida está en vuelo');

      (c.read(sessionProvider.notifier) as _Sesion).cambiar(_usuario('u2'));
      expect(c.read(completionNoticesProvider), isEmpty);

      subida.complete(json(404, errorJson('not_found')));
      await pumpEventQueue(times: 200);
      expect(c.read(completionNoticesProvider), isEmpty);
    });

    test(
      'tampoco tras salir y volver a entrar con u1 (es otra sesión)',
      () async {
        final c = await preparar();
        c.read(syncSchedulerProvider).requestSync();
        await pumpEventQueue(times: 200);

        final sesion = c.read(sessionProvider.notifier) as _Sesion;
        sesion.salir();
        sesion.cambiar(_usuario('u1'));
        subida.complete(json(404, errorJson('not_found')));
        await pumpEventQueue(times: 200);
        expect(c.read(completionNoticesProvider), isEmpty);
      },
    );

    test('addAll con otro dueño o sin sesión no añade nada', () async {
      final c = contenedor((o) async => json(404, errorJson('not_found')));
      final avisos = c.read(completionNoticesProvider.notifier);
      avisos.addAll('u2', ['de otra cuenta']);
      expect(c.read(completionNoticesProvider), isEmpty);
      avisos.addAll('u1', ['de u1']);
      expect(c.read(completionNoticesProvider), ['de u1']);
      (c.read(sessionProvider.notifier) as _Sesion).salir();
      c.read(completionNoticesProvider.notifier).addAll('u1', ['sin sesión']);
      expect(c.read(completionNoticesProvider), isEmpty);
    });
  });

  test('los avisos no pasan a otra sesión', () async {
    final c = contenedor((o) async => json(404, errorJson('not_found')));
    c.read(completionNoticesProvider.notifier).addAll('u1', ['aviso de u1']);
    expect(c.read(completionNoticesProvider), ['aviso de u1']);
    (c.read(sessionProvider.notifier) as _Sesion).cambiar(_usuario('u2'));
    expect(c.read(completionNoticesProvider), isEmpty);
  });

  // cableado: pendingPhotoUploaderProvider
  test('la subida usa el reloj de la app para los 7 días', () async {
    final c = contenedor(
      (o) async => json(200, {'taskCompletion': filaServidor(hasPhoto: true)}),
    );
    final subida = c.read(pendingPhotoUploaderProvider);
    await subida.save(completadoId, webp);
    final guardada = await db.select(db.pendingPhotos).getSingle();
    expect(guardada.createdAt, ahora.millisecondsSinceEpoch);

    ahora = ahora.add(const Duration(days: 8));
    await subida.uploadDue();
    expect(subidas(), isEmpty);
    expect((await subida.takeNotices()).single.failure, 'expired');
  });

  // cableado: completionSocialRepositoryProvider
  test(
    'el repositorio usa el reloj de la app para un Retry-After con fecha',
    () async {
      final c = contenedor(
        (o) async => ResponseBody.fromString(
          '{"error":{"code":"photo_quota","message":"x"}}',
          429,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
            'retry-after': [
              HttpDate.format(ahora.add(const Duration(seconds: 200))),
            ],
          },
        ),
      );
      final subida = c.read(pendingPhotoUploaderProvider);
      await subida.save(completadoId, webp);
      // La subida pasa por este repositorio (el de la app, con su reloj).
      expect(c.read(completionSocialRepositoryProvider), isNotNull);
      await subida.uploadDue();
      final f = await db.select(db.pendingPhotos).getSingle();
      expect(
        f.nextAttemptAt,
        ahora.add(const Duration(seconds: 200)).millisecondsSinceEpoch,
      );
    },
  );
}
