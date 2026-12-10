// Calendario en modo Mes (US3-1, US3-2, §6.3 de la 004; lámina 6 de la 005): un
// punto bajo los días con tareas, hoy con anillo, otros meses atenuados.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/theme.dart' show contrasteWcag, temaOscuro;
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
  ThemeData? tema,
}) async {
  final (repo, _) = await montarVista(
    tester,
    pantalla: const CalendarScreen(),
    preparar: preparar,
    tamano: const Size(600, 1400),
    tema: tema,
  );
  await tester.tap(find.text('Mes'));
  await tester.pumpAndSettle();
  return repo;
}

ProviderContainer _contenedor(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(CalendarScreen)));

String _periodo(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('calendario-periodo'))).data!;

Finder _punto(LocalDate d) => find.byKey(Key('punto-$d'));

/// Añade "lunes y jueves a las 18:00" desde el 1-3-2027.
void _lunesYJueves(FakeTasksRepo r) {
  r.tareas.add((
    const LocalTask(
      id: 'lj',
      title: 'Gimnasio',
      startTime: 18 * 60,
      recurrenceType: 'WEEKLY',
      recurrenceDays: '[1,4]',
      recurrenceStartDate: '2027-03-01',
    ),
    EngineTask(
      id: 'lj',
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
    expect(_punto(d), esperado ? findsOneWidget : findsNothing, reason: '$d');
  }
}

void main() {
  group('calendario: mes', () {
    pruebaDeVista('las semanas del mes, de lunes a domingo, sin filas enteras '
        'de otro mes', (tester) async {
      await _montar(tester);
      expect(_periodo(tester), 'Marzo 2027');
      // Marzo de 2027 empieza en lunes: del 1-3 al 4-4 (cinco semanas).
      expect(find.byKey(const Key('dia-2027-03-01')), findsOneWidget);
      expect(find.byKey(const Key('dia-2027-04-04')), findsOneWidget);
      expect(find.byKey(const Key('dia-2027-02-28')), findsNothing);
      expect(find.byKey(const Key('dia-2027-04-05')), findsNothing);
    });

    pruebaDeVista('lunes y jueves: punto en todos esos días y en ningún otro, '
        'en dos meses (US3-2, §6.3)', (tester) async {
      await _montar(tester, preparar: _lunesYJueves);
      _comprobarLunesYJueves(LocalDate(2027, 3, 1), LocalDate(2027, 4, 4));
      await tester.tap(find.byKey(const Key('calendario-siguiente')));
      await tester.pumpAndSettle();
      expect(_periodo(tester), 'Abril 2027');
      _comprobarLunesYJueves(LocalDate(2027, 3, 29), LocalDate(2027, 5, 2));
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
      expect(_punto(LocalDate(2027, 3, 15)), findsNothing);
      expect(_punto(LocalDate(2027, 3, 18)), findsOneWidget);
    });

    pruebaDeVista(
      'una tarea que cruza la medianoche pone punto en los dos días',
      (tester) async {
        await _montar(
          tester,
          preparar: (r) => r.anadir(
            'n',
            'Guardia',
            fecha: hoy,
            hora: 23 * 60,
            duracion: 120,
          ),
        );
        expect(_punto(hoy), findsOneWidget);
        expect(_punto(hoy.addDays(1)), findsOneWidget);
        expect(_punto(hoy.addDays(2)), findsNothing);
      },
    );

    pruebaDeVista('hoy con anillo y los días de otros meses atenuados, con '
        'contraste', (tester) async {
      await _montar(tester);
      // Hoy es el día elegido: relleno.
      expect(find.byKey(const Key('elegido-2027-03-10')), findsOneWidget);
      await tester.tap(find.byKey(const Key('dia-2027-03-11')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('hoy-2027-03-10')), findsOneWidget);

      Text numero(String dia, String n) => tester.widget<Text>(
        find.descendant(
          of: find.byKey(Key('dia-$dia')),
          matching: find.text(n),
        ),
      );
      await tester.tap(find.byKey(const Key('calendario-siguiente')));
      await tester.pumpAndSettle();
      final dentro = numero('2027-04-14', '14');
      final fuera = numero('2027-03-29', '29');
      expect(fuera.style!.color, isNot(dentro.style!.color));
      final tema = Theme.of(
        tester.element(find.byKey(const Key('dia-2027-03-29'))),
      );
      expect(
        contrasteWcag(fuera.style!.color!, tema.colorScheme.surface),
        greaterThanOrEqualTo(4.5),
      );
    });

    pruebaDeVista('en el tema oscuro los puntos mantienen 3:1', (tester) async {
      await _montar(
        tester,
        tema: temaOscuro(),
        preparar: (r) => r.anadir('a', 'Una', fecha: LocalDate(2027, 3, 12)),
      );
      final punto = tester.widget<Container>(_punto(LocalDate(2027, 3, 12)));
      final color = (punto.decoration! as BoxDecoration).color!;
      expect(
        contrasteWcag(color, temaOscuro().colorScheme.surface),
        greaterThanOrEqualTo(3),
      );
    });

    pruebaDeVista('diciembre pasa a enero con la flecha', (tester) async {
      await _montar(tester);
      _contenedor(tester)
          .read(calendarAnchorProvider.notifier)
          .set(LocalDate(2026, 12, 20));
      await tester.pumpAndSettle();
      expect(_periodo(tester), 'Diciembre 2026');
      await tester.tap(find.byKey(const Key('calendario-siguiente')));
      await tester.pumpAndSettle();
      expect(_periodo(tester), 'Enero 2027');
      // Enero de 2027 empieza en viernes 1: la tira arranca el 28-12.
      expect(find.byKey(const Key('dia-2026-12-28')), findsOneWidget);
      await tester.tap(find.byKey(const Key('calendario-anterior')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('calendario-anterior')));
      await tester.pumpAndSettle();
      expect(_periodo(tester), 'Noviembre 2026');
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
      expect(_periodo(tester), 'Febrero 2027');
      expect(c.read(calendarAnchorDayProvider), LocalDate(2027, 2, 28));
    });

    pruebaDeVista('"Hoy" vuelve al mes actual y al día de hoy', (tester) async {
      await _montar(tester);
      final c = _contenedor(tester);
      c.read(calendarAnchorProvider.notifier).set(LocalDate(2026, 12, 20));
      c
          .read(calendarSelectedDayProvider.notifier)
          .select(LocalDate(2026, 12, 20));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('calendario-hoy')));
      await tester.pumpAndSettle();
      expect(_periodo(tester), 'Marzo 2027');
      expect(c.read(calendarAnchorProvider), isNull);
      expect(c.read(calendarSelectedDayProvider), isNull);
      // Sigue en Mes.
      expect(c.read(calendarModeProvider), CalendarMode.month);
    });
  });
}
