// T012: calendario semanal y cambio de modo (US3-4, research R11).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/schedule/calendar_screen.dart';
import 'package:taskillo/features/schedule/schedule_providers.dart';

import '../../support/fake_tasks_repo.dart';

final hoy = hoyDePrueba; // miércoles 10-3-2027

Future<FakeTasksRepo> _montar(
  WidgetTester tester, {
  void Function(FakeTasksRepo)? preparar,
  List<LocalTaskGroup> grupos = const [],
}) async {
  final (repo, _) = await montarVista(
    tester,
    pantalla: const CalendarScreen(),
    preparar: preparar,
    grupos: grupos,
    tamano: const Size(600, 1400),
  );
  return repo;
}

ProviderContainer _contenedor(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(CalendarScreen)));

Future<void> _aSemana(WidgetTester tester) async {
  await tester.tap(find.text('Semana'));
  await tester.pumpAndSettle();
}

Future<void> _aMes(WidgetTester tester) async {
  await tester.tap(find.text('Mes'));
  await tester.pumpAndSettle();
}

void main() {
  group('calendario: semana (US3-4)', () {
    pruebaDeVista('siete filas de lunes a domingo con el periodo', (
      tester,
    ) async {
      await _montar(tester);
      await _aSemana(tester);
      expect(find.text('8-14 de marzo'), findsOneWidget);
      for (var i = 8; i <= 14; i++) {
        expect(
          find.byKey(Key('semana-2027-03-${i.toString().padLeft(2, '0')}')),
          findsOneWidget,
        );
      }
      expect(find.byKey(const Key('semana-2027-03-07')), findsNothing);
      expect(find.byKey(const Key('semana-2027-03-15')), findsNothing);
      // Ya no se dibuja la cuadrícula del mes.
      expect(find.byKey(const Key('dia-2027-03-10')), findsNothing);
    });

    pruebaDeVista('muestra hora y título y los puntos de grupo', (
      tester,
    ) async {
      await _montar(
        tester,
        grupos: [grupoDePrueba('g1', 'Trabajo'), grupoDePrueba('g2', 'Casa')],
        preparar: (r) {
          r.anadir('a', 'Reunión', fecha: hoy, hora: 10 * 60, grupo: 'g1');
          r.anadir('b', 'Compra', fecha: hoy, hora: 18 * 60 + 30, grupo: 'g2');
          r.anadir('c', 'Llamar', fecha: hoy);
        },
      );
      await _aSemana(tester);
      final fila = find.byKey(const Key('semana-2027-03-10'));
      expect(
        find.descendant(of: fila, matching: find.text('10:00')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: fila, matching: find.text('Reunión')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: fila, matching: find.text('18:30')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: fila, matching: find.text('Llamar')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('punto-2027-03-10-0')), findsOneWidget);
      expect(find.byKey(const Key('punto-2027-03-10-1')), findsOneWidget);
      expect(
        find.byKey(const Key('punto-2027-03-10-2')),
        findsOneWidget,
      ); // sin grupo
      expect(find.byKey(const Key('punto-2027-03-10-3')), findsNothing);
    });

    pruebaDeVista('más de 3 tareas: tres y "+N"', (tester) async {
      await _montar(
        tester,
        preparar: (r) {
          for (var i = 0; i < 5; i++) {
            r.anadir('t$i', 'Tarea $i', fecha: hoy, hora: (8 + i) * 60);
          }
        },
      );
      await _aSemana(tester);
      for (var i = 0; i < 3; i++) {
        expect(find.text('Tarea $i'), findsOneWidget);
      }
      expect(find.text('Tarea 3'), findsNothing);
      expect(find.text('Tarea 4'), findsNothing);
      expect(find.text('+2'), findsOneWidget);
      expect(find.byKey(const Key('semana-mas-2027-03-10')), findsOneWidget);
    });

    pruebaDeVista('exactamente 3 tareas no llevan "+N"', (tester) async {
      await _montar(
        tester,
        preparar: (r) {
          for (var i = 0; i < 3; i++) {
            r.anadir('t$i', 'Tarea $i', fecha: hoy, hora: (8 + i) * 60);
          }
        },
      );
      await _aSemana(tester);
      expect(find.byKey(const Key('semana-mas-2027-03-10')), findsNothing);
    });

    pruebaDeVista('una semana que cruza el fin de mes', (tester) async {
      await _montar(
        tester,
        preparar: (r) {
          r.anadir('a', 'Fin de mes', fecha: LocalDate(2027, 3, 31), hora: 600);
          r.anadir('b', 'Inicio', fecha: LocalDate(2027, 4, 1), hora: 600);
          r.anadir('c', 'Fuera', fecha: LocalDate(2027, 4, 5), hora: 600);
        },
      );
      await _aSemana(tester);
      _contenedor(tester)
          .read(calendarAnchorProvider.notifier)
          .set(LocalDate(2027, 3, 31));
      await tester.pumpAndSettle();
      expect(find.text('29 mar – 4 abr 2027'), findsOneWidget);
      expect(find.byKey(const Key('semana-2027-03-29')), findsOneWidget);
      expect(find.byKey(const Key('semana-2027-04-04')), findsOneWidget);
      expect(find.text('Fin de mes'), findsOneWidget);
      expect(find.text('Inicio'), findsOneWidget);
      expect(find.text('Fuera'), findsNothing);
    });

    pruebaDeVista('una tarea que cruza la medianoche sale en los dos días', (
      tester,
    ) async {
      await _montar(
        tester,
        preparar: (r) =>
            r.anadir('n', 'Noche', fecha: hoy, hora: 23 * 60, duracion: 120),
      );
      await _aSemana(tester);
      for (final d in ['2027-03-10', '2027-03-11']) {
        expect(
          find.descendant(
            of: find.byKey(Key('semana-$d')),
            matching: find.text('Noche'),
          ),
          findsOneWidget,
          reason: d,
        );
      }
      expect(find.text('Noche'), findsNWidgets(2));
    });

    pruebaDeVista('el día siguiente marca "continúa" y no repite la hora', (
      tester,
    ) async {
      await _montar(
        tester,
        preparar: (r) =>
            r.anadir('n', 'Noche', fecha: hoy, hora: 23 * 60, duracion: 120),
      );
      await _aSemana(tester);
      expect(
        find.descendant(
          of: find.byKey(const Key('semana-2027-03-10')),
          matching: find.text('23:00'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('semana-2027-03-11')),
          matching: find.text('continúa'),
        ),
        findsOneWidget,
      );
      expect(find.text('23:00'), findsOneWidget);
    });

    pruebaDeVista('las flechas mueven una semana', (tester) async {
      await _montar(tester);
      await _aSemana(tester);
      await tester.tap(find.byKey(const Key('calendario-siguiente')));
      await tester.pumpAndSettle();
      expect(find.text('15-21 de marzo'), findsOneWidget);
      await tester.tap(find.byKey(const Key('calendario-anterior')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('calendario-anterior')));
      await tester.pumpAndSettle();
      expect(find.text('1-7 de marzo'), findsOneWidget);
    });

    pruebaDeVista('una semana que cruza de año', (tester) async {
      await _montar(tester);
      await _aSemana(tester);
      _contenedor(tester)
          .read(calendarAnchorProvider.notifier)
          .set(LocalDate(2027, 1, 1));
      await tester.pumpAndSettle();
      expect(find.text('28 dic 2026 – 3 ene 2027'), findsOneWidget);
    });

    pruebaDeVista('mes -> semana: la semana del día seleccionado si es del mes '
        '(V3)', (tester) async {
      await _montar(tester);
      _contenedor(tester)
          .read(selectedDayProvider.notifier)
          .select(LocalDate(2027, 3, 21));
      await _aSemana(tester);
      expect(find.text('15-21 de marzo'), findsOneWidget);
    });

    pruebaDeVista('mes -> semana: sin seleccionado del mes, la semana de hoy '
        '(V3)', (tester) async {
      await _montar(tester);
      final c = _contenedor(tester);
      c.read(selectedDayProvider.notifier).select(LocalDate(2027, 2, 2));
      c.read(calendarAnchorProvider.notifier).set(LocalDate(2027, 3, 29));
      await tester.pumpAndSettle();
      await _aSemana(tester);
      expect(find.text('8-14 de marzo'), findsOneWidget);
    });

    pruebaDeVista('mes -> semana -> mes conserva el periodo (R11)', (
      tester,
    ) async {
      await _montar(tester);
      await tester.tap(find.byKey(const Key('calendario-siguiente')));
      await tester.pumpAndSettle();
      expect(find.text('Abril de 2027'), findsOneWidget);
      await _aSemana(tester);
      // Hoy (10-3) no está en abril y no hay día seleccionado: primera semana de abril
      // (V3), la que contiene el 1-4-2027 (jueves).
      expect(find.text('29 mar – 4 abr 2027'), findsOneWidget);
      await _aMes(tester);
      expect(find.text('Abril de 2027'), findsOneWidget);
    });

    pruebaDeVista('semana -> mes conserva la semana mirada', (tester) async {
      await _montar(tester);
      await _aSemana(tester);
      for (var i = 0; i < 4; i++) {
        await tester.tap(find.byKey(const Key('calendario-siguiente')));
        await tester.pumpAndSettle();
      }
      expect(find.text('5-11 de abril'), findsOneWidget);
      await _aMes(tester);
      expect(find.text('Abril de 2027'), findsOneWidget);
    });

    pruebaDeVista('"Hoy" en la semana vuelve a la semana actual', (
      tester,
    ) async {
      await _montar(tester);
      await _aSemana(tester);
      await tester.tap(find.byKey(const Key('calendario-siguiente')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('calendario-hoy')));
      await tester.pumpAndSettle();
      expect(find.text('8-14 de marzo'), findsOneWidget);
    });

    pruebaDeVista('sin tareas: estado vacío de la semana', (tester) async {
      await _montar(tester);
      await _aSemana(tester);
      expect(find.text('No hay tareas esta semana.'), findsOneWidget);
    });

    pruebaDeVista('etiqueta semántica de cada fila', (tester) async {
      await _montar(
        tester,
        grupos: [grupoDePrueba('g1', 'Trabajo')],
        preparar: (r) => r.anadir('a', 'Reunión', fecha: hoy, grupo: 'g1'),
      );
      await _aSemana(tester);
      final handle = tester.ensureSemantics();
      expect(
        find.bySemanticsLabel(
          RegExp('miércoles 10 de marzo, 1 tarea: Trabajo'),
        ),
        findsOneWidget,
      );
      handle.dispose();
    });
  });
}
