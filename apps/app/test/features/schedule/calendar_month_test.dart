// T011: calendario mensual (US3-1, US3-2, §6.3, research R11 y R12).
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/core/theme.dart' show contrasteWcag, temaOscuro;
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/schedule/calendar_screen.dart';
import 'package:taskillo/features/schedule/schedule_providers.dart';

import '../../support/fake_tasks_repo.dart';

final hoy = hoyDePrueba; // miércoles 10-3-2027

Future<FakeTasksRepo> _montar(
  WidgetTester tester, {
  void Function(FakeTasksRepo)? preparar,
  List<LocalTaskGroup> grupos = const [],
  Size tamano = const Size(600, 1400),
  ThemeData? tema,
}) async {
  final (repo, _) = await montarVista(
    tester,
    pantalla: const CalendarScreen(),
    preparar: preparar,
    grupos: grupos,
    tamano: tamano,
    tema: tema,
  );
  return repo;
}

ProviderContainer _contenedor(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(CalendarScreen)));

Finder _punto(String dia, int i) => find.byKey(Key('punto-$dia-$i'));

/// Añade "lunes y jueves a las 18:00" desde el 1-3-2027.
void _lunesYJueves(FakeTasksRepo r, {String id = 'lj'}) {
  r.tareas.add((
    LocalTask(
      id: id,
      title: 'Gimnasio',
      startTime: 18 * 60,
      recurrenceType: 'WEEKLY',
      recurrenceStartDate: '2027-03-01',
    ),
    EngineTask(
      id: id,
      startTime: 18 * 60,
      recurrenceType: RecurrenceType.weekly,
      recurrenceDays: const [1, 4],
      recurrenceStartDate: LocalDate(2027, 3, 1),
    ),
  ));
}

void _comprobarLunesYJueves(LocalDate desde, LocalDate hasta) {
  for (var d = desde; d.compareTo(hasta) <= 0; d = d.addDays(1)) {
    final esperado = d.isoWeekday == 1 || d.isoWeekday == 4;
    expect(
      _punto(d.toString(), 0),
      esperado ? findsOneWidget : findsNothing,
      reason: '$d',
    );
  }
}

void main() {

  group('foco del teclado en el mes (PU-25)', () {
    Future<void> tabularAlMes(WidgetTester tester) async {
      for (var i = 0; i < 15; i++) {
        if (find.byKey(const Key('foco-dia-2027-03-10')).evaluate().isNotEmpty) {
          return;
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
    }

    pruebaDeVista('las celdas no son paradas de tabulación: el mes es un solo '
        'grupo', (tester) async {
      await _montar(tester);
      final celdas = tester.widgetList<InkWell>(
        find.byWidgetPredicate(
          (w) =>
              w is InkWell &&
              w.key is ValueKey &&
              (w.key! as ValueKey).value.toString().startsWith('dia-'),
        ),
      );
      expect(celdas, hasLength(42));
      expect(celdas.every((c) => !c.canRequestFocus), isTrue);
      await tabularAlMes(tester);
      expect(find.byKey(const Key('foco-dia-2027-03-10')), findsOneWidget);
    });

    pruebaDeVista('arriba y abajo mueven una semana; izquierda y derecha un día '
        'dentro del mes', (tester) async {
      await _montar(tester);
      await tabularAlMes(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(find.byKey(const Key('foco-dia-2027-03-17')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(find.byKey(const Key('foco-dia-2027-03-16')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(find.byKey(const Key('foco-dia-2027-03-09')), findsOneWidget);
      expect(find.text('Marzo de 2027'), findsOneWidget);
    });

    pruebaDeVista('al pasar del último día del mes la vista cambia de mes y el '
        'foco sigue', (tester) async {
      await _montar(tester);
      await tabularAlMes(tester);
      for (var i = 0; i < 4; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
      }
      await tester.pumpAndSettle();
      // 10-3 + 28 días = 7-4.
      expect(find.text('Abril de 2027'), findsOneWidget);
      expect(find.byKey(const Key('foco-dia-2027-04-07')), findsOneWidget);
    });

    pruebaDeVista('Intro abre el día con el foco', (tester) async {
      await _montar(tester);
      await tabularAlMes(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(_contenedor(tester).read(selectedDayProvider), hoy.addDays(1));
    });
  });

  group('contraste y "+N" (PU-24)', () {
    pruebaDeVista('en el tema oscuro los puntos de otro mes mantienen 3:1 y no '
        'se atenúan', (tester) async {
      await _montar(
        tester,
        tema: temaOscuro(),
        grupos: [grupoDePrueba('g0', 'G0')],
        preparar: (r) {
          r.anadir('t', 'T', fecha: LocalDate(2027, 4, 2), grupo: 'g0');
        },
      );
      // 2-4-2027 cae en la cuadrícula de marzo, pero es de otro mes.
      final punto = _punto('2027-04-02', 0);
      expect(punto, findsOneWidget);
      expect(
        find.ancestor(of: punto, matching: find.byType(Opacity)),
        findsNothing,
      );
      final deco = tester.widget<Container>(punto).decoration as BoxDecoration;
      expect(
        contrasteWcag(deco.color!, temaOscuro().colorScheme.surface),
        greaterThanOrEqualTo(3.0),
      );
    });

    pruebaDeVista('con celdas de 51 dp o más el desbordamiento dice "+N"', (
      tester,
    ) async {
      await _montar(
        tester,
        grupos: [for (var i = 0; i < 6; i++) grupoDePrueba('g$i', 'G$i')],
        preparar: (r) {
          for (var i = 0; i < 6; i++) {
            r.anadir('t$i', 'T$i', fecha: hoy, grupo: 'g$i');
          }
        },
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('mas-2027-03-10'))).data,
        '+2',
      );
    });

    pruebaDeVista('con celdas estrechas queda el "+" sin número', (tester) async {
      await _montar(
        tester,
        tamano: const Size(330, 1400),
        grupos: [for (var i = 0; i < 6; i++) grupoDePrueba('g$i', 'G$i')],
        preparar: (r) {
          for (var i = 0; i < 6; i++) {
            r.anadir('t$i', 'T$i', fecha: hoy, grupo: 'g$i');
          }
        },
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('mas-2027-03-10'))).data,
        '+',
      );
    });
  });
  group('calendario: mes (US3)', () {
    pruebaDeVista('cabecera con el periodo y 42 celdas de lunes a domingo', (
      tester,
    ) async {
      await _montar(tester);
      expect(find.text('Marzo de 2027'), findsOneWidget);
      // Marzo de 2027 empieza en lunes: la cuadrícula va del 1-3 al 11-4.
      expect(find.byKey(const Key('dia-2027-03-01')), findsOneWidget);
      expect(find.byKey(const Key('dia-2027-04-11')), findsOneWidget);
      expect(find.byKey(const Key('dia-2027-04-12')), findsNothing);
      expect(
        find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith('dia-'),
        ),
        findsNWidgets(42),
      );
      expect(find.text('L'), findsOneWidget);
      expect(find.text('D'), findsOneWidget);
    });

    pruebaDeVista('dos grupos el mismo día dan dos puntos (US3-1)', (
      tester,
    ) async {
      await _montar(
        tester,
        grupos: [grupoDePrueba('g1', 'Trabajo'), grupoDePrueba('g2', 'Casa')],
        preparar: (r) {
          r.anadir('a', 'Uno', fecha: hoy, hora: 9 * 60, grupo: 'g1');
          r.anadir('b', 'Dos', fecha: hoy, hora: 10 * 60, grupo: 'g2');
          r.anadir('c', 'Tres', fecha: hoy, hora: 11 * 60, grupo: 'g1');
        },
      );
      expect(_punto('2027-03-10', 0), findsOneWidget);
      expect(_punto('2027-03-10', 1), findsOneWidget);
      expect(_punto('2027-03-10', 2), findsNothing);
      expect(_punto('2027-03-11', 0), findsNothing);
    });

    pruebaDeVista('más de 4 grupos: 4 puntos y un "+"', (tester) async {
      await _montar(
        tester,
        grupos: [for (var i = 0; i < 6; i++) grupoDePrueba('g$i', 'G$i')],
        preparar: (r) {
          for (var i = 0; i < 6; i++) {
            r.anadir('t$i', 'T$i', fecha: hoy, grupo: 'g$i');
          }
        },
      );
      expect(_punto('2027-03-10', 3), findsOneWidget);
      expect(_punto('2027-03-10', 4), findsNothing);
      expect(find.byKey(const Key('mas-2027-03-10')), findsOneWidget);
    });

    pruebaDeVista('lunes y jueves: punto en todos esos días y en ningún otro, '
        'en dos meses (US3-2, §6.3)', (tester) async {
      await _montar(tester, preparar: _lunesYJueves);
      // Marzo de 2027: cuadrícula del 1-3 al 11-4.
      _comprobarLunesYJueves(LocalDate(2027, 3, 1), LocalDate(2027, 4, 11));
      _contenedor(tester)
          .read(calendarAnchorProvider.notifier)
          .set(LocalDate(2027, 4, 15));
      await tester.pumpAndSettle();
      expect(find.text('Abril de 2027'), findsOneWidget);
      // Abril: cuadrícula del 29-3 al 9-5.
      _comprobarLunesYJueves(LocalDate(2027, 3, 29), LocalDate(2027, 5, 9));
    });

    pruebaDeVista('un lunes saltado no tiene punto', (tester) async {
      await _montar(
        tester,
        preparar: (r) {
          _lunesYJueves(r);
          r.excepciones.add(
            EngineException(
              taskId: 'lj',
              occurrenceDate: LocalDate(2027, 3, 15),
              kind: ExceptionKind.skip,
            ),
          );
        },
      );
      expect(_punto('2027-03-15', 0), findsNothing);
      expect(_punto('2027-03-18', 0), findsOneWidget);
    });

    pruebaDeVista('hoy marcado y los días de otros meses atenuados', (
      tester,
    ) async {
      await _montar(tester);
      expect(find.byKey(const Key('hoy-2027-03-10')), findsOneWidget);
      expect(find.byKey(const Key('hoy-2027-03-11')), findsNothing);
      final dentro = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const Key('dia-2027-03-11')),
          matching: find.text('11'),
        ),
      );
      final fuera = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const Key('dia-2027-04-05')),
          matching: find.text('5'),
        ),
      );
      // Atenuados sin perder legibilidad: otro color, pero con contraste >= 4,5:1.
      expect(fuera.style!.color, isNot(dentro.style!.color));
      final tema = Theme.of(
        tester.element(find.byKey(const Key('dia-2027-04-05'))),
      );
      expect(
        contrasteWcag(fuera.style!.color!, tema.colorScheme.surface),
        greaterThanOrEqualTo(4.5),
      );
    });

    pruebaDeVista('las flechas del teclado cambian de mes', (tester) async {
      await _montar(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(find.text('Abril de 2027'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(find.text('Febrero de 2027'), findsOneWidget);
    });

    pruebaDeVista('diciembre pasa a enero con la flecha', (tester) async {
      await _montar(tester);
      _contenedor(tester)
          .read(calendarAnchorProvider.notifier)
          .set(LocalDate(2026, 12, 20));
      await tester.pumpAndSettle();
      expect(find.text('Diciembre de 2026'), findsOneWidget);
      await tester.tap(find.byKey(const Key('calendario-siguiente')));
      await tester.pumpAndSettle();
      expect(find.text('Enero de 2027'), findsOneWidget);
      // Enero de 2027 empieza en viernes 1: la cuadrícula arranca el 28-12.
      expect(find.byKey(const Key('dia-2026-12-28')), findsOneWidget);
      await tester.tap(find.byKey(const Key('calendario-anterior')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('calendario-anterior')));
      await tester.pumpAndSettle();
      expect(find.text('Noviembre de 2026'), findsOneWidget);
    });

    pruebaDeVista('31 de enero + un mes cae en el 28 de febrero', (
      tester,
    ) async {
      await _montar(tester);
      final c = _contenedor(tester);
      c.read(calendarAnchorProvider.notifier).set(LocalDate(2027, 1, 31));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('calendario-siguiente')));
      await tester.pumpAndSettle();
      expect(find.text('Febrero de 2027'), findsOneWidget);
      expect(c.read(calendarAnchorDayProvider), LocalDate(2027, 2, 28));
    });

    pruebaDeVista('"Hoy" vuelve al mes actual', (tester) async {
      await _montar(tester);
      final c = _contenedor(tester);
      c.read(calendarAnchorProvider.notifier).set(LocalDate(2026, 12, 20));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('calendario-hoy')));
      await tester.pumpAndSettle();
      expect(find.text('Marzo de 2027'), findsOneWidget);
      expect(c.read(calendarAnchorProvider), isNull);
    });

    pruebaDeVista('etiqueta semántica por celda y tooltip en Windows', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      await _montar(
        tester,
        grupos: [grupoDePrueba('g1', 'Trabajo'), grupoDePrueba('g2', 'Casa')],
        preparar: (r) {
          r.anadir('a', 'Uno', fecha: hoy, grupo: 'g1');
          r.anadir('b', 'Dos', fecha: hoy, grupo: 'g2');
          r.anadir('c', 'Tres', fecha: hoy);
        },
      );
      final handle = tester.ensureSemantics();
      expect(
        find.bySemanticsLabel(RegExp('3 tareas: Trabajo, Casa, Sin grupo')),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel(RegExp('sin tareas')), findsWidgets);
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Tooltip && w.message == '3 tareas: Trabajo, Casa, Sin grupo',
        ),
        findsOneWidget,
      );
      handle.dispose();
      debugDefaultTargetPlatformOverride = null;
    });

    pruebaDeVista('sin tareas: estado vacío', (tester) async {
      await _montar(tester);
      expect(find.byKey(const Key('calendario-vacio')), findsOneWidget);
      expect(find.text('No hay tareas en este mes.'), findsOneWidget);
    });

    pruebaDeVista('con tareas no sale el estado vacío', (tester) async {
      await _montar(tester, preparar: (r) => r.anadir('a', 'Uno', fecha: hoy));
      expect(find.byKey(const Key('calendario-vacio')), findsNothing);
    });
  });
}
