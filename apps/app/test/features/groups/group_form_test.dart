import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/features/groups/catalogo.dart';
import 'package:taskillo/features/groups/group_form.dart';
import 'package:taskillo/features/groups/groups_providers.dart';
import 'package:taskillo/features/groups/groups_repository.dart';

/// Repositorio simulado: registra las escrituras sin tocar drift.
class _Repo implements GroupsRepository {
  final creados = <({String name, String colorHex, String? icon})>[];
  final editados =
      <({String id, String name, String colorHex, String? icon})>[];
  final borrados = <String>[];
  GroupValidationException? fallo;

  @override
  Future<void> delete(String id) async => borrados.add(id);

  @override
  Future<LocalTaskGroup> create({
    required String name,
    required String colorHex,
    String? icon,
  }) async {
    if (fallo != null) throw fallo!;
    creados.add((name: name, colorHex: colorHex, icon: icon));
    return LocalTaskGroup(
      id: 'nuevo',
      name: name,
      colorHex: colorHex,
      icon: icon,
      sortOrder: 0,
    );
  }

  @override
  Future<void> update(
    String id, {
    required String name,
    required String colorHex,
    required String? icon,
  }) async {
    editados.add((id: id, name: name, colorHex: colorHex, icon: icon));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<_Repo> _abrir(WidgetTester tester, {LocalTaskGroup? grupo}) async {
  tester.view.physicalSize = const Size(1000, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = _Repo();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [groupsRepositoryProvider.overrideWithValue(repo)],
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => GroupFormScreen(grupo: grupo),
                ),
              ),
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
  return repo;
}

Finder get _campo => find.byKey(const Key('grupo-form-nombre'));
Finder get _guardar => find.widgetWithText(FilledButton, 'Guardar');

bool _guardarActivo(WidgetTester tester) =>
    tester.widget<FilledButton>(_guardar).onPressed != null;

void _prueba(String d, Future<void> Function(WidgetTester) cuerpo) {
  testWidgets(d, (tester) async {
    await cuerpo(tester);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}

LocalTaskGroup _g() => const LocalTaskGroup(
  id: 'g1',
  name: 'Casa',
  colorHex: '#16A34A',
  icon: 'home',
  sortOrder: 0,
);

void main() {
  _prueba('crear: textos en español, contador de 80 y Guardar desactivado', (
    tester,
  ) async {
    await _abrir(tester);
    expect(find.text('Nuevo grupo'), findsOneWidget);
    expect(find.text('Nombre'), findsOneWidget);
    expect(find.text('0/80'), findsOneWidget);
    expect(find.text('Sin icono'), findsOneWidget);
    expect(find.text('Cancelar'), findsOneWidget);
    expect(_guardarActivo(tester), isFalse);
  });

  _prueba('81 caracteres: contador en 81/80, error y Guardar desactivado', (
    tester,
  ) async {
    await _abrir(tester);
    await tester.enterText(_campo, 'a' * 81);
    await tester.pump();
    expect(find.text('81/80'), findsOneWidget);
    expect(find.text('Máximo 80 caracteres'), findsOneWidget);
    expect(_guardarActivo(tester), isFalse);
    await tester.enterText(_campo, 'a' * 80);
    await tester.pump();
    expect(_guardarActivo(tester), isTrue);
  });

  _prueba('el contador cuenta unidades UTF-16 como el repositorio (emojis)', (
    tester,
  ) async {
    await _abrir(tester);
    // 41 emojis son 41 caracteres visibles pero 82 unidades UTF-16.
    await tester.enterText(_campo, '😀' * 41);
    await tester.pump();
    expect(find.text('82/80'), findsOneWidget);
    expect(find.text('Máximo 80 caracteres'), findsOneWidget);
    expect(_guardarActivo(tester), isFalse);
    await tester.enterText(_campo, '😀' * 40);
    await tester.pump();
    expect(find.text('80/80'), findsOneWidget);
    expect(_guardarActivo(tester), isTrue);
  });

  _prueba('el contador y Guardar miden el nombre recortado', (tester) async {
    await _abrir(tester);
    await tester.enterText(_campo, '${'a' * 80} ');
    await tester.pump();
    expect(find.text('80/80'), findsOneWidget);
    expect(find.text('Máximo 80 caracteres'), findsNothing);
    expect(_guardarActivo(tester), isTrue);
  });

  _prueba('solo espacios no es válido', (tester) async {
    await _abrir(tester);
    await tester.enterText(_campo, '    ');
    await tester.pump();
    expect(_guardarActivo(tester), isFalse);
  });

  _prueba(
    'crear: solo el nombre es obligatorio (color preseleccionado, sin icono)',
    (tester) async {
      final repo = await _abrir(tester);
      await tester.enterText(_campo, '  Trabajo  ');
      await tester.pump();
      await tester.tap(_guardar);
      await tester.pumpAndSettle();
      expect(repo.creados, hasLength(1));
      expect(repo.creados.single.name, 'Trabajo');
      expect(paletaGrupos, contains(repo.creados.single.colorHex));
      expect(repo.creados.single.icon, isNull);
      expect(
        find.text('Nuevo grupo'),
        findsNothing,
        reason: 'cierra el formulario',
      );
    },
  );

  _prueba('crear: elegir color e icono', (tester) async {
    final repo = await _abrir(tester);
    await tester.enterText(_campo, 'Gimnasio');
    await tester.tap(find.bySemanticsLabel(RegExp('Rojo')));
    await tester.tap(find.byIcon(Icons.fitness_center));
    await tester.pump();
    await tester.tap(_guardar);
    await tester.pumpAndSettle();
    expect(repo.creados.single.colorHex, paletaGrupos.first);
    expect(repo.creados.single.icon, 'fitness_center');
  });

  _prueba('el color elegido se anuncia como seleccionado con su nombre', (
    tester,
  ) async {
    final h = tester.ensureSemantics();
    await _abrir(tester);
    await tester.tap(find.bySemanticsLabel(RegExp('Rojo')));
    await tester.pump();
    final s = tester.getSemantics(find.bySemanticsLabel(RegExp('Rojo')));
    expect(s.label, contains('Rojo'));
    expect(s.flagsCollection.isSelected.toBoolOrNull(), isTrue);
    expect(find.byIcon(Icons.check), findsOneWidget);
    h.dispose();
  });

  _prueba('editar: precarga los datos y llama a update', (tester) async {
    final repo = await _abrir(tester, grupo: _g());
    expect(find.text('Editar grupo'), findsOneWidget);
    expect(tester.widget<TextField>(_campo).controller!.text, 'Casa');
    expect(_guardarActivo(tester), isTrue);
    await tester.enterText(_campo, 'Hogar');
    await tester.tap(find.text('Sin icono'));
    await tester.pump();
    await tester.tap(_guardar);
    await tester.pumpAndSettle();
    expect(repo.editados.single, (
      id: 'g1',
      name: 'Hogar',
      colorHex: '#16A34A',
      icon: null,
    ));
    expect(repo.creados, isEmpty);
  });

  _prueba('Intro guarda', (tester) async {
    final repo = await _abrir(tester);
    await tester.enterText(_campo, 'Estudios');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(repo.creados.single.name, 'Estudios');
  });

  _prueba('Intro con el nombre inválido no guarda', (tester) async {
    final repo = await _abrir(tester);
    await tester.tap(_campo);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(repo.creados, isEmpty);
    expect(find.text('Nuevo grupo'), findsOneWidget);
  });

  _prueba('Esc cancela sin guardar', (tester) async {
    final repo = await _abrir(tester);
    await tester.enterText(_campo, 'Algo');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Nuevo grupo'), findsNothing);
    expect(repo.creados, isEmpty);
  });

  _prueba('un rechazo del repositorio se muestra y no cierra', (tester) async {
    final repo = await _abrir(tester);
    repo.fallo = GroupValidationException('name', 'Nombre no válido');
    await tester.enterText(_campo, 'X');
    await tester.pump();
    await tester.tap(_guardar);
    await tester.pumpAndSettle();
    expect(find.text('Nombre no válido'), findsOneWidget);
    expect(find.text('Nuevo grupo'), findsOneWidget);
  });

  _prueba('crear: no ofrece borrar', (tester) async {
    await _abrir(tester);
    expect(find.text('Borrar grupo'), findsNothing);
  });

  _prueba('editar: Borrar grupo pide confirmación con el nombre', (
    tester,
  ) async {
    final repo = await _abrir(tester, grupo: _g());
    await tester.tap(find.text('Borrar grupo'));
    await tester.pumpAndSettle();
    expect(find.text('¿Borrar el grupo «Casa»?'), findsOneWidget);
    expect(repo.borrados, isEmpty);
  });

  _prueba('cancelar la confirmación no borra y deja el formulario', (
    tester,
  ) async {
    final repo = await _abrir(tester, grupo: _g());
    await tester.tap(find.text('Borrar grupo'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Cancelar'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Editar grupo'), findsOneWidget);
    expect(repo.borrados, isEmpty);
  });

  _prueba('confirmar borra el grupo y cierra el formulario', (tester) async {
    final repo = await _abrir(tester, grupo: _g());
    await tester.tap(find.text('Borrar grupo'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Borrar'),
      ),
    );
    await tester.pumpAndSettle();
    expect(repo.borrados, ['g1']);
    expect(find.text('Editar grupo'), findsNothing);
  });

  _prueba('editar a 360 dp con letra al 150 %: la fila de acciones no desborda',
      (tester) async {
    await _abrir(tester, grupo: _g());
    tester.view.physicalSize = const Size(360, 800);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Borrar grupo', skipOffstage: false), findsOneWidget);
    expect(find.text('Guardar'), findsOneWidget);
  });

  _prueba('la confirmación explica el alcance del borrado', (tester) async {
    await _abrir(tester, grupo: _g());
    await tester.tap(find.text('Borrar grupo'));
    await tester.pumpAndSettle();
    expect(
      find.text('Se borrará también en tus otros dispositivos.'),
      findsOneWidget,
    );
  });

  _prueba('Windows: el color enfocado con el teclado muestra un aro de foco '
      'y el nombre del color aparece como ayuda', (tester) async {
    await _abrir(tester);
    expect(find.byKey(const Key('muestra-foco')), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(find.byKey(const Key('muestra-foco')), findsOneWidget);
    expect(
      find.byWidgetPredicate((w) => w is Tooltip && w.message == 'Rojo'),
      findsOneWidget,
    );
  });
}
