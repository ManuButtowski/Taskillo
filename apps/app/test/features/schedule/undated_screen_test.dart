import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/features/schedule/calendar_screen.dart';
import 'package:taskillo/features/schedule/undated_screen.dart';
import 'package:taskillo/features/tasks/edit_scope_dialog.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';

import '../../support/fake_tasks_repo.dart';

final hoy = hoyDePrueba;

/// Monta el Calendario en `/` y "Sin fecha" en `/sin-fecha`, y entra en la bandeja.
Future<(FakeTasksRepo, AperturasDeFormulario)> _montarBandeja(
  WidgetTester tester, {
  void Function(FakeTasksRepo)? preparar,
}) async {
  final r = await montarVista(
    tester,
    pantalla: const CalendarScreen(),
    sinFecha: const UndatedScreen(),
    preparar: preparar,
  );
  await tester.tap(find.byKey(const Key('atajo-sin-fecha')));
  await tester.pumpAndSettle();
  return r;
}

double _y(WidgetTester tester, String texto) =>
    tester.getTopLeft(find.text(texto)).dy;

Future<void> _asignarFechaDe(WidgetTester tester, String titulo) async {
  // El botón de calendario de la fila (lámina 6).
  await tester.tap(find.byTooltip('Dar fecha a «$titulo»'));
  await tester.pumpAndSettle();
}

void main() {
  group('bandeja "Sin fecha" (US1-5)', () {
    pruebaDeVista('lista las tareas sin fecha en orden de creación', (
      tester,
    ) async {
      await _montarBandeja(
        tester,
        preparar: (r) {
          r.anadir('1', 'Zapatos');
          r.anadir('2', 'Bolsa');
          r.anadir('3', 'Ajo');
          r.anadir('4', 'Con fecha', fecha: hoy);
        },
      );
      expect(find.byKey(const Key('pantalla-sin-fecha')), findsOneWidget);
      expect(_y(tester, 'Zapatos'), lessThan(_y(tester, 'Bolsa')));
      expect(_y(tester, 'Bolsa'), lessThan(_y(tester, 'Ajo')));
      expect(find.text('Con fecha'), findsNothing);
    });

    pruebaDeVista('estado vacío', (tester) async {
      await _montarBandeja(tester);
      expect(find.byKey(const Key('sin-fecha-vacio')), findsOneWidget);
    });

    pruebaDeVista('completar con un toque y desmarcar', (tester) async {
      final (repo, _) = await _montarBandeja(
        tester,
        preparar: (r) => r.anadir('s', 'Ordenar cajón'),
      );
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      expect(repo.completados.single.taskId, 's');
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);

      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      expect(repo.completados, isEmpty);
    });

    pruebaDeVista('asignar fecha de hoy: sale de la bandeja y aparece en Hoy', (
      tester,
    ) async {
      final (repo, _) = await _montarBandeja(
        tester,
        preparar: (r) {
          r.anadir('a', 'Llamar al banco');
          r.anadir('b', 'Otra');
        },
      );
      await _asignarFechaDe(tester, 'Llamar al banco');
      // El selector abre en hoy; "OK" lo acepta.
      expect(find.byType(DatePickerDialog), findsOneWidget);
      await tester.tap(find.text('ACEPTAR'));
      await tester.pumpAndSettle();

      expect(repo.actualizados['a']!.scheduledDate, hoy);
      expect(find.text('Fecha asignada.'), findsOneWidget);
      expect(find.text('Llamar al banco'), findsNothing); // fuera de la bandeja
      expect(find.text('Otra'), findsOneWidget);

      await tester.tap(
        find.byType(BackButton),
      ); // la localización en español no es "Back"
      await tester.pumpAndSettle();
      expect(find.text('Llamar al banco'), findsOneWidget); // en el Calendario
      expect(find.text('Sin fecha · 1'), findsOneWidget);
    });

    pruebaDeVista(
      'asignar fecha conserva el resto, también la alarma a una hora',
      (tester) async {
        final (repo, _) = await _montarBandeja(
          tester,
          preparar: (r) =>
              r.anadir('a', 'Medicina', grupo: 'g', alarmaFija: 8 * 60),
        );
        await _asignarFechaDe(tester, 'Medicina');
        await tester.tap(find.text('ACEPTAR'));
        await tester.pumpAndSettle();
        final valores = repo.actualizados['a']!;
        expect(valores.title, 'Medicina');
        expect(valores.groupId, 'g');
        expect(valores.alarmTime, 8 * 60);
        expect(valores.scheduledDate, hoy);
      },
    );

    pruebaDeVista('cancelar el selector no cambia nada', (tester) async {
      final (repo, _) = await _montarBandeja(
        tester,
        preparar: (r) => r.anadir('a', 'Llamar'),
      );
      await _asignarFechaDe(tester, 'Llamar');
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(repo.actualizados, isEmpty);
      expect(find.text('Llamar'), findsOneWidget);
    });

    pruebaDeVista('una tarea que ya no existe se avisa al asignarle fecha', (
      tester,
    ) async {
      final (repo, _) = await _montarBandeja(
        tester,
        preparar: (r) => r.anadir('a', 'Llamar'),
      );
      await _asignarFechaDe(tester, 'Llamar');
      repo.tareas
          .clear(); // la borró otro dispositivo sin que la lista lo viera
      await tester.tap(find.text('ACEPTAR'));
      await tester.pumpAndSettle();
      expect(find.text('Esa tarea ya no existe.'), findsOneWidget);
    });
  });

  // Acciones de `TaskActions` desde la bandeja.
  group('acciones de tarea', () {
    pruebaDeVista('borrar con "Deshacer" y escritura a los 6 s', (
      tester,
    ) async {
      final (repo, _) = await _montarBandeja(
        tester,
        preparar: (r) {
          r.anadir('a', 'Una');
          r.anadir('b', 'Otra');
        },
      );
      await tester.tap(find.byTooltip('Acciones de «Una»'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Borrar'));
      await tester.pumpAndSettle();
      expect(find.text('Tarea borrada.'), findsOneWidget);
      expect(find.text('Una'), findsNothing);

      await tester.tap(find.text('Deshacer'));
      await tester.pumpAndSettle();
      expect(find.text('Una'), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      expect(repo.borrados, isEmpty);

      await tester.tap(find.byTooltip('Acciones de «Una»'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Borrar'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 7));
      expect(repo.borrados, ['a']);
    });

    pruebaDeVista('no ofrece saltar; sí editar, borrar y dar fecha', (
      tester,
    ) async {
      await _montarBandeja(tester, preparar: (r) => r.anadir('a', 'Una'));
      await tester.tap(find.byTooltip('Acciones de «Una»'));
      await tester.pumpAndSettle();
      expect(find.text('Saltar esta vez'), findsNothing);
      expect(find.text('Editar'), findsOneWidget);
      // Dar fecha va en el botón de calendario de la fila, no en el menú.
      expect(find.text('Asignar fecha'), findsNothing);
      expect(find.byTooltip('Dar fecha a «Una»'), findsOneWidget);
      expect(find.text('Borrar'), findsOneWidget);
    });

    pruebaDeVista('editar abre el formulario con la tarea', (tester) async {
      final (_, aperturas) = await _montarBandeja(
        tester,
        preparar: (r) => r.anadir('a', 'Una'),
      );
      await tester.tap(find.byTooltip('Acciones de «Una»'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();
      expect(find.text('Guardar'), findsOneWidget);
      expect((aperturas.editar.single! as dynamic).id, 'a');
      expect(aperturas.editar.single, isNot(isA<TaskEditRequest>()));
    });
  });

  group('diseño (lámina 6)', () {
    pruebaDeVista('texto de ayuda, grupo o "Sin grupo" en cada fila', (
      tester,
    ) async {
      await montarVista(
        tester,
        pantalla: const CalendarScreen(),
        sinFecha: const UndatedScreen(),
        grupos: [grupoDePrueba('g', 'Trabajo')],
        preparar: (r) {
          r.anadir('a', 'Actualizar la documentación', grupo: 'g');
          r.anadir('b', 'Comprar regalo');
        },
      );
      await tester.tap(find.byKey(const Key('atajo-sin-fecha')));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Tareas sin fecha ni repetición. Pulsa el calendario de una para '
          'darle fecha.',
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('sin-fecha-a')),
          matching: find.text('Trabajo'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('sin-fecha-b')),
          matching: find.text('Sin grupo'),
        ),
        findsOneWidget,
      );
      // Sin horario: no tienen fecha.
      expect(find.text('Sin hora'), findsNothing);
    });

    pruebaDeVista('tocar la fila abre su detalle; completar desde él', (
      tester,
    ) async {
      final (repo, _) = await _montarBandeja(
        tester,
        preparar: (r) => r.anadir('a', 'Leer apuntes'),
      );
      await tester.tap(find.text('Leer apuntes'));
      await tester.pumpAndSettle();
      final detalle = find.byKey(const Key('detalle-tarea'));
      expect(detalle, findsOneWidget);
      expect(
        find.descendant(of: detalle, matching: find.text('Sin fecha')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('detalle-completar')));
      await tester.pumpAndSettle();
      expect(repo.completados.single.taskId, 'a');
      expect(find.text('Desmarcar'), findsOneWidget);
    });

    pruebaDeVista('el detalle de "Sin fecha" no se queda abierto en el '
        'Calendario al volver', (tester) async {
      await _montarBandeja(
        tester,
        preparar: (r) => r.anadir('a', 'Leer apuntes'),
      );
      await tester.tap(find.text('Leer apuntes'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('detalle-cerrar')));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('pantalla-calendario')), findsOneWidget);
      expect(find.byKey(const Key('detalle-tarea')), findsNothing);
    });

    pruebaDeVista('+ abre el formulario sin fecha', (tester) async {
      final (_, aperturas) = await _montarBandeja(tester);
      await tester.tap(find.byKey(const Key('sin-fecha-nueva-tarea')));
      await tester.pumpAndSettle();
      final v = aperturas.nueva.single! as TaskValues;
      expect(v.scheduledDate, isNull);
      expect(v.title, isEmpty);
    });
  });
}
