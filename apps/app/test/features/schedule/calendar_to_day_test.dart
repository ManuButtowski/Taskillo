// T013: pulsar un día del calendario abre su cuadrante (US3-3, research R2 y R11).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/schedule/calendar_screen.dart';
import 'package:taskillo/features/schedule/day_screen.dart';
import 'package:taskillo/features/schedule/schedule_providers.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';

import '../../support/fake_tasks_repo.dart';

final hoy = hoyDePrueba; // miércoles 10-3-2027

/// 10:30 hora local del 10-3-2027 (Madrid va en UTC+1 hasta el 28 de marzo).
DateTime _ahora() => DateTime.utc(2027, 3, 10, 9, 30);

Future<FakeTasksRepo> _montar(
  WidgetTester tester, {
  void Function(FakeTasksRepo)? preparar,
  DateTime Function()? reloj,
}) async {
  final (repo, _) = await montarVista(
    tester,
    // Mismo orden que las pestañas del armazón (Calendario, Cuadrante...).
    ramas: const {
      '/calendario': CalendarScreen(),
      '/cuadrante': DayScreen(),
      '/': SizedBox(),
    },
    inicial: '/calendario',
    preparar: preparar,
    reloj: reloj ?? _ahora,
  );
  return repo;
}

ProviderContainer _contenedor(WidgetTester tester) => ProviderScope.containerOf(
  tester.element(find.byType(CalendarScreen, skipOffstage: false)),
);

Future<void> _irA(WidgetTester tester, String destino) async {
  await tester.tap(
    find.descendant(
      of: find.byKey(const Key('nav-rail')),
      matching: find.text(destino),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('del calendario al cuadrante (US3-3)', () {
    pruebaDeVista('pulsar el jueves abre el cuadrante de ese día con su tarea '
        'de las 18:00', (tester) async {
      await _montar(
        tester,
        preparar: (r) => r.anadir(
          'g',
          'Gimnasio',
          fecha: LocalDate(2027, 3, 18),
          hora: 18 * 60,
          duracion: 60,
        ),
      );
      expect(find.byKey(const Key('pantalla-calendario')), findsOneWidget);
      await tester.tap(find.byKey(const Key('dia-2027-03-18')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('pantalla-cuadrante')), findsOneWidget);
      expect(find.text('jueves 18 de marzo de 2027'), findsOneWidget);
      expect(find.byKey(const Key('bloque-g')), findsOneWidget);
      expect(find.text('18:00–19:00'), findsOneWidget);
      expect(
        _contenedor(tester).read(selectedDayProvider),
        LocalDate(2027, 3, 18),
      );
    });

    pruebaDeVista('en la semana, pulsar una fila también abre el cuadrante', (
      tester,
    ) async {
      await _montar(
        tester,
        preparar: (r) =>
            r.anadir('a', 'Reunión', fecha: LocalDate(2027, 3, 12), hora: 600),
      );
      await tester.tap(find.text('Semana'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('semana-2027-03-12')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('pantalla-cuadrante')), findsOneWidget);
      expect(find.text('viernes 12 de marzo de 2027'), findsOneWidget);
      expect(find.byKey(const Key('marca-a')), findsOneWidget);
    });

    pruebaDeVista('volver al calendario conserva el periodo y el modo', (
      tester,
    ) async {
      await _montar(tester);
      await tester.tap(find.byKey(const Key('calendario-siguiente')));
      await tester.pumpAndSettle();
      expect(find.text('Abril de 2027'), findsOneWidget);
      await tester.tap(find.byKey(const Key('dia-2027-04-15')));
      await tester.pumpAndSettle();
      expect(find.text('jueves 15 de abril de 2027'), findsOneWidget);

      await _irA(tester, 'Calendario');
      expect(find.byKey(const Key('pantalla-calendario')), findsOneWidget);
      expect(find.text('Abril de 2027'), findsOneWidget);
    });

    pruebaDeVista('"Hoy" del cuadrante vuelve a hoy', (tester) async {
      await _montar(tester);
      await tester.tap(find.byKey(const Key('dia-2027-03-18')));
      await tester.pumpAndSettle();
      expect(find.text('jueves 18 de marzo de 2027'), findsOneWidget);
      await tester.tap(find.byKey(const Key('cuadrante-hoy')));
      await tester.pumpAndSettle();
      expect(find.text('miércoles 10 de marzo de 2027'), findsOneWidget);
      expect(_contenedor(tester).read(selectedDayProvider), isNull);
    });

    pruebaDeVista('con la app abierta, "Hoy" cambia de día al pasar la '
        'medianoche', (tester) async {
      // 23:59 del 10-3-2027 en Madrid (UTC+1) = 22:59 UTC.
      var ahora = DateTime.utc(2027, 3, 10, 22, 59);
      await _montar(tester, reloj: () => ahora);
      await tester.tap(find.byKey(const Key('dia-2027-03-18')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cuadrante-hoy')));
      await tester.pumpAndSettle();
      expect(find.text('miércoles 10 de marzo de 2027'), findsOneWidget);

      ahora = DateTime.utc(2027, 3, 10, 23, 1); // ya es el 11 en Madrid
      await tester.pump(intervaloCambioDeDia + const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('jueves 11 de marzo de 2027'), findsOneWidget);
    });
  });
}
