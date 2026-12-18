// Repositorio del completado social (spec 009, T015; contracts/api.md §2 y §6). Con un adaptador HTTP
// falso: cada ruta escribe la fila devuelta; los errores no cambian nada en local; una respuesta que
// vuelve tras cerrar sesión, con otra cuenta o con la base vaciada (época: dueño y generación de
// `sync_state`) no escribe; tampoco si el completado tiene cambios en cola o ya hay una versión más nueva.
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/data/local/local_session.dart';
import 'package:taskillo/features/completions/completion_social_repository.dart';

import '../../support/fake_adapter.dart';
import 'completion_support.dart';

void main() {
  late AppDatabase db;
  late FakeAdapter adapter;
  late CompletionSocialRepository repo;
  String? sesion = 'u1';
  var hayRed = true;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    sesion = 'u1';
    hayRed = true;
    adapter = FakeAdapter((o) async => json(200, {'taskCompletion': filaServidor()}));
    final dio = Dio(BaseOptions(baseUrl: 'http://api.test/api/v1'))
      ..httpClientAdapter = adapter;
    repo = CompletionSocialRepository(
      dio: dio,
      db: db,
      sessionUserId: () => sesion,
      hayRed: () async => hayRed,
    );
    await sembrar(db);
  });
  tearDown(() => db.close());

  Map<String, Object?> cuerpo(RequestOptions o) =>
      (o.data is String ? jsonDecode(o.data as String) : o.data)
          as Map<String, Object?>;

  group('cada ruta confirmada escribe la fila del servidor', () {
    test('publicar', () async {
      adapter.handler = (o) async => json(200, {
        'taskCompletion': filaServidor(
          publishedAt: '2026-12-17T07:00:02.000Z',
          postId: 'p1',
        ),
      });
      await repo.publish(completadoId);
      final r = adapter.requests.single;
      expect((r.method, r.path), ('PUT', '/me/completions/$completadoId/publication'));
      final c = await completado(db);
      expect((c.postId, c.publishedAt, c.version), (
        'p1',
        DateTime.utc(2026, 12, 17, 7, 0, 2).millisecondsSinceEpoch,
        2,
      ));
    });

    test('retirar', () async {
      await repo.unpublish(completadoId);
      final r = adapter.requests.single;
      expect((r.method, r.path), ('DELETE', '/me/completions/$completadoId/publication'));
      expect((await completado(db)).version, 2);
    });

    test('cambiar el comentario: se normaliza antes de enviarlo', () async {
      adapter.handler = (o) async =>
          json(200, {'taskCompletion': filaServidor(comment: 'Uno\nDos')});
      await repo.setComment(completadoId, ' Uno\r\nDos\u202e ');
      final r = adapter.requests.single;
      expect((r.method, r.path), ('PUT', '/me/completions/$completadoId/comment'));
      expect(cuerpo(r), {'comment': 'Uno\nDos'});
      expect((await completado(db)).comment, 'Uno\nDos');
    });

    test('un comentario sin nada visible se envía como null', () async {
      await repo.setComment(completadoId, ' \u200b ');
      expect(cuerpo(adapter.requests.single), {'comment': null});
    });

    test('quitar la foto', () async {
      await repo.removePhoto(completadoId);
      final r = adapter.requests.single;
      expect((r.method, r.path), ('DELETE', '/me/completions/$completadoId/photo'));
    });

    test('subir la foto: bytes tal cual con image/webp', () async {
      adapter.handler = (o) async =>
          json(200, {'taskCompletion': filaServidor(hasPhoto: true)});
      await repo.uploadPhoto(completadoId, Uint8List.fromList([1, 2, 3]));
      final r = adapter.requests.single;
      expect((r.method, r.path), ('PUT', '/me/completions/$completadoId/photo'));
      expect(r.contentType, 'image/webp');
      expect(r.data, [1, 2, 3]);
      expect((await completado(db)).hasPhoto, isTrue);
    });
  });

  group('errores de §6: nada cambia en local', () {
    Future<CompletionSocialException> falla(
      int status,
      String code,
      Future<void> Function() accion,
    ) async {
      adapter.handler = (o) async => json(status, errorJson(code));
      final antes = await completado(db);
      try {
        await accion();
      } on CompletionSocialException catch (e) {
        expect(await completado(db), antes);
        return e;
      }
      fail('no lanzó');
    }

    test('404', () async {
      final e = await falla(404, 'not_found', () => repo.publish(completadoId));
      expect(e.code, 'not_found');
    });

    test('409 grupo no visible', () async {
      final e = await falla(
        409,
        'group_not_visible',
        () => repo.publish(completadoId),
      );
      expect(e.message, 'El grupo de esta tarea no es visible para tus amigos.');
    });

    test('422 comentario', () async {
      final e = await falla(
        422,
        'validation_error',
        () => repo.setComment(completadoId, 'x'),
      );
      expect(e.code, 'validation_error');
    });

    test('foto: 422, 413, 429 y 503 con sus textos', () async {
      expect(
        (await falla(422, 'invalid_photo', () => repo.uploadPhoto(completadoId, Uint8List(1)))).message,
        'La foto no es una imagen válida.',
      );
      expect(
        (await falla(413, 'payload_too_large', () => repo.uploadPhoto(completadoId, Uint8List(1)))).message,
        'La foto es demasiado grande.',
      );
      expect(
        (await falla(429, 'photo_quota', () => repo.uploadPhoto(completadoId, Uint8List(1)))).message,
        'Has llegado al máximo de 20 fotos en 24 horas. Se subirá más tarde.',
      );
      expect(
        (await falla(503, 'photos_unavailable', () => repo.uploadPhoto(completadoId, Uint8List(1)))).message,
        'Las fotos no están disponibles ahora. Se subirá más tarde.',
      );
    });

    test('sin red', () async {
      hayRed = false;
      adapter.handler = (o) async => throw DioException(
        requestOptions: o,
        type: DioExceptionType.connectionError,
      );
      final antes = await completado(db);
      await expectLater(
        repo.publish(completadoId),
        throwsA(
          isA<CompletionSocialException>()
              .having((e) => e.code, 'code', 'network')
              .having((e) => e.message, 'message', 'Necesitas conexión para esto.'),
        ),
      );
      expect(await completado(db), antes);
    });

    test('un completado aún sin subir no llama a la API', () async {
      await db.update(db.taskCompletions).write(
        const TaskCompletionsCompanion(version: Value(null)),
      );
      await expectLater(
        repo.publish(completadoId),
        throwsA(isA<CompletionSocialException>().having((e) => e.code, 'code', 'not_synced')),
      );
      expect(adapter.requests, isEmpty);
    });

    test('sin sesión no llama a la API', () async {
      sesion = null;
      await expectLater(repo.publish(completadoId), throwsA(isA<CompletionSocialException>()));
      expect(adapter.requests, isEmpty);
    });

    test('con la sesión de otra cuenta no llama a la API', () async {
      sesion = 'u2';
      await expectLater(repo.publish(completadoId), throwsA(isA<CompletionSocialException>()));
      expect(adapter.requests, isEmpty);
    });
  });

  // Época (como el hallazgo 6 de la 008): la respuesta pertenece a la sesión y
  // a la base en que se pidió.
  group('una respuesta de otra época no escribe', () {
    Future<void> publicarCon(Future<void> Function() entretanto) async {
      adapter.handler = (o) async {
        await entretanto();
        return json(200, {
          'taskCompletion': filaServidor(postId: 'p1', publishedAt: '2026-12-17T07:00:02.000Z'),
        });
      };
      await repo.publish(completadoId);
    }

    test('tras cerrar la sesión (base conservada)', () async {
      await publicarCon(() async => sesion = null);
      expect((await completado(db)).postId, isNull);
    });

    test('tras entrar con otra cuenta', () async {
      await publicarCon(() async {
        sesion = 'u2';
        await LocalSession(db).ensureOwner('u2');
      });
      expect(await db.select(db.taskCompletions).get(), isEmpty);
    });

    test('tras vaciar la base y volver a entrar la misma cuenta', () async {
      await publicarCon(() async {
        await LocalSession(db).wipeAll();
        await sembrar(db, generation: 'g2');
      });
      expect((await completado(db)).postId, isNull);
    });

    test('con un cambio del completado en cola', () async {
      await publicarCon(() async {
        await db.into(db.syncOutbox).insert(
          SyncOutboxCompanion.insert(
            changeId: 'cambio',
            entity: 'taskCompletion',
            rowId: completadoId,
            op: 'delete',
            createdAt: 1,
          ),
        );
      });
      expect((await completado(db)).postId, isNull);
    });

    test('con una versión local más nueva (llegó antes por el pull)', () async {
      await publicarCon(() async {
        await db.update(db.taskCompletions).write(
          const TaskCompletionsCompanion(version: Value(5)),
        );
      });
      final c = await completado(db);
      expect((c.postId, c.version), (null, 5));
    });

    test('si el completado ya no está en local, no lo resucita', () async {
      await publicarCon(() async {
        await db.delete(db.taskCompletions).go();
      });
      expect(await db.select(db.taskCompletions).get(), isEmpty);
    });
  });
}
