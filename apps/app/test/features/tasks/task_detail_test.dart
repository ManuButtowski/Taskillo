import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/schedule/calendar_screen.dart';
import 'package:taskillo/features/tasks/task_detail.dart';

import '../../support/fake_tasks_repo.dart';

final hoy = hoyDePrueba; // miércoles 10-3-2027

/// "Revisar API", de lunes a viernes de 09:00 a 11:00, 15 min antes, con notas.
void _revisarApi(FakeTasksRepo r) {
  r.tareas.add((
    const LocalTask(
      id: 'api',
      title: 'Revisar API del backend',
      groupId: 'g',
      notes: 'Revisar los endpoints de sesiones.',
      startTime: 540,
      durationMinutes: 120,
      alarmOffsetMinutes: 15,
      recurrenceType: 'WEEKLY',
      recurrenceDays: '[1,2,3,4,5]',
      recurrenceStartDate: '2027-03-01',
    ),
    EngineTask(
      id: 'api',
      groupId: 'g',
      startTime: 540,
      durationMinutes: 120,
      recurrenceType: RecurrenceType.weekly,
      recurrenceDays: const [1, 2, 3, 4, 5],
      recurrenceStartDate: LocalDate(2027, 3, 1),
    ),
  ));
}

Future<(FakeTasksRepo, AperturasDeFormulario)> _montar(
  WidgetTester tester, {
  double ancho = 400,
  void Function(FakeTasksRepo)? preparar,
}) => montarVista(
  tester,
  pantalla: const CalendarScreen(),
  tamano: Size(ancho, 900),
  grupos: [grupoDePrueba('g', 'Trabajo')],
  preparar:
      preparar ??
      (r) {
        _revisarApi(r);
        r.anadir('p', 'Puntual', fecha: hoy, hora: 13 * 60);
      },
);

Future<void> _abrir(WidgetTester tester, String titulo) async {
  await tester.tap(find.text(titulo));
  await tester.pumpAndSettle();
}

final _detalle = find.byKey(const Key('detalle-tarea'));
final _hoja = find.byKey(const Key('detalle-hoja'));
final _panel = find.byKey(const Key('detalle-panel'));

Future<void> _ancho(WidgetTester tester, double ancho) async {
  tester.view.physicalSize = Size(ancho, 900);
  await tester.pumpAndSettle();
}

void main() {
  pruebaDeVista('compacto: tocar la fila abre la hoja con todo el detalle', (
    tester,
  ) async {
    await _montar(tester);
    expect(_detalle, findsNothing);
    await _abrir(tester, 'Revisar API del backend');
    expect(_hoja, findsOneWidget);
    expect(_panel, findsNothing);
    final en = find.descendant(of: _detalle, matching: find.byType(Text));
    String textos() =>
        tester.widgetList<Text>(en).map((t) => t.data).join(' | ');
    expect(textos(), contains('Revisar API del backend'));
    expect(textos(), contains('Miércoles, 10 de marzo de 2027'));
    expect(textos(), contains('09:00 – 11:00 (2 h)'));
    expect(textos(), contains('De lunes a viernes'));
    expect(textos(), contains('Desde el 01/03/2027, sin fin'));
    expect(textos(), contains('15 minutos antes (08:45)'));
    expect(textos(), contains('Revisar los endpoints de sesiones.'));
    expect(
      find.descendant(of: _detalle, matching: find.text('Trabajo')),
      findsOneWidget,
    );
    expect(find.text('Completar'), findsOneWidget);
  });

  pruebaDeVista('800 dp: panel lateral, sin velo', (tester) async {
    await _montar(tester, ancho: 800);
    await _abrir(tester, 'Revisar API del backend');
    expect(_panel, findsOneWidget);
    expect(_hoja, findsNothing);
    expect(find.byKey(const Key('detalle-velo')), findsNothing);
  });

  pruebaDeVista('cruzar 600 dp con el detalle abierto conserva la tarea', (
    tester,
  ) async {
    await _montar(tester);
    await _abrir(tester, 'Revisar API del backend');
    expect(_hoja, findsOneWidget);

    await _ancho(tester, 800);
    expect(_hoja, findsNothing);
    expect(_panel, findsOneWidget);
    expect(
      find.descendant(
        of: _detalle,
        matching: find.text('Revisar API del backend'),
      ),
      findsOneWidget,
    );

    await _ancho(tester, 1280);
    // En amplio, el Calendario lo pone en su tercera columna (T014).
    expect(
      find.descendant(
        of: find.byKey(const Key('calendario-col-detalle')),
        matching: find.text('Revisar API del backend'),
      ),
      findsOneWidget,
    );

    await _ancho(tester, 400);
    expect(_hoja, findsOneWidget);
    expect(
      find.descendant(
        of: _detalle,
        matching: find.text('Revisar API del backend'),
      ),
      findsOneWidget,
    );
  });

  pruebaDeVista('completar desde el detalle; luego "Desmarcar"', (
    tester,
  ) async {
    final (repo, _) = await _montar(tester);
    await _abrir(tester, 'Puntual');
    await tester.tap(find.byKey(const Key('detalle-completar')));
    await tester.pumpAndSettle();
    expect(repo.completados.single.taskId, 'p');
    expect(find.text('Desmarcar'), findsOneWidget);

    await tester.tap(find.byKey(const Key('detalle-completar')));
    await tester.pumpAndSettle();
    expect(repo.completados, isEmpty);
    expect(find.text('Completar'), findsOneWidget);
  });

  pruebaDeVista('completar una recurrente marca solo esa ocurrencia', (
    tester,
  ) async {
    final (repo, _) = await _montar(tester);
    await _abrir(tester, 'Revisar API del backend');
    await tester.tap(find.byKey(const Key('detalle-completar')));
    await tester.pumpAndSettle();
    expect(repo.completados.single.occurrenceDate, hoy);
  });

  pruebaDeVista('borrar cierra el detalle y ofrece deshacer', (tester) async {
    final (repo, _) = await _montar(tester);
    await _abrir(tester, 'Puntual');
    await tester.tap(find.byKey(const Key('detalle-borrar')));
    await tester.pumpAndSettle();
    expect(_detalle, findsNothing);
    expect(find.text('Tarea borrada.'), findsOneWidget);
    await tester.tap(find.text('Deshacer'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 7));
    expect(repo.borrados, isEmpty);
    expect(find.text('Puntual'), findsOneWidget);
  });

  pruebaDeVista('Editar en una recurrente pasa por "¿Qué quieres editar?"', (
    tester,
  ) async {
    final (_, aperturas) = await _montar(tester);
    await _abrir(tester, 'Revisar API del backend');
    await tester.tap(find.byKey(const Key('detalle-editar')));
    await tester.pumpAndSettle();
    expect(find.text('¿Qué quieres editar?'), findsOneWidget);
    expect(aperturas.editar, isEmpty);
  });

  pruebaDeVista('Editar en una puntual abre el formulario', (tester) async {
    final (_, aperturas) = await _montar(tester);
    await _abrir(tester, 'Puntual');
    await tester.tap(find.byKey(const Key('detalle-editar')));
    await tester.pumpAndSettle();
    expect((aperturas.editar.single! as LocalTask).id, 'p');
  });

  pruebaDeVista('la tarea borrada por sincronización cierra el detalle', (
    tester,
  ) async {
    final (repo, _) = await _montar(tester);
    await _abrir(tester, 'Puntual');
    expect(_detalle, findsOneWidget);
    await repo.delete('p'); // llega un borrado del servidor
    await tester.pumpAndSettle();
    expect(_detalle, findsNothing);
    final c = ProviderScope.containerOf(
      tester.element(find.byType(CalendarScreen)),
    );
    expect(
      c.read(selectedOccurrenceProvider(DetailDestination.calendar)),
      isNull,
    );
  });

  pruebaDeVista('el velo cierra la hoja', (tester) async {
    await _montar(tester);
    await _abrir(tester, 'Puntual');
    await tester.tapAt(const Offset(200, 40));
    await tester.pumpAndSettle();
    expect(_detalle, findsNothing);
  });

  pruebaDeVista('arrastrar la hoja hacia abajo la cierra', (tester) async {
    await _montar(tester);
    await _abrir(tester, 'Puntual');
    await tester.drag(_hoja, const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(_detalle, findsNothing);
  });

  pruebaDeVista('un arrastre corto no la cierra', (tester) async {
    await _montar(tester);
    await _abrir(tester, 'Puntual');
    await tester.timedDrag(
      _hoja,
      const Offset(0, 40),
      const Duration(milliseconds: 800),
    );
    await tester.pumpAndSettle();
    expect(_detalle, findsOneWidget);
  });

  pruebaDeVista('el botón atrás cierra el detalle y no la pantalla', (
    tester,
  ) async {
    await _montar(tester);
    await _abrir(tester, 'Puntual');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_detalle, findsNothing);
    expect(find.byKey(const Key('pantalla-calendario')), findsOneWidget);
  });

  pruebaDeVista('la X cierra el detalle', (tester) async {
    await _montar(tester, ancho: 800);
    await _abrir(tester, 'Puntual');
    await tester.tap(find.byKey(const Key('detalle-cerrar')));
    await tester.pumpAndSettle();
    expect(_detalle, findsNothing);
  });

  // QA del bloque 3, hallazgo 2: en compacto la hoja es modal para el teclado
  // y el lector de pantalla (FR-025).
  group('hoja modal en compacto', () {
    bool focoEnLaHoja() {
      final c = FocusManager.instance.primaryFocus?.context;
      if (c == null) return false;
      var dentro = false;
      c.visitAncestorElements((e) {
        if (e.widget.key == const Key('detalle-hoja')) dentro = true;
        return !dentro;
      });
      return dentro;
    }

    pruebaDeVista('al abrirse el foco entra en la hoja y Tab no sale', (
      tester,
    ) async {
      await _montar(tester);
      await _abrir(tester, 'Revisar API del backend');
      expect(focoEnLaHoja(), isTrue);
      for (var i = 0; i < 20; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(focoEnLaHoja(), isTrue, reason: 'tras $i Tab');
      }
      for (var i = 0; i < 5; i++) {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
        await tester.pump();
        expect(focoEnLaHoja(), isTrue, reason: 'tras $i Mayús+Tab');
      }
    });

    pruebaDeVista('Escape la cierra y devuelve el foco a la fila', (
      tester,
    ) async {
      await _montar(tester);
      final fila = Focus.of(tester.element(find.text('Puntual')));
      fila.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(_hoja, findsOneWidget);
      expect(focoEnLaHoja(), isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(_detalle, findsNothing);
      expect(FocusManager.instance.primaryFocus, same(fila));
    });

    pruebaDeVista('lo de detrás queda fuera de la semántica', (tester) async {
      final semantica = tester.ensureSemantics();
      await _montar(tester);
      expect(find.semantics.byLabel(RegExp('Puntual')), findsWidgets);
      await _abrir(tester, 'Revisar API del backend');
      expect(find.semantics.byLabel(RegExp('Puntual')), findsNothing);
      expect(
        find.semantics.byLabel(RegExp('Revisar API del backend')),
        findsWidgets,
      );
      expect(find.semantics.byLabel('Cerrar el detalle'), findsOneWidget);
      semantica.dispose();
    });

    pruebaDeVista('800 dp: Escape también cierra el panel', (tester) async {
      await _montar(tester, ancho: 800);
      await _abrir(tester, 'Puntual');
      // Foco en la X del panel (no modal: Tab no tiene por qué entrar antes).
      Focus.of(
        tester.element(
          find.descendant(
            of: find.byKey(const Key('detalle-cerrar')),
            matching: find.byType(Icon),
          ),
        ),
      ).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(_detalle, findsNothing);
    });
  });

  group('textos', () {
    test('textoDeAlarma', () {
      const base = LocalTask(id: 't', title: 't', startTime: 540);
      expect(textoDeAlarma(base), isNull);
      expect(
        textoDeAlarma(base.copyWith(alarmOffsetMinutes: const Value(15))),
        '15 minutos antes (08:45)',
      );
      expect(
        textoDeAlarma(base.copyWith(alarmOffsetMinutes: const Value(0))),
        'A la hora de inicio (09:00)',
      );
      expect(
        textoDeAlarma(base.copyWith(alarmOffsetMinutes: const Value(60))),
        '1 hora antes (08:00)',
      );
      expect(
        textoDeAlarma(
          const LocalTask(
            id: 't',
            title: 't',
            startTime: 10,
            alarmOffsetMinutes: 30,
          ),
        ),
        '30 minutos antes (23:40)',
      );
      expect(
        textoDeAlarma(const LocalTask(id: 't', title: 't', alarmTime: 480)),
        'A las 08:00',
      );
    });

    test('textoDeFechaCompleta', () {
      expect(
        textoDeFechaCompleta(LocalDate(2026, 12, 9)),
        'Miércoles, 9 de diciembre de 2026',
      );
    });
  });
}
