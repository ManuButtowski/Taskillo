import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/schedule/calendar_grid.dart';
import 'package:taskillo/features/schedule/schedule_providers.dart';
import 'package:taskillo/features/schedule/calendar_screen.dart';
import 'package:taskillo/features/tasks/edit_scope_dialog.dart';
import 'package:taskillo/features/tasks/task_tile.dart';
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
  pantalla: const CalendarScreen(),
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
  group('lista del día elegido, hoy por defecto (US1-1)', () {
    pruebaDeVista('orden: con hora ordenadas y las sin hora al final (US1-1)', (
      tester,
    ) async {
      await _montar(
        tester,
        preparar: (r) {
          r.anadir('1', 'Sin reloj', fecha: hoy);
          r.anadir('2', 'De tarde', fecha: hoy, hora: 18 * 60);
          r.anadir('3', 'De mañana', fecha: hoy, hora: 9 * 60);
          r.anadir('4', 'Mañana', fecha: hoy.addDays(1));
        },
      );
      expect(_y(tester, 'De mañana'), lessThan(_y(tester, 'De tarde')));
      expect(_y(tester, 'De tarde'), lessThan(_y(tester, 'Sin reloj')));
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
          r.completados.add(EngineCompletion(taskId: 'a', occurrenceDate: hoy));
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

    // Sin reloj de pared (QA del bloque 6, hallazgo 3): lo determinista es que
    // la casilla queda marcada tras exactamente dos fotogramas, sin
    // `pumpAndSettle` ni avanzar el reloj simulado, es decir, sin esperar a la
    // red. Los milisegundos reales se miden en `benchmark/rendimiento_main.dart`.
    pruebaDeVista('completar se ve en dos fotogramas, sin esperar a la red '
        '(SC-002)', (tester) async {
      await _montar(
        tester,
        preparar: (r) => r.anadir('a', 'Regar plantas', fecha: hoy),
      );
      await tester.tap(find.byType(Checkbox));
      await tester.pump(); // el primer fotograma tras el toque
      await tester.pump(); // y el del cambio de la consulta local
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
    });

    pruebaDeVista(
      'una ocurrencia saltada no aparece y "Deshacer" la devuelve (US1-3)',
      (tester) async {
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
      },
    );

    pruebaDeVista(
      'una ocurrencia movida a hoy sale con su hora nueva (US1-4)',
      (tester) async {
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
      },
    );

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

    pruebaDeVista(
      'hora, duración y "termina al día siguiente" si cruza medianoche',
      (tester) async {
        await _montar(
          tester,
          preparar: (r) {
            r.anadir('n', 'Guardia', fecha: hoy, hora: 23 * 60, duracion: 120);
            r.anadir('c', 'Reunión', fecha: hoy, hora: 10 * 60, duracion: 90);
          },
        );
        expect(find.text('23:00 – 01:00'), findsOneWidget);
        expect(find.text('termina al día siguiente'), findsOneWidget);
        expect(find.text('10:00 – 11:30'), findsOneWidget);
      },
    );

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

    pruebaDeVista('se actualiza cuando llegan cambios (FR-010)', (
      tester,
    ) async {
      final (repo, _) = await _montar(tester);
      expect(find.byKey(const Key('dia-libre')), findsOneWidget);
      // Algo llega por sincronización: la lista lo muestra sin recargar.
      await repo.create(
        TaskValues(title: 'Llegó del servidor', scheduledDate: hoy),
      );
      await tester.pumpAndSettle();
      expect(find.text('Llegó del servidor'), findsOneWidget);
      expect(find.byKey(const Key('dia-libre')), findsNothing);
    });
  });

  group('estado vacío y accesos', () {
    pruebaDeVista(
      'estado vacío: un solo botón de crear, el flotante, que abre el formulario de hoy',
      (tester) async {
        final (_, aperturas) = await _montar(tester);
        expect(find.text('Día libre'), findsOneWidget);
        expect(find.byKey(const Key('hoy-vacio-crear')), findsNothing);
        expect(find.text('Crear tarea'), findsNothing);
        expect(find.byTooltip('Nueva tarea'), findsOneWidget);
        await tester.tap(find.byKey(const Key('calendario-nueva-tarea')));
        await tester.pumpAndSettle();
        expect(find.text('Formulario nuevo'), findsOneWidget);
        final valores = aperturas.nueva.single! as TaskValues;
        expect(valores.scheduledDate, hoy);
      },
    );

    pruebaDeVista(
      '"Nueva tarea" con el campo vacío abre el formulario sin título '
      'y con la fecha de hoy',
      (tester) async {
        final (repo, aperturas) = await _montar(tester);
        await tester.tap(find.byKey(const Key('calendario-nueva-tarea')));
        await tester.pumpAndSettle();
        final valores = aperturas.nueva.single! as TaskValues;
        expect(valores.title, isEmpty);
        expect(valores.scheduledDate, hoy);
        expect(repo.creados, isEmpty); // abrir el formulario no crea nada
      },
    );

    pruebaDeVista('"Sin fecha · N" cuenta las pendientes y abre la bandeja', (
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
      expect(find.text('Sin fecha · 2'), findsOneWidget);
      await tester.tap(find.byKey(const Key('atajo-sin-fecha')));
      await tester.pumpAndSettle();
      expect(find.text('Pantalla sin fecha'), findsOneWidget);
    });
  });

  // Acciones de `TaskActions` vistas desde la lista del Calendario (borrado diferido,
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
      await tester.tap(find.text('Borrar'));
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

    pruebaDeVista(
      '"Deshacer" del borrado devuelve la tarea y no escribe nada',
      (tester) async {
        final (repo, _) = await _montar(
          tester,
          preparar: (r) => r.anadir('a', 'Una vez', fecha: hoy),
        );
        await tester.tap(find.byTooltip('Acciones de «Una vez»'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Borrar'));
        await tester.pumpAndSettle();
        expect(find.text('Una vez'), findsNothing);

        await tester.tap(find.text('Deshacer'));
        await tester.pumpAndSettle();
        expect(find.text('Una vez'), findsOneWidget);
        await tester.pump(const Duration(seconds: 10));
        expect(repo.borrados, isEmpty);
        expect(find.text('Una vez'), findsOneWidget);
      },
    );

    pruebaDeVista(
      'borrar una recurrente avisa de que se van sus repeticiones',
      (tester) async {
        await _montar(
          tester,
          preparar: (r) => r.anadir('d', 'Vitaminas', diaria: true),
        );
        await tester.tap(find.byTooltip('Acciones de «Vitaminas»'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Borrar'));
        await tester.pumpAndSettle();
        expect(
          find.text('Tarea borrada con todas sus repeticiones.'),
          findsOneWidget,
        );
        expect(find.text('Vitaminas'), findsNothing);
        await tester.tap(find.text('Deshacer'));
        await tester.pumpAndSettle();
        expect(find.text('Vitaminas'), findsOneWidget);
      },
    );

    pruebaDeVista('"Deshacer" tardío dice que ya no se puede', (tester) async {
      final (repo, _) = await _montar(
        tester,
        preparar: (r) => r.anadir('a', 'Una vez', fecha: hoy),
      );
      await tester.tap(find.byTooltip('Acciones de «Una vez»'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Borrar'));
      await tester.pumpAndSettle();

      // La escritura se adelanta (p. ej. la app pasó a segundo plano) con el
      // aviso aún en pantalla.
      final contenedor = ProviderScope.containerOf(
        tester.element(find.byType(CalendarScreen)),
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
      expect(find.text('Borrar'), findsOneWidget);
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
      await _editarDesdeElMenu(tester, 'Una vez');
      await tester.pumpAndSettle();
      expect(find.text('Guardar'), findsOneWidget);
      expect((aperturas.editar.single! as dynamic).id, 'a');
    });

    pruebaDeVista(
      'editar una recurrente pregunta el alcance de la ocurrencia',
      (tester) async {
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
      },
    );

    // Spec 009, T033: si algo de lo que se mueve está publicado (o con foto
    // o intención de publicar), "Esta y las siguientes" avisa antes.
    for (final social in [true, false]) {
      pruebaDeVista('editar una recurrente con publicaciones que se mueven '
          'avisa antes de partir ($social)', (tester) async {
        final (repo, aperturas) = await _montar(
          tester,
          preparar: (r) => r
            ..anadir('d', 'Vitaminas', diaria: true)
            ..mueveSocial = social,
        );
        await _editarDesdeElMenu(tester, 'Vitaminas');
        await tester.pumpAndSettle();
        await elegirAlcance(tester, EditScope.estaYSiguientes);
        expect(
          find.byKey(const Key('alcance-aviso-publicaciones')),
          social ? findsOneWidget : findsNothing,
        );
        expect(repo.preguntasSociales.single, (id: 'd', desde: hoy));
        if (social) {
          expect(aperturas.editar, isEmpty);
          await tester.tap(find.byKey(const Key('alcance-continuar')));
          await tester.pumpAndSettle();
        }
        expect(
          (aperturas.editar.single! as TaskEditRequest).alcance,
          EditScope.estaYSiguientes,
        );
      });
    }

    pruebaDeVista('cancelar el diálogo de alcance no abre el formulario', (
      tester,
    ) async {
      final (_, aperturas) = await _montar(
        tester,
        preparar: (r) => r.anadir('d', 'Vitaminas', diaria: true),
      );
      await _editarDesdeElMenu(tester, 'Vitaminas');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('alcance-cancelar')));
      await tester.pumpAndSettle();
      expect(aperturas.editar, isEmpty);
      expect(find.text('Guardar'), findsNothing);
    });

    pruebaDeVista(
      'abrir el formulario cierra el "Deshacer"; Guardar no deshace el salto',
      (tester) async {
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

        await _editarDesdeElMenu(tester, 'Una vez');
        await tester.pumpAndSettle();
        expect(find.text('Guardar'), findsOneWidget);
        expect(find.text('Deshacer'), findsNothing);
        await tester.tap(find.text('Guardar'));
        await tester.pumpAndSettle();
        expect(guardado, isTrue);
        expect(repo.excepciones, hasLength(1)); // el salto sigue
      },
    );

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

  group('semana y mes (US1-2, US1-3, research R2)', () {
    final viernes = hoy.addDays(2); // 12-3-2027
    final sabado = hoy.addDays(3);

    Future<(FakeTasksRepo, AperturasDeFormulario)> conTareas(
      WidgetTester tester, {
      Size tamano = const Size(400, 1000),
    }) => montarVista(
      tester,
      pantalla: const CalendarScreen(),
      sinFecha: Scaffold(
        appBar: AppBar(title: const Text('Sin fecha')),
        body: const Text('Pantalla sin fecha'),
      ),
      plantillas: Scaffold(
        appBar: AppBar(title: const Text('Plantillas')),
        body: const Text('Pantalla plantillas'),
      ),
      tamano: tamano,
      preparar: (r) {
        r.anadir('h', 'De hoy', fecha: hoy, hora: 9 * 60);
        r.anadir('v', 'Del viernes', fecha: viernes, hora: 10 * 60);
      },
    );

    String periodo(WidgetTester tester) =>
        tester.widget<Text>(find.byKey(const Key('calendario-periodo'))).data!;

    pruebaDeVista('abre en Semana, con hoy elegido y su lista', (tester) async {
      await conTareas(tester);
      final modo = tester.widget<SegmentedButton<CalendarMode>>(
        find.byKey(const Key('calendario-modo')),
      );
      expect(modo.selected, {CalendarMode.week});
      expect(periodo(tester), 'Marzo 2027');
      for (final d in weekDays(hoy)) {
        expect(find.byKey(Key('dia-$d')), findsOneWidget);
      }
      expect(find.byKey(Key('elegido-$hoy')), findsOneWidget);
      expect(find.text('HOY · MIÉRCOLES 10 DE MARZO'), findsOneWidget);
      expect(find.text('De hoy'), findsOneWidget);
      expect(find.text('Del viernes'), findsNothing);
    });

    pruebaDeVista('punto bajo los días con tareas y no en los demás', (
      tester,
    ) async {
      await conTareas(tester);
      expect(find.byKey(Key('punto-$hoy')), findsOneWidget);
      expect(find.byKey(Key('punto-$viernes')), findsOneWidget);
      expect(find.byKey(Key('punto-$sabado')), findsNothing);
    });

    pruebaDeVista(
      'tocar otro día cambia la lista; uno vacío dice "Día libre"',
      (tester) async {
        await conTareas(tester);
        await tester.tap(find.byKey(Key('dia-$viernes')));
        await tester.pumpAndSettle();
        expect(find.byKey(Key('elegido-$viernes')), findsOneWidget);
        // Hoy sigue con su anillo.
        expect(find.byKey(Key('hoy-$hoy')), findsOneWidget);
        expect(find.text('VIERNES 12 DE MARZO'), findsOneWidget);
        expect(find.text('Del viernes'), findsOneWidget);
        expect(find.text('De hoy'), findsNothing);

        await tester.tap(find.byKey(Key('dia-$sabado')));
        await tester.pumpAndSettle();
        expect(find.text('Día libre'), findsOneWidget);
        expect(
          find.text('No tienes tareas este día. Pulsa + para crear una.'),
          findsOneWidget,
        );
      },
    );

    pruebaDeVista('+ abre el formulario con el día elegido', (tester) async {
      final (_, aperturas) = await conTareas(tester);
      await tester.tap(find.byKey(Key('dia-$viernes')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('calendario-nueva-tarea')));
      await tester.pumpAndSettle();
      final valores = aperturas.nueva.single! as TaskValues;
      expect(valores.scheduledDate, viernes);
      expect(valores.title, isEmpty);
    });

    pruebaDeVista('Mes, Semana y Hoy (US1-3)', (tester) async {
      await conTareas(tester);
      await tester.tap(find.text('Mes'));
      await tester.pumpAndSettle();
      expect(periodo(tester), 'Marzo 2027');
      expect(find.byKey(Key('dia-${LocalDate(2027, 3, 31)}')), findsOneWidget);
      // La última fila de la cuadrícula (5-11 de abril) cae entera fuera del mes.
      expect(find.byKey(Key('dia-${LocalDate(2027, 4, 5)}')), findsNothing);

      await tester.tap(find.byKey(const Key('calendario-siguiente')));
      await tester.pumpAndSettle();
      expect(periodo(tester), 'Abril 2027');
      // El día elegido no cambia al pasar de mes.
      expect(find.text('HOY · MIÉRCOLES 10 DE MARZO'), findsOneWidget);

      await tester.tap(find.byKey(Key('dia-${LocalDate(2027, 4, 14)}')));
      await tester.pumpAndSettle();
      expect(find.text('MIÉRCOLES 14 DE ABRIL'), findsOneWidget);

      await tester.tap(find.text('Semana'));
      await tester.pumpAndSettle();
      // La semana del día elegido.
      expect(
        find.byKey(Key('elegido-${LocalDate(2027, 4, 14)}')),
        findsOneWidget,
      );
      expect(find.byKey(Key('dia-${LocalDate(2027, 4, 12)}')), findsOneWidget);

      await tester.tap(find.byKey(const Key('calendario-hoy')));
      await tester.pumpAndSettle();
      expect(periodo(tester), 'Marzo 2027');
      expect(find.byKey(Key('elegido-$hoy')), findsOneWidget);
      expect(find.text('HOY · MIÉRCOLES 10 DE MARZO'), findsOneWidget);
    });

    pruebaDeVista('en el mes, un día de otro mes lleva a ese mes', (
      tester,
    ) async {
      await conTareas(tester);
      await tester.tap(find.text('Mes'));
      await tester.pumpAndSettle();
      final abril = LocalDate(2027, 4, 1);
      await tester.tap(find.byKey(Key('dia-$abril')));
      await tester.pumpAndSettle();
      expect(periodo(tester), 'Abril 2027');
      expect(find.byKey(Key('elegido-$abril')), findsOneWidget);
    });

    pruebaDeVista('las flechas mueven una semana; al cruzar de mes, los dos', (
      tester,
    ) async {
      await conTareas(tester);
      await tester.tap(find.byKey(const Key('calendario-siguiente')));
      await tester.pumpAndSettle();
      expect(find.byKey(Key('dia-${hoy.addDays(7)}')), findsOneWidget);
      expect(find.byKey(Key('dia-$hoy')), findsNothing);
      await tester.tap(find.byKey(const Key('calendario-siguiente')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('calendario-siguiente')));
      await tester.pumpAndSettle();
      expect(periodo(tester), 'Marzo – abril 2027');
      await tester.tap(find.byKey(const Key('calendario-anterior')));
      await tester.pumpAndSettle();
      expect(periodo(tester), 'Marzo 2027');
    });

    pruebaDeVista('la tira es un solo grupo de foco: las flechas mueven el día '
        'elegido y el periodo lo sigue', (tester) async {
      await conTareas(tester);
      Focus.of(tester.element(find.byKey(Key('dia-$hoy')))).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(find.byKey(Key('elegido-${hoy.addDays(1)}')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      // Una semana más: la tira pasa a la semana siguiente.
      expect(find.byKey(Key('elegido-${hoy.addDays(8)}')), findsOneWidget);
      expect(find.byKey(Key('dia-$hoy')), findsNothing);
      // Las celdas no son paradas de tabulación.
      final celda = tester.widget<InkWell>(
        find.byKey(Key('dia-${hoy.addDays(8)}')),
      );
      expect(celda.canRequestFocus, isFalse);
    });

    pruebaDeVista('etiqueta semántica de cada día con sus tareas', (
      tester,
    ) async {
      await conTareas(tester);
      expect(
        find.bySemanticsLabel('miércoles 10 de marzo, 1 tarea: Sin grupo, hoy'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('sábado 13 de marzo, sin tareas'),
        findsOneWidget,
      );
    });

    pruebaDeVista('atajos: "Plantillas" y "Sin fecha · N" abren sus pantallas '
        'con flecha atrás (US1-4)', (tester) async {
      await conTareas(tester);
      await tester.tap(find.byKey(const Key('atajo-plantillas')));
      await tester.pumpAndSettle();
      expect(find.text('Pantalla plantillas'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('pantalla-calendario')), findsOneWidget);

      expect(find.text('Sin fecha · 0'), findsOneWidget);
      await tester.tap(find.byKey(const Key('atajo-sin-fecha')));
      await tester.pumpAndSettle();
      expect(find.text('Pantalla sin fecha'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('pantalla-calendario')), findsOneWidget);
    });

    pruebaDeVista('a 360 dp con la letra al 130 % no se desborda', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await conTareas(tester, tamano: const Size(360, 740));
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Mes'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  pruebaDeVista('el modo, el periodo y el día se conservan al cambiar de '
      'pestaña (SC-003, pantallas reales)', (tester) async {
    await montarVista(
      tester,
      ramas: const {
        '/': CalendarScreen(),
        '/cuadrante': SizedBox(),
        '/grupos': Center(child: Text('Pantalla grupos')),
      },
      preparar: (r) => r.anadir('h', 'De hoy', fecha: hoy),
    );
    await tester.tap(find.text('Mes'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('calendario-siguiente')));
    await tester.pumpAndSettle();
    final elegido = LocalDate(2027, 4, 14);
    await tester.tap(find.byKey(Key('dia-$elegido')));
    await tester.pumpAndSettle();

    Future<void> irA(String destino) async {
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('nav-rail')),
          matching: find.text(destino),
        ),
      );
      await tester.pumpAndSettle();
    }

    await irA('Grupos');
    expect(find.text('Pantalla grupos'), findsOneWidget);
    await irA('Calendario');
    expect(
      tester
          .widget<SegmentedButton<CalendarMode>>(
            find.byKey(const Key('calendario-modo')),
          )
          .selected,
      {CalendarMode.month},
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('calendario-periodo'))).data,
      'Abril 2027',
    );
    expect(find.byKey(Key('elegido-$elegido')), findsOneWidget);
  });

  group('textoDePeriodo', () {
    test('mes, semana de un mes, semana que cruza de mes y de año', () {
      expect(
        textoDePeriodo(CalendarMode.month, LocalDate(2026, 12, 9)),
        'Diciembre 2026',
      );
      expect(
        textoDePeriodo(CalendarMode.week, LocalDate(2026, 12, 9)),
        'Diciembre 2026',
      );
      expect(
        textoDePeriodo(CalendarMode.week, LocalDate(2026, 11, 30)),
        'Noviembre – diciembre 2026',
      );
      expect(
        textoDePeriodo(CalendarMode.week, LocalDate(2026, 12, 31)),
        'Diciembre 2026 – enero 2027',
      );
    });
  });

  group('anchos (FR-007, lámina 12)', () {
    Future<(FakeTasksRepo, AperturasDeFormulario)> montarA(
      WidgetTester tester,
      double ancho,
    ) => montarVista(
      tester,
      pantalla: const CalendarScreen(),
      tamano: Size(ancho, 800),
      grupos: [grupoDePrueba('g', 'Trabajo')],
      preparar: (r) {
        r.anadir('a', 'Reunión', fecha: hoy, hora: 9 * 60, grupo: 'g');
        r.anadir('b', 'Informe', fecha: hoy, hora: 11 * 60);
        r.completados.add(EngineCompletion(taskId: 'a', occurrenceDate: hoy));
      },
    );

    final colLista = find.byKey(const Key('calendario-col-lista'));
    final colDetalle = find.byKey(const Key('calendario-col-detalle'));

    pruebaDeVista('1280 dp: tres columnas, recuento y "Nueva tarea"', (
      tester,
    ) async {
      final (_, aperturas) = await montarA(tester, 1280);
      expect(find.byKey(const Key('calendario-col-periodo')), findsOneWidget);
      expect(colLista, findsOneWidget);
      expect(colDetalle, findsOneWidget);
      // Columnas de izquierda a derecha.
      expect(
        tester.getTopLeft(find.byKey(const Key('calendario-col-periodo'))).dx,
        lessThan(tester.getTopLeft(colLista).dx),
      );
      expect(
        tester.getTopLeft(colLista).dx,
        lessThan(tester.getTopLeft(colDetalle).dx),
      );
      expect(find.text('Hoy · miércoles, 10 de marzo'), findsOneWidget);
      expect(find.text('2 tareas · 1 hecha'), findsOneWidget);
      // Atajos en su tarjeta.
      // Sin recurrentes (T022: el atajo dice cuántas se repiten).
      expect(find.text('Ninguna tarea se repite'), findsOneWidget);
      expect(find.text('0 tareas'), findsOneWidget);
      // El selector de modo va en la barra superior.
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byKey(const Key('calendario-modo')),
        ),
        findsOneWidget,
      );
      // Sin elegir: el detalle invita a elegir.
      expect(find.byKey(const Key('detalle-vacio')), findsOneWidget);
      // Sin botón flotante: "Nueva tarea" en la cabecera de la lista.
      expect(find.byType(FloatingActionButton), findsNothing);
      await tester.tap(find.text('Nueva tarea'));
      await tester.pumpAndSettle();
      expect((aperturas.nueva.single! as TaskValues).scheduledDate, hoy);
    });

    pruebaDeVista('1280 dp: tocar una fila la resalta y abre el detalle fijo', (
      tester,
    ) async {
      await montarA(tester, 1280);
      await tester.tap(find.text('Informe'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: colDetalle, matching: find.text('Informe')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('detalle-hoja')), findsNothing);
      expect(find.byKey(const Key('detalle-panel')), findsNothing);
      final fila = tester.widget<TaskTile>(find.byKey(ValueKey('fila-b-$hoy')));
      expect(fila.selected, isTrue);
      expect(
        tester.widget<TaskTile>(find.byKey(ValueKey('fila-a-$hoy'))).selected,
        isFalse,
      );
      // Cerrar deja la columna con la indicación.
      await tester.tap(find.byKey(const Key('detalle-cerrar')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('detalle-vacio')), findsOneWidget);
    });

    // QA del bloque 3, leve 1 (T030): Escape cierra el detalle en todos los
    // anchos, también en la columna fija de 1280 dp.
    pruebaDeVista('1280 dp: Escape en la columna del detalle la vacía', (
      tester,
    ) async {
      await montarA(tester, 1280);
      await tester.tap(find.text('Informe'));
      await tester.pumpAndSettle();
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
      expect(find.byKey(const Key('detalle-vacio')), findsOneWidget);
    });

    pruebaDeVista('900 dp: una columna como compacto, con panel lateral', (
      tester,
    ) async {
      await montarA(tester, 900);
      expect(colLista, findsNothing);
      expect(colDetalle, findsNothing);
      expect(find.byKey(const Key('calendario-nueva-tarea')), findsOneWidget);
      expect(find.text('HOY · MIÉRCOLES 10 DE MARZO'), findsOneWidget);
      await tester.tap(find.text('Informe'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('detalle-panel')), findsOneWidget);
      expect(
        tester.widget<TaskTile>(find.byKey(ValueKey('fila-b-$hoy'))).selected,
        isTrue,
      );
    });

    pruebaDeVista('400 dp: compacto, con hoja', (tester) async {
      await montarA(tester, 400);
      expect(colLista, findsNothing);
      expect(find.byKey(const Key('calendario-nueva-tarea')), findsOneWidget);
      await tester.tap(find.text('Informe'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('detalle-hoja')), findsOneWidget);
    });
  });
}

/// Editar desde el menú de la fila (tocar la fila abre el detalle, T013).
Future<void> _editarDesdeElMenu(WidgetTester tester, String titulo) async {
  await tester.tap(find.byTooltip('Acciones de «$titulo»'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Editar'));
}
