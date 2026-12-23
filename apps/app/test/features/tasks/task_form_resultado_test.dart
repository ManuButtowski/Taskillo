import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/groups/groups_providers.dart';
import 'package:taskillo/features/tasks/task_form.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';

final hoy = LocalDate(2027, 3, 10);

class _Repo implements TasksRepository {
  @override
  Stream<List<TaskOccurrence>> watchOccurrences(
    DateRange range, {
    RangeMode mode = RangeMode.belongs,
  }) => Stream.value(const []);

  @override
  Future<LocalTask> create(TaskValues values) async =>
      LocalTask(id: 'nueva', title: values.title);

  @override
  Future<void> update(String id, TaskValues values) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Guardia (T007 de la 010): el formulario devuelve `true` al **crear**, para
/// que el asistente (que lo abre con «Más opciones») se cierre; al cancelar o
/// editar no devuelve nada.
void main() {
  Future<List<Object?>> abrir(WidgetTester tester, {LocalTask? tarea}) async {
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final resultado = <Object?>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tasksRepositoryProvider.overrideWithValue(_Repo()),
          todayProvider.overrideWithValue(() => hoy),
          groupsProvider.overrideWith((_) => Stream.value(const [])),
        ],
        child: MaterialApp(
          locale: const Locale('es'),
          supportedLocales: const [Locale('es')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  final r = await Navigator.of(context).push<bool>(
                    MaterialPageRoute(
                      builder: (_) => TaskFormScreen(tarea: tarea),
                    ),
                  );
                  resultado
                    ..clear()
                    ..add(r)
                    ..add('cerrado');
                },
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    return resultado;
  }

  testWidgets('crear devuelve true', (tester) async {
    final r = await abrir(tester);
    await tester.enterText(find.byKey(const Key('tarea-form-titulo')), 'Pan');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
    await tester.pumpAndSettle();
    expect(r, [true, 'cerrado']);
  });

  testWidgets('editar no devuelve nada', (tester) async {
    final r = await abrir(
      tester,
      tarea: LocalTask(id: 't', title: 'Pan'),
    );
    await tester.enterText(find.byKey(const Key('tarea-form-titulo')), 'Pan 2');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
    await tester.pumpAndSettle();
    expect(r, [null, 'cerrado']);
  });

  testWidgets('cancelar sin cambios no devuelve nada', (tester) async {
    final r = await abrir(tester);
    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();
    expect(r, [null, 'cerrado']);
  });
}
