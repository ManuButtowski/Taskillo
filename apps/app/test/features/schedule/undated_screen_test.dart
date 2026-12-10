import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/features/schedule/calendar_screen.dart';
import 'package:taskillo/features/schedule/undated_screen.dart';
import 'package:taskillo/features/tasks/edit_scope_dialog.dart';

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
  await tester.tap(find.byTooltip('Acciones de «$titulo»'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Asignar fecha'));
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

    pruebaDeVista('alta rápida sin fecha: Intro crea, vacía el campo y deja el foco', (
      tester,
    ) async {
      final (repo, _) = await _montarBandeja(tester);
      await tester.enterText(find.byKey(const Key('alta-rapida')), 'Ordenar cajón');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(repo.creados.single.title, 'Ordenar cajón');
      expect(repo.creados.single.scheduledDate, isNull);
      expect(find.text('Ordenar cajón'), findsOneWidget);
      final campo = tester.widget<EditableText>(find.byType(EditableText));
      expect(campo.controller.text, isEmpty);
      expect(campo.focusNode.hasFocus, isTrue);
    });

    pruebaDeVista('alta rápida con texto en blanco no crea nada y deja el foco', (
      tester,
    ) async {
      final (repo, _) = await _montarBandeja(tester);
      await tester.enterText(find.byKey(const Key('alta-rapida')), '   ');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(repo.creados, isEmpty);
      expect(find.byKey(const Key('sin-fecha-vacio')), findsOneWidget);
      final campo = tester.widget<EditableText>(find.byType(EditableText));
      expect(campo.focusNode.hasFocus, isTrue);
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

      await tester.tap(find.byType(BackButton)); // la localización en español no es "Back"
      await tester.pumpAndSettle();
      expect(find.text('Llamar al banco'), findsOneWidget); // en el Calendario
      expect(find.text('Sin fecha · 1'), findsOneWidget);
    });

    pruebaDeVista('asignar fecha conserva el resto, también la alarma a una hora', (
      tester,
    ) async {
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
    });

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
      repo.tareas.clear(); // la borró otro dispositivo sin que la lista lo viera
      await tester.tap(find.text('ACEPTAR'));
      await tester.pumpAndSettle();
      expect(find.text('Esa tarea ya no existe.'), findsOneWidget);
    });
  });

  // Acciones de `TaskActions` desde la bandeja.
  group('acciones de tarea', () {
    pruebaDeVista('borrar con "Deshacer" y escritura a los 6 s', (tester) async {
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

    pruebaDeVista('no ofrece saltar; sí editar y asignar fecha', (tester) async {
      await _montarBandeja(tester, preparar: (r) => r.anadir('a', 'Una'));
      await tester.tap(find.byTooltip('Acciones de «Una»'));
      await tester.pumpAndSettle();
      expect(find.text('Saltar esta vez'), findsNothing);
      expect(find.text('Editar'), findsOneWidget);
      expect(find.text('Asignar fecha'), findsOneWidget);
      expect(find.text('Borrar'), findsOneWidget);
    });

    pruebaDeVista('editar abre el formulario con la tarea', (tester) async {
      final (_, aperturas) = await _montarBandeja(
        tester,
        preparar: (r) => r.anadir('a', 'Una'),
      );
      await tester.tap(find.text('Una'));
      await tester.pumpAndSettle();
      expect(find.text('Guardar'), findsOneWidget);
      expect((aperturas.editar.single! as dynamic).id, 'a');
      expect(aperturas.editar.single, isNot(isA<TaskEditRequest>()));
    });
  });
}
