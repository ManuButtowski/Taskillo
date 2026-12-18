import 'dart:async';
import 'dart:typed_data';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/core/fallo_de_red.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/groups/groups_providers.dart';
import 'package:taskillo/features/shell/app_shell.dart';
import 'package:taskillo/features/tasks/edit_scope_dialog.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';

/// "Hoy" fijo de los tests de vistas: miércoles 10 de marzo de 2027.
final hoyDePrueba = LocalDate(2027, 3, 10);

/// Repositorio simulado en memoria que calcula con el motor real (la base de
/// drift no avanza con el reloj falso de los widget tests; la lógica del
/// repositorio ya se prueba en `tasks_repository_test.dart`).
class FakeTasksRepo implements TasksRepository {
  final _flujo = StreamController<void>.broadcast();
  final tareas = <(LocalTask, EngineTask)>[];
  final excepciones = <EngineException>[];
  final completados = <EngineCompletion>[];
  final creados = <TaskValues>[];
  final borrados = <String>[];

  /// Llamadas a `moveOnly` ("solo esta") y a `splitFrom` ("esta y las siguientes").
  final movidos =
      <({String id, LocalDate fecha, LocalDate destino, int? hora})>[];
  final divididos = <({String id, LocalDate desde, TaskValues valores})>[];

  /// Lo que contesta `movesSocialCompletions` (aviso al partir, T033), y con
  /// qué se preguntó.
  bool mueveSocial = false;
  final preguntasSociales = <({String id, LocalDate desde})>[];

  /// Valores con los que se llamó a `update`, por id.
  final actualizados = <String, TaskValues>{};

  void _cambio() => _flujo.add(null);

  void anadir(
    String id,
    String titulo, {
    LocalDate? fecha,
    int? hora,
    int? duracion,
    bool diaria = false,
    String? grupo,
    int? alarmaFija,
    LocalDate? desde,
  }) {
    tareas.add((
      LocalTask(
        id: id,
        title: titulo,
        groupId: grupo,
        scheduledDate: fecha?.toString(),
        startTime: hora,
        durationMinutes: duracion,
        alarmTime: alarmaFija,
        recurrenceType: diaria ? 'DAILY' : null,
        recurrenceStartDate: diaria ? (desde ?? hoyDePrueba).toString() : null,
      ),
      EngineTask(
        id: id,
        groupId: grupo,
        scheduledDate: fecha,
        startTime: hora,
        durationMinutes: duracion,
        recurrenceType: diaria ? RecurrenceType.daily : null,
        recurrenceStartDate: diaria ? (desde ?? hoyDePrueba) : null,
      ),
    ));
  }

  /// Tarea que se repite con cualquier regla (Plantillas).
  void anadirRecurrente(
    String id,
    String titulo, {
    required RecurrenceType tipo,
    List<int>? dias,
    required LocalDate desde,
    LocalDate? hasta,
    int? hora,
    int? duracion,
    String? grupo,
  }) {
    tareas.add((
      LocalTask(
        id: id,
        title: titulo,
        groupId: grupo,
        startTime: hora,
        durationMinutes: duracion,
        recurrenceType: switch (tipo) {
          RecurrenceType.daily => 'DAILY',
          RecurrenceType.weekly => 'WEEKLY',
          RecurrenceType.monthly => 'MONTHLY',
        },
        recurrenceDays: dias == null ? null : '[${dias.join(',')}]',
        recurrenceStartDate: desde.toString(),
        recurrenceEndDate: hasta?.toString(),
      ),
      EngineTask(
        id: id,
        groupId: grupo,
        startTime: hora,
        durationMinutes: duracion,
        recurrenceType: tipo,
        recurrenceDays: dias,
        recurrenceStartDate: desde,
        recurrenceEndDate: hasta,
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
  Stream<List<RecurringTask>> watchRecurring() => _observar(
    () => [
      for (final (t, _) in tareas)
        if (t.recurrenceType != null)
          RecurringTask(
            t,
            exceptions: [
              for (final e in excepciones)
                if (e.taskId == t.id) e,
            ],
            completions: [
              for (final c in completados)
                if (c.taskId == t.id) c,
            ],
          ),
    ],
  );

  @override
  Future<LocalTask> create(TaskValues values) async {
    creados.add(values);
    anadir(
      'nueva${creados.length}',
      values.title,
      fecha: values.scheduledDate,
      hora: values.startTime,
    );
    _cambio();
    return tareas.last.$1;
  }

  @override
  Future<void> update(String id, TaskValues values) async {
    final i = tareas.indexWhere((t) => t.$1.id == id);
    if (i < 0) throw StateError('Esa tarea ya no existe.');
    final antes = tareas[i].$1;
    tareas.removeAt(i);
    anadir(
      id,
      values.title,
      fecha: values.scheduledDate,
      hora: values.startTime,
      duracion: values.durationMinutes,
      grupo: values.groupId,
      alarmaFija: values.alarmTime,
      diaria: antes.recurrenceType != null,
    );
    // Conserva la posición de creación (el orden de "Sin fecha").
    tareas.insert(i, tareas.removeLast());
    actualizados[id] = values;
    _cambio();
  }

  @override
  Future<LocalTask?> byId(String id) async {
    for (final t in tareas) {
      if (t.$1.id == id) return t.$1;
    }
    return null;
  }

  @override
  Future<void> delete(String id) async {
    borrados.add(id);
    tareas.removeWhere((t) => t.$1.id == id);
    _cambio();
  }

  /// Lo que la ficha pasó a `complete` (spec 009, T017), en orden.
  final completadosConExtras =
      <({String taskId, String? comment, bool publish, Uint8List? photo})>[];

  /// Tareas cuyo desmarcado perdería algo social (`uncompleteLosesSocial`).
  final pierdenSocial = <String>{};

  @override
  Future<bool> uncompleteLosesSocial(
    String taskId, {
    LocalDate? occurrenceDate,
  }) async => pierdenSocial.contains(taskId);

  @override
  Future<void> complete(
    String taskId, {
    LocalDate? occurrenceDate,
    String? comment,
    bool publish = false,
    Uint8List? photo,
  }) async {
    completadosConExtras.add((
      taskId: taskId,
      comment: comment,
      publish: publish,
      photo: photo,
    ));
    completados.add(
      EngineCompletion(
        taskId: taskId,
        occurrenceDate: occurrenceDate ?? hoyDePrueba,
      ),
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
  Future<void> moveOnly(
    String taskId,
    LocalDate occurrenceDate, {
    required LocalDate date,
    required int? startTime,
    required int? durationMinutes,
  }) async {
    movidos.add((
      id: taskId,
      fecha: occurrenceDate,
      destino: date,
      hora: startTime,
    ));
    _cambio();
  }

  @override
  Future<String> splitFrom(
    LocalTask task,
    LocalDate d,
    TaskValues values, {
    bool carryFutureExceptions = false,
  }) async {
    divididos.add((id: task.id, desde: d, valores: values));
    _cambio();
    return task.id;
  }

  @override
  Future<bool> movesSocialCompletions(LocalTask task, LocalDate d) async {
    preguntasSociales.add((id: task.id, desde: d));
    return mueveSocial;
  }

  @override
  Future<void> restoreOccurrence(String taskId, LocalDate d) async {
    excepciones.removeWhere((e) => e.taskId == taskId && e.occurrenceDate == d);
    _cambio();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

LocalTaskGroup grupoDePrueba(String id, String nombre) => LocalTaskGroup(
  isVisibleToFriends: false,
  privateScheduleMode: 'BUSY',
  id: id,
  name: nombre,
  colorHex: '#2F6FEB',
  icon: 'work',
  sortOrder: 0,
  isVisibleInWidget: true,
);

/// Lo que recibió el formulario simulado al editar o crear.
class AperturasDeFormulario {
  /// Extras con los que se abrió `/tareas/editar` (una `LocalTask` o un
  /// `TaskEditRequest`).
  final editar = <Object?>[];

  /// Extras con los que se abrió `/tareas/nueva`.
  final nueva = <Object?>[];
}

/// Monta [pantalla] en la ruta `/` de un `GoRouter` con `/sin-fecha` (si se da
/// [sinFecha]) y formularios simulados en `/tareas/editar` y `/tareas/nueva`.
/// Devuelve el repositorio simulado y las aperturas de formulario. Con [ramas]
/// (ruta -> pantalla) monta en su lugar el armazón real con una rama por entrada,
/// empezando en [inicial].
Future<(FakeTasksRepo, AperturasDeFormulario)> montarVista(
  WidgetTester tester, {
  Widget? pantalla,
  Widget? sinFecha,
  Widget? plantillas,
  void Function(FakeTasksRepo)? preparar,
  List<LocalTaskGroup> grupos = const [],
  DateTime Function()? reloj,
  Size tamano = const Size(1000, 1600),

  /// Repositorio simulado propio (p. ej. uno que registra los rangos pedidos).
  FakeTasksRepo? repositorio,
  VoidCallback? alGuardar,
  Map<String, Widget>? ramas,
  String inicial = '/',
  ThemeData? tema,

  /// Proveedores fijados además de los del arnés (p. ej. el estado de
  /// sincronización en los goldens).
  List<Override> overrides = const [],
}) async {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  tester.view.physicalSize = tamano;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final db = AppDatabase(NativeDatabase.memory());
  final repo = repositorio ?? FakeTasksRepo();
  final aperturas = AperturasDeFormulario();
  preparar?.call(repo);
  final router = GoRouter(
    initialLocation: inicial,
    routes: [
      if (ramas != null)
        StatefulShellRoute.indexedStack(
          builder: (_, _, shell) => AppShell(navigationShell: shell),
          branches: [
            for (final e in ramas.entries)
              StatefulShellBranch(
                routes: [GoRoute(path: e.key, builder: (_, _) => e.value)],
              ),
          ],
        )
      else
        GoRoute(path: '/', builder: (_, _) => pantalla!),
      if (plantillas != null)
        GoRoute(path: '/plantillas', builder: (_, _) => plantillas),
      if (sinFecha != null)
        GoRoute(path: '/sin-fecha', builder: (_, _) => sinFecha),
      GoRoute(
        path: '/tareas/editar',
        builder: (_, state) {
          aperturas.editar.add(state.extra);
          return Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: alGuardar,
                child: const Text('Guardar'),
              ),
            ),
          );
        },
      ),
      GoRoute(
        path: '/tareas/nueva',
        builder: (_, state) {
          aperturas.nueva.add(state.extra);
          return const Scaffold(body: Center(child: Text('Formulario nuevo')));
        },
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        tasksRepositoryProvider.overrideWithValue(repo),
        if (reloj == null)
          todayProvider.overrideWithValue(() => hoyDePrueba)
        else ...[
          clockProvider.overrideWithValue(reloj),
          userTimeZoneProvider.overrideWithValue('Europe/Madrid'),
        ],
        groupsProvider.overrideWith((_) => Stream.value(grupos)),
        hayRedProvider.overrideWithValue(() async => false),
        connectivityChangesProvider.overrideWithValue(
          () => const Stream<List<ConnectivityResult>>.empty(),
        ),
        ...overrides,
      ],
      // Como la app real: textos de Material en español ("Aceptar", "Cancelar").
      child: MaterialApp.router(
        routerConfig: router,
        debugShowCheckedModeBanner: false,
        theme: tema,
        locale: const Locale('es'),
        supportedLocales: const [Locale('es')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (repo, aperturas);
}

/// `testWidgets` que, al acabar, desmonta la pantalla y deja correr el reloj:
/// el indicador de sincronización escucha una consulta de drift y al soltarla
/// deja un temporizador de duración cero.
void pruebaDeVista(
  String descripcion,
  Future<void> Function(WidgetTester tester) cuerpo,
) {
  testWidgets(descripcion, (tester) async {
    await cuerpo(tester);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}

/// Elige [alcance] en el diálogo de alcance de edición.
Future<void> elegirAlcance(WidgetTester tester, EditScope alcance) async {
  await tester.tap(
    find.byKey(
      Key(
        alcance == EditScope.soloEsta
            ? 'alcance-solo-esta'
            : 'alcance-siguientes',
      ),
    ),
  );
  await tester.pumpAndSettle();
}
