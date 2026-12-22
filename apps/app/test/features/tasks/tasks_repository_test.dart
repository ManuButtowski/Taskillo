import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/ids.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';
import 'package:taskillo/sync/outbox.dart';

// "Hoy" fijo: miércoles 10 de marzo de 2027.
final hoy = LocalDate(2027, 3, 10);
final ahora = DateTime.utc(2027, 3, 10, 9, 30);

Future<List<SyncOutboxData>> _cola(AppDatabase db) =>
    (db.select(db.syncOutbox)..orderBy([(o) => OrderingTerm.asc(o.seq)])).get();

Map<String, Object?> _json(SyncOutboxData e) =>
    jsonDecode(e.payload!) as Map<String, Object?>;

String _resumen(SyncOutboxData e) => '${e.entity}:${e.op}:${e.rowId}';

/// Lo que se compara de una ocurrencia (sin depender de la identidad del objeto).
String _ocurrencia(Occurrence o) =>
    '${o.taskId}|${o.occurrenceDate}|${o.date}|${o.startTime}|'
    '${o.durationMinutes}|${o.moved}|${o.done}|${o.groupId}';

/// Recurrente lunes y jueves a las 18:00 (60 min) desde el lunes 1 de
/// febrero de 2027, ya devuelta por el servidor (`version` 3).
Future<void> _sembrarLunesYJueves(AppDatabase db, String id) => db
    .into(db.tasks)
    .insert(
      TasksCompanion.insert(
        id: id,
        title: 'Gimnasio',
        groupId: const Value('g1'),
        startTime: const Value(18 * 60),
        durationMinutes: const Value(60),
        alarmOffsetMinutes: const Value(10),
        recurrenceType: const Value('WEEKLY'),
        recurrenceDays: const Value('[1,4]'),
        recurrenceStartDate: const Value('2027-02-01'),
        version: const Value(3),
      ),
    );

Future<void> _sembrarExcepcion(
  AppDatabase db,
  String taskId,
  LocalDate d, {
  String kind = 'SKIP',
  int? newStartTime,
}) => db
    .into(db.taskExceptions)
    .insert(
      TaskExceptionsCompanion.insert(
        id: exceptionId(taskId, d),
        taskId: taskId,
        occurrenceDate: d.toString(),
        kind: kind,
        newStartTime: Value(newStartTime),
        version: const Value(1),
      ),
    );

Future<void> _sembrarCompletado(
  AppDatabase db,
  String taskId,
  LocalDate d, {
  int completedAt = 1000,
}) => db
    .into(db.taskCompletions)
    .insert(
      TaskCompletionsCompanion.insert(
        id: completionId(taskId, d),
        taskId: taskId,
        occurrenceDate: d.toString(),
        completedAt: completedAt,
        version: const Value(1),
      ),
    );

void main() {
  late AppDatabase db;
  late TasksRepository repo;
  late int cambios;
  late int n;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    cambios = 0;
    n = 0;
    repo = TasksRepository(
      db,
      Outbox(db),
      onLocalChange: () => cambios++,
      today: () => hoy,
      timeZone: () => 'Europe/Madrid',
      now: () => ahora,
      newId: () => 'nueva-${n++}',
    );
  });
  tearDown(() => db.close());

  final semana = DateRange(hoy, hoy.addDays(6));

  group('create', () {
    test('lo creado sale sin red y deja su upsert en la cola', () async {
      final t = await repo.create(
        TaskValues(
          title: '  Dentista ',
          notes: '',
          scheduledDate: LocalDate(2027, 3, 12),
          startTime: 10 * 60,
          durationMinutes: 45,
          alarmOffsetMinutes: 15,
          groupId: 'g1',
        ),
      );

      final ocurrencias = await repo.watchOccurrences(semana).first;
      expect(ocurrencias, hasLength(1));
      expect(ocurrencias.single.task.title, 'Dentista');
      expect(ocurrencias.single.occurrence.date, LocalDate(2027, 3, 12));
      expect(ocurrencias.single.occurrence.startTime, 600);
      expect(ocurrencias.single.occurrence.done, isFalse);

      final cola = await _cola(db);
      expect(cola.map(_resumen), ['task:upsert:${t.id}']);
      expect(cola.single.baseVersion, isNull);
      expect(_json(cola.single), {
        'groupId': 'g1',
        'title': 'Dentista',
        'notes': null,
        'scheduledDate': '2027-03-12',
        'startTime': '10:00',
        'durationMinutes': 45,
        'alarmOffsetMinutes': 15,
        'alarmTime': null,
        'recurrenceType': null,
        'recurrenceDays': null,
        'recurrenceStartDate': null,
        'recurrenceEndDate': null,
      });
      expect(cambios, 1);
    });

    test('solo título va a watchUndated() y no a las ocurrencias', () async {
      final t = await repo.create(const TaskValues(title: 'Comprar pan'));

      final sinFecha = await repo.watchUndated().first;
      expect(sinFecha.map((u) => u.task.id), [t.id]);
      expect(sinFecha.single.done, isFalse);
      expect(await repo.watchOccurrences(semana).first, isEmpty);
    });

    test('watchRecurring: solo las recurrentes, con sus completados y '
        'excepciones, sin escribir nada (T022)', () async {
      await repo.create(const TaskValues(title: 'Puntual'));
      final r = await repo.create(
        TaskValues(
          title: 'Gimnasio',
          recurrenceType: RecurrenceType.daily,
          recurrenceStartDate: hoy,
        ),
      );
      final otra = await repo.create(
        TaskValues(
          title: 'Repaso',
          recurrenceType: RecurrenceType.monthly,
          recurrenceDays: const [31],
          recurrenceStartDate: hoy,
        ),
      );
      await repo.complete(r.id, occurrenceDate: hoy);
      await repo.skip(r.id, hoy.addDays(1));
      final colaAntes = (await _cola(db)).length;

      final l = await repo.watchRecurring().first;
      expect(
        l.map((x) => x.task.title),
        unorderedEquals(['Gimnasio', 'Repaso']),
      );
      final g = l.firstWhere((x) => x.task.id == r.id);
      expect(g.completions.map((c) => c.occurrenceDate), [hoy]);
      expect(g.exceptions.map((e) => e.occurrenceDate), [hoy.addDays(1)]);
      final m = l.firstWhere((x) => x.task.id == otra.id);
      expect(m.completions, isEmpty);
      expect(m.exceptions, isEmpty);
      expect(await _cola(db), hasLength(colaAntes));

      await repo.delete(otra.id);
      expect((await repo.watchRecurring().first).map((x) => x.task.id), [r.id]);
    });

    test('recurrente semanal: días ordenados y sin repetir en la fila y en la cola', () async {
      final t = await repo.create(
        TaskValues(
          title: 'Correr',
          startTime: 7 * 60,
          alarmTime: null,
          recurrenceType: RecurrenceType.weekly,
          recurrenceDays: const [4, 1, 4],
          recurrenceStartDate: hoy,
        ),
      );
      expect(t.recurrenceDays, '[1,4]');
      expect(t.scheduledDate, isNull);
      final cola = await _cola(db);
      expect(_json(cola.single)['recurrenceDays'], [1, 4]);
      expect(_json(cola.single)['recurrenceType'], 'WEEKLY');
      expect(_json(cola.single)['recurrenceStartDate'], '2027-03-10');
    });

    test('watchOccurrences se refresca al escribir', () async {
      final emisiones = <int>[];
      final sub = repo
          .watchOccurrences(semana)
          .listen((l) => emisiones.add(l.length));
      await pumpEventQueue();
      await repo.create(TaskValues(title: 'A', scheduledDate: hoy));
      await pumpEventQueue();
      await sub.cancel();
      expect(emisiones.first, 0);
      expect(emisiones.last, 1);
    });
  });

  group('update', () {
    test('cambia la fila y encola un upsert con la versión local', () async {
      await _sembrarLunesYJueves(db, 't1');
      final actual = await repo.byId('t1');
      await repo.update(
        't1',
        TaskValues.fromLocal(actual!).copyWith(title: 'Pesas'),
      );
      expect((await repo.byId('t1'))!.title, 'Pesas');
      final cola = await _cola(db);
      expect(cola.map(_resumen), ['task:upsert:t1']);
      expect(cola.single.baseVersion, 3);
      expect(_json(cola.single)['startTime'], '18:00');
      expect(_json(cola.single)['alarmOffsetMinutes'], 10);
      expect(cambios, 1);
    });

    test('cambiar de grupo una tarea con completados: sus ocurrencias pasadas '
        'hechas salen con el grupo nuevo', () async {
      await _sembrarLunesYJueves(db, 't1');
      await _sembrarCompletado(db, 't1', LocalDate(2027, 3, 1));
      final actual = (await repo.byId('t1'))!;
      await repo.update(
        't1',
        TaskValues.fromLocal(actual).copyWith(groupId: () => 'g2'),
      );
      final pasadas = await repo
          .watchOccurrences(
            DateRange(LocalDate(2027, 3, 1), LocalDate(2027, 3, 1)),
          )
          .first;
      expect(pasadas.single.occurrence.done, isTrue);
      expect(pasadas.single.occurrence.groupId, 'g2');
    });
  });

  group('complete / uncomplete', () {
    test('completar la de hoy deja pendiente la de mañana (US4-1)', () async {
      final t = await repo.create(
        TaskValues(
          title: 'Meditar',
          recurrenceType: RecurrenceType.daily,
          recurrenceStartDate: hoy,
        ),
      );
      await repo.complete(t.id, occurrenceDate: hoy);

      final dos = await repo
          .watchOccurrences(DateRange(hoy, hoy.addDays(1)))
          .first;
      expect(dos.map((o) => o.occurrence.done), [true, false]);

      final cola = await _cola(db);
      final c = cola.last;
      expect(c.entity, 'taskCompletion');
      expect(c.op, 'upsert');
      expect(c.rowId, completionId(t.id, hoy));
      expect(_json(c), {
        'taskId': t.id,
        'occurrenceDate': '2027-03-10',
        'completedAt': '2027-03-10T09:30:00.000Z',
      });
    });

    test(
      'completar dos veces la misma ocurrencia no escribe nada más',
      () async {
        await _sembrarLunesYJueves(db, 't1');
        final jueves = LocalDate(2027, 3, 11);
        await repo.complete('t1', occurrenceDate: jueves);
        final antes = cambios;
        await repo.complete('t1', occurrenceDate: jueves);
        expect(cambios, antes);
        expect(await _cola(db), hasLength(1));
      },
    );

    test('completar una movida usa la fecha original (US4-2)', () async {
      await _sembrarLunesYJueves(db, 't1');
      final jueves = LocalDate(2027, 3, 11);
      final viernes = LocalDate(2027, 3, 12);
      await repo.moveOnly(
        't1',
        jueves,
        date: viernes,
        startTime: 20 * 60,
        durationMinutes: 60,
      );
      await repo.complete('t1', occurrenceDate: jueves);

      final o = (await repo.watchOccurrences(semana).first)
          .map((e) => e.occurrence)
          .singleWhere((o) => o.date == viernes);
      expect(o.occurrenceDate, jueves);
      expect(o.done, isTrue);
      final completados = await db.select(db.taskCompletions).get();
      expect(completados.single.id, completionId('t1', jueves));
      expect(completados.single.occurrenceDate, '2027-03-11');
    });

    test('completar una fecha que no es ocurrencia lanza error', () async {
      await _sembrarLunesYJueves(db, 't1');
      await expectLater(
        repo.complete('t1', occurrenceDate: hoy), // miércoles
        throwsArgumentError,
      );
    });

    test(
      'desmarcar un completado del servidor deja la entrada delete',
      () async {
        await _sembrarLunesYJueves(db, 't1');
        final lunes = LocalDate(2027, 3, 8);
        await _sembrarCompletado(db, 't1', lunes);
        await repo.uncomplete('t1', occurrenceDate: lunes);

        expect(await db.select(db.taskCompletions).get(), isEmpty);
        final cola = await _cola(db);
        expect(cola.map(_resumen), [
          'taskCompletion:delete:${completionId('t1', lunes)}',
        ]);
        expect(cola.single.baseVersion, 1);
        expect(cambios, 1);
      },
    );

    // Spec 009, T030 (QA del bloque 4, hallazgo 1): desmarcar un completado
    // publicado y volver a completarlo sin red deja `[delete, upsert]`: el
    // borrado retira la publicación en el servidor; fusionado, no la retiraba.
    group('desmarcar y volver a completar sin red (T030)', () {
      final lunes = LocalDate(2027, 3, 8);
      Future<void> sembrarPublicado() => db
          .into(db.taskCompletions)
          .insert(
            TaskCompletionsCompanion.insert(
              id: completionId('t1', lunes),
              taskId: 't1',
              occurrenceDate: lunes.toString(),
              completedAt: 1000,
              version: const Value(4),
              comment: const Value('Hecho'),
              publishedAt: const Value(2000),
              postId: const Value('00000000-0000-4000-8000-0000000000a1'),
              hasPhoto: const Value(true),
            ),
          );

      test(
        'desde la lista: [delete, upsert] con change_id distintos',
        () async {
          await _sembrarLunesYJueves(db, 't1');
          await sembrarPublicado();
          await repo.uncomplete('t1', occurrenceDate: lunes);
          await repo.complete('t1', occurrenceDate: lunes);

          final cola = await _cola(db);
          final id = completionId('t1', lunes);
          expect(cola.map(_resumen), [
            'taskCompletion:delete:$id',
            'taskCompletion:upsert:$id',
          ]);
          expect(cola[0].baseVersion, 4);
          expect(cola[1].baseVersion, isNull);
          expect(cola[1].changeId, isNot(cola[0].changeId));
          expect(_json(cola[1]).keys, {
            'taskId',
            'occurrenceDate',
            'completedAt',
          });
        },
      );

      test('desde la ficha con comentario y casilla: [delete, upsert{comment, '
          'publish}]', () async {
        await _sembrarLunesYJueves(db, 't1');
        await sembrarPublicado();
        await repo.uncomplete('t1', occurrenceDate: lunes);
        await repo.complete(
          't1',
          occurrenceDate: lunes,
          comment: 'Otro',
          publish: true,
        );

        final cola = await _cola(db);
        expect(cola.map((e) => e.op), ['delete', 'upsert']);
        expect(_json(cola[1]), {
          'taskId': 't1',
          'occurrenceDate': '2027-03-08',
          'completedAt': '2027-03-10T09:30:00.000Z',
          'comment': 'Otro',
          'publish': true,
        });
      });

      test('desmarcar → completar → desmarcar: solo [delete]', () async {
        await _sembrarLunesYJueves(db, 't1');
        await sembrarPublicado();
        await repo.uncomplete('t1', occurrenceDate: lunes);
        await repo.complete('t1', occurrenceDate: lunes);
        await repo.uncomplete('t1', occurrenceDate: lunes);

        final e = (await _cola(db)).single;
        expect((e.op, e.baseVersion), ('delete', 4));
      });

      test('excepción SKIP subida: deshacer y volver a saltar sin red → '
          '[delete, upsert]', () async {
        await _sembrarLunesYJueves(db, 't1');
        await _sembrarExcepcion(db, 't1', lunes);
        await repo.restoreOccurrence('t1', lunes);
        await repo.skip('t1', lunes);

        final cola = await _cola(db);
        final id = exceptionId('t1', lunes);
        expect(cola.map(_resumen), [
          'taskException:delete:$id',
          'taskException:upsert:$id',
        ]);
        expect(cola[1].changeId, isNot(cola[0].changeId));
      });
    });

    test('completar y desmarcar sin enviar no deja nada en la cola', () async {
      await _sembrarLunesYJueves(db, 't1');
      final lunes = LocalDate(2027, 3, 8);
      await repo.complete('t1', occurrenceDate: lunes);
      await repo.uncomplete('t1', occurrenceDate: lunes);
      expect(await _cola(db), isEmpty);
    });

    test('"Sin fecha" se completa con la fecha de hoy (R5)', () async {
      final t = await repo.create(const TaskValues(title: 'Llamar'));
      await repo.complete(t.id);
      final c = (await db.select(db.taskCompletions).get()).single;
      expect(c.occurrenceDate, '2027-03-10');
      expect(c.id, completionId(t.id, hoy));
      expect((await repo.watchUndated().first).single.done, isTrue);
    });

    test('puntual con fecha se completa con su fecha (R5)', () async {
      final viernes = LocalDate(2027, 3, 12);
      final t = await repo.create(
        TaskValues(title: 'Recoger', scheduledDate: viernes),
      );
      await repo.complete(t.id);
      final c = (await db.select(db.taskCompletions).get()).single;
      expect(c.occurrenceDate, '2027-03-12');
    });

    test('puntual ya hecha (completado de otro día) no añade otro', () async {
      final t = await repo.create(const TaskValues(title: 'Llamar'));
      await _sembrarCompletado(db, t.id, LocalDate(2027, 3, 1));
      await repo.complete(t.id);
      expect(await db.select(db.taskCompletions).get(), hasLength(1));
    });

    test('desmarcar una puntual borra todos sus completados vivos', () async {
      await db
          .into(db.tasks)
          .insert(
            TasksCompanion.insert(
              id: 'p1',
              title: 'Llamar',
              version: const Value(2),
            ),
          );
      await _sembrarCompletado(db, 'p1', LocalDate(2027, 3, 1));
      await _sembrarCompletado(db, 'p1', LocalDate(2027, 3, 2));
      await repo.uncomplete('p1');
      expect(await db.select(db.taskCompletions).get(), isEmpty);
      final cola = await _cola(db);
      expect(cola.map((e) => '${e.entity}:${e.op}'), [
        'taskCompletion:delete',
        'taskCompletion:delete',
      ]);
      expect((await repo.watchUndated().first).single.done, isFalse);
    });
  });

  // Spec 009, T013 (data-model.md "Base local drift v7"). Guardia: solo la
  // ficha manda `comment` y `publish`; completar desde cualquier otro sitio
  // manda exactamente las tres claves de siempre.
  group('parte social al completar (spec 009, T013)', () {
    Future<LocalTaskCompletion> unico() =>
        db.select(db.taskCompletions).getSingle();

    test(
      'desde la lista: exactamente taskId, occurrenceDate y completedAt, sin '
      'intención de publicar',
      () async {
        final t = await repo.create(const TaskValues(title: 'Llamar'));
        await repo.complete(t.id);
        final entrada = (await _cola(db)).last;
        expect(_json(entrada).keys.toList()..sort(), [
          'completedAt',
          'occurrenceDate',
          'taskId',
        ]);
        final c = await unico();
        expect((c.comment, c.publishPending, c.hasPhoto), (null, false, false));
      },
    );

    test('desde la ficha con comentario y publicar: los manda y guarda la '
        'intención', () async {
      final t = await repo.create(const TaskValues(title: 'Llamar'));
      await repo.complete(t.id, comment: 'Por fin', publish: true);
      final entrada = (await _cola(db)).last;
      expect(_json(entrada), {
        'taskId': t.id,
        'occurrenceDate': '2027-03-10',
        'completedAt': '2027-03-10T09:30:00.000Z',
        'comment': 'Por fin',
        'publish': true,
      });
      final c = await unico();
      expect((c.comment, c.publishPending), ('Por fin', true));
      expect(cambios, greaterThan(0));
    });

    test(
      'desde la ficha sin publicar ni comentario: solo las tres claves',
      () async {
        final t = await repo.create(const TaskValues(title: 'Llamar'));
        await repo.complete(t.id, comment: null, publish: false);
        expect(_json((await _cola(db)).last).keys.toSet(), {
          'taskId',
          'occurrenceDate',
          'completedAt',
        });
        expect((await unico()).publishPending, isFalse);
      },
    );

    test(
      'con comentario y sin publicar: manda el comentario y no publish',
      () async {
        await _sembrarLunesYJueves(db, 't1');
        await repo.complete(
          't1',
          occurrenceDate: hoy.addDays(1),
          comment: 'Ok',
        );
        expect(_json((await _cola(db)).last), {
          'taskId': 't1',
          'occurrenceDate': '2027-03-11',
          'completedAt': '2027-03-10T09:30:00.000Z',
          'comment': 'Ok',
        });
      },
    );

    // Spec 009, T033 (QA del bloque 4, hallazgo 4; decisiones.md 2026-12-18):
    // al partir una recurrente, lo privado viaja (comentario y foto pendiente)
    // y lo público se retira (nunca `publish` en el alta nueva).
    group('splitFrom (T033)', () {
      final d = LocalDate(2027, 3, 15);
      Future<String> partir() async {
        final original = (await repo.byId('t1'))!;
        return repo.splitFrom(original, d, TaskValues.fromLocal(original));
      }

      Map<String, Object?> altaNueva(List<SyncOutboxData> cola, String nueva) =>
          _json(
            cola.lastWhere(
              (e) =>
                  e.op == 'upsert' &&
                  e.entity == 'taskCompletion' &&
                  e.rowId == completionId(nueva, d),
            ),
          );

      test(
        'con comentario: el alta nueva lleva el comentario y nunca publish',
        () async {
          await _sembrarLunesYJueves(db, 't1');
          await repo.complete(
            't1',
            occurrenceDate: d,
            comment: 'x',
            publish: true,
          );
          final nueva = await partir();
          final c = await unico();
          expect((c.taskId, c.comment, c.publishPending), (nueva, 'x', false));
          expect(altaNueva(await _cola(db), nueva), {
            'taskId': nueva,
            'occurrenceDate': '2027-03-15',
            'completedAt': '2027-03-10T09:30:00.000Z',
            'comment': 'x',
          });
        },
      );

      test('sin comentario: solo las tres claves', () async {
        await _sembrarLunesYJueves(db, 't1');
        await repo.complete('t1', occurrenceDate: d, publish: true);
        final nueva = await partir();
        expect(altaNueva(await _cola(db), nueva).keys.toSet(), {
          'taskId',
          'occurrenceDate',
          'completedAt',
        });
      });

      test('un completado del servidor publicado: delete del antiguo y alta '
          'nueva con su comentario', () async {
        await _sembrarLunesYJueves(db, 't1');
        await db
            .into(db.taskCompletions)
            .insert(
              TaskCompletionsCompanion.insert(
                id: completionId('t1', d),
                taskId: 't1',
                occurrenceDate: d.toString(),
                completedAt: 1000,
                version: const Value(3),
                comment: const Value('Del servidor'),
                publishedAt: const Value(2000),
                postId: const Value('00000000-0000-4000-8000-0000000000a1'),
                hasPhoto: const Value(true),
              ),
            );
        final nueva = await partir();
        final cola = await _cola(db);
        final viejo = cola.singleWhere((e) => e.rowId == completionId('t1', d));
        expect((viejo.op, viejo.baseVersion), ('delete', 3));
        expect(altaNueva(cola, nueva)['comment'], 'Del servidor');
        expect(altaNueva(cola, nueva).containsKey('publish'), isFalse);
        final c = await unico();
        expect((c.postId, c.publishedAt, c.hasPhoto), (null, null, false));
      });

      test('la foto pendiente pasa al id nuevo (con su createdAt) y la del '
          'antiguo ya no existe', () async {
        await _sembrarLunesYJueves(db, 't1');
        await repo.complete('t1', occurrenceDate: d);
        final bytes = Uint8List.fromList([82, 73, 70, 70]);
        await db
            .into(db.pendingPhotos)
            .insert(
              PendingPhotosCompanion.insert(
                completionId: completionId('t1', d),
                bytes: bytes,
                createdAt: 12345,
              ),
            );
        final nueva = await partir();
        final f = await db.select(db.pendingPhotos).getSingle();
        expect(f.completionId, completionId(nueva, d));
        expect(f.bytes, bytes);
        expect(f.createdAt, 12345);
      });

      // Para el aviso del diálogo: ¿algún completado que se mueve está
      // publicado, con intención de publicar o con foto subida?
      group('movesSocialCompletions', () {
        Future<void> sembrar(
          LocalDate dia, {
          int? publishedAt,
          bool publishPending = false,
          bool hasPhoto = false,
        }) => db
            .into(db.taskCompletions)
            .insert(
              TaskCompletionsCompanion.insert(
                id: completionId('t1', dia),
                taskId: 't1',
                occurrenceDate: dia.toString(),
                completedAt: 1000,
                version: const Value(1),
                publishedAt: Value(publishedAt),
                publishPending: Value(publishPending),
                hasPhoto: Value(hasPhoto),
                comment: const Value('solo comentario'),
              ),
            );
        Future<bool> mueve(LocalDate desde) async =>
            repo.movesSocialCompletions((await repo.byId('t1'))!, desde);

        for (final (nombre, publicado, pendiente, foto) in [
          ('publicado', 2000, false, false),
          ('con intención de publicar', null, true, false),
          ('con foto subida', null, false, true),
        ]) {
          test('$nombre: sí', () async {
            await _sembrarLunesYJueves(db, 't1');
            await sembrar(
              d,
              publishedAt: publicado,
              publishPending: pendiente,
              hasPhoto: foto,
            );
            expect(await mueve(d), isTrue);
          });
        }

        test('solo con comentario o sin completados: no', () async {
          await _sembrarLunesYJueves(db, 't1');
          expect(await mueve(d), isFalse);
          await sembrar(d);
          expect(await mueve(d), isFalse);
        });

        test('uno publicado anterior a d no se mueve: no', () async {
          await _sembrarLunesYJueves(db, 't1');
          await sembrar(LocalDate(2027, 3, 8), publishedAt: 2000);
          expect(await mueve(d), isFalse);
        });

        test('partir en su sitio (d = inicio): no se mueve nada', () async {
          await _sembrarLunesYJueves(db, 't1');
          final inicio = LocalDate.parse(
            (await repo.byId('t1'))!.recurrenceStartDate!,
          );
          await sembrar(inicio, publishedAt: 2000);
          expect(await mueve(inicio), isFalse);
        });
      });

      test('un completado antiguo nunca subido se mueve sin dejar delete en '
          'la cola', () async {
        await _sembrarLunesYJueves(db, 't1');
        await repo.complete('t1', occurrenceDate: d, comment: 'x');
        await partir();
        final cola = await _cola(db);
        expect(cola.where((e) => e.rowId == completionId('t1', d)), isEmpty);
      });
    });

    // QA del bloque 1, leve 2, y del bloque 3, hallazgo 3: el comentario se
    // normaliza antes de enviarlo (si no, el servidor rechazaría el completado).
    test(
      'el comentario pegado con CRLF y controles sale normalizado',
      () async {
        final t = await repo.create(const TaskValues(title: 'Llamar'));
        await repo.complete(
          t.id,
          comment: '  Uno\r\nDos\u202e\t ',
          publish: true,
        );
        expect(_json((await _cola(db)).last)['comment'], 'Uno\nDos');
        expect((await unico()).comment, 'Uno\nDos');
      },
    );

    test('un comentario sin nada visible no viaja', () async {
      final t = await repo.create(const TaskValues(title: 'Llamar'));
      await repo.complete(t.id, comment: ' \u200b \r\n');
      expect(_json((await _cola(db)).last).keys.toSet(), {
        'taskId',
        'occurrenceDate',
        'completedAt',
      });
      expect((await unico()).comment, isNull);
    });

    test(
      'desmarcar borra la foto pendiente del completado y solo esa',
      () async {
        await _sembrarLunesYJueves(db, 't1');
        final jueves = hoy.addDays(1);
        final lunes = LocalDate(2027, 3, 15);
        await repo.complete('t1', occurrenceDate: jueves);
        await repo.complete('t1', occurrenceDate: lunes);
        for (final d in [jueves, lunes]) {
          await db
              .into(db.pendingPhotos)
              .insert(
                PendingPhotosCompanion.insert(
                  completionId: completionId('t1', d),
                  bytes: Uint8List.fromList([1]),
                  createdAt: 1,
                ),
              );
        }

        await repo.uncomplete('t1', occurrenceDate: jueves);

        final fotos = await db.select(db.pendingPhotos).get();
        expect(fotos.map((f) => f.completionId), [completionId('t1', lunes)]);
      },
    );

    test('desmarcar una no recurrente borra la foto pendiente', () async {
      final t = await repo.create(const TaskValues(title: 'Llamar'));
      await repo.complete(t.id);
      final c = await unico();
      await db
          .into(db.pendingPhotos)
          .insert(
            PendingPhotosCompanion.insert(
              completionId: c.id,
              bytes: Uint8List.fromList([1]),
              createdAt: 1,
            ),
          );
      await repo.uncomplete(t.id);
      expect(await db.select(db.pendingPhotos).get(), isEmpty);
    });
  });

  group('completado provisional (spec 007, T008)', () {
    late DateTime reloj;
    late String zona;
    late TasksRepository conZona;

    setUp(() {
      reloj = ahora;
      zona = 'Europe/Madrid';
      conZona = TasksRepository(
        db,
        Outbox(db),
        onLocalChange: () {},
        today: () => hoy,
        timeZone: () => zona,
        now: () => reloj,
        newId: () => 'z-${n++}',
      );
    });

    Future<LocalTaskCompletion> unico() =>
        db.select(db.taskCompletions).getSingle();

    test('completar deja la copa pendiente y el día de copas en la zona del '
        'perfil, no en UTC', () async {
      // 09:30 UTC del 10 de marzo = 22:30 del 9 en Pago Pago (UTC−11).
      zona = 'Pacific/Pago_Pago';
      final t = await conZona.create(const TaskValues(title: 'Llamar'));
      await conZona.complete(t.id);
      final c = await unico();
      expect((c.pointsAwarded, c.cupDate), (null, '2027-03-09'));
    });

    test(
      '23:59 y 00:01 en Europe/Madrid caen en días de copas distintos',
      () async {
        final a = await conZona.create(const TaskValues(title: 'A'));
        final b = await conZona.create(const TaskValues(title: 'B'));
        reloj = DateTime.utc(2027, 3, 10, 22, 59); // 23:59 en Madrid (CET)
        await conZona.complete(a.id);
        reloj = DateTime.utc(2027, 3, 10, 23, 1); // 00:01 del 11
        await conZona.complete(b.id);

        final dias = {
          for (final c in await db.select(db.taskCompletions).get())
            c.taskId: c.cupDate,
        };
        expect(dias, {a.id: '2027-03-10', b.id: '2027-03-11'});
      },
    );

    test('desmarcar una copa confirmada y volver a marcar deja una sola fila, '
        'provisional', () async {
      await _sembrarLunesYJueves(db, 't1');
      final lunes = LocalDate(2027, 3, 8);
      await db
          .into(db.taskCompletions)
          .insert(
            TaskCompletionsCompanion.insert(
              id: completionId('t1', lunes),
              taskId: 't1',
              occurrenceDate: lunes.toString(),
              completedAt: DateTime.utc(2027, 3, 8, 19).millisecondsSinceEpoch,
              pointsAwarded: const Value(1),
              cupDate: const Value('2027-03-08'),
              version: const Value(2),
            ),
          );

      await conZona.uncomplete('t1', occurrenceDate: lunes);
      await conZona.complete('t1', occurrenceDate: lunes);

      final c = await unico();
      expect(c.id, completionId('t1', lunes));
      expect((c.pointsAwarded, c.cupDate), (null, '2027-03-10'));
    });

    // QA del bloque 2, hallazgo 2: una zona que la app no conoce no impide
    // completar; se usa la zona por defecto y queda un aviso.
    test('con una zona desconocida completa igual, con el día de la zona por '
        'defecto', () async {
      final avisos = <String>[];
      final anterior = debugPrint;
      debugPrint = (m, {wrapWidth}) => avisos.add(m ?? '');
      addTearDown(() => debugPrint = anterior);
      zona = 'Marte/Olympus';
      reloj = DateTime.utc(2027, 3, 10, 23, 30); // 00:30 del 11 en Madrid
      final t = await conZona.create(const TaskValues(title: 'Llamar'));
      await conZona.complete(t.id);
      final c = await unico();
      expect((c.pointsAwarded, c.cupDate), (null, '2027-03-11'));
      expect(await _cola(db), hasLength(2));
      expect(avisos, isNotEmpty);
    });

    test('el payload del push no lleva la copa ni el día de copas', () async {
      final t = await conZona.create(const TaskValues(title: 'Llamar'));
      await conZona.complete(t.id);
      final entrada = (await _cola(db)).last;
      expect(entrada.entity, 'taskCompletion');
      expect(_json(entrada).keys.toSet(), {
        'taskId',
        'occurrenceDate',
        'completedAt',
      });
    });

    test('splitFrom pasa el completado a la tarea nueva con el día de copas '
        'recalculado de su completedAt y la copa pendiente', () async {
      await _sembrarLunesYJueves(db, 't1');
      final d = LocalDate(2027, 3, 15);
      await db
          .into(db.taskCompletions)
          .insert(
            TaskCompletionsCompanion.insert(
              id: completionId('t1', d),
              taskId: 't1',
              occurrenceDate: d.toString(),
              // 00:30 del 11 en Madrid (adelantado).
              completedAt: DateTime.utc(
                2027,
                3,
                10,
                23,
                30,
              ).millisecondsSinceEpoch,
              pointsAwarded: const Value(1),
              cupDate: const Value('2000-01-01'),
              version: const Value(1),
            ),
          );

      final original = (await conZona.byId('t1'))!;
      final nuevaId = await conZona.splitFrom(
        original,
        d,
        TaskValues.fromLocal(original),
      );

      final c = await unico();
      expect(c.taskId, nuevaId);
      expect((c.pointsAwarded, c.cupDate), (null, '2027-03-11'));
    });
  });

  group('skip / moveOnly / restoreOccurrence', () {
    test('saltar crea la excepción SKIP con el id derivado', () async {
      await _sembrarLunesYJueves(db, 't1');
      final lunes = LocalDate(2027, 3, 15);
      await repo.skip('t1', lunes);

      final dias =
          (await repo
                  .watchOccurrences(DateRange(hoy, LocalDate(2027, 3, 18)))
                  .first)
              .map((o) => o.occurrence.date);
      expect(dias, [LocalDate(2027, 3, 11), LocalDate(2027, 3, 18)]);
      final cola = await _cola(db);
      expect(cola.map(_resumen), [
        'taskException:upsert:${exceptionId('t1', lunes)}',
      ]);
      expect(_json(cola.single), {
        'taskId': 't1',
        'occurrenceDate': '2027-03-15',
        'kind': 'SKIP',
        'newDate': null,
        'newStartTime': null,
        'newDurationMinutes': null,
      });
    });

    test(
      '"Deshacer" del salto (restoreOccurrence) sin enviar deja la cola vacía',
      () async {
        await _sembrarLunesYJueves(db, 't1');
        final lunes = LocalDate(2027, 3, 15);
        await repo.skip('t1', lunes);
        await repo.restoreOccurrence('t1', lunes);
        expect(await db.select(db.taskExceptions).get(), isEmpty);
        expect(await _cola(db), isEmpty);
      },
    );

    test(
      'mover "solo esta" guarda solo lo que cambia (US3-2, US3-4)',
      () async {
        await _sembrarLunesYJueves(db, 't1');
        final jueves = LocalDate(2027, 3, 11);
        await repo.moveOnly(
          't1',
          jueves,
          date: jueves,
          startTime: 20 * 60,
          durationMinutes: 60,
        );
        final cola = await _cola(db);
        expect(_json(cola.single), {
          'taskId': 't1',
          'occurrenceDate': '2027-03-11',
          'kind': 'MOVE',
          'newDate': null,
          'newStartTime': '20:00',
          'newDurationMinutes': null,
        });
        final o = (await repo.watchOccurrences(semana).first).first.occurrence;
        expect(o.startTime, 20 * 60);
        expect(o.moved, isTrue);
      },
    );

    test('volver a los valores de la plantilla borra la excepción', () async {
      await _sembrarLunesYJueves(db, 't1');
      final jueves = LocalDate(2027, 3, 11);
      await _sembrarExcepcion(
        db,
        't1',
        jueves,
        kind: 'MOVE',
        newStartTime: 1200,
      );
      await repo.moveOnly(
        't1',
        jueves,
        date: jueves,
        startTime: 18 * 60,
        durationMinutes: 60,
      );
      expect(await db.select(db.taskExceptions).get(), isEmpty);
      final cola = await _cola(db);
      expect(cola.map(_resumen), [
        'taskException:delete:${exceptionId('t1', jueves)}',
      ]);
    });

    test('"solo esta" no puede quitar la hora ni la duración', () async {
      await _sembrarLunesYJueves(db, 't1');
      final jueves = LocalDate(2027, 3, 11);
      await expectLater(
        repo.moveOnly(
          't1',
          jueves,
          date: jueves,
          startTime: null,
          durationMinutes: null,
        ),
        throwsA(isA<TaskValidationException>()),
      );
      await expectLater(
        repo.moveOnly(
          't1',
          jueves,
          date: jueves,
          startTime: 19 * 60,
          durationMinutes: null,
        ),
        throwsA(isA<TaskValidationException>()),
      );
      expect(await _cola(db), isEmpty);
    });

    test('saltar o mover una tarea no recurrente lanza error', () async {
      final t = await repo.create(TaskValues(title: 'A', scheduledDate: hoy));
      await expectLater(repo.skip(t.id, hoy), throwsArgumentError);
      await expectLater(
        repo.moveOnly(
          t.id,
          hoy,
          date: hoy,
          startTime: null,
          durationMinutes: null,
        ),
        throwsArgumentError,
      );
    });
  });

  group('splitFrom ("esta y las siguientes")', () {
    // Lunes 15 de marzo de 2027: D, posterior a hoy.
    final d = LocalDate(2027, 3, 15);
    final antesDeD = DateRange(LocalDate(2027, 2, 1), d.addDays(-1));

    Future<List<String>> anteriores() async => [
      for (final o in await repo.watchOccurrences(antesDeD).first)
        _ocurrencia(o.occurrence),
    ];

    Future<void> sembrar() async {
      await _sembrarLunesYJueves(db, 't1');
      // Antes de D: un salto y un completado.
      await _sembrarExcepcion(db, 't1', LocalDate(2027, 3, 8));
      await _sembrarCompletado(db, 't1', LocalDate(2027, 3, 4));
      // Desde D: una movida, un salto y un completado (adelantado) del día D.
      await _sembrarExcepcion(db, 't1', d, kind: 'MOVE', newStartTime: 1200);
      await _sembrarExcepcion(db, 't1', LocalDate(2027, 3, 22));
      await _sembrarCompletado(db, 't1', d, completedAt: 4242);
    }

    TaskValues nuevos(LocalTask t) =>
        TaskValues.fromLocal(t).copyWith(startTime: () => 19 * 60);

    test('sin carryFutureExceptions: cierra la original, crea la nueva, '
        'borra las excepciones futuras y pasa el completado de D', () async {
      await sembrar();
      final previas = await anteriores();

      final original = (await repo.byId('t1'))!;
      final nuevaId = await repo.splitFrom(original, d, nuevos(original));

      expect(nuevaId, 'nueva-0');
      final o = (await repo.byId('t1'))!;
      expect(o.recurrenceEndDate, '2027-03-14');
      expect(o.startTime, 18 * 60);
      final nueva = (await repo.byId(nuevaId))!;
      expect(nueva.recurrenceStartDate, '2027-03-15');
      expect(nueva.recurrenceEndDate, isNull);
      expect(nueva.startTime, 19 * 60);
      expect(nueva.alarmOffsetMinutes, 10); // hereda la alarma (R6-b)
      expect(nueva.groupId, 'g1');
      expect(nueva.scheduledDate, isNull);

      final excepciones = await db.select(db.taskExceptions).get();
      expect(excepciones.map((e) => e.occurrenceDate), ['2027-03-08']);

      final completados = await db.select(db.taskCompletions).get();
      expect(
        completados.map((c) => '${c.taskId}:${c.occurrenceDate}:${c.id}'),
        unorderedEquals([
          't1:2027-03-04:${completionId('t1', LocalDate(2027, 3, 4))}',
          '$nuevaId:2027-03-15:${completionId(nuevaId, d)}',
        ]),
      );
      final pasado = completados.singleWhere((c) => c.taskId == nuevaId);
      expect(pasado.completedAt, 4242);

      expect(await anteriores(), previas);

      final desdeD =
          (await repo
                  .watchOccurrences(DateRange(d, LocalDate(2027, 3, 22)))
                  .first)
              .map((e) => e.occurrence)
              .toList();
      expect(
        desdeD.map((o) => '${o.taskId}:${o.date}:${o.startTime}:${o.done}'),
        [
          '$nuevaId:2027-03-15:1140:true',
          '$nuevaId:2027-03-18:1140:false',
          '$nuevaId:2027-03-22:1140:false',
        ],
      );

      final cola = await _cola(db);
      expect(cola.map(_resumen), [
        'task:upsert:t1',
        'task:upsert:$nuevaId',
        'taskException:delete:${exceptionId('t1', d)}',
        'taskException:delete:${exceptionId('t1', LocalDate(2027, 3, 22))}',
        'taskCompletion:upsert:${completionId(nuevaId, d)}',
        'taskCompletion:delete:${completionId('t1', d)}',
      ]);
      expect(cola.first.baseVersion, 3);
      expect(_json(cola.first)['recurrenceEndDate'], '2027-03-14');
      expect(_json(cola[1])['recurrenceStartDate'], '2027-03-15');
      expect(_json(cola[1])['startTime'], '19:00');
      expect(_json(cola[4]), {
        'taskId': nuevaId,
        'occurrenceDate': '2027-03-15',
        'completedAt': DateTime.fromMillisecondsSinceEpoch(
          4242,
          isUtc: true,
        ).toIso8601String(),
      });
      expect(cambios, 1);
    });

    test('con carryFutureExceptions: copia las excepciones futuras a la nueva', () async {
      await sembrar();
      final previas = await anteriores();

      final original = (await repo.byId('t1'))!;
      final nuevaId = await repo.splitFrom(
        original,
        d,
        nuevos(original),
        carryFutureExceptions: true,
      );

      final excepciones = await db.select(db.taskExceptions).get();
      expect(
        excepciones.map(
          (e) => '${e.taskId}:${e.occurrenceDate}:${e.kind}:${e.id}',
        ),
        unorderedEquals([
          't1:2027-03-08:SKIP:${exceptionId('t1', LocalDate(2027, 3, 8))}',
          '$nuevaId:2027-03-15:MOVE:${exceptionId(nuevaId, d)}',
          '$nuevaId:2027-03-22:SKIP:'
              '${exceptionId(nuevaId, LocalDate(2027, 3, 22))}',
        ]),
      );
      expect(await anteriores(), previas);

      final desdeD =
          (await repo
                  .watchOccurrences(DateRange(d, LocalDate(2027, 3, 22)))
                  .first)
              .map((e) => '${e.occurrence.date}:${e.occurrence.startTime}');
      // El lunes 15 conserva su MOVE a las 20:00; el 22 sigue saltado.
      expect(desdeD, ['2027-03-15:1200', '2027-03-18:1140']);

      final cola = await _cola(db);
      expect(cola.map(_resumen), [
        'task:upsert:t1',
        'task:upsert:$nuevaId',
        'taskException:upsert:${exceptionId(nuevaId, d)}',
        'taskException:delete:${exceptionId('t1', d)}',
        'taskException:upsert:${exceptionId(nuevaId, LocalDate(2027, 3, 22))}',
        'taskException:delete:${exceptionId('t1', LocalDate(2027, 3, 22))}',
        'taskCompletion:upsert:${completionId(nuevaId, d)}',
        'taskCompletion:delete:${completionId('t1', d)}',
      ]);
    });

    test('en la fecha de inicio edita en sitio', () async {
      final t = await repo.create(
        TaskValues(
          title: 'Correr',
          startTime: 7 * 60,
          recurrenceType: RecurrenceType.daily,
          recurrenceStartDate: d,
        ),
      );
      await _sembrarExcepcion(db, t.id, d.addDays(2));
      final id = await repo.splitFrom(
        t,
        d,
        TaskValues.fromLocal(t).copyWith(startTime: () => 8 * 60),
      );
      expect(id, t.id);
      final tareas = await db.select(db.tasks).get();
      expect(tareas, hasLength(1));
      expect(tareas.single.startTime, 8 * 60);
      expect(tareas.single.recurrenceStartDate, '2027-03-15');
      expect(tareas.single.recurrenceEndDate, isNull);
      // Las excepciones futuras tampoco se arrastran en sitio (R6-b).
      expect(await db.select(db.taskExceptions).get(), isEmpty);
    });

    test('desde hoy está permitido', () async {
      await _sembrarLunesYJueves(db, 't1');
      final jueves = LocalDate(2027, 3, 11);
      final hoyRepo = TasksRepository(
        db,
        Outbox(db),
        onLocalChange: () {},
        today: () => jueves,
        timeZone: () => 'Europe/Madrid',
        newId: () => 'otra',
      );
      final t = (await repo.byId('t1'))!;
      final id = await hoyRepo.splitFrom(t, jueves, TaskValues.fromLocal(t));
      expect(id, 'otra');
      expect((await repo.byId('t1'))!.recurrenceEndDate, '2027-03-10');
    });

    test('en el pasado lanza error y no escribe nada', () async {
      await _sembrarLunesYJueves(db, 't1');
      final t = (await repo.byId('t1'))!;
      await expectLater(
        repo.splitFrom(t, LocalDate(2027, 3, 8), TaskValues.fromLocal(t)),
        throwsArgumentError,
      );
      expect(await _cola(db), isEmpty);
      expect(cambios, 0);
    });

    test('valida los valores nuevos con las reglas de R12', () async {
      await _sembrarLunesYJueves(db, 't1');
      final t = (await repo.byId('t1'))!;
      await expectLater(
        repo.splitFrom(t, d, TaskValues.fromLocal(t).copyWith(title: '   ')),
        throwsA(isA<TaskValidationException>()),
      );
      expect(await _cola(db), isEmpty);
    });
  });

  group('delete', () {
    test('borrar una recurrente encola los delete de sus excepciones antes '
        'que el de la tarea', () async {
      await _sembrarLunesYJueves(db, 't1');
      await _sembrarExcepcion(db, 't1', LocalDate(2027, 3, 8));
      await _sembrarExcepcion(db, 't1', LocalDate(2027, 3, 11));
      await repo.delete('t1');

      expect(await db.select(db.tasks).get(), isEmpty);
      expect(await db.select(db.taskExceptions).get(), isEmpty);
      final cola = await _cola(db);
      expect(cola.map((e) => '${e.entity}:${e.op}'), [
        'taskException:delete',
        'taskException:delete',
        'task:delete',
      ]);
      expect(cola.last.baseVersion, 3);
      expect(cambios, 1);
    });

    test('borrar una tarea que no existe no hace nada', () async {
      await repo.delete('nada');
      expect(await _cola(db), isEmpty);
      expect(cambios, 0);
    });
  });

  group('validación (research R12)', () {
    final casos = <String, (TaskValues, String)>{
      'título vacío': (const TaskValues(title: '   '), 'title'),
      'título de 201': (TaskValues(title: 'a' * 201), 'title'),
      'notas de 2001': (TaskValues(title: 'a', notes: 'n' * 2001), 'notes'),
      'hora sin fecha ni recurrencia': (
        const TaskValues(title: 'a', startTime: 600),
        'scheduledDate',
      ),
      'alarma fija sin fecha ni recurrencia': (
        const TaskValues(title: 'a', alarmTime: 600),
        'scheduledDate',
      ),
      'duración sin hora': (
        TaskValues(title: 'a', scheduledDate: hoy, durationMinutes: 30),
        'durationMinutes',
      ),
      'duración 0': (
        TaskValues(
          title: 'a',
          scheduledDate: hoy,
          startTime: 600,
          durationMinutes: 0,
        ),
        'durationMinutes',
      ),
      'duración 1441': (
        TaskValues(
          title: 'a',
          scheduledDate: hoy,
          startTime: 600,
          durationMinutes: 1441,
        ),
        'durationMinutes',
      ),
      'minutos antes sin hora': (
        TaskValues(title: 'a', scheduledDate: hoy, alarmOffsetMinutes: 10),
        'alarmOffsetMinutes',
      ),
      'minutos antes 1441': (
        TaskValues(
          title: 'a',
          scheduledDate: hoy,
          startTime: 600,
          alarmOffsetMinutes: 1441,
        ),
        'alarmOffsetMinutes',
      ),
      'alarma fija con hora de inicio': (
        TaskValues(
          title: 'a',
          scheduledDate: hoy,
          startTime: 600,
          alarmTime: 540,
        ),
        'alarmTime',
      ),
      'hora fuera de rango': (
        TaskValues(title: 'a', scheduledDate: hoy, startTime: 1440),
        'startTime',
      ),
      'fecha con recurrencia': (
        TaskValues(
          title: 'a',
          scheduledDate: hoy,
          recurrenceType: RecurrenceType.daily,
          recurrenceStartDate: hoy,
        ),
        'scheduledDate',
      ),
      'recurrencia sin inicio': (
        const TaskValues(title: 'a', recurrenceType: RecurrenceType.daily),
        'recurrenceStartDate',
      ),
      'fin antes del inicio': (
        TaskValues(
          title: 'a',
          recurrenceType: RecurrenceType.daily,
          recurrenceStartDate: hoy,
          recurrenceEndDate: hoy.addDays(-1),
        ),
        'recurrenceEndDate',
      ),
      'diaria con días': (
        TaskValues(
          title: 'a',
          recurrenceType: RecurrenceType.daily,
          recurrenceDays: const [1],
          recurrenceStartDate: hoy,
        ),
        'recurrenceDays',
      ),
      'semanal sin días': (
        TaskValues(
          title: 'a',
          recurrenceType: RecurrenceType.weekly,
          recurrenceDays: const [],
          recurrenceStartDate: hoy,
        ),
        'recurrenceDays',
      ),
      'semanal con el día 8': (
        TaskValues(
          title: 'a',
          recurrenceType: RecurrenceType.weekly,
          recurrenceDays: const [1, 8],
          recurrenceStartDate: hoy,
        ),
        'recurrenceDays',
      ),
      'mensual con dos días': (
        TaskValues(
          title: 'a',
          recurrenceType: RecurrenceType.monthly,
          recurrenceDays: const [1, 15],
          recurrenceStartDate: hoy,
        ),
        'recurrenceDays',
      ),
      'mensual con el día 32': (
        TaskValues(
          title: 'a',
          recurrenceType: RecurrenceType.monthly,
          recurrenceDays: const [32],
          recurrenceStartDate: hoy,
        ),
        'recurrenceDays',
      ),
      'días sin recurrencia': (
        const TaskValues(title: 'a', recurrenceDays: [1]),
        'recurrenceDays',
      ),
      'inicio sin recurrencia': (
        TaskValues(title: 'a', recurrenceStartDate: hoy),
        'recurrenceStartDate',
      ),
    };

    for (final MapEntry(key: nombre, value: (valores, campo))
        in casos.entries) {
      test('rechaza: $nombre ($campo)', () async {
        await expectLater(
          repo.create(valores),
          throwsA(
            isA<TaskValidationException>().having(
              (e) => e.field,
              'field',
              campo,
            ),
          ),
        );
        expect(await db.select(db.tasks).get(), isEmpty);
        expect(await _cola(db), isEmpty);
        expect(cambios, 0);
      });
    }

    test(
      'acepta los límites: 200 de título, 2000 de notas, 1440 min, mensual 31',
      () async {
        await repo.create(
          TaskValues(
            title: 'a' * 200,
            notes: 'n' * 2000,
            startTime: 0,
            durationMinutes: 1440,
            alarmOffsetMinutes: 1440,
            recurrenceType: RecurrenceType.monthly,
            recurrenceDays: const [31],
            recurrenceStartDate: hoy,
            recurrenceEndDate: hoy,
          ),
        );
        await repo.create(
          TaskValues(title: 'b', scheduledDate: hoy, alarmTime: 1439),
        );
        await repo.create(
          TaskValues(
            title: 'c',
            recurrenceType: RecurrenceType.monthly,
            recurrenceDays: const [5, 5],
            recurrenceStartDate: hoy,
          ),
        );
        expect(await db.select(db.tasks).get(), hasLength(3));
      },
    );
  });

  group('orden de "Sin fecha"', () {
    test('es el orden de creación (ids UUIDv7), no el del título', () async {
      // Repositorio con los ids reales (UUIDv7), no los de prueba.
      final real = TasksRepository(
        db,
        Outbox(db),
        onLocalChange: () {},
        today: () => hoy,
        timeZone: () => 'Europe/Madrid',
        now: () => ahora,
      );
      const titulos = ['Zapatos', 'Bolsa', 'Mesa', 'Ajo'];
      for (final t in titulos) {
        await real.create(TaskValues(title: t));
        // Los ids UUIDv7 llevan los milisegundos de creación.
        await Future<void>.delayed(const Duration(milliseconds: 3));
      }
      final lista = await real.watchUndated().first;
      expect([for (final u in lista) u.task.title], titulos);
    });
  });

  // Completar desde la ficha con foto y desmarcar lo que tiene parte social
  // (spec 009, T017).
  group('ficha: foto al completar y desmarcar con lo social (T017)', () {
    final jueves = LocalDate(2027, 3, 11);
    final webp = Uint8List.fromList([82, 73, 70, 70, 1, 2]);

    test('la foto se guarda como pendiente del mismo completado', () async {
      await _sembrarLunesYJueves(db, 't1');
      await repo.complete(
        't1',
        occurrenceDate: jueves,
        comment: 'Hecho',
        publish: true,
        photo: webp,
      );
      final foto = await db.select(db.pendingPhotos).getSingle();
      expect(foto.completionId, completionId('t1', jueves));
      expect(foto.bytes, webp);
      // La foto nunca viaja en el push: el payload no la menciona.
      final cola = await db.select(db.syncOutbox).get();
      expect(cola.single.payload, isNot(contains('photo')));
    });

    test('sin foto no hay foto pendiente', () async {
      await _sembrarLunesYJueves(db, 't1');
      await repo.complete('t1', occurrenceDate: jueves);
      expect(await db.select(db.pendingPhotos).get(), isEmpty);
    });

    test('si ya estaba completada, la foto no se guarda', () async {
      await _sembrarLunesYJueves(db, 't1');
      await repo.complete('t1', occurrenceDate: jueves);
      await repo.complete('t1', occurrenceDate: jueves, photo: webp);
      expect(await db.select(db.pendingPhotos).get(), isEmpty);
    });

    group('uncompleteLosesSocial', () {
      Future<void> sembrar({
        int? publishedAt,
        bool publishPending = false,
        bool hasPhoto = false,
      }) => db
          .into(db.taskCompletions)
          .insert(
            TaskCompletionsCompanion.insert(
              id: completionId('t1', jueves),
              taskId: 't1',
              occurrenceDate: jueves.toString(),
              completedAt: 1000,
              version: const Value(1),
              publishedAt: Value(publishedAt),
              publishPending: Value(publishPending),
              hasPhoto: Value(hasPhoto),
              comment: const Value('solo comentario'),
            ),
          );
      Future<bool> pierde() =>
          repo.uncompleteLosesSocial('t1', occurrenceDate: jueves);

      for (final (nombre, publicado, pendiente, foto) in [
        ('publicado', 2000, false, false),
        ('con intención de publicar', null, true, false),
        ('con foto subida', null, false, true),
      ]) {
        test('$nombre: sí', () async {
          await _sembrarLunesYJueves(db, 't1');
          await sembrar(
            publishedAt: publicado,
            publishPending: pendiente,
            hasPhoto: foto,
          );
          expect(await pierde(), isTrue);
        });
      }

      test('con foto pendiente de subir: sí', () async {
        await _sembrarLunesYJueves(db, 't1');
        await repo.complete('t1', occurrenceDate: jueves, photo: webp);
        expect(await pierde(), isTrue);
      });

      test('solo con comentario, sin completar o de otro día: no', () async {
        await _sembrarLunesYJueves(db, 't1');
        expect(await pierde(), isFalse);
        await sembrar();
        expect(await pierde(), isFalse);
        expect(
          await repo.uncompleteLosesSocial(
            't1',
            occurrenceDate: LocalDate(2027, 3, 8),
          ),
          isFalse,
        );
      });
    });
  });
}
