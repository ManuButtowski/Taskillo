import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/core/cross_isolate_lease.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/data/local/local_session.dart';
import 'package:taskillo/features/today_widget/today_publisher.dart';

import '../../support/fake_today_surface.dart';

const _ana = User(
  id: 'u1',
  email: 'ana@ejemplo.com',
  username: 'ana',
  displayName: 'Ana',
  timezone: 'Europe/Madrid',
  socialEnabled: false,
  shareSchedule: false,
  photosEnabled: false,
);

final _ahora = DateTime.utc(2026, 12, 14, 9);

// ignore: avoid_dynamic_calls
void _esperarSiOcupada(dynamic db) => db.execute('PRAGMA busy_timeout = 5000');

Future<void> _tarea(AppDatabase db, String titulo) => db
    .into(db.tasks)
    .insert(
      TasksCompanion.insert(
        id: titulo,
        title: titulo,
        scheduledDate: const Value('2026-12-14'),
      ),
    );

TodayPublisher _publicador(
  AppDatabase db,
  FakeTodaySurface superficie, {
  User? Function()? perfil,
  CrossIsolateLease? lease,
}) => TodayPublisher(
  db: db,
  surface: superficie,
  lease: lease ?? SqliteCrossIsolateLease(db),
  readProfile: () async => perfil == null ? _ana : perfil(),
  now: () => _ahora,
);

void main() {
  group('lo que se publica', () {
    late AppDatabase db;
    late FakeTodaySurface superficie;

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      superficie = FakeTodaySurface();
      await LocalSession(db).ensureOwner('u1');
      await _tarea(db, 'Gimnasio');
    });

    test('con sesión, las tareas de la base y su generación', () async {
      await _publicador(db, superficie).publish();

      final estado = await db.select(db.syncState).getSingle();
      expect(superficie.ultima['state'], 'signedIn');
      expect(superficie.ultima['generation'], estado.generation);
      expect(superficie.ultima['timezone'], 'Europe/Madrid');
      expect(titulosDe(superficie.ultima), ['Gimnasio']);
    });

    test('sin perfil: signedOut y ninguna tarea', () async {
      await _publicador(db, superficie, perfil: () => null).publish();

      expect(superficie.ultima['state'], 'signedOut');
      expect(superficie.ultima['days'], isEmpty);
    });

    test('la base es de otro usuario: signedOut y ninguna tarea', () async {
      await (db.update(db.syncState)).write(
        const SyncStateCompanion(ownerUserId: Value('otro')),
      );

      await _publicador(db, superficie).publish();

      expect(superficie.ultima['state'], 'signedOut');
      expect(superficie.ultima['days'], isEmpty);
    });

    test('publishSignedOut no lee la base: ninguna tarea', () async {
      await _publicador(db, superficie).publishSignedOut();

      expect(superficie.ultima['state'], 'signedOut');
      expect(superficie.ultima['days'], isEmpty);
    });

    test('publishSignedOut se escribe aunque no llegue el arrendamiento',
        () async {
      await _publicador(
        db,
        superficie,
        lease: const _LeaseOcupado(),
      ).publishSignedOut();

      expect(superficie.ultima['state'], 'signedOut');
    });

    test('un fallo de la superficie no se propaga', () async {
      superficie.alPublicar = (_) => throw StateError('sin plugin');
      final publicador = _publicador(db, superficie);

      await expectLater(publicador.publish(), completes);
      await expectLater(publicador.publishSignedOut(), completes);
    });
  });

  group('dos motores sobre la misma base (FR-004, FR-012)', () {
    late AppDatabase a;
    late AppDatabase b;

    setUp(() async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      addTearDown(
        () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false,
      );
      final dir = await Directory.systemTemp.createTemp('taskillo_today_');
      addTearDown(() => dir.delete(recursive: true));
      final fichero = File('${dir.path}/taskillo.sqlite');
      AppDatabase abrir() => AppDatabase(
        NativeDatabase.createInBackground(fichero, setup: _esperarSiOcupada),
      );
      a = abrir();
      await LocalSession(a).ensureOwner('u1');
      b = abrir();
      addTearDown(() async {
        await a.close();
        await b.close();
      });
    });

    test('queda la instantánea de la última escritura', () async {
      final superficie = FakeTodaySurface();
      final dentro = Completer<void>();
      final seguir = Completer<void>();
      superficie.alPublicar = (_) async {
        if (dentro.isCompleted) return;
        dentro.complete();
        await seguir.future;
      };
      await _tarea(a, 'Antes');

      // A ya ha leído y está escribiendo cuando B escribe y publica.
      final primera = _publicador(a, superficie).publish();
      await dentro.future;
      await _tarea(b, 'Después');
      final segunda = _publicador(b, superficie).publish();
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(superficie.publicadas, isEmpty, reason: 'B espera a A');
      seguir.complete();
      await Future.wait([primera, segunda]);

      expect(
        titulosDe(superficie.ultima),
        unorderedEquals(['Antes', 'Después']),
      );
    });

    test('la base se lee dentro del arrendamiento', () async {
      final superficie = FakeTodaySurface();
      final tomado = Completer<void>();
      final soltar = Completer<void>();
      final otro = SqliteCrossIsolateLease(b).run('today', () async {
        tomado.complete();
        await soltar.future;
      });
      await tomado.future;

      final publicacion = _publicador(a, superficie).publish();
      await Future<void>.delayed(const Duration(milliseconds: 250));
      await _tarea(b, 'Escrita mientras esperaba');
      soltar.complete();
      await Future.wait([otro, publicacion]);

      expect(titulosDe(superficie.ultima), ['Escrita mientras esperaba']);
    });
  });
}

class _LeaseOcupado implements CrossIsolateLease {
  const _LeaseOcupado();

  @override
  Future<T> run<T>(String name, Future<T> Function() body) async =>
      throw LeaseTimeoutException(name);
}
