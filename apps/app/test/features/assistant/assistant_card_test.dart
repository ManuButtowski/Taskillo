import 'package:drift/drift.dart' show Value;
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/router.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/features/assistant/assistant_card.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:task_parser/task_parser.dart' show ParseIssue;

import '../../support/app_harness.dart';
import '../../support/fake_adapter.dart';
import '../../support/fakes.dart';

/// Martes 22 de diciembre de 2026, 10:00 en Madrid (09:00 UTC).
final ahora = DateTime.utc(2026, 12, 22, 9);

/// Los seis escenarios de la historia 2 y la edición de la tarjeta (T010).
void main() {
  Future<AppDePrueba> abrir(WidgetTester tester) async {
    final a = await montarApp(
      tester,
      usuario: usuarioEjemplo(),
      handler: rutas({
        'GET /me/sessions': (o) async => json(200, {'sessions': []}),
      }),
      overrides: [clockProvider.overrideWithValue(() => ahora)],
    );
    for (final (i, nombre) in ['Gimnasio', 'Casa'].indexed) {
      await a.db
          .into(a.db.taskGroups)
          .insert(
            TaskGroupsCompanion.insert(
              id: 'g${i + 1}',
              name: nombre,
              colorHex: '#3B82F6',
              sortOrder: i,
            ),
          );
    }
    a.container.read(routerProvider).push('/asistente');
    await tester.pumpAndSettle();
    return a;
  }

  Finder k(String clave) => find.byKey(Key(clave));

  Future<void> escribir(WidgetTester tester, String frase) async {
    await tester.enterText(k('asistente-campo'), frase);
    await tester.pumpAndSettle();
  }

  Future<void> crear(WidgetTester tester) async {
    await tester.ensureVisible(k('asistente-crear'));
    await tester.tap(k('asistente-crear'));
    await tester.pumpAndSettle();
  }

  Future<void> sembrarReunion(AppDePrueba a) => a.db
      .into(a.db.tasks)
      .insert(
        TasksCompanion.insert(
          id: 'reunion',
          title: 'Reunión',
          scheduledDate: const Value('2026-12-23'),
          startTime: const Value(9 * 60),
          durationMinutes: const Value(60),
        ),
      );

  group('escenarios de la historia 2', () {
    testWidgets('1: una hora que ya pasó avisa y deja crear', (tester) async {
      final a = await abrir(tester);
      await escribir(tester, 'hoy a las 9 llamar');
      expect(k('asistente-aviso-pasada'), findsOneWidget);
      expect(find.textContaining('ya han pasado'), findsOneWidget);
      await crear(tester);
      expect(await a.db.select(a.db.tasks).get(), hasLength(1));
    });

    testWidgets('1b: una a las 10:00 exactas aún no ha pasado', (tester) async {
      await abrir(tester);
      await escribir(tester, 'hoy a las 10 llamar');
      expect(k('asistente-aviso-pasada'), findsNothing);
    });

    testWidgets('2: avisa de que se solapa y se puede crear igualmente', (
      tester,
    ) async {
      final a = await abrir(tester);
      await sembrarReunion(a);
      await escribir(tester, 'mañana de 9:30 a 10 dentista');
      expect(find.text('Se solapa con «Reunión»'), findsOneWidget);
      await crear(tester);
      expect(await a.db.select(a.db.tasks).get(), hasLength(2));
    });

    testWidgets('2b: sin duración no hay solape', (tester) async {
      final a = await abrir(tester);
      await sembrarReunion(a);
      await escribir(tester, 'mañana a las 9:30 dentista');
      expect(k('asistente-aviso-solape'), findsNothing);
    });

    testWidgets('3: lo cambiado a mano se conserva al seguir escribiendo', (
      tester,
    ) async {
      final a = await abrir(tester);
      await escribir(tester, 'mañana de 9 a 9:30 dentista');
      await tester.tap(k('asistente-duracion'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('1 h'));
      await tester.pumpAndSettle();
      expect(find.text('1 h'), findsOneWidget);
      await escribir(tester, 'mañana de 9 a 9:30 dentista con Ana');
      expect(find.text('Dentista con Ana'), findsOneWidget);
      expect(find.text('1 h'), findsOneWidget);
      await crear(tester);
      final t = (await a.db.select(a.db.tasks).get()).single;
      expect(t.durationMinutes, 60);
      expect(t.title, 'Dentista con Ana');
    });

    testWidgets('4: «a las 5» propone 17:00 y un toque lo cambia a 05:00', (
      tester,
    ) async {
      final a = await abrir(tester);
      await escribir(tester, 'a las 5 merienda');
      expect(find.text('17:00'), findsOneWidget);
      expect(k('asistente-aviso-hora'), findsOneWidget);
      await tester.tap(find.text('Cambiar a 05:00'));
      await tester.pumpAndSettle();
      expect(find.text('05:00'), findsOneWidget);
      expect(k('asistente-aviso-hora'), findsNothing);
      await crear(tester);
      expect((await a.db.select(a.db.tasks).get()).single.startTime, 5 * 60);
    });

    testWidgets('5: «cada 2 semanas» avisa y nunca se vuelve semanal', (
      tester,
    ) async {
      final a = await abrir(tester);
      await escribir(tester, 'cada 2 semanas el lunes regar');
      expect(k('asistente-aviso-unsupported_recurrence'), findsOneWidget);
      expect(k('asistente-repeticion'), findsNothing);
      expect(find.text('Lunes 28'), findsOneWidget);
      expect(
        find.descendant(
          of: k('asistente-titulo'),
          matching: find.textContaining('egar'),
        ),
        findsOneWidget,
      );
      await crear(tester);
      final t = (await a.db.select(a.db.tasks).get()).single;
      expect(t.recurrenceType, isNull);
      expect(t.scheduledDate, '2026-12-28');
    });

    testWidgets('6: «Más opciones» abre el formulario con todo y, al '
        'cancelar, vuelve con el texto', (tester) async {
      final a = await abrir(tester);
      await escribir(tester, 'mañana de 9 a 9:30 dentista en gimnasio');
      await tester.tap(k('asistente-mas-opciones'));
      await tester.pumpAndSettle();
      expect(k('tarea-form-titulo'), findsOneWidget);
      expect(
        tester.widget<TextField>(k('tarea-form-titulo')).controller!.text,
        'Dentista',
      );
      String campo(String clave) => tester
          .widget<TextField>(find.byKey(Key(clave), skipOffstage: false))
          .controller!
          .text;
      expect(
        tester
            .widget<Text>(
              find.byKey(
                const Key('tarea-form-fecha-completa'),
                skipOffstage: false,
              ),
            )
            .data,
        contains('23'),
      );
      expect(campo('tarea-form-hora'), '09:00');
      await tester.tap(k('tarea-form-cerrar'));
      await tester.pumpAndSettle();
      expect(k('pantalla-asistente'), findsOneWidget);
      expect(
        find.text('mañana de 9 a 9:30 dentista en gimnasio'),
        findsOneWidget,
      );
      expect(await a.db.select(a.db.tasks).get(), isEmpty);
    });

    testWidgets('6b: crear desde el formulario cierra también el asistente', (
      tester,
    ) async {
      final a = await abrir(tester);
      await escribir(tester, 'mañana dentista');
      await tester.tap(k('asistente-mas-opciones'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
      await tester.pumpAndSettle();
      expect(k('pantalla-asistente'), findsNothing);
      expect(k('tarea-form-titulo'), findsNothing);
      expect(await a.db.select(a.db.tasks).get(), hasLength(1));
    });
  });

  group('textos de los avisos del parser', () {
    for (final (frase, aviso) in [
      ('cena el 31 de febrero', ParseIssue.nonexistentDate),
      ('cena lunes 27', ParseIssue.weekdayMismatch),
      ('avísame 10 minutos antes de comprar pan', ParseIssue.alarmNeedsTime),
      ('regar cada 3 semanas', ParseIssue.unsupportedRecurrence),
    ]) {
      testWidgets('«$frase»', (tester) async {
        await abrir(tester);
        await escribir(tester, frase);
        expect(k('asistente-aviso-${aviso.code}'), findsOneWidget);
        expect(find.text(issueText(aviso)), findsOneWidget);
      });
    }

    test('hay un texto para cada aviso y ninguno repetido', () {
      final textos = [for (final i in ParseIssue.values) issueText(i)];
      expect(textos.toSet().length, ParseIssue.values.length);
      expect(textos.every((t) => t.length > 20), isTrue);
    });
  });

  testWidgets('la pasada y el solape se anuncian al lector de pantalla', (
    tester,
  ) async {
    final a = await abrir(tester);
    await sembrarReunion(a);
    await escribir(tester, 'hoy a las 9 llamar');
    await escribir(tester, 'ayer de 9:30 a 10 dentista');
    for (final clave in ['asistente-aviso-pasada']) {
      final sem = tester.widget<Semantics>(
        find.descendant(of: k(clave), matching: find.byType(Semantics)).first,
      );
      expect(sem.properties.liveRegion, isTrue, reason: clave);
    }
    await escribir(tester, 'mañana de 9:30 a 10 dentista');
    final sem = tester.widget<Semantics>(
      find
          .descendant(
            of: k('asistente-aviso-solape'),
            matching: find.byType(Semantics),
          )
          .first,
    );
    expect(sem.properties.liveRegion, isTrue);
  });

  group('editar la tarjeta', () {
    testWidgets('el título se cambia con un diálogo', (tester) async {
      final a = await abrir(tester);
      await escribir(tester, 'mañana dentista');
      await tester.tap(k('asistente-titulo'));
      await tester.pumpAndSettle();
      await tester.enterText(k('asistente-titulo-campo'), 'Cita con Ana');
      await tester.tap(k('asistente-titulo-guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Cita con Ana'), findsOneWidget);
      await crear(tester);
      expect(
        (await a.db.select(a.db.tasks).get()).single.title,
        'Cita con Ana',
      );
    });

    testWidgets('quitar el título deja crear solo con título', (tester) async {
      await abrir(tester);
      await escribir(tester, 'mañana dentista');
      await tester.tap(find.byTooltip('Quitar el título'));
      await tester.pumpAndSettle();
      expect(find.text('Sin título'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(k('asistente-crear')).onPressed,
        isNull,
      );
    });

    testWidgets('la fecha se cambia con el selector', (tester) async {
      final a = await abrir(tester);
      await escribir(tester, 'mañana dentista');
      await tester.tap(k('asistente-fecha'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('28'));
      await tester.tap(find.text('ACEPTAR'));
      await tester.pumpAndSettle();
      expect(find.text('Lunes 28'), findsOneWidget);
      await crear(tester);
      expect(
        (await a.db.select(a.db.tasks).get()).single.scheduledDate,
        '2026-12-28',
      );
    });

    testWidgets('quitar la fecha quita la hora y la duración', (tester) async {
      await abrir(tester);
      await escribir(tester, 'mañana de 9 a 9:30 dentista');
      await tester.tap(find.byTooltip('Quitar la fecha'));
      await tester.pumpAndSettle();
      expect(k('asistente-hora'), findsNothing);
      expect(k('asistente-duracion'), findsNothing);
      expect(find.text('Sin fecha'), findsOneWidget);
    });

    testWidgets('quitar la hora quita duración y alarma', (tester) async {
      final a = await abrir(tester);
      await escribir(
        tester,
        'mañana de 9 a 9:30 dentista avísame 10 minutos antes',
      );
      expect(k('asistente-alarma'), findsOneWidget);
      await tester.tap(find.byTooltip('Quitar la hora'));
      await tester.pumpAndSettle();
      expect(k('asistente-duracion'), findsNothing);
      expect(k('asistente-alarma'), findsNothing);
      expect(k('asistente-sin-hora'), findsOneWidget);
      await crear(tester);
      final t = (await a.db.select(a.db.tasks).get()).single;
      expect(t.startTime, isNull);
      expect(t.durationMinutes, isNull);
      expect(t.alarmOffsetMinutes, isNull);
    });

    testWidgets('«Sin hora» permite poner una', (tester) async {
      await abrir(tester);
      await escribir(tester, 'mañana dentista');
      await tester.tap(k('asistente-sin-hora'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ACEPTAR'));
      await tester.pumpAndSettle();
      expect(find.text('09:00'), findsOneWidget);
    });

    testWidgets('el grupo se cambia y se quita', (tester) async {
      final a = await abrir(tester);
      await escribir(tester, 'pesas en gimnasio');
      expect(k('asistente-grupo'), findsOneWidget);
      await tester.tap(k('asistente-grupo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Casa'));
      await tester.pumpAndSettle();
      await crear(tester);
      expect((await a.db.select(a.db.tasks).get()).single.groupId, 'g2');
    });

    testWidgets('quitar el grupo lo deja sin grupo', (tester) async {
      final a = await abrir(tester);
      await escribir(tester, 'pesas en gimnasio');
      await tester.tap(find.byTooltip('Quitar el grupo'));
      await tester.pumpAndSettle();
      expect(k('asistente-sin-grupo'), findsOneWidget);
      await crear(tester);
      expect((await a.db.select(a.db.tasks).get()).single.groupId, isNull);
    });

    testWidgets('quitar la repetición deja una tarea en su primera fecha', (
      tester,
    ) async {
      final a = await abrir(tester);
      await escribir(tester, 'pesas los lunes y jueves a las 18:00');
      await tester.tap(find.byTooltip('Quitar la repetición'));
      await tester.pumpAndSettle();
      expect(k('asistente-repeticion'), findsNothing);
      expect(find.text('Jueves 24'), findsOneWidget);
      await crear(tester);
      final t = (await a.db.select(a.db.tasks).get()).single;
      expect(t.recurrenceType, isNull);
      expect(t.scheduledDate, '2026-12-24');
      expect(t.startTime, 18 * 60);
    });

    testWidgets('quitar la alarma', (tester) async {
      final a = await abrir(tester);
      await escribir(
        tester,
        'mañana a las 9 dentista recuérdame 15 minutos antes',
      );
      expect(find.text('15 minutos antes'), findsOneWidget);
      await tester.tap(find.byTooltip('Quitar la alarma'));
      await tester.pumpAndSettle();
      await crear(tester);
      expect(
        (await a.db.select(a.db.tasks).get()).single.alarmOffsetMinutes,
        isNull,
      );
    });
  });

  testWidgets('cada fila de la tarjeta se lee con su etiqueta', (tester) async {
    final handle = tester.ensureSemantics();
    await abrir(tester);
    await escribir(tester, 'mañana de 9 a 9:30 dentista');
    expect(
      find.bySemanticsLabel('Fecha: Mañana, miércoles 23'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Hora: 09:00'), findsOneWidget);
    expect(find.bySemanticsLabel('Duración: 30 min'), findsOneWidget);
    final nodo = tester.getSemantics(find.bySemanticsLabel('Hora: 09:00'));
    expect(nodo.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    handle.dispose();
  });
}
