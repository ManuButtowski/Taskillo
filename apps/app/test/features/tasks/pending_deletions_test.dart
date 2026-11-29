import 'dart:async';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/features/groups/groups_repository.dart';
import 'package:taskillo/features/tasks/pending_deletions.dart';
import 'package:taskillo/sync/outbox.dart';

/// Escribe en un registro con el orden de las llamadas.
class _Registro {
  final llamadas = <String>[];

  Future<void> Function() escribir(String nombre) =>
      () async => llamadas.add(nombre);
}

ProviderContainer _contenedor() {
  final c = ProviderContainer();
  addTearDown(c.dispose);
  return c;
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  group('con reloj falso', () {
    test('"Deshacer" no escribe nada, ni al vencer la ventana', () {
      fakeAsync((async) {
        final c = _contenedor();
        final r = _Registro();
        final p = c.read(pendingDeletionsProvider.notifier);

        late Object token;
        p
            .programar(grupos: {'g'}, tareas: {'t'}, escribir: r.escribir('a'))
            .then((v) => token = v);
        async.flushMicrotasks();
        expect(c.read(pendingDeletionsProvider).grupos, {'g'});
        expect(c.read(pendingDeletionsProvider).tareas, {'t'});

        async.elapse(const Duration(seconds: 3));
        p.deshacer(token);
        expect(c.read(pendingDeletionsProvider).vacio, isTrue);

        async.elapse(const Duration(seconds: 30));
        expect(r.llamadas, isEmpty);
        expect(p.hayPendiente, isFalse);
      });
    });

    test('al vencer los 6 s escribe una sola vez y no antes', () {
      fakeAsync((async) {
        final c = _contenedor();
        final r = _Registro();
        final p = c.read(pendingDeletionsProvider.notifier);
        p.programar(grupos: {'g'}, escribir: r.escribir('a'));
        async.flushMicrotasks();

        async.elapse(const Duration(milliseconds: 5900));
        expect(r.llamadas, isEmpty);
        async.elapse(const Duration(milliseconds: 200));
        expect(r.llamadas, ['a']);

        async.elapse(const Duration(minutes: 1));
        expect(r.llamadas, ['a']);
        // Lo escrito sigue oculto hasta que la base lo confirme.
        expect(c.read(pendingDeletionsProvider).grupos, {'g'});
      });
    });

    test('otro borrado confirma antes el anterior, en orden', () {
      fakeAsync((async) {
        final c = _contenedor();
        final r = _Registro();
        final p = c.read(pendingDeletionsProvider.notifier);
        p.programar(grupos: {'g'}, escribir: r.escribir('primero'));
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 2));
        expect(r.llamadas, isEmpty);

        p.programar(tareas: {'t'}, escribir: r.escribir('segundo'));
        async.flushMicrotasks();
        expect(r.llamadas, ['primero']);
        expect(c.read(pendingDeletionsProvider).grupos, {'g'});
        expect(c.read(pendingDeletionsProvider).tareas, {'t'});

        // El temporizador del primero ya no cuenta: el segundo tiene sus 6 s.
        async.elapse(const Duration(seconds: 5));
        expect(r.llamadas, ['primero']);
        async.elapse(const Duration(seconds: 2));
        expect(r.llamadas, ['primero', 'segundo']);
      });
    });

    test('"Deshacer" tardío (ya escrito) devuelve false y no cambia nada', () {
      fakeAsync((async) {
        final c = _contenedor();
        final r = _Registro();
        final p = c.read(pendingDeletionsProvider.notifier);
        late Object token;
        p
            .programar(tareas: {'t'}, escribir: r.escribir('a'))
            .then((v) => token = v);
        async.flushMicrotasks();

        expect(p.deshacer(token), isTrue);
        p
            .programar(tareas: {'t'}, escribir: r.escribir('b'))
            .then((v) => token = v);
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 7));
        expect(r.llamadas, ['b']);

        expect(p.deshacer(token), isFalse);
        expect(r.llamadas, ['b']);
      });
    });

    test('dos programar seguidos, sin esperar, no se pisan: se escriben los dos en orden', () {
      fakeAsync((async) {
        final c = _contenedor();
        final r = _Registro();
        final p = c.read(pendingDeletionsProvider.notifier);
        // Sin `flushMicrotasks` entre las dos llamadas.
        p.programar(grupos: {'g'}, escribir: r.escribir('a'));
        p.programar(tareas: {'t'}, escribir: r.escribir('b'));
        async.flushMicrotasks();
        expect(c.read(pendingDeletionsProvider).grupos, {'g'});
        expect(c.read(pendingDeletionsProvider).tareas, {'t'});

        async.elapse(const Duration(seconds: 7));
        expect(r.llamadas, ['a', 'b']);
        expect(p.hayPendiente, isFalse);
      });
    });

    test('"Deshacer" de un borrado ya sustituido no toca el nuevo', () {
      fakeAsync((async) {
        final c = _contenedor();
        final r = _Registro();
        final p = c.read(pendingDeletionsProvider.notifier);
        late Object viejo;
        p
            .programar(grupos: {'g'}, escribir: r.escribir('a'))
            .then((v) => viejo = v);
        async.flushMicrotasks();
        p.programar(tareas: {'t'}, escribir: r.escribir('b'));
        async.flushMicrotasks();

        p.deshacer(viejo);
        expect(c.read(pendingDeletionsProvider).tareas, {'t'});
        async.elapse(const Duration(seconds: 7));
        expect(r.llamadas, ['a', 'b']);
      });
    });

    for (final estado in [
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.detached,
    ]) {
      test('al pasar a ${estado.name} confirma lo pendiente', () {
        fakeAsync((async) {
          final c = _contenedor();
          final r = _Registro();
          final p = c.read(pendingDeletionsProvider.notifier);
          p.programar(grupos: {'g'}, escribir: r.escribir('a'));
          async.flushMicrotasks();

          binding.handleAppLifecycleStateChanged(estado);
          async.flushMicrotasks();
          expect(r.llamadas, ['a']);
          expect(p.hayPendiente, isFalse);
        });
      });
    }

    test('inactive no confirma (solo pierde el foco)', () {
      fakeAsync((async) {
        final c = _contenedor();
        final r = _Registro();
        final p = c.read(pendingDeletionsProvider.notifier);
        p.programar(grupos: {'g'}, escribir: r.escribir('a'));
        async.flushMicrotasks();
        binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        async.flushMicrotasks();
        expect(r.llamadas, isEmpty);
        binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      });
    });

    test('confirmar (cierre de sesión) escribe ya y espera a que acabe', () {
      fakeAsync((async) {
        final c = _contenedor();
        final termina = Completer<void>();
        var escrito = false;
        final p = c.read(pendingDeletionsProvider.notifier);
        p.programar(
          grupos: {'g'},
          escribir: () async {
            await termina.future;
            escrito = true;
          },
        );
        async.flushMicrotasks();

        var confirmado = false;
        p.confirmar().then((_) => confirmado = true);
        async.flushMicrotasks();
        expect(confirmado, isFalse);
        termina.complete();
        async.flushMicrotasks();
        expect(escrito && confirmado, isTrue);
      });
    });

    test('descartar (cambio de cuenta) no escribe nada y limpia lo oculto', () {
      fakeAsync((async) {
        final c = _contenedor();
        final r = _Registro();
        final p = c.read(pendingDeletionsProvider.notifier);
        p.programar(grupos: {'g'}, tareas: {'t'}, escribir: r.escribir('a'));
        async.flushMicrotasks();

        p.descartar();
        async.flushMicrotasks();
        expect(c.read(pendingDeletionsProvider).vacio, isTrue);
        async.elapse(const Duration(minutes: 1));
        expect(r.llamadas, isEmpty);

        // Con la sesión de otra cuenta, un borrado nuevo funciona normal.
        p.programar(grupos: {'x'}, escribir: r.escribir('b'));
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 7));
        expect(r.llamadas, ['b']);
      });
    });

    test('descartar espera a una escritura que ya había empezado', () {
      fakeAsync((async) {
        final c = _contenedor();
        final termina = Completer<void>();
        final p = c.read(pendingDeletionsProvider.notifier);
        p.programar(grupos: {'g'}, escribir: () => termina.future);
        async.flushMicrotasks();
        p.confirmar();
        async.flushMicrotasks();

        var descartado = false;
        p.descartar().then((_) => descartado = true);
        async.flushMicrotasks();
        expect(descartado, isFalse);
        termina.complete();
        async.flushMicrotasks();
        expect(descartado, isTrue);
      });
    });

    test('si la escritura falla, lo oculto vuelve a verse', () {
      fakeAsync((async) {
        final c = _contenedor();
        final p = c.read(pendingDeletionsProvider.notifier);
        p.programar(
          grupos: {'g'},
          escribir: () async => throw StateError('no se pudo'),
        );
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 7));
        expect(c.read(pendingDeletionsProvider).vacio, isTrue);
      });
    });

    test('cerrar el contenedor cancela el temporizador sin escribir', () {
      fakeAsync((async) {
        final c = ProviderContainer();
        final r = _Registro();
        c
            .read(pendingDeletionsProvider.notifier)
            .programar(grupos: {'g'}, escribir: r.escribir('a'));
        async.flushMicrotasks();
        c.dispose();
        async.elapse(const Duration(seconds: 10));
        expect(r.llamadas, isEmpty);
        expect(async.nonPeriodicTimerCount, 0);
      });
    });
  });

  // Con la base real (la escritura de drift no avanza con el reloj falso): la
  // ventana se acorta a 80 ms.
  group('con la base real', () {
    late AppDatabase db;
    late ProviderContainer c;
    late GroupsRepository repo;

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      repo = GroupsRepository(db, Outbox(db), onLocalChange: () {});
      c = ProviderContainer(
        overrides: [
          ventanaDeshacerProvider.overrideWithValue(
            const Duration(milliseconds: 80),
          ),
        ],
      );
      await db
          .into(db.taskGroups)
          .insert(
            TaskGroupsCompanion.insert(
              id: 'g',
              name: 'Casa',
              colorHex: '#3B82F6',
              sortOrder: 0,
              version: const Value(1),
            ),
          );
      await db
          .into(db.tasks)
          .insert(
            TasksCompanion.insert(
              id: 't',
              title: 'Fregar',
              groupId: const Value('g'),
              version: const Value(1),
            ),
          );
    });
    tearDown(() async {
      c.dispose();
      await db.close();
    });

    Future<int> filasEnCola() async =>
        (await db.select(db.syncOutbox).get()).length;

    test('"Deshacer" no deja nada en la base ni en la cola', () async {
      final p = c.read(pendingDeletionsProvider.notifier);
      final token = await p.programar(
        grupos: {'g'},
        escribir: () => repo.delete('g', tasks: TareasDelGrupo.borrar),
      );
      expect(await filasEnCola(), 0);
      p.deshacer(token);
      await Future<void>.delayed(const Duration(milliseconds: 250));

      expect(await filasEnCola(), 0);
      expect(await db.select(db.taskGroups).get(), hasLength(1));
      expect(await db.select(db.tasks).get(), hasLength(1));
    });

    test('al vencer la ventana escribe tareas antes que el grupo', () async {
      final p = c.read(pendingDeletionsProvider.notifier);
      await p.programar(
        grupos: {'g'},
        tareas: {'t'},
        escribir: () => repo.delete('g', tasks: TareasDelGrupo.borrar),
      );
      expect(await filasEnCola(), 0);
      await Future<void>.delayed(const Duration(milliseconds: 250));

      final cola = await (db.select(
        db.syncOutbox,
      )..orderBy([(o) => OrderingTerm.asc(o.seq)])).get();
      expect(cola.map((e) => '${e.entity}:${e.op}:${e.rowId}').toList(), [
        'task:delete:t',
        'taskGroup:delete:g',
      ]);
    });

    test(
      'la app que pasa a segundo plano dentro de la ventana escribe ya',
      () async {
        final p = c.read(pendingDeletionsProvider.notifier);
        await p.programar(grupos: {'g'}, escribir: () => repo.delete('g'));
        binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await p.confirmar();
        binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        expect(await filasEnCola(), 2); // upsert de la tarea y delete del grupo
      },
    );
  });
}
