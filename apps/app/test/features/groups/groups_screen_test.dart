import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/fallo_de_red.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/features/groups/catalogo.dart';
import 'package:taskillo/features/groups/groups_providers.dart';
import 'package:taskillo/features/groups/groups_repository.dart';
import 'package:taskillo/features/groups/groups_screen.dart';
import 'package:taskillo/features/tasks/pending_deletions.dart';

/// Repositorio simulado en memoria (la base de drift es asíncrona de verdad y
/// no avanza con el reloj falso de los widget tests; su lógica ya se prueba en
/// `groups_repository_test.dart`). Valida el orden como el real.
class _Repo implements GroupsRepository {
  final _flujo = StreamController<List<LocalTaskGroup>>.broadcast();
  var grupos = <LocalTaskGroup>[];
  final llamadas = <List<String>>[];

  /// Se ejecuta al empezar `reorder`, antes de validar (simula un pull).
  void Function()? alReordenar;

  /// Si no es nulo, `reorder` espera a que se complete (escritura en vuelo).
  Completer<void>? puerta;

  /// Si es verdadero, la lectura de los grupos falla (error local).
  bool falla = false;

  /// Si no es nulo, `reorder` falla con este error (no es de lista obsoleta).
  Object? falloAlReordenar;

  void fijar(List<LocalTaskGroup> nuevos) {
    grupos = nuevos;
    _flujo.add(List.of(grupos));
  }

  @override
  Stream<List<LocalTaskGroup>> watchAll() async* {
    if (falla) throw StateError('lectura');
    yield List.of(grupos);
    yield* _flujo.stream;
  }

  @override
  Future<void> reorder(List<String> ids) async {
    llamadas.add(ids);
    alReordenar?.call();
    await puerta?.future;
    if (falloAlReordenar != null) throw falloAlReordenar!;
    final actuales = grupos.map((g) => g.id).toSet();
    if (ids.length != actuales.length || !ids.every(actuales.contains)) {
      throw ArgumentError.value(ids, 'ids', 'lista obsoleta');
    }
    final porId = {for (final g in grupos) g.id: g};
    fijar([
      for (var i = 0; i < ids.length; i++)
        LocalTaskGroup(
          id: ids[i],
          name: porId[ids[i]]!.name,
          colorHex: porId[ids[i]]!.colorHex,
          icon: porId[ids[i]]!.icon,
          sortOrder: i,
        ),
    ]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

LocalTaskGroup _g(
  String id,
  String nombre,
  int orden, {
  String? icono,
  String color = '#2563EB',
}) => LocalTaskGroup(
  id: id,
  name: nombre,
  colorHex: color,
  icon: icono,
  sortOrder: orden,
);

Future<_Repo> _montar(
  WidgetTester tester, {
  List<LocalTaskGroup> grupos = const [],
  TargetPlatform plataforma = TargetPlatform.windows,
  VoidCallback? onCrear,
  void Function(LocalTaskGroup)? onEditar,
}) async {
  tester.view.physicalSize = const Size(1000, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // El indicador de sincronización construye el motor, que pide la base.
  final db = AppDatabase(NativeDatabase.memory());
  final repo = _Repo()..grupos = grupos;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        groupsRepositoryProvider.overrideWithValue(repo),
        hayRedProvider.overrideWithValue(() async => false),
        connectivityChangesProvider.overrideWithValue(
          () => const Stream<List<ConnectivityResult>>.empty(),
        ),
      ],
      child: MaterialApp(
        theme: ThemeData(platform: plataforma),
        home: GroupsScreen(onCrear: onCrear, onEditar: onEditar),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

List<String> _nombres(WidgetTester tester) => tester
    .widgetList<Text>(find.byKey(const Key('grupo-nombre')))
    .map((t) => t.data!)
    .toList();

Future<void> _arrastrar(
  WidgetTester tester,
  Finder origen,
  double dy, {
  Duration espera = const Duration(milliseconds: 100),
  PointerDeviceKind tipo = PointerDeviceKind.mouse,
}) async {
  final g = await tester.startGesture(tester.getCenter(origen), kind: tipo);
  await tester.pump(espera);
  await g.moveBy(Offset(0, dy));
  await tester.pump();
  await g.up();
  await tester.pumpAndSettle();
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  _prueba('muestra los grupos por orden con nombre e icono', (tester) async {
    await _montar(
      tester,
      grupos: [
        _g('a', 'Trabajo', 0, icono: 'work'),
        _g('b', 'Casa', 1, icono: 'home'),
      ],
    );

    expect(_nombres(tester), ['Trabajo', 'Casa']);
    expect(find.byIcon(Symbols.work_rounded), findsOneWidget);
    expect(find.byIcon(Symbols.home_rounded), findsOneWidget);
    expect(find.byKey(const Key('sync-indicator')), findsOneWidget);
  });

  _prueba('con dos o más grupos hay una pista para reordenar según la '
      'plataforma', (tester) async {
    await _montar(
      tester,
      plataforma: TargetPlatform.android,
      grupos: [_g('a', 'Casa', 0), _g('b', 'Trabajo', 1)],
    );
    expect(find.text('Mantén pulsado un grupo para reordenarlo.'),
        findsOneWidget);
  });

  _prueba('en escritorio la pista habla del asa y de Alt + flechas', (
    tester,
  ) async {
    await _montar(tester, grupos: [_g('a', 'Casa', 0), _g('b', 'Trabajo', 1)]);
    expect(find.textContaining('Alt + flechas'), findsWidgets);
    expect(find.text('Mantén pulsado un grupo para reordenarlo.'),
        findsNothing);
  });

  _prueba('con un solo grupo no hay pista de reordenar', (tester) async {
    await _montar(
      tester,
      plataforma: TargetPlatform.android,
      grupos: [_g('a', 'Casa', 0)],
    );
    expect(find.text('Mantén pulsado un grupo para reordenarlo.'),
        findsNothing);
  });

  _prueba('el estado vacío explica qué es un grupo', (tester) async {
    await _montar(tester);
    expect(find.text('Aún no tienes grupos'), findsOneWidget);
    expect(find.textContaining('Un grupo reúne tareas del mismo tema'),
        findsOneWidget);
  });

  _prueba('el error de lectura local ofrece "Reintentar" y recupera la lista',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    final repo = _Repo()
      ..falla = true
      ..grupos = [_g('a', 'Casa', 0)];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          groupsRepositoryProvider.overrideWithValue(repo),
          hayRedProvider.overrideWithValue(() async => false),
          connectivityChangesProvider.overrideWithValue(
            () => const Stream<List<ConnectivityResult>>.empty(),
          ),
        ],
        child: const MaterialApp(home: GroupsScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('No se pudieron leer los grupos'),
        findsOneWidget);

    repo.falla = false;
    await tester.tap(find.widgetWithText(TextButton, 'Reintentar'));
    await tester.pumpAndSettle();

    expect(_nombres(tester), ['Casa']);
  });

  _prueba('el color no es la única pista: sin icono se usa la inicial', (
    tester,
  ) async {
    await _montar(tester, grupos: [_g('a', 'Ocio', 0)]);

    expect(find.text('O'), findsOneWidget);
  });

  _prueba('la inicial de cada color de la paleta llega a 4,5:1', (
    tester,
  ) async {
    await _montar(
      tester,
      grupos: [
        for (var i = 0; i < paletaGrupos.length; i++)
          _g('g$i', 'Grupo', i, color: paletaGrupos[i]),
      ],
    );

    final avatares = tester.widgetList<CircleAvatar>(find.byType(CircleAvatar));
    expect(avatares, hasLength(paletaGrupos.length));
    for (final a in avatares) {
      expect(
        contrasteWcag(a.foregroundColor!, a.backgroundColor!),
        greaterThanOrEqualTo(4.5),
        reason: 'primer plano sobre ${a.backgroundColor}',
      );
    }
  });

  _prueba('un grupo con el borrado pendiente se oculta y "Deshacer" lo '
      'devuelve sin escribir', (tester) async {
    await _montar(
      tester,
      grupos: [_g('a', 'Casa', 0), _g('b', 'Trabajo', 1)],
    );
    final pendientes = ProviderScope.containerOf(
      tester.element(find.byType(GroupsScreen)),
    ).read(pendingDeletionsProvider.notifier);
    var escrito = false;
    final token = await pendientes.programar(
      grupos: {'a'},
      escribir: () async => escrito = true,
    );
    await tester.pumpAndSettle();
    expect(_nombres(tester), ['Trabajo']);

    pendientes.deshacer(token);
    await tester.pumpAndSettle();
    expect(_nombres(tester), ['Casa', 'Trabajo']);
    await tester.pump(const Duration(seconds: 10));
    expect(escrito, isFalse);
  });

  _prueba('estado vacío con botón para crear', (tester) async {
    var creado = 0;
    await _montar(tester, onCrear: () => creado++);

    expect(find.text('Aún no tienes grupos'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Crear grupo'));
    expect(creado, 1);
  });

  _prueba('en Windows las asas son visibles y arrastrar llama a reorder', (
    tester,
  ) async {
    final repo = await _montar(
      tester,
      grupos: [_g('a', 'Uno', 0), _g('b', 'Dos', 1), _g('c', 'Tres', 2)],
    );

    final asas = find.byIcon(Icons.drag_indicator);
    expect(asas, findsNWidgets(3));
    await _arrastrar(tester, asas.first, 130);

    expect(repo.llamadas, [
      ['b', 'a', 'c'],
    ]);
    expect(_nombres(tester), ['Dos', 'Uno', 'Tres']);
  });

  _prueba('en Windows Alt+flecha abajo/arriba reordena la fila enfocada', (
    tester,
  ) async {
    final repo = await _montar(
      tester,
      onEditar: (_) {},
      grupos: [_g('a', 'Uno', 0), _g('b', 'Dos', 1), _g('c', 'Tres', 2)],
    );

    // El primer Tab enfoca el indicador de sincronización de la barra; el
    // segundo, la primera fila.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pumpAndSettle();
    expect(repo.llamadas, [
      ['b', 'a', 'c'],
    ]);
    expect(_nombres(tester), ['Dos', 'Uno', 'Tres']);

    // La fila sigue enfocada: Alt+arriba la devuelve a su sitio.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pumpAndSettle();
    expect(_nombres(tester), ['Uno', 'Dos', 'Tres']);
  });

  _prueba('en Android no hay asas y se reordena con pulsación larga', (
    tester,
  ) async {
    final repo = await _montar(
      tester,
      plataforma: TargetPlatform.android,
      grupos: [_g('a', 'Uno', 0), _g('b', 'Dos', 1)],
    );

    expect(find.byIcon(Icons.drag_indicator), findsNothing);
    await _arrastrar(
      tester,
      find.text('Uno'),
      120,
      espera: const Duration(milliseconds: 700),
      tipo: PointerDeviceKind.touch,
    );

    expect(repo.llamadas, [
      ['b', 'a'],
    ]);
  });

  _prueba(
    'con una lista obsoleta (un pull crea un grupo al arrastrar) avisa y refresca sin romperse',
    (tester) async {
      final repo = await _montar(
        tester,
        grupos: [_g('a', 'Uno', 0), _g('b', 'Dos', 1)],
      );
      repo.alReordenar = () =>
          repo.fijar([...repo.grupos, _g('c', 'Nuevo', 2)]);

      await _arrastrar(tester, find.byIcon(Icons.drag_indicator).first, 130);

      expect(tester.takeException(), isNull);
      expect(
        find.text('La lista ha cambiado; se ha actualizado.'),
        findsOneWidget,
      );
      // Orden real, con el grupo nuevo y sin el reorden obsoleto.
      expect(_nombres(tester), ['Uno', 'Dos', 'Nuevo']);
    },
  );

  _prueba(
    'un error de la base al reordenar (no de lista obsoleta) se avisa y vuelve '
    'el orden real (T023)',
    (tester) async {
      final repo = await _montar(
        tester,
        grupos: [_g('a', 'Uno', 0), _g('b', 'Dos', 1)],
      );
      repo.falloAlReordenar = StateError('base ocupada');

      await _arrastrar(tester, find.byIcon(Icons.drag_indicator).first, 130);

      expect(tester.takeException(), isNull);
      expect(
        find.text('No se ha podido guardar el nuevo orden.'),
        findsOneWidget,
      );
      expect(_nombres(tester), ['Uno', 'Dos']);
    },
  );

  _prueba(
    'un pull que llega mientras se guarda el orden no hace parpadear el orden '
    'antiguo (T023)',
    (tester) async {
      final repo = await _montar(
        tester,
        grupos: [_g('a', 'Uno', 0), _g('b', 'Dos', 1)],
      );
      repo.puerta = Completer<void>();

      await _arrastrar(tester, find.byIcon(Icons.drag_indicator).first, 130);
      expect(_nombres(tester), ['Dos', 'Uno']);

      // Llega un pull que cambia un nombre pero aún trae el orden viejo.
      repo.fijar([_g('a', 'Uno!', 0), _g('b', 'Dos', 1)]);
      await tester.pumpAndSettle();
      expect(_nombres(tester), ['Dos', 'Uno!'], reason: 'sin volver al viejo');

      repo.puerta!.complete();
      await tester.pumpAndSettle();
      expect(_nombres(tester), ['Dos', 'Uno!']);
    },
  );

  _prueba(
    'tras guardar, un cambio posterior de la base manda sobre el orden '
    'provisional (T023)',
    (tester) async {
      final repo = await _montar(
        tester,
        grupos: [_g('a', 'Uno', 0), _g('b', 'Dos', 1)],
      );
      await _arrastrar(tester, find.byIcon(Icons.drag_indicator).first, 130);
      expect(_nombres(tester), ['Dos', 'Uno']);

      repo.fijar([_g('a', 'Uno', 0), _g('b', 'Dos', 1)]);
      await tester.pumpAndSettle();

      expect(_nombres(tester), ['Uno', 'Dos']);
    },
  );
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
