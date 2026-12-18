// T009: bandeja "Sin hora" y asignación de hora (FR-008, research R7, US2-5).
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/schedule/day_layout.dart';
import 'package:taskillo/features/schedule/day_screen.dart';
import 'package:taskillo/features/schedule/day_timeline.dart';
import 'package:taskillo/features/tasks/edit_scope_dialog.dart';
import 'package:taskillo/features/tasks/task_actions.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';
import 'package:taskillo/sync/outbox.dart';

import 'package:taskillo/features/schedule/schedule_providers.dart';

import '../../support/fake_tasks_repo.dart';

final hoy = hoyDePrueba;

/// 10:30 hora local del 10-3-2027.
DateTime _reloj() => DateTime.utc(2027, 3, 10, 9, 30);

void main() {
  group('escritura con el repositorio real', () {
    late AppDatabase db;
    late TasksRepository repo;
    late int cambios;
    late int n;

    setUp(() {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      db = AppDatabase(NativeDatabase.memory());
      cambios = 0;
      n = 0;
      repo = TasksRepository(
        db,
        Outbox(db),
        onLocalChange: () => cambios++,
        today: () => hoy,
        timeZone: () => 'Europe/Madrid',
        now: () => DateTime.utc(2027, 3, 10, 9, 30),
        newId: () => 'id-${n++}',
      );
    });
    tearDown(() => db.close());

    /// Monta un contexto con `TaskActions` sobre [repo] y llama a [cuerpo].
    Future<T> conAcciones<T>(
      WidgetTester tester,
      Future<T> Function(TaskActions acc) cuerpo,
    ) async {
      late TaskActions acc;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tasksRepositoryProvider.overrideWithValue(repo),
            todayProvider.overrideWithValue(() => hoy),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) {
                  acc = TaskActions.of(context, ref.read);
                  return const SizedBox();
                },
              ),
            ),
          ),
        ),
      );
      final r = await tester.runAsync(() => cuerpo(acc));
      await tester.pump();
      return r as T;
    }

    Future<TaskOccurrence> ocurrencia(
      WidgetTester tester,
      String id,
      LocalDate dia,
    ) async {
      final lista = (await tester.runAsync(
        () => repo
            .watchOccurrences(DateRange(dia, dia), mode: RangeMode.touches)
            .first,
      ))!;
      return lista.firstWhere((o) => o.task.id == id);
    }

    testWidgets('una puntual pasa a las 16:00 y sale en el cuadrante (US2-5)', (
      tester,
    ) async {
      final t = (await tester.runAsync(
        () => repo.create(TaskValues(title: 'Dentista', scheduledDate: hoy)),
      ))!;
      final o = await ocurrencia(tester, t.id, hoy);
      expect(TaskActions.puedeAsignarHora(o), isTrue);
      await conAcciones(tester, (a) => a.writeStartTime(o, 16 * 60, null));

      final despues = await ocurrencia(tester, t.id, hoy);
      expect(despues.occurrence.startTime, 960);
      final tramo = sliceForDay(despues.occurrence, hoy)!;
      expect(tramo.startMinute, 960);
      expect(tramo.isMark, isTrue); // sin duración: sale como marca
      expect(cambios, 2); // la alta y la hora: el motor de alarmas se entera
    });

    testWidgets('recurrente "solo esta": excepción MOVE y las demás siguen '
        'sin hora', (tester) async {
      final t = (await tester.runAsync(
        () => repo.create(
          TaskValues(
            title: 'Regar',
            recurrenceType: RecurrenceType.daily,
            recurrenceStartDate: hoy.addDays(-3),
          ),
        ),
      ))!;
      final o = await ocurrencia(tester, t.id, hoy);
      await conAcciones(
        tester,
        (a) => a.writeStartTime(o, 16 * 60, EditScope.soloEsta),
      );

      final excepciones = (await tester.runAsync(
        () => db.select(db.taskExceptions).get(),
      ))!;
      expect(excepciones, hasLength(1));
      expect(excepciones.single.kind, 'MOVE');
      expect(excepciones.single.occurrenceDate, hoy.toString());
      expect(excepciones.single.newStartTime, 960);
      expect((await ocurrencia(tester, t.id, hoy)).occurrence.startTime, 960);
      expect(
        (await ocurrencia(tester, t.id, hoy.addDays(1))).occurrence.startTime,
        isNull,
      );
      expect(
        (await ocurrencia(tester, t.id, hoy.addDays(-1))).occurrence.startTime,
        isNull,
      );
    });

    testWidgets(
      'recurrente "esta y las siguientes": las anteriores no cambian',
      (tester) async {
        final t = (await tester.runAsync(
          () => repo.create(
            TaskValues(
              title: 'Regar',
              recurrenceType: RecurrenceType.daily,
              recurrenceStartDate: hoy.addDays(-3),
            ),
          ),
        ))!;
        final o = await ocurrencia(tester, t.id, hoy);
        await conAcciones(
          tester,
          (a) => a.writeStartTime(o, 16 * 60, EditScope.estaYSiguientes),
        );

        final hoyLista = (await tester.runAsync(
          () => repo.watchOccurrences(DateRange(hoy, hoy.addDays(1))).first,
        ))!;
        expect(hoyLista.map((x) => x.occurrence.startTime), [960, 960]);
        expect(
          (await ocurrencia(
            tester,
            t.id,
            hoy.addDays(-1),
          )).occurrence.startTime,
          isNull,
        );
      },
    );

    testWidgets('hora fija de aviso: pasa a "0 minutos antes" con mensaje', (
      tester,
    ) async {
      final t = (await tester.runAsync(
        () => repo.create(
          TaskValues(title: 'Pastilla', scheduledDate: hoy, alarmTime: 9 * 60),
        ),
      ))!;
      final o = await ocurrencia(tester, t.id, hoy);
      await conAcciones(tester, (a) => a.writeStartTime(o, 16 * 60, null));

      final fila = (await tester.runAsync(() => repo.byId(t.id)))!;
      expect(fila.startTime, 960);
      expect(fila.alarmTime, isNull);
      expect(fila.alarmOffsetMinutes, 0);
      expect(find.textContaining('09:00'), findsOneWidget);
      expect(find.textContaining('0 minutos antes'), findsOneWidget);
    });

    testWidgets(
      '"solo esta" conserva la hora fija de aviso y avisa de que no cambia',
      (tester) async {
        final t = (await tester.runAsync(
          () => repo.create(
            TaskValues(
              title: 'Pastilla',
              recurrenceType: RecurrenceType.daily,
              recurrenceStartDate: hoy.addDays(-1),
              alarmTime: 9 * 60,
            ),
          ),
        ))!;
        final o = await ocurrencia(tester, t.id, hoy);
        await conAcciones(
          tester,
          (a) => a.writeStartTime(o, 16 * 60, EditScope.soloEsta),
        );
        final fila = (await tester.runAsync(() => repo.byId(t.id)))!;
        expect(fila.alarmTime, 9 * 60);
        expect(find.textContaining('0 minutos antes'), findsNothing);
        expect(
          find.textContaining('sigue sonando a las 09:00'),
          findsOneWidget,
        );
      },
    );

    testWidgets('una hecha no se asigna ni escribe', (tester) async {
      final t = (await tester.runAsync(
        () => repo.create(TaskValues(title: 'Hecha', scheduledDate: hoy)),
      ))!;
      await tester.runAsync(() => repo.complete(t.id));
      final o = await ocurrencia(tester, t.id, hoy);
      expect(o.occurrence.done, isTrue);
      expect(TaskActions.puedeAsignarHora(o), isFalse);
      final antes = cambios;
      await conAcciones(tester, (a) => a.assignStartTime(o, 16 * 60));
      expect(cambios, antes);
      expect(
        (await ocurrencia(tester, t.id, hoy)).occurrence.startTime,
        isNull,
      );
    });

    testWidgets('con otro día (semana, T018): la puntual cambia de día y de '
        'hora', (tester) async {
      final t = (await tester.runAsync(
        () => repo.create(TaskValues(title: 'Dentista', scheduledDate: hoy)),
      ))!;
      final o = await ocurrencia(tester, t.id, hoy);
      final jueves = hoy.addDays(1);
      await conAcciones(
        tester,
        (a) => a.writeStartTime(o, 16 * 60, null, dia: jueves),
      );
      final fila = (await tester.runAsync(() => repo.byId(t.id)))!;
      expect(fila.scheduledDate, jueves.toString());
      expect(fila.startTime, 960);
      expect(
        (await tester.runAsync(
          () => repo
              .watchOccurrences(DateRange(hoy, hoy), mode: RangeMode.touches)
              .first,
        ))!,
        isEmpty,
      );
    });

    testWidgets('con otro día (semana, T018): la recurrente "solo esta" se '
        'mueve a ese día y las demás no cambian', (tester) async {
      final t = (await tester.runAsync(
        () => repo.create(
          TaskValues(
            title: 'Regar',
            recurrenceType: RecurrenceType.daily,
            recurrenceStartDate: hoy.addDays(-3),
          ),
        ),
      ))!;
      final o = await ocurrencia(tester, t.id, hoy);
      await conAcciones(
        tester,
        (a) => a.writeStartTime(
          o,
          16 * 60,
          EditScope.soloEsta,
          dia: hoy.addDays(2),
        ),
      );
      final excepciones = (await tester.runAsync(
        () => db.select(db.taskExceptions).get(),
      ))!;
      expect(excepciones.single.kind, 'MOVE');
      expect(excepciones.single.occurrenceDate, hoy.toString());
      expect(excepciones.single.newDate, hoy.addDays(2).toString());
      expect(excepciones.single.newStartTime, 960);
      expect(
        (await ocurrencia(tester, t.id, hoy.addDays(1))).occurrence.startTime,
        isNull,
      );
    });
  });

  group('alcance de una recurrente', () {
    Future<(FakeTasksRepo, AperturasDeFormulario)> montar(
      WidgetTester tester,
      void Function(FakeTasksRepo) preparar,
    ) => montarVista(
      tester,
      pantalla: const DayScreen(),
      preparar: preparar,
      reloj: _reloj,
      tamano: const Size(500, 900),
    );

    Future<void> tocarChip(WidgetTester tester, String id) async {
      await tester.tap(find.byKey(Key('sinhora-$id')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ACEPTAR'));
      await tester.pumpAndSettle();
    }

    pruebaDeVista('de hoy: ofrece las dos opciones; "solo esta" mueve', (
      tester,
    ) async {
      final (repo, _) = await montar(
        tester,
        (r) => r.anadir('d', 'Regar', diaria: true),
      );
      await tocarChip(tester, 'd');
      expect(find.byKey(const Key('alcance-siguientes')), findsOneWidget);
      expect(find.text('¿A cuáles asignar la hora?'), findsOneWidget);
      await elegirAlcance(tester, EditScope.soloEsta);
      expect(repo.movidos, hasLength(1));
      expect(repo.movidos.single.fecha, hoy);
      expect(repo.movidos.single.hora, 9 * 60);
      expect(repo.divididos, isEmpty);
    });

    pruebaDeVista('"esta y las siguientes" divide desde la ocurrencia', (
      tester,
    ) async {
      final (repo, _) = await montar(
        tester,
        (r) => r.anadir('d', 'Regar', diaria: true),
      );
      await tocarChip(tester, 'd');
      await elegirAlcance(tester, EditScope.estaYSiguientes);
      expect(repo.divididos, hasLength(1));
      expect(repo.divididos.single.desde, hoy);
      expect(repo.divididos.single.valores.startTime, 9 * 60);
      expect(repo.movidos, isEmpty);
    });

    // Spec 009, T033: asignar la hora a "esta y las siguientes" parte la
    // recurrente; con publicaciones que se mueven, avisa antes.
    pruebaDeVista('con publicaciones que se mueven, "esta y las siguientes" '
        'avisa antes de partir', (tester) async {
      final (repo, _) = await montar(
        tester,
        (r) => r
          ..anadir('d', 'Regar', diaria: true)
          ..mueveSocial = true,
      );
      await tocarChip(tester, 'd');
      await elegirAlcance(tester, EditScope.estaYSiguientes);
      expect(
        find.byKey(const Key('alcance-aviso-publicaciones')),
        findsOneWidget,
      );
      expect(repo.divididos, isEmpty);
      await tester.tap(find.byKey(const Key('alcance-continuar')));
      await tester.pumpAndSettle();
      expect(repo.divididos.single.desde, hoy);
    });

    pruebaDeVista('con publicaciones que se mueven, "solo esta" no enseña el '
        'aviso', (tester) async {
      final (repo, _) = await montar(
        tester,
        (r) => r
          ..anadir('d', 'Regar', diaria: true)
          ..mueveSocial = true,
      );
      await tocarChip(tester, 'd');
      await elegirAlcance(tester, EditScope.soloEsta);
      expect(
        find.byKey(const Key('alcance-aviso-publicaciones')),
        findsNothing,
      );
      expect(repo.movidos, hasLength(1));
    });

    pruebaDeVista('en el pasado no se ofrece "esta y las siguientes"', (
      tester,
    ) async {
      final (repo, _) = await montar(
        tester,
        (r) => r.anadir('d', 'Regar', diaria: true, desde: hoy.addDays(-5)),
      );
      final c = ProviderScope.containerOf(
        tester.element(find.byType(DayScreen)),
      );
      c.read(selectedDayProvider.notifier).select(hoy.addDays(-2));
      await tester.pumpAndSettle();
      await tocarChip(tester, 'd');
      expect(find.byKey(const Key('alcance-siguientes')), findsNothing);
      expect(find.byKey(const Key('alcance-pasada')), findsOneWidget);
      await tester.tap(find.byKey(const Key('alcance-cancelar')));
      await tester.pumpAndSettle();
      expect(repo.movidos, isEmpty);
      expect(repo.divididos, isEmpty);
    });
  });

  group('bandeja y arrastre', () {
    Future<(FakeTasksRepo, AperturasDeFormulario)> montar(
      WidgetTester tester,
      void Function(FakeTasksRepo) preparar,
    ) => montarVista(
      tester,
      pantalla: const DayScreen(),
      preparar: preparar,
      reloj: _reloj,
      tamano: const Size(500, 900),
    );

    double scroll(WidgetTester tester) => tester
        .state<ScrollableState>(
          find.descendant(
            of: find.byKey(const Key('cuadrante-scroll')),
            matching: find.byType(Scrollable),
          ),
        )
        .position
        .pixels;

    /// Posición global de las [hora] horas del eje.
    Offset enEje(WidgetTester tester, double hora, {double x = 250}) {
      final eje = tester.getTopLeft(find.byKey(const Key('cuadrante-eje')));
      return Offset(x, eje.dy + hora * alturaDeHora);
    }

    pruebaDeVista('la bandeja lista las tareas del día sin hora', (
      tester,
    ) async {
      await montar(tester, (r) {
        r.anadir('a', 'Sin hora', fecha: hoy);
        r.anadir('b', 'Con hora', fecha: hoy, hora: 600, duracion: 30);
        r.anadir('c', 'Mañana', fecha: hoy.addDays(1));
        r.anadir('d', 'Recurrente', diaria: true);
      });
      expect(find.byKey(const Key('bandeja-sin-hora')), findsOneWidget);
      expect(find.byKey(const Key('sinhora-a')), findsOneWidget);
      expect(find.byKey(const Key('sinhora-d')), findsOneWidget);
      expect(find.byKey(const Key('sinhora-b')), findsNothing);
      expect(find.byKey(const Key('sinhora-c')), findsNothing);
    });

    pruebaDeVista('sin tareas sin hora no hay bandeja', (tester) async {
      await montar(
        tester,
        (r) => r.anadir('b', 'Con hora', fecha: hoy, hora: 600),
      );
      expect(find.byKey(const Key('bandeja-sin-hora')), findsNothing);
    });

    pruebaDeVista('arrastrar y soltar a las 16:00 asigna la hora (US2-5)', (
      tester,
    ) async {
      final (repo, _) = await montar(
        tester,
        (r) => r.anadir('a', 'Dentista', fecha: hoy),
      );
      final gesto = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('sinhora-a'))),
      );
      await tester.pump(const Duration(milliseconds: 600)); // pulsación larga
      await gesto.moveTo(enEje(tester, 16, x: 240));
      await gesto.moveTo(enEje(tester, 16));
      await tester.pump();
      // Guía con la hora mientras se arrastra.
      expect(find.byKey(const Key('guia-hora')), findsOneWidget);
      expect(find.text('16:00'), findsWidgets);
      await gesto.up();
      await tester.pumpAndSettle();

      expect(repo.actualizados['a']!.startTime, 16 * 60);
      expect(find.byKey(const Key('guia-hora')), findsNothing);
      expect(find.byKey(const Key('marca-a')), findsOneWidget);
      expect(find.byKey(const Key('bandeja-sin-hora')), findsNothing);
    });

    pruebaDeVista('si la tarea se borra durante el arrastre, al soltar avisa y '
        'no escribe', (tester) async {
      final (repo, _) = await montar(
        tester,
        (r) => r.anadir('a', 'Dentista', fecha: hoy),
      );
      final gesto = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('sinhora-a'))),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await gesto.moveTo(enEje(tester, 16, x: 240));
      await gesto.moveTo(enEje(tester, 16));
      await tester.pump();
      // Otro dispositivo la borra mientras se arrastra.
      await repo.delete('a');
      await tester.pump();
      await gesto.up();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(repo.actualizados, isEmpty);
      expect(find.text('Esa tarea ya no existe.'), findsOneWidget);
      expect(find.byKey(const Key('guia-hora')), findsNothing);
    });

    pruebaDeVista('al soltar escribe sobre la fila actual, no sobre la que se '
        'vio al empezar a arrastrar (PU-27)', (tester) async {
      final (repo, _) = await montar(
        tester,
        (r) => r.anadir('a', 'Dentista', fecha: hoy),
      );
      final gesto = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('sinhora-a'))),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await gesto.moveTo(enEje(tester, 16, x: 240));
      await gesto.moveTo(enEje(tester, 16));
      await tester.pump();
      // Mientras se arrastra, la sincronización cambia el título de la tarea.
      await repo.update(
        'a',
        TaskValues(title: 'Dentista (cambiado)', scheduledDate: hoy),
      );
      await tester.pump();
      await gesto.up();
      await tester.pumpAndSettle();

      final escrito = repo.actualizados['a']!;
      expect(escrito.title, 'Dentista (cambiado)');
      expect(escrito.startTime, 16 * 60);
    });

    pruebaDeVista('en Windows se arrastra sin pulsación larga', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final (repo, _) = await montar(
        tester,
        (r) => r.anadir('a', 'Dentista', fecha: hoy),
      );
      expect(find.byType(Draggable<TaskOccurrence>), findsOneWidget);
      final gesto = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('sinhora-a'))),
      );
      await gesto.moveBy(const Offset(0, 40));
      await gesto.moveTo(enEje(tester, 12.3));
      await tester.pump();
      await gesto.up();
      await tester.pumpAndSettle();
      // 12:18 se redondea a 12:15.
      expect(repo.actualizados['a']!.startTime, 12 * 60 + 15);
      debugDefaultTargetPlatformOverride = null;
    });

    pruebaDeVista('en Windows un gesto horizontal desplaza la bandeja', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final (repo, _) = await montar(tester, (r) {
        for (var i = 0; i < 12; i++) {
          r.anadir('t$i', 'Tarea número $i', fecha: hoy);
        }
      });
      final lista = find.descendant(
        of: find.byKey(const Key('bandeja-sin-hora')),
        matching: find.byType(Scrollable),
      );
      double desplazado() =>
          tester.state<ScrollableState>(lista).position.pixels;
      expect(desplazado(), 0);
      await tester.drag(
        find.byKey(const Key('sinhora-t0')),
        const Offset(-150, 0),
      );
      await tester.pumpAndSettle();
      expect(desplazado(), greaterThan(0));
      expect(repo.actualizados, isEmpty);
      debugDefaultTargetPlatformOverride = null;
    });

    pruebaDeVista('soltar fuera del eje no asigna nada', (tester) async {
      final (repo, _) = await montar(
        tester,
        (r) => r.anadir('a', 'Dentista', fecha: hoy),
      );
      final gesto = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('sinhora-a'))),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await gesto.moveTo(const Offset(250, 5)); // sobre la barra, fuera del eje
      await tester.pump();
      await gesto.up();
      await tester.pumpAndSettle();
      expect(repo.actualizados, isEmpty);
    });

    pruebaDeVista('cerca del borde inferior el eje se desplaza solo', (
      tester,
    ) async {
      await montar(tester, (r) => r.anadir('a', 'Dentista', fecha: hoy));
      final antes = scroll(tester);
      final visor = tester.getRect(find.byKey(const Key('cuadrante-scroll')));
      final gesto = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('sinhora-a'))),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await gesto.moveTo(Offset(240, visor.bottom - 10));
      await gesto.moveTo(Offset(250, visor.bottom - 10));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(scroll(tester), greaterThan(antes));
      await gesto.cancel();
      await tester.pumpAndSettle();
      final tras = scroll(tester);
      await tester.pump(const Duration(milliseconds: 400));
      expect(scroll(tester), tras); // al soltar se detiene
    });

    pruebaDeVista('una hecha no se arrastra', (tester) async {
      await montar(tester, (r) {
        r.anadir('a', 'Hecha', fecha: hoy);
        r.anadir('b', 'Pendiente', fecha: hoy);
        r.completados.add(EngineCompletion(taskId: 'a', occurrenceDate: hoy));
      });
      expect(find.byKey(const Key('sinhora-a')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('sinhora-a')),
          matching: find.byType(LongPressDraggable<TaskOccurrence>),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('sinhora-b')),
          matching: find.byType(LongPressDraggable<TaskOccurrence>),
        ),
        findsOneWidget,
      );
    });

    pruebaDeVista('tocar la tarea abre el selector de hora y la asigna', (
      tester,
    ) async {
      final (repo, _) = await montar(
        tester,
        (r) => r.anadir('a', 'Dentista', fecha: hoy),
      );
      await tester.tap(find.byKey(const Key('sinhora-a')));
      await tester.pumpAndSettle();
      expect(find.byType(TimePickerDialog), findsOneWidget);
      await tester.tap(find.text('ACEPTAR'));
      await tester.pumpAndSettle();
      expect(repo.actualizados['a']!.startTime, 9 * 60);
      expect(find.byKey(const Key('marca-a')), findsOneWidget);
    });

    pruebaDeVista('cancelar el selector no cambia nada', (tester) async {
      final (repo, _) = await montar(
        tester,
        (r) => r.anadir('a', 'Dentista', fecha: hoy),
      );
      await tester.tap(find.byKey(const Key('sinhora-a')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(repo.actualizados, isEmpty);
    });
  });
}
