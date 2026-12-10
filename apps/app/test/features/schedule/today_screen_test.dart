import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/features/schedule/today_screen.dart';
import 'package:taskillo/features/tasks/edit_scope_dialog.dart';
import 'package:taskillo/features/tasks/pending_deletions.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';

import '../../support/fake_tasks_repo.dart';

final hoy = hoyDePrueba;

Future<(FakeTasksRepo, AperturasDeFormulario)> _montar(
  WidgetTester tester, {
  void Function(FakeTasksRepo)? preparar,
  List<LocalTaskGroup> grupos = const [],
  DateTime Function()? reloj,
  VoidCallback? alGuardar,
  Size tamano = const Size(1000, 1600),
}) => montarVista(
  tester,
  pantalla: const TodayScreen(),
  sinFecha: const Scaffold(body: Center(child: Text('Pantalla sin fecha'))),
  preparar: preparar,
  grupos: grupos,
  reloj: reloj,
  alGuardar: alGuardar,
  tamano: tamano,
);

double _y(WidgetTester tester, String texto) =>
    tester.getTopLeft(find.text(texto)).dy;

void main() {
  group('lista de hoy (US1)', () {
    pruebaDeVista('orden: con hora ordenadas y las sin hora al final (US1-1)', (
      tester,
    ) async {
      await _montar(
        tester,
        preparar: (r) {
          r.anadir('1', 'Sin hora', fecha: hoy);
          r.anadir('2', 'De tarde', fecha: hoy, hora: 18 * 60);
          r.anadir('3', 'De mañana', fecha: hoy, hora: 9 * 60);
          r.anadir('4', 'Mañana', fecha: hoy.addDays(1));
        },
      );
      expect(_y(tester, 'De mañana'), lessThan(_y(tester, 'De tarde')));
      expect(_y(tester, 'De tarde'), lessThan(_y(tester, 'Sin hora')));
      expect(find.text('Mañana'), findsNothing); // solo hoy
    });

    pruebaDeVista('las completadas se quedan en su sitio, tachadas', (
      tester,
    ) async {
      await _montar(
        tester,
        preparar: (r) {
          r.anadir('a', 'Primera', fecha: hoy, hora: 9 * 60);
          r.anadir('b', 'Segunda', fecha: hoy, hora: 10 * 60);
          r.completados.add(
            EngineCompletion(taskId: 'a', occurrenceDate: hoy),
          );
        },
      );
      expect(_y(tester, 'Primera'), lessThan(_y(tester, 'Segunda')));
      final texto = tester.widget<Text>(find.text('Primera'));
      expect(texto.style?.decoration, TextDecoration.lineThrough);
    });

    pruebaDeVista('completar con un toque, sin red, y desmarcar (US1-2)', (
      tester,
    ) async {
      final (repo, _) = await _montar(
        tester,
        preparar: (r) => r.anadir('a', 'Regar plantas', fecha: hoy),
      );
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);

      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      expect(repo.completados.single.taskId, 'a');
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);

      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      expect(repo.completados, isEmpty);
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);
    });

    pruebaDeVista('completar se ve en menos de 100 ms (SC-002)', (
      tester,
    ) async {
      await _montar(
        tester,
        preparar: (r) => r.anadir('a', 'Regar plantas', fecha: hoy),
      );
      final reloj = Stopwatch()..start();
      await tester.tap(find.byType(Checkbox));
      await tester.pump(); // el primer fotograma tras el toque
      await tester.pump(); // y el del cambio de la consulta local
      reloj.stop();
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
      expect(reloj.elapsedMilliseconds, lessThan(100));
    });

    pruebaDeVista('una ocurrencia saltada no aparece y "Deshacer" la devuelve (US1-3)', (
      tester,
    ) async {
      final (repo, _) = await _montar(
        tester,
        preparar: (r) => r.anadir('d', 'Vitaminas', diaria: true),
      );
      expect(find.text('Vitaminas'), findsOneWidget);

      await tester.tap(find.byTooltip('Acciones de «Vitaminas»'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Saltar esta vez'));
      await tester.pumpAndSettle();

      expect(repo.excepciones.single.occurrenceDate, hoy);
      expect(find.text('Vitaminas'), findsNothing);
      expect(find.text('Ocurrencia saltada.'), findsOneWidget);

      await tester.tap(find.text('Deshacer'));
      await tester.pumpAndSettle();
      expect(repo.excepciones, isEmpty);
      expect(find.text('Vitaminas'), findsOneWidget);
    });

    pruebaDeVista('una ocurrencia movida a hoy sale con su hora nueva (US1-4)', (
      tester,
    ) async {
      await _montar(
        tester,
        preparar: (r) {
          r.anadir('d', 'Yoga', diaria: true);
          r.excepciones.add(
            EngineException(
              taskId: 'd',
              occurrenceDate: hoy.addDays(2),
              kind: ExceptionKind.move,
              newDate: hoy,
              newStartTime: 7 * 60 + 30,
            ),
          );
        },
      );
      expect(find.text('07:30'), findsOneWidget);
      expect(find.text('movida'), findsOneWidget);
      // La de hoy sin mover (sin hora) sigue en su sitio, tras la movida.
      expect(find.text('Yoga'), findsNWidgets(2));
    });

    pruebaDeVista('lo que empezó ayer y sigue hoy lleva "empezó ayer"', (
      tester,
    ) async {
      // 00:30 del 10-3-2027 en Madrid (UTC+1) = 23:30 UTC del 9.
      await _montar(
        tester,
        reloj: () => DateTime.utc(2027, 3, 9, 23, 30),
        preparar: (r) {
          r.anadir(
            'g',
            'Guardia',
            fecha: hoy.addDays(-1),
            hora: 23 * 60,
            duracion: 120,
          );
          r.anadir('p', 'Pendiente', fecha: hoy, hora: 9 * 60);
        },
      );
      expect(find.text('empezó ayer'), findsOneWidget);
      expect(find.text('termina al día siguiente'), findsNothing);
      expect(_y(tester, 'Guardia'), lessThan(_y(tester, 'Pendiente')));
    });

    pruebaDeVista('hora, duración y "termina al día siguiente" si cruza medianoche', (
      tester,
    ) async {
      await _montar(
        tester,
        preparar: (r) {
          r.anadir('n', 'Guardia', fecha: hoy, hora: 23 * 60, duracion: 120);
          r.anadir('c', 'Reunión', fecha: hoy, hora: 10 * 60, duracion: 90);
        },
      );
      expect(find.text('23:00–01:00'), findsOneWidget);
      expect(find.text('termina al día siguiente'), findsOneWidget);
      expect(find.text('10:00–11:30'), findsOneWidget);
      expect(find.text('1 h 30 min'), findsOneWidget);
    });

    pruebaDeVista('el grupo se muestra con su nombre, no solo con color', (
      tester,
    ) async {
      await _montar(
        tester,
        grupos: [grupoDePrueba('g', 'Trabajo')],
        preparar: (r) => r.anadir('a', 'Informe', fecha: hoy, grupo: 'g'),
      );
      expect(find.text('Trabajo'), findsOneWidget);
      expect(find.byIcon(Symbols.work_rounded), findsOneWidget);
    });

    pruebaDeVista('cambia de día al pasar la medianoche con la app abierta', (
      tester,
    ) async {
      // 23:59 del 10-3-2027 en Madrid (UTC+1) = 22:59 UTC.
      var ahora = DateTime.utc(2027, 3, 10, 22, 59);
      await _montar(
        tester,
        reloj: () => ahora,
        preparar: (r) {
          r.anadir('1', 'De hoy', fecha: hoy);
          r.anadir('2', 'Del 11', fecha: hoy.addDays(1));
        },
      );
      expect(find.text('De hoy'), findsOneWidget);
      expect(find.text('Del 11'), findsNothing);

      ahora = DateTime.utc(2027, 3, 10, 23, 1); // ya es el 11 en Madrid
      await tester.pump(intervaloCambioDeDia + const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('De hoy'), findsNothing);
      expect(find.text('Del 11'), findsOneWidget);
    });

    pruebaDeVista('se actualiza cuando llegan cambios (FR-010)', (tester) async {
      final (repo, _) = await _montar(tester);
      expect(find.byKey(const Key('hoy-vacio')), findsOneWidget);
      // Algo llega por sincronización: la lista lo muestra sin recargar.
      await repo.create(
        TaskValues(title: 'Llegó del servidor', scheduledDate: hoy),
      );
      await tester.pumpAndSettle();
      expect(find.text('Llegó del servidor'), findsOneWidget);
      expect(find.byKey(const Key('hoy-vacio')), findsNothing);
    });
  });

  group('estado vacío y accesos', () {
    pruebaDeVista('estado vacío: un solo botón de crear, el flotante, que abre el formulario de hoy', (
      tester,
    ) async {
      final (_, aperturas) = await _montar(tester);
      expect(find.text('Nada para hoy'), findsOneWidget);
      expect(find.byKey(const Key('hoy-vacio-crear')), findsNothing);
      expect(find.text('Crear tarea'), findsNothing);
      expect(find.text('Nueva tarea'), findsOneWidget);
      await tester.tap(find.byKey(const Key('hoy-nueva-tarea')));
      await tester.pumpAndSettle();
      expect(find.text('Formulario nuevo'), findsOneWidget);
      final valores = aperturas.nueva.single! as TaskValues;
      expect(valores.scheduledDate, hoy);
    });

    pruebaDeVista('un único botón "Nueva tarea" abre el formulario con el título escrito', (
      tester,
    ) async {
      final (_, aperturas) = await _montar(tester);
      expect(find.text('Nueva tarea'), findsOneWidget); // solo el FAB
      await tester.enterText(find.byKey(const Key('alta-rapida')), 'Dentista');
      await tester.tap(find.byKey(const Key('hoy-nueva-tarea')));
      await tester.pumpAndSettle();
      final valores = aperturas.nueva.single! as TaskValues;
      expect(valores.title, 'Dentista');
      expect(valores.scheduledDate, hoy);
    });

    pruebaDeVista('"Nueva tarea" con el campo vacío abre el formulario sin título '
        'y con la fecha de hoy', (tester) async {
      final (repo, aperturas) = await _montar(tester);
      await tester.tap(find.byKey(const Key('hoy-nueva-tarea')));
      await tester.pumpAndSettle();
      final valores = aperturas.nueva.single! as TaskValues;
      expect(valores.title, isEmpty);
      expect(valores.scheduledDate, hoy);
      expect(repo.creados, isEmpty); // abrir el formulario no crea nada
    });

    pruebaDeVista('móvil (H4): al volver del formulario el alta rápida no coge '
        'el foco ni abre el teclado', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      await _montar(tester);
      await tester.tap(find.byKey(const Key('alta-rapida')));
      await tester.pump();
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).focusNode
            .hasFocus,
        isTrue,
      );

      await tester.tap(find.byKey(const Key('hoy-nueva-tarea')));
      await tester.pumpAndSettle();
      expect(find.text('Formulario nuevo'), findsOneWidget);
      await tester.binding.handlePopRoute(); // Atrás
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('hoy-nueva-tarea')), findsOneWidget);
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).focusNode
            .hasFocus,
        isFalse,
      );
    });

    pruebaDeVista('"Sin fecha (N)" cuenta las pendientes y abre la bandeja', (
      tester,
    ) async {
      await _montar(
        tester,
        preparar: (r) {
          r.anadir('a', 'Uno');
          r.anadir('b', 'Dos');
          r.anadir('c', 'Hecha');
          r.completados.add(EngineCompletion(taskId: 'c', occurrenceDate: hoy));
        },
      );
      expect(find.text('Sin fecha (2)'), findsOneWidget);
      await tester.tap(find.byKey(const Key('acceso-sin-fecha')));
      await tester.pumpAndSettle();
      expect(find.text('Pantalla sin fecha'), findsOneWidget);
    });

    pruebaDeVista('a 1400 dp el contenido no pasa de 720 dp', (tester) async {
      await _montar(
        tester,
        tamano: const Size(1400, 900),
        preparar: (r) => r.anadir('a', 'Una tarea', fecha: hoy),
      );
      final ancho = tester.getSize(find.byKey(const Key('alta-rapida'))).width;
      expect(ancho, lessThanOrEqualTo(anchoMaximoDeLista));
    });
  });

  group('alta rápida (R9, H4)', () {
    pruebaDeVista('Intro crea la tarea con fecha de hoy, vacía el campo y deja el foco', (
      tester,
    ) async {
      final (repo, _) = await _montar(tester);
      await tester.enterText(find.byKey(const Key('alta-rapida')), 'Comprar pan');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(repo.creados.single.title, 'Comprar pan');
      expect(repo.creados.single.scheduledDate, hoy);
      expect(find.text('Comprar pan'), findsOneWidget); // ya en la lista de hoy
      final campo = tester.widget<EditableText>(find.byType(EditableText));
      expect(campo.controller.text, isEmpty);
      expect(campo.focusNode.hasFocus, isTrue);

      // Listo para otra; un texto en blanco no crea nada.
      await tester.enterText(find.byKey(const Key('alta-rapida')), 'Llamar');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.enterText(find.byKey(const Key('alta-rapida')), '   ');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(repo.creados.map((v) => v.title), ['Comprar pan', 'Llamar']);
    });
  });

  // Acciones de `TaskActions` vistas desde la lista de hoy (borrado diferido,
  // "Deshacer" y edición con el diálogo de alcance): antes se probaban solo con
  // la pantalla de Tareas provisional.
  group('acciones de tarea', () {
    pruebaDeVista('borrar: sin diálogo, se oculta y se escribe a los 6 s', (
      tester,
    ) async {
      final (repo, _) = await _montar(
        tester,
        preparar: (r) {
          r.anadir('a', 'Una vez', fecha: hoy);
          r.anadir('b', 'Otra', fecha: hoy);
        },
      );
      await tester.tap(find.byTooltip('Acciones de «Una vez»'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Borrar tarea'));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Tarea borrada.'), findsOneWidget);
      expect(find.text('Deshacer'), findsOneWidget);
      expect(find.text('Una vez'), findsNothing);
      expect(find.text('Otra'), findsOneWidget);
      expect(repo.borrados, isEmpty);

      await tester.pump(const Duration(seconds: 5));
      expect(repo.borrados, isEmpty);
      await tester.pump(const Duration(seconds: 2));
      expect(repo.borrados, ['a']);
      await tester.pumpAndSettle();
      expect(repo.tareas, hasLength(1));
    });

    pruebaDeVista('"Deshacer" del borrado devuelve la tarea y no escribe nada', (
      tester,
    ) async {
      final (repo, _) = await _montar(
        tester,
        preparar: (r) => r.anadir('a', 'Una vez', fecha: hoy),
      );
      await tester.tap(find.byTooltip('Acciones de «Una vez»'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Borrar tarea'));
      await tester.pumpAndSettle();
      expect(find.text('Una vez'), findsNothing);

      await tester.tap(find.text('Deshacer'));
      await tester.pumpAndSettle();
      expect(find.text('Una vez'), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      expect(repo.borrados, isEmpty);
      expect(find.text('Una vez'), findsOneWidget);
    });

    pruebaDeVista('borrar una recurrente avisa de que se van sus repeticiones', (
      tester,
    ) async {
      await _montar(
        tester,
        preparar: (r) => r.anadir('d', 'Vitaminas', diaria: true),
      );
      await tester.tap(find.byTooltip('Acciones de «Vitaminas»'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Borrar tarea'));
      await tester.pumpAndSettle();
      expect(
        find.text('Tarea borrada con todas sus repeticiones.'),
        findsOneWidget,
      );
      expect(find.text('Vitaminas'), findsNothing);
      await tester.tap(find.text('Deshacer'));
      await tester.pumpAndSettle();
      expect(find.text('Vitaminas'), findsOneWidget);
    });

    pruebaDeVista('"Deshacer" tardío dice que ya no se puede', (tester) async {
      final (repo, _) = await _montar(
        tester,
        preparar: (r) => r.anadir('a', 'Una vez', fecha: hoy),
      );
      await tester.tap(find.byTooltip('Acciones de «Una vez»'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Borrar tarea'));
      await tester.pumpAndSettle();

      // La escritura se adelanta (p. ej. la app pasó a segundo plano) con el
      // aviso aún en pantalla.
      final contenedor = ProviderScope.containerOf(
        tester.element(find.byType(TodayScreen)),
      );
      await contenedor.read(pendingDeletionsProvider.notifier).confirmar();
      await tester.pump();
      expect(repo.borrados, ['a']);

      await tester.tap(find.text('Deshacer'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Ya no se puede deshacer.'), findsOneWidget);
      expect(find.text('Una vez'), findsNothing);
    });

    pruebaDeVista('una puntual no ofrece saltar; una recurrente sí', (
      tester,
    ) async {
      await _montar(
        tester,
        preparar: (r) {
          r.anadir('a', 'Una vez', fecha: hoy);
          r.anadir('d', 'Vitaminas', diaria: true);
        },
      );
      await tester.tap(find.byTooltip('Acciones de «Una vez»'));
      await tester.pumpAndSettle();
      expect(find.text('Saltar esta vez'), findsNothing);
      expect(find.text('Borrar tarea'), findsOneWidget);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Acciones de «Vitaminas»'));
      await tester.pumpAndSettle();
      expect(find.text('Saltar esta vez'), findsOneWidget);
    });

    pruebaDeVista('editar una puntual abre el formulario con la tarea', (
      tester,
    ) async {
      final (_, aperturas) = await _montar(
        tester,
        preparar: (r) => r.anadir('a', 'Una vez', fecha: hoy),
      );
      await tester.tap(find.text('Una vez'));
      await tester.pumpAndSettle();
      expect(find.text('Guardar'), findsOneWidget);
      expect((aperturas.editar.single! as dynamic).id, 'a');
    });

    pruebaDeVista('editar una recurrente pregunta el alcance de la ocurrencia', (
      tester,
    ) async {
      final (_, aperturas) = await _montar(
        tester,
        preparar: (r) => r.anadir('d', 'Vitaminas', diaria: true),
      );
      await tester.tap(find.byTooltip('Acciones de «Vitaminas»'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();
      expect(find.text('¿Qué quieres editar?'), findsOneWidget);
      expect(aperturas.editar, isEmpty);

      await elegirAlcance(tester, EditScope.estaYSiguientes);
      final peticion = aperturas.editar.single! as TaskEditRequest;
      expect(peticion.tarea.id, 'd');
      expect(peticion.alcance, EditScope.estaYSiguientes);
      expect(peticion.ocurrencia.occurrenceDate, hoy);
    });

    pruebaDeVista('cancelar el diálogo de alcance no abre el formulario', (
      tester,
    ) async {
      final (_, aperturas) = await _montar(
        tester,
        preparar: (r) => r.anadir('d', 'Vitaminas', diaria: true),
      );
      await tester.tap(find.text('Vitaminas'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('alcance-cancelar')));
      await tester.pumpAndSettle();
      expect(aperturas.editar, isEmpty);
      expect(find.text('Guardar'), findsNothing);
    });

    pruebaDeVista('abrir el formulario cierra el "Deshacer"; Guardar no deshace el salto', (
      tester,
    ) async {
      var guardado = false;
      final (repo, _) = await _montar(
        tester,
        alGuardar: () => guardado = true,
        preparar: (r) {
          r.anadir('d', 'Vitaminas', diaria: true);
          r.anadir('a', 'Una vez', fecha: hoy);
        },
      );
      await tester.tap(find.byTooltip('Acciones de «Vitaminas»'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Saltar esta vez'));
      await tester.pumpAndSettle();
      expect(find.text('Deshacer'), findsOneWidget);

      await tester.tap(find.text('Una vez'));
      await tester.pumpAndSettle();
      expect(find.text('Guardar'), findsOneWidget);
      expect(find.text('Deshacer'), findsNothing);
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(guardado, isTrue);
      expect(repo.excepciones, hasLength(1)); // el salto sigue
    });

    pruebaDeVista('el menú de cada fila nombra su tarea', (tester) async {
      await _montar(
        tester,
        preparar: (r) {
          r.anadir('a', 'Informe', fecha: hoy);
          r.anadir('b', 'Compra', fecha: hoy);
        },
      );
      expect(find.byTooltip('Acciones de «Informe»'), findsOneWidget);
      expect(find.byTooltip('Acciones de «Compra»'), findsOneWidget);
    });
  });
}
