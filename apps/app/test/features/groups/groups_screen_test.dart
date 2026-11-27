import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/fallo_de_red.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/features/groups/groups_providers.dart';
import 'package:taskillo/features/groups/groups_repository.dart';
import 'package:taskillo/features/groups/groups_screen.dart';

/// Repositorio simulado en memoria (la base de drift es asíncrona de verdad y
/// no avanza con el reloj falso de los widget tests; su lógica ya se prueba en
/// `groups_repository_test.dart`). Valida el orden como el real.
class _Repo implements GroupsRepository {
  final _flujo = StreamController<List<LocalTaskGroup>>.broadcast();
  var grupos = <LocalTaskGroup>[];
  final llamadas = <List<String>>[];

  /// Se ejecuta al empezar `reorder`, antes de validar (simula un pull).
  void Function()? alReordenar;

  void fijar(List<LocalTaskGroup> nuevos) {
    grupos = nuevos;
    _flujo.add(List.of(grupos));
  }

  @override
  Stream<List<LocalTaskGroup>> watchAll() async* {
    yield List.of(grupos);
    yield* _flujo.stream;
  }

  @override
  Future<void> reorder(List<String> ids) async {
    llamadas.add(ids);
    alReordenar?.call();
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

LocalTaskGroup _g(String id, String nombre, int orden, {String? icono}) =>
    LocalTaskGroup(
      id: id,
      name: nombre,
      colorHex: '#2563EB',
      icon: icono,
      sortOrder: orden,
    );

Future<_Repo> _montar(
  WidgetTester tester, {
  List<LocalTaskGroup> grupos = const [],
  TargetPlatform plataforma = TargetPlatform.windows,
  VoidCallback? onCrear,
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
        home: GroupsScreen(onCrear: onCrear),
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
    expect(find.byIcon(Icons.work), findsOneWidget);
    expect(find.byIcon(Icons.home), findsOneWidget);
    expect(find.byKey(const Key('sync-indicator')), findsOneWidget);
  });

  _prueba('el color no es la única pista: sin icono se usa la inicial', (
    tester,
  ) async {
    await _montar(tester, grupos: [_g('a', 'Ocio', 0)]);

    expect(find.text('O'), findsOneWidget);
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
