import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/features/groups/catalogo.dart';
import 'package:taskillo/features/groups/group_form.dart';
import 'package:taskillo/features/groups/groups_providers.dart';
import 'package:taskillo/features/groups/delete_group.dart';
import 'package:taskillo/features/groups/groups_repository.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';
import 'package:taskillo/shared/ui/app_icons.dart';

/// Repositorio simulado: registra las escrituras sin tocar drift.
class _Repo implements GroupsRepository {
  final creados = <({String name, String colorHex, String? icon})>[];
  final editados =
      <({String id, String name, String colorHex, String? icon})>[];
  final borrados = <(String, TareasDelGrupo)>[];

  /// `isVisibleInWidget` de cada alta o edición.
  final visibles = <bool?>[];

  /// Ids de las tareas vivas del grupo que se borra.
  var tareasDelGrupo = <String>[];
  GroupValidationException? fallo;

  @override
  Future<void> delete(
    String id, {
    TareasDelGrupo tasks = TareasDelGrupo.dejarSinGrupo,
  }) async => borrados.add((id, tasks));

  @override
  Future<LocalTaskGroup> create({
    required String name,
    required String colorHex,
    String? icon,
    bool isVisibleInWidget = true,
  }) async {
    if (fallo != null) throw fallo!;
    visibles.add(isVisibleInWidget);
    creados.add((name: name, colorHex: colorHex, icon: icon));
    return LocalTaskGroup(
      isVisibleToFriends: false,
      privateScheduleMode: 'BUSY',
      id: 'nuevo',
      name: name,
      colorHex: colorHex,
      icon: icon,
      sortOrder: 0,
      isVisibleInWidget: true,
    );
  }

  @override
  Future<void> update(
    String id, {
    required String name,
    required String colorHex,
    required String? icon,
    bool? isVisibleInWidget,
  }) async {
    visibles.add(isVisibleInWidget);
    editados.add((id: id, name: name, colorHex: colorHex, icon: icon));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Solo responde a lo que pide el borrado de un grupo: sus tareas.
class _TareasRepo implements TasksRepository {
  _TareasRepo(this.grupos);

  final _Repo grupos;

  @override
  Future<List<String>> idsOfGroup(String groupId) async =>
      grupos.tareasDelGrupo;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<_Repo> _abrir(
  WidgetTester tester, {
  LocalTaskGroup? grupo,
  List<String> tareas = const [],
}) async {
  tester.view.physicalSize = const Size(1000, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = _Repo()..tareasDelGrupo = tareas;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        groupsRepositoryProvider.overrideWithValue(repo),
        tasksRepositoryProvider.overrideWithValue(_TareasRepo(repo)),
      ],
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
Finder get _guardar => find.byKey(const Key('grupo-guardar'));

bool _guardarActivo(WidgetTester tester) =>
    tester.widget<ButtonStyleButton>(_guardar).onPressed != null;

void _prueba(String d, Future<void> Function(WidgetTester) cuerpo) {
  testWidgets(d, (tester) async {
    await cuerpo(tester);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}

LocalTaskGroup _g() => const LocalTaskGroup(
  isVisibleToFriends: false,
  privateScheduleMode: 'BUSY',
  id: 'g1',
  name: 'Casa',
  colorHex: '#16A34A',
  icon: 'home',
  sortOrder: 0,
  isVisibleInWidget: true,
);

void main() {
  _prueba('crear: textos en español, contador de 80 y Guardar desactivado', (
    tester,
  ) async {
    await _abrir(tester);
    expect(find.text('Nuevo grupo'), findsOneWidget);
    expect(find.text('Nombre'), findsOneWidget);
    expect(find.text('0/80'), findsOneWidget);
    expect(find.bySemanticsLabel('Sin icono'), findsOneWidget);
    expect(find.byTooltip('Cancelar'), findsOneWidget);
    expect(find.text('Vista previa'), findsOneWidget);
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

  _prueba('las muestras de la paleta se pintan con el color de su hex', (
    tester,
  ) async {
    await _abrir(tester);
    for (final hex in paletaGrupos) {
      final color = Color(0xFF000000 | int.parse(hex.substring(1), radix: 16));
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.decoration is BoxDecoration &&
              (w.decoration! as BoxDecoration).color == color,
        ),
        findsWidgets,
        reason: hex,
      );
    }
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
    await tester.tap(find.byIcon(Symbols.fitness_center_rounded));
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
    expect(find.byIcon(AppIcons.check), findsOneWidget);
    h.dispose();
  });

  _prueba('editar: precarga los datos y llama a update', (tester) async {
    final repo = await _abrir(tester, grupo: _g());
    expect(find.text('Editar grupo'), findsOneWidget);
    expect(tester.widget<TextField>(_campo).controller!.text, 'Casa');
    expect(_guardarActivo(tester), isTrue);
    await tester.enterText(_campo, 'Hogar');
    await tester.tap(find.byKey(const Key('icono-sin-icono')));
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

  _prueba('Esc sin cambios cierra sin preguntar', (tester) async {
    final repo = await _abrir(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Nuevo grupo'), findsNothing);
    expect(find.text('¿Descartar los cambios?'), findsNothing);
    expect(repo.creados, isEmpty);
  });

  _prueba('Esc con cambios pregunta; "Seguir editando" conserva lo escrito', (
    tester,
  ) async {
    final repo = await _abrir(tester);
    await tester.enterText(_campo, 'Algo');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('¿Descartar los cambios?'), findsOneWidget);

    await tester.tap(find.text('Seguir editando'));
    await tester.pumpAndSettle();

    expect(find.text('¿Descartar los cambios?'), findsNothing);
    expect(find.text('Nuevo grupo'), findsOneWidget);
    expect(
      find.descendant(of: _campo, matching: find.text('Algo')),
      findsOneWidget,
    );
    expect(repo.creados, isEmpty);
  });

  _prueba('Esc con cambios y "Descartar" cierra sin guardar', (tester) async {
    final repo = await _abrir(tester);
    await tester.enterText(_campo, 'Algo');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Descartar'));
    await tester.pumpAndSettle();
    expect(find.text('Nuevo grupo'), findsNothing);
    expect(repo.creados, isEmpty);
  });

  _prueba('Atrás del sistema y Cancelar con cambios también preguntan', (
    tester,
  ) async {
    await _abrir(tester);
    await tester.enterText(_campo, 'Algo');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('¿Descartar los cambios?'), findsOneWidget);
    await tester.tap(find.text('Seguir editando'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('grupo-cerrar')));
    await tester.pumpAndSettle();
    expect(find.text('¿Descartar los cambios?'), findsOneWidget);
  });

  _prueba('editar: cambiar y volver al valor original no cuenta como cambio', (
    tester,
  ) async {
    await _abrir(tester, grupo: _g());
    await tester.enterText(_campo, 'Otro');
    await tester.enterText(_campo, 'Casa');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('¿Descartar los cambios?'), findsNothing);
    expect(find.text('Editar grupo'), findsNothing);
  });

  _prueba('guardar cierra sin preguntar', (tester) async {
    final repo = await _abrir(tester);
    await tester.enterText(_campo, 'Algo');
    await tester.pump();
    await tester.tap(_guardar);
    await tester.pumpAndSettle();
    expect(find.text('¿Descartar los cambios?'), findsNothing);
    expect(find.text('Nuevo grupo'), findsNothing);
    expect(repo.creados, hasLength(1));
  });

  _prueba('cada icono del selector tiene nombre visible al pasar el ratón', (
    tester,
  ) async {
    await _abrir(tester);
    for (final e in nombresIconos.entries) {
      expect(
        find.byWidgetPredicate((w) => w is Tooltip && w.message == e.value),
        findsOneWidget,
        reason: e.key,
      );
    }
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

  _prueba('sin tareas: borra sin diálogo, cierra y avisa con "Deshacer"; '
      'escribe a los 6 s', (tester) async {
    final repo = await _abrir(tester, grupo: _g());
    await tester.tap(find.text('Borrar grupo'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Editar grupo'), findsNothing);
    expect(find.text('Grupo «Casa» borrado.'), findsOneWidget);
    expect(find.text('Deshacer'), findsOneWidget);
    expect(
      repo.borrados,
      isEmpty,
      reason: 'nada se escribe dentro de la ventana',
    );

    await tester.pump(const Duration(seconds: 5));
    expect(repo.borrados, isEmpty);
    await tester.pump(const Duration(seconds: 2));
    expect(repo.borrados, [('g1', TareasDelGrupo.dejarSinGrupo)]);
    // El aviso se cierra solo con la ventana: "Deshacer" ya no se ofrece
    // cuando el borrado está escrito (QA del bloque 3, leve 2; regla del
    // 2026-12-10 sobre los avisos con acción).
    await tester.pumpAndSettle();
    expect(find.text('Grupo «Casa» borrado.'), findsNothing);
    expect(find.text('Deshacer'), findsNothing);
  });

  _prueba('"Deshacer" no escribe nada ni al vencer la ventana', (tester) async {
    final repo = await _abrir(tester, grupo: _g());
    await tester.tap(find.text('Borrar grupo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deshacer'));
    await tester.pump(const Duration(seconds: 10));
    expect(repo.borrados, isEmpty);
  });

  _prueba('con tareas: pregunta qué hacer, con "Dejarlas sin grupo" '
      'preseleccionada', (tester) async {
    final repo = await _abrir(tester, grupo: _g(), tareas: ['a', 'b', 'c']);
    await tester.tap(find.text('Borrar grupo'));
    await tester.pumpAndSettle();

    expect(find.text('¿Qué hacemos con sus 3 tareas?'), findsOneWidget);
    expect(find.textContaining('Vas a borrar el grupo «'), findsOneWidget);
    expect(find.text('Dejarlas sin grupo'), findsOneWidget);
    expect(find.text('Borrarlas también'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Cancelar'),
      ),
      findsOneWidget,
    );
    expect(kOpcionPorDefectoAlBorrarGrupo, OpcionBorrarGrupo.dejarSinGrupo);
    final sin = tester.widget<RadioListTile<OpcionBorrarGrupo>>(
      find.widgetWithText(
        RadioListTile<OpcionBorrarGrupo>,
        'Dejarlas sin grupo',
      ),
    );
    expect(sin.value, OpcionBorrarGrupo.dejarSinGrupo);
    expect(
      RadioGroup.maybeOf<OpcionBorrarGrupo>(
        tester.element(find.text('Dejarlas sin grupo')),
      )?.groupValue,
      OpcionBorrarGrupo.dejarSinGrupo,
    );
    // Lámina 11 (T023): "Borrar grupo" en rojo, con su texto legible.
    final boton = tester.widget<FilledButton>(
      find.byKey(const Key('borrar-grupo-confirmar')),
    );
    final esquema = Theme.of(tester.element(find.byType(AlertDialog)))
        .colorScheme;
    expect(
      boton.style!.backgroundColor!.resolve(const <WidgetState>{}),
      esquema.error,
    );
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    expect(repo.borrados, isEmpty);

    // Confirmar con lo preseleccionado deja las tareas sin grupo.
    await tester.tap(find.widgetWithText(FilledButton, 'Borrar grupo'));
    await tester.pumpAndSettle();
    expect(
      find.text('Grupo «Casa» borrado; sus 3 tareas quedan sin grupo.'),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 7));
    expect(repo.borrados, [('g1', TareasDelGrupo.dejarSinGrupo)]);
  });

  _prueba('"Borrarlas también" borra el grupo con sus tareas', (tester) async {
    final repo = await _abrir(tester, grupo: _g(), tareas: ['a']);
    await tester.tap(find.text('Borrar grupo'));
    await tester.pumpAndSettle();
    expect(find.text('¿Qué hacemos con su tarea?'), findsOneWidget);
    await tester.tap(find.text('Borrarlas también'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Borrar grupo'));
    await tester.pumpAndSettle();
    expect(find.text('Grupo «Casa» y su tarea borrados.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 7));
    expect(repo.borrados, [('g1', TareasDelGrupo.borrar)]);
  });

  _prueba('cancelar el diálogo no borra, no avisa y deja el formulario', (
    tester,
  ) async {
    final repo = await _abrir(tester, grupo: _g(), tareas: ['a']);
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
    expect(find.byType(SnackBar), findsNothing);
    await tester.pump(const Duration(seconds: 10));
    expect(repo.borrados, isEmpty);
  });

  _prueba('con la opción por defecto "ninguna", confirmar está desactivado '
      'hasta elegir', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => pedirDestinoDeTareas(
              context,
              n: 2,
              porDefecto: OpcionBorrarGrupo.ninguna,
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    FilledButton confirmar() => tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Borrar grupo'),
    );
    expect(confirmar().onPressed, isNull);
    await tester.tap(find.text('Borrarlas también'));
    await tester.pump();
    expect(confirmar().onPressed, isNotNull);
  });

  _prueba(
    'editar a 360 dp con letra al 150 %: la fila de acciones no desborda',
    (tester) async {
      await _abrir(tester, grupo: _g());
      tester.view.physicalSize = const Size(360, 800);
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // La sección "Amigos" (spec 008) deja el botón más abajo: se desplaza.
      await tester.scrollUntilVisible(
        find.text('Borrar grupo'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Borrar grupo'), findsOneWidget);
      expect(find.text('Guardar'), findsOneWidget);
    },
  );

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

  // T026 (láminas 9 y 14): 12 colores con su nombre y 20 iconos más "sin icono".
  _prueba('12 colores con su nombre a la vista y 21 opciones de icono', (
    tester,
  ) async {
    await _abrir(tester);
    for (final n in nombresColoresGrupos) {
      expect(find.text(n), findsOneWidget, reason: n);
    }
    expect(
      find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('icono-'),
      ),
      findsNWidgets(catalogoIconos.length + 1),
    );
    expect(catalogoIconos, hasLength(20));
  });

  _prueba('la vista previa sigue al nombre, el color y el icono', (
    tester,
  ) async {
    await _abrir(tester);
    expect(
      find.descendant(
        of: find.byKey(const Key('grupo-vista-previa')),
        matching: find.text('Nombre del grupo'),
      ),
      findsOneWidget,
    );
    await tester.enterText(_campo, 'Gimnasio');
    await tester.tap(find.byKey(const Key('icono-fitness_center')));
    await tester.pump();
    final previa = find.byKey(const Key('grupo-vista-previa'));
    expect(
      find.descendant(of: previa, matching: find.text('Gimnasio')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: previa,
        matching: find.byIcon(Symbols.fitness_center_rounded),
      ),
      findsOneWidget,
    );
  });

  // T010 (spec 006, US5): interruptor de visibilidad en widget y notificación.
  Finder interruptor() => find.byKey(const Key('grupo-visible-widget'));
  bool activado(WidgetTester tester) =>
      tester.widget<SwitchListTile>(interruptor()).value;

  _prueba('crear: "Mostrar en el widget y la notificación" viene activado y se '
      'guarda así', (tester) async {
    final repo = await _abrir(tester);
    expect(find.text('Mostrar en el widget y la notificación'), findsOneWidget);
    expect(find.text('En la app se sigue viendo igual'), findsOneWidget);
    expect(activado(tester), isTrue);
    await tester.enterText(_campo, 'Trabajo');
    await tester.pump();
    await tester.tap(_guardar);
    await tester.pumpAndSettle();
    expect(repo.visibles, [true]);
  });

  _prueba('editar: apagarlo cuenta como cambio y se guarda apagado', (
    tester,
  ) async {
    final repo = await _abrir(tester, grupo: _g());
    await tester.tap(interruptor());
    await tester.pump();
    expect(activado(tester), isFalse);
    await tester.tap(_guardar);
    await tester.pumpAndSettle();
    expect(repo.visibles, [false]);
  });

  _prueba(
    'editar un grupo oculto lo muestra apagado; apagar y encender sin más '
    'no cuenta como cambio',
    (tester) async {
      await _abrir(tester, grupo: _g().copyWith(isVisibleInWidget: false));
      expect(activado(tester), isFalse);
      await tester.tap(interruptor());
      await tester.pump();
      await tester.tap(interruptor());
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('¿Descartar los cambios?'), findsNothing);
      expect(find.text('Editar grupo'), findsNothing);
    },
  );

  _prueba('salir tras apagarlo pregunta antes de descartar', (tester) async {
    await _abrir(tester, grupo: _g());
    await tester.tap(interruptor());
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('¿Descartar los cambios?'), findsOneWidget);
  });

  _prueba('el interruptor se anuncia con su etiqueta, su estado y la ayuda, y '
      'mide al menos 48 dp', (tester) async {
    final h = tester.ensureSemantics();
    await _abrir(tester, grupo: _g());
    final s = tester.getSemantics(interruptor());
    expect(s.label, contains('Mostrar en el widget y la notificación'));
    expect(s.label, contains('En la app se sigue viendo igual'));
    expect(
      s.getSemanticsData().flagsCollection.isToggled.toBoolOrNull(),
      isTrue,
    );
    expect(tester.getSize(interruptor()).height, greaterThanOrEqualTo(48));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    h.dispose();
  });

  _prueba('ningún control del editor baja de 48 dp '
      '(androidTapTargetGuideline)', (tester) async {
    final h = tester.ensureSemantics();
    await _abrir(tester, grupo: _g());
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    h.dispose();
  });
}
