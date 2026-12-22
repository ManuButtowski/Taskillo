// Fotos pendientes de subir (spec 009, T015; research R9). Con un adaptador HTTP falso y el reloj
// inyectado: se suben cuando el completado ya está en el servidor; 429/503/sin red → se reintenta
// respetando Retry-After; 422/413/404 → se descarta con aviso; más de 7 días → se descarta con aviso
// (un aviso por foto). Guardia: nunca se suben sin sesión ni con la sesión de otra cuenta.
import 'dart:async';
import 'dart:io' show HttpDate;

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/features/completions/completion_social_repository.dart';
import 'package:taskillo/features/completions/pending_photos.dart';

import '../../support/fake_adapter.dart';
import 'completion_support.dart';

void main() {
  late AppDatabase db;
  late FakeAdapter adapter;
  late PendingPhotoUploader fotos;
  late DateTime ahora;
  String? sesion;
  var hayRed = true;
  final webp = Uint8List.fromList([82, 73, 70, 70]);

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    ahora = DateTime.utc(2026, 12, 17, 9);
    sesion = 'u1';
    hayRed = true;
    adapter = FakeAdapter(
      (o) async => json(200, {'taskCompletion': filaServidor(hasPhoto: true)}),
    );
    final dio = Dio(BaseOptions(baseUrl: 'http://api.test/api/v1'))
      ..httpClientAdapter = adapter;
    final repo = CompletionSocialRepository(
      dio: dio,
      db: db,
      sessionUserId: () => sesion,
      hayRed: () async => hayRed,
      now: () => ahora,
    );
    fotos = PendingPhotoUploader(
      db: db,
      repository: repo,
      sessionUserId: () => sesion,
      now: () => ahora,
    );
    await sembrar(db);
  });
  tearDown(() => db.close());

  Future<PendingPhoto?> pendiente() =>
      db.select(db.pendingPhotos).getSingleOrNull();
  Iterable<RequestOptions> subidas() =>
      adapter.requests.where((r) => r.path.endsWith('/photo'));

  test('guardar sustituye la anterior del mismo completado', () async {
    await fotos.save(completadoId, Uint8List.fromList([1]));
    await db
        .update(db.pendingPhotos)
        .write(
          const PendingPhotosCompanion(
            attempts: Value(3),
            failure: Value('gone'),
          ),
        );
    ahora = ahora.add(const Duration(hours: 1));
    await fotos.save(completadoId, webp);
    final f = (await pendiente())!;
    expect(f.bytes, webp);
    expect((f.attempts, f.failure, f.nextAttemptAt), (0, null, null));
    expect(f.createdAt, ahora.millisecondsSinceEpoch);
  });

  test('sube con la sesión del dueño, la borra y escribe la fila', () async {
    await fotos.save(completadoId, webp);
    await fotos.uploadDue();
    final r = subidas().single;
    expect((r.method, r.contentType), ('PUT', 'image/webp'));
    expect(r.data, webp);
    expect(await pendiente(), isNull);
    expect((await completado(db)).hasPhoto, isTrue);
    expect(await fotos.takeNotices(), isEmpty);
  });

  test('espera al alta del completado en el servidor', () async {
    await db
        .update(db.taskCompletions)
        .write(const TaskCompletionsCompanion(version: Value(null)));
    await fotos.save(completadoId, webp);
    await fotos.uploadDue();
    expect(subidas(), isEmpty);
    expect((await pendiente())!.attempts, 0);

    await db
        .update(db.taskCompletions)
        .write(const TaskCompletionsCompanion(version: Value(1)));
    await fotos.uploadDue();
    expect(subidas(), hasLength(1));
    expect(await pendiente(), isNull);
  });

  group('guardia: sesión y dueño', () {
    test('sin sesión no sube', () async {
      await fotos.save(completadoId, webp);
      sesion = null;
      await fotos.uploadDue();
      expect(adapter.requests, isEmpty);
      expect(await pendiente(), isNotNull);
    });

    test('con la sesión de otra cuenta no sube', () async {
      await fotos.save(completadoId, webp);
      sesion = 'u2';
      await fotos.uploadDue();
      expect(adapter.requests, isEmpty);
      expect(await pendiente(), isNotNull);
    });
  });

  group('reintentos', () {
    test('429 con Retry-After: espera lo que pide el servidor', () async {
      adapter.handler = (o) async => ResponseBody.fromString(
        '{"error":{"code":"photo_quota","message":"x"}}',
        429,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
          'retry-after': ['120'],
        },
      );
      await fotos.save(completadoId, webp);
      await fotos.uploadDue();
      var f = (await pendiente())!;
      expect((f.attempts, f.failure), (1, null));
      expect(
        f.nextAttemptAt,
        ahora.add(const Duration(seconds: 120)).millisecondsSinceEpoch,
      );

      ahora = ahora.add(const Duration(seconds: 119));
      await fotos.uploadDue();
      expect(subidas(), hasLength(1));

      adapter.handler = (o) async =>
          json(200, {'taskCompletion': filaServidor(hasPhoto: true)});
      ahora = ahora.add(const Duration(seconds: 1));
      await fotos.uploadDue();
      expect(subidas(), hasLength(2));
      expect(await pendiente(), isNull);
    });

    // Spec 009, T032 (QA del bloque 4, hallazgo 3): la cuota de fotos pide
    // esperar hasta 24 h; la subida no la recorta a los 5 min de la
    // sincronización.
    group('Retry-After de la cuota (T032)', () {
      void cuota(String retryAfter) {
        adapter.handler = (o) async => ResponseBody.fromString(
          '{"error":{"code":"photo_quota","message":"x"}}',
          429,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
            'retry-after': [retryAfter],
          },
        );
      }

      Future<int?> siguiente() async {
        await fotos.save(completadoId, webp);
        await fotos.uploadDue();
        return (await pendiente())!.nextAttemptAt;
      }

      test('3600 s → dentro de 1 h', () async {
        cuota('3600');
        expect(
          await siguiente(),
          ahora.add(const Duration(hours: 1)).millisecondsSinceEpoch,
        );
      });

      test('fecha HTTP a 6 h → dentro de 6 h', () async {
        cuota(HttpDate.format(ahora.add(const Duration(hours: 6))));
        expect(
          await siguiente(),
          ahora.add(const Duration(hours: 6)).millisecondsSinceEpoch,
        );
      });

      test('200000 s → tope de 24 h', () async {
        cuota('200000');
        expect(
          await siguiente(),
          ahora.add(const Duration(hours: 24)).millisecondsSinceEpoch,
        );
      });

      test(
        '503 sin cabecera → la espera creciente de siempre (1 min)',
        () async {
          adapter.handler = (o) async =>
              json(503, errorJson('photos_unavailable'));
          expect(
            await siguiente(),
            ahora.add(const Duration(minutes: 1)).millisecondsSinceEpoch,
          );
        },
      );
    });

    test('503 sin Retry-After: reintenta más tarde, sin aviso', () async {
      adapter.handler = (o) async => json(503, errorJson('photos_unavailable'));
      await fotos.save(completadoId, webp);
      await fotos.uploadDue();
      final f = (await pendiente())!;
      expect((f.attempts, f.failure), (1, null));
      expect(f.nextAttemptAt, greaterThan(ahora.millisecondsSinceEpoch));
      expect(await fotos.takeNotices(), isEmpty);
    });

    test('sin red: nada cambia salvo el intento', () async {
      hayRed = false;
      adapter.handler = (o) async => throw DioException(
        requestOptions: o,
        type: DioExceptionType.connectionError,
      );
      await fotos.save(completadoId, webp);
      await fotos.uploadDue();
      final f = (await pendiente())!;
      expect(f.bytes, webp);
      expect(f.failure, isNull);
      expect((await completado(db)).hasPhoto, isFalse);
    });
  });

  group('descartes con aviso único', () {
    Future<void> respondeY(int status, String code, String fallo) async {
      adapter.handler = (o) async => json(status, errorJson(code));
      await fotos.save(completadoId, webp);
      await fotos.uploadDue();
      final f = (await pendiente())!;
      expect(f.failure, fallo);
      expect(f.bytes, isEmpty);
      final avisos = await fotos.takeNotices();
      expect(avisos.single.taskTitle, 'Correr');
      expect(avisos.single.failure, fallo);
      expect(await pendiente(), isNull);
      expect(await fotos.takeNotices(), isEmpty);
    }

    test('422', () => respondeY(422, 'invalid_photo', 'invalid'));
    test('413', () => respondeY(413, 'payload_too_large', 'invalid'));
    test('404', () => respondeY(404, 'not_found', 'gone'));

    test('con más de 7 días se descarta sin subir', () async {
      await fotos.save(completadoId, webp);
      ahora = ahora.add(const Duration(days: 7, seconds: 1));
      await fotos.uploadDue();
      expect(adapter.requests, isEmpty);
      final avisos = await fotos.takeNotices();
      expect(avisos.single.failure, 'expired');
      expect(
        avisos.single.message,
        'No se pudo subir la foto de «Correr». La publicación sigue, sin foto.',
      );
    });

    test('a los 7 días justos aún se sube', () async {
      await fotos.save(completadoId, webp);
      ahora = ahora.add(const Duration(days: 7));
      await fotos.uploadDue();
      expect(subidas(), hasLength(1));
    });

    test('un completado que ya no está en local se descarta', () async {
      await fotos.save(completadoId, webp);
      await db.delete(db.taskCompletions).go();
      await fotos.uploadDue();
      expect(adapter.requests, isEmpty);
      expect((await fotos.takeNotices()).single.failure, 'gone');
    });
  });

  // Spec 009, T031 (QA del bloque 4, hallazgo 2): una subida colgada no puede
  // dejar la pasada esperando para siempre (y con ella la siguiente). La subida
  // lleva sendTimeout de 90 s y receiveTimeout de 30 s; un tiempo agotado es
  // "sin red": la foto queda pendiente para otro intento.
  group('subida colgada (T031)', () {
    // Adaptador que respeta el tiempo: si la petición lo trae, lo da por
    // agotado; si no, no contesta nunca.
    void colgar() {
      adapter.handler = (o) async {
        if (o.sendTimeout != null) {
          throw DioException(
            requestOptions: o,
            type: DioExceptionType.sendTimeout,
          );
        }
        return Completer<ResponseBody>().future;
      };
    }

    test(
      'la subida lleva sendTimeout de 90 s y receiveTimeout de 30 s',
      () async {
        await fotos.save(completadoId, webp);
        await fotos.uploadDue();
        final r = subidas().single;
        expect(
          (r.sendTimeout, r.receiveTimeout),
          (const Duration(seconds: 90), const Duration(seconds: 30)),
        );
      },
    );

    test('con el tiempo agotado queda pendiente con nextAttemptAt y la '
        'siguiente pasada no espera a la anterior', () async {
      colgar();
      await fotos.save(completadoId, webp);
      await fotos.uploadDue().timeout(const Duration(seconds: 5));
      final f = (await pendiente())!;
      expect(f.attempts, 1);
      expect(f.nextAttemptAt, isNotNull);
      expect(f.nextAttemptAt! > ahora.millisecondsSinceEpoch, isTrue);

      ahora = DateTime.fromMillisecondsSinceEpoch(
        f.nextAttemptAt!,
        isUtc: true,
      );
      await fotos.uploadDue().timeout(const Duration(seconds: 5));
      expect((await pendiente())!.attempts, 2);
    });
  });
}
