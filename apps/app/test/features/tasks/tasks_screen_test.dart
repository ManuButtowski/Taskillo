import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/core/fallo_de_red.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/groups/groups_providers.dart';
import 'package:taskillo/features/tasks/pending_deletions.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';
import 'package:taskillo/features/tasks/tasks_screen.dart';

// "Hoy" fijo: miércoles 10 de marzo de 2027.
final hoy = LocalDate(2027, 3, 10);

/// Repositorio simulado en memoria que calcula con el motor real (la base de
/// drift no avanza con el reloj falso de los widget tests; la lógica del
/// repositorio ya se prueba en `tasks_repository_test.dart`).
class _Repo implements TasksRepository {
  final _flujo = StreamController<void>.broadcast();
  final tareas = <(LocalTask, EngineTask)>[];
  final excepciones = <EngineException>[];
  final completados = <EngineCompletion>[];
  final creados = <String>[];
  final borrados = <String>[];

  void _cambio() => _flujo.add(null);

  void anadir(
    String id,
    String titulo, {
    LocalDate? fecha,
    int? hora,
    int? duracion,
    bool diaria = false,
    String? grupo,
  }) {
    tareas.add((
      LocalTask(
        id: id,
        title: titulo,
        groupId: grupo,
        scheduledDate: fecha?.toString(),
        startTime: hora,
        durationMinutes: duracion,
        recurrenceType: diaria ? 'DAILY' : null,
        recurrenceStartDate: diaria ? hoy.toString() : null,
      ),
      EngineTask(
        id: id,
        groupId: grupo,
        scheduledDate: fecha,
        startTime: hora,
        durationMinutes: duracion,
        recurrenceType: diaria ? RecurrenceType.daily : null,
        recurrenceStartDate: diaria ? hoy : null,
      ),
    ));
  }

  EngineInput get _entrada => EngineInput(
    tasks: [for (final t in tareas) t.$2],
    exceptions: excepciones,
    completions: completados,
  );

  Stream<T> _observar<T>(T Function() calcular) async* {
    yield calcular();
    await for (final _ in _flujo.stream) {
      yield calcular();
    }
  }

  @override
  Stream<List<TaskOccurrence>> watchOccurrences(
    DateRange range, {
    RangeMode mode = RangeMode.belongs,
  }) => _observar(
    () => [
      for (final o in occurrences(_entrada, range, mode))
        TaskOccurrence(tareas.firstWhere((t) => t.$1.id == o.taskId).$1, o),
    ],
  );

  @override
  Stream<List<UndatedTaskEntry>> watchUndated() => _observar(
    () => [
      for (final u in undated(_entrada))
        UndatedTaskEntry(
          tareas.firstWhere((t) => t.$1.id == u.taskId).$1,
          done: u.done,
        ),
    ],
  );

  @override
  Future<LocalTask> create(TaskValues values) async {
    creados.add(values.title);
    anadir('nueva${creados.length}', values.title);
    _cambio();
    return tareas.last.$1;
  }

  @override
  Future<void> delete(String id) async {
    borrados.add(id);
    tareas.removeWhere((t) => t.$1.id == id);
    _cambio();
  }

  @override
  Future<void> complete(String taskId, {LocalDate? occurrenceDate}) async {
    completados.add(
      EngineCompletion(taskId: taskId, occurrenceDate: occurrenceDate ?? hoy),
    );
    _cambio();
  }

  @override
  Future<void> uncomplete(String taskId, {LocalDate? occurrenceDate}) async {
    completados.removeWhere((c) => c.taskId == taskId);
    _cambio();
  }

  @override
  Future<void> skip(String taskId, LocalDate occurrenceDate) async {
    excepciones.add(
      EngineException(
        taskId: taskId,
        occurrenceDate: occurrenceDate,
        kind: ExceptionKind.skip,
      ),
    );
    _cambio();
  }

  @override
  Future<void> restoreOccurrence(String taskId, LocalDate d) async {
    excepciones.removeWhere((e) => e.taskId == taskId && e.occurrenceDate == d);
    _cambio();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

LocalTaskGroup _grupo(String id, String nombre) => LocalTaskGroup(
  id: id,
  name: nombre,
  colorHex: '#2F6FEB',
  icon: 'work',
  sortOrder: 0,
);

Future<_Repo> _montar(
  WidgetTester tester, {
  void Function(_Repo)? preparar,
  List<LocalTaskGroup> grupos = const [],
  DateTime Function()? reloj,
  bool conFormulario = false,
  void Function()? alGuardar,
}) async {
  tester.view.physicalSize = const Size(1000, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final db = AppDatabase(NativeDatabase.memory());
  final repo = _Repo();
  preparar?.call(repo);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        tasksRepositoryProvider.overrideWithValue(repo),
        if (reloj == null)
          todayProvider.overrideWithValue(() => hoy)
        else ...[
          clockProvider.overrideWithValue(reloj),
          userTimeZoneProvider.overrideWithValue('Europe/Madrid'),
        ],
        groupsProvider.overrideWith((_) => Stream.value(grupos)),
        hayRedProvider.overrideWithValue(() async => false),
        connectivityChangesProvider.overrideWithValue(
          () => const Stream<List<ConnectivityResult>>.empty(),
        ),
      ],
      child: MaterialApp(
        home: conFormulario
            ? Builder(
                builder: (contexto) => TasksScreen(
                  onEditar: (t, o) => Navigator.of(contexto).push(
                    MaterialPageRoute<void>(
                      builder: (_) => Scaffold(
                        body: Center(
                          child: FilledButton(
                            onPressed: alGuardar,
                            child: const Text('Guardar'),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              )
            : const TasksScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

double _y(WidgetTester tester, String texto) =>
    tester.getTopLeft(find.text(texto)).dy;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUpAll(initTimeZones);

  _prueba('estados vacíos de las dos secciones', (tester) async {
    await _montar(tester);
    expect(find.text('Sin fecha'), findsOneWidget);
    expect(find.text('Próximas'), findsOneWidget);
    expect(find.textContaining('Nada pendiente sin fecha'), findsOneWidget);
    expect(find.textContaining('próximos 60 días'), findsOneWidget);
    expect(find.byKey(const Key('sync-indicator')), findsOneWidget);
  });

  _prueba('alta rápida: Intro guarda, vacía el campo y deja el foco', (
    tester,
  ) async {
    final repo = await _montar(tester);
    await tester.enterText(find.byKey(const Key('alta-rapida')), 'Comprar pan');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(repo.creados, ['Comprar pan']);
    expect(find.text('Comprar pan'), findsOneWidget); // ya en "Sin fecha"
    final campo = tester.widget<EditableText>(find.byType(EditableText));
    expect(campo.controller.text, isEmpty);
    expect(campo.focusNode.hasFocus, isTrue);

    // Listo para otra, y un texto en blanco no crea nada.
    await tester.enterText(find.byKey(const Key('alta-rapida')), 'Llamar');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.enterText(find.byKey(const Key('alta-rapida')), '   ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(repo.creados, ['Comprar pan', 'Llamar']);
  });

  _prueba('completar con un toque marca la casilla', (tester) async {
    final repo = await _montar(
      tester,
      preparar: (r) => r.anadir('a', 'Regar plantas', fecha: hoy),
    );
    var casilla = tester.widget<Checkbox>(find.byType(Checkbox));
    expect(casilla.value, isFalse);

    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();

    expect(repo.completados.single.taskId, 'a');
    casilla = tester.widget<Checkbox>(find.byType(Checkbox));
    expect(casilla.value, isTrue);

    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(repo.completados, isEmpty);
  });

  _prueba('las "Sin fecha" también se completan', (tester) async {
    final repo = await _montar(
      tester,
      preparar: (r) => r.anadir('s', 'Ordenar cajón'),
    );
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(repo.completados.single.taskId, 's');
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
  });

  _prueba('agrupa por día y ordena por hora con las "sin hora" al final', (
    tester,
  ) async {
    await _montar(
      tester,
      preparar: (r) {
        r.anadir('1', 'Sin hora', fecha: hoy);
        r.anadir('2', 'De tarde', fecha: hoy, hora: 18 * 60);
        r.anadir('3', 'De mañana', fecha: hoy, hora: 9 * 60);
        r.anadir('4', 'Pasado mañana', fecha: hoy.addDays(2));
        r.anadir('5', 'Fuera de rango', fecha: hoy.addDays(61));
      },
    );
    expect(_y(tester, 'De mañana'), lessThan(_y(tester, 'De tarde')));
    expect(_y(tester, 'De tarde'), lessThan(_y(tester, 'Sin hora')));
    expect(_y(tester, 'Hoy'), lessThan(_y(tester, 'De mañana')));
    expect(find.text('viernes 12 de marzo'), findsOneWidget);
    expect(_y(tester, 'Sin hora'), lessThan(_y(tester, 'viernes 12 de marzo')));
    expect(find.text('Fuera de rango'), findsNothing);
  });

  _prueba('la lista cambia de día al pasar la medianoche con la app abierta', (
    tester,
  ) async {
    // 23:59 del 10-3-2027 en Madrid (UTC+1) = 22:59 UTC.
    var ahora = DateTime.utc(2027, 3, 10, 22, 59);
    await _montar(
      tester,
      reloj: () => ahora,
      preparar: (r) => r.anadir('1', 'De mañana', fecha: hoy.addDays(1)),
    );
    expect(find.text('Mañana'), findsOneWidget);
    expect(find.text('Hoy'), findsNothing);

    ahora = DateTime.utc(2027, 3, 10, 23, 1); // ya es el 11 en Madrid
    await tester.pump(intervaloCambioDeDia + const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Hoy'), findsOneWidget);
    expect(find.text('Mañana'), findsNothing);
  });

  _prueba('hora, duración y "termina al día siguiente" si cruza medianoche', (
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
    expect(find.text('2 h'), findsOneWidget);
    expect(find.text('termina al día siguiente'), findsOneWidget);
    expect(find.text('10:00–11:30'), findsOneWidget);
    expect(find.text('1 h 30 min'), findsOneWidget);
  });

  _prueba('el grupo se muestra con su nombre, no solo con color', (
    tester,
  ) async {
    await _montar(
      tester,
      grupos: [_grupo('g', 'Trabajo')],
      preparar: (r) => r.anadir('a', 'Informe', fecha: hoy, grupo: 'g'),
    );
    expect(find.text('Trabajo'), findsOneWidget);
    expect(find.byIcon(Icons.work), findsOneWidget);
  });

  _prueba('saltar una ocurrencia y "Deshacer" la devuelve', (tester) async {
    final repo = await _montar(
      tester,
      preparar: (r) => r.anadir('d', 'Vitaminas', diaria: true),
    );
    // Hoy + 60 días: 61 ocurrencias; se salta la de hoy (la primera).
    expect(find.text('Hoy'), findsOneWidget);

    await tester.tap(find.byTooltip(RegExp('^Acciones de')).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Saltar esta vez'));
    await tester.pumpAndSettle();

    expect(repo.excepciones.single.occurrenceDate, hoy);
    expect(find.text('Hoy'), findsNothing);
    expect(find.text('Ocurrencia saltada.'), findsOneWidget);

    await tester.tap(find.text('Deshacer'));
    await tester.pumpAndSettle();

    expect(repo.excepciones, isEmpty);
    expect(find.text('Hoy'), findsOneWidget);
  });

  _prueba('borrar una tarea: sin diálogo, se oculta y se escribe a los 6 s', (
    tester,
  ) async {
    final repo = await _montar(
      tester,
      preparar: (r) {
        r.anadir('a', 'Una vez', fecha: hoy);
        r.anadir('b', 'Otra', fecha: hoy);
      },
    );
    await tester.tap(find.byTooltip(RegExp('^Acciones de')).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Borrar tarea'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Tarea borrada.'), findsOneWidget);
    expect(find.text('Deshacer'), findsOneWidget);
    expect(
      find.text('Una vez').evaluate().length +
          find.text('Otra').evaluate().length,
      1,
    );
    expect(repo.borrados, isEmpty);

    await tester.pump(const Duration(seconds: 5));
    expect(repo.borrados, isEmpty);
    await tester.pump(const Duration(seconds: 2));
    expect(repo.borrados, hasLength(1));
    await tester.pumpAndSettle();
    expect(repo.tareas, hasLength(1));
  });

  _prueba('"Deshacer" del borrado devuelve la tarea y no escribe nada', (
    tester,
  ) async {
    final repo = await _montar(
      tester,
      preparar: (r) => r.anadir('a', 'Una vez', fecha: hoy),
    );
    await tester.tap(find.byTooltip(RegExp('^Acciones de')));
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

  _prueba('borrar una recurrente avisa de que se van sus repeticiones', (
    tester,
  ) async {
    await _montar(
      tester,
      preparar: (r) => r.anadir('d', 'Vitaminas', diaria: true),
    );
    await tester.tap(find.byTooltip(RegExp('^Acciones de')).first);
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
    expect(find.text('Vitaminas'), findsWidgets);
  });

  _prueba('abrir el formulario cierra el "Deshacer"; Guardar no deshace el salto', (
    tester,
  ) async {
    var guardado = false;
    final repo = await _montar(
      tester,
      conFormulario: true,
      alGuardar: () => guardado = true,
      preparar: (r) => r.anadir('d', 'Vitaminas', diaria: true),
    );
    await tester.tap(find.byTooltip(RegExp('^Acciones de')).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Saltar esta vez'));
    await tester.pumpAndSettle();
    expect(find.text('Deshacer'), findsOneWidget);

    await tester.tap(find.byTooltip(RegExp('^Acciones de')).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Editar'));
    await tester.pumpAndSettle();

    expect(find.text('Guardar'), findsOneWidget);
    expect(find.text('Deshacer'), findsNothing);
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(guardado, isTrue);
    expect(repo.excepciones, hasLength(1)); // el salto sigue
  });

  _prueba('una tarea no recurrente no ofrece saltar; editar desactivado', (
    tester,
  ) async {
    await _montar(
      tester,
      preparar: (r) => r.anadir('a', 'Una vez', fecha: hoy),
    );
    await tester.tap(find.byTooltip(RegExp('^Acciones de')));
    await tester.pumpAndSettle();
    expect(find.text('Saltar esta vez'), findsNothing);
    expect(find.text('Borrar tarea'), findsOneWidget);
    final editar = tester.widget<PopupMenuItem<String>>(
      find.widgetWithText(PopupMenuItem<String>, 'Editar'),
    );
    expect(editar.enabled, isFalse);
  });

  _prueba('el menú de cada fila nombra su tarea', (tester) async {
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

  _prueba('"Deshacer" tardío no queda en silencio: dice que ya no se puede', (
    tester,
  ) async {
    final repo = await _montar(
      tester,
      preparar: (r) => r.anadir('a', 'Una vez', fecha: hoy),
    );
    await tester.tap(find.byTooltip(RegExp('^Acciones de')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Borrar tarea'));
    await tester.pumpAndSettle();

    // La escritura se adelanta (p. ej. la app pasó a segundo plano) con el
    // aviso aún en pantalla.
    final contenedor = ProviderScope.containerOf(
      tester.element(find.byType(TasksScreen)),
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

  _prueba('lo que empezó ayer y sigue hoy sale bajo "Hoy", no bajo ayer', (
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
    expect(find.text('Guardia'), findsOneWidget);
    expect(find.text('Hoy'), findsOneWidget);
    expect(find.text('martes 9 de marzo'), findsNothing);
    expect(find.text('empezó ayer'), findsOneWidget);
    expect(find.text('termina al día siguiente'), findsNothing);
    expect(_y(tester, 'Hoy'), lessThan(_y(tester, 'Guardia')));
    expect(_y(tester, 'Guardia'), lessThan(_y(tester, 'Pendiente')));
  });
}

/// `testWidgets` que, al acabar, desmonta la pantalla y deja correr el reloj:
/// el indicador de sincronización escucha una consulta de drift y al soltarla
/// deja un temporizador de duración cero.
void _prueba(
  String descripcion,
  Future<void> Function(WidgetTester tester) cuerpo,
) {
  testWidgets(descripcion, (tester) async {
    await cuerpo(tester);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
