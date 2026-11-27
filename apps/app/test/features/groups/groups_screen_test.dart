import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/features/groups/groups_providers.dart';
import 'package:taskillo/features/groups/groups_repository.dart';
import 'package:taskillo/features/groups/groups_screen.dart';
import 'package:taskillo/sync/outbox.dart';

/// Repositorio que registra las llamadas a reorder y, si se pide, hace que la
/// lista sea obsoleta (un pull crea un grupo mientras se arrastra).
class _Repo extends GroupsRepository {
  _Repo(super.db, super.outbox, {required super.onLocalChange});

  final llamadas = <List<String>>[];
  Future<void> Function()? antesDeReordenar;

  @override
  Future<void> reorder(List<String> ids) async {
    llamadas.add(ids);
    await antesDeReordenar?.call();
    return super.reorder(ids);
  }
}

Future<void> _sembrar(
  AppDatabase db,
  String id,
  String nombre,
  int orden, {
  String color = '#2563EB',
  String? icono,
}) => db
    .into(db.taskGroups)
    .insert(
      TaskGroupsCompanion.insert(
        id: id,
        name: nombre,
        colorHex: color,
        icon: Value(icono),
        sortOrder: orden,
        version: const Value(1),
      ),
    );

Future<({AppDatabase db, _Repo repo})> _montar(
  WidgetTester tester, {
  TargetPlatform plataforma = TargetPlatform.windows,
  void Function()? onCrear,
}) async {
  tester.view.physicalSize = const Size(1000, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  final repo = _Repo(db, Outbox(db), onLocalChange: () {});
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        groupsRepositoryProvider.overrideWithValue(repo),
      ],
      child: MaterialApp(
        theme: ThemeData(platform: plataforma),
        home: GroupsScreen(onCrear: onCrear),
      ),
    ),
  );
  return (db: db, repo: repo);
}

List<String> _nombres(WidgetTester tester) => tester
    .widgetList<Text>(find.byKey(const Key('grupo-nombre')))
    .map((t) => t.data!)
    .toList();

void main() {
  testWidgets('muestra los grupos por orden con nombre e icono', (tester) async {
    final e = await _montar(tester);
    await _sembrar(e.db, 'b', 'Casa', 1, icono: 'home');
    await _sembrar(e.db, 'a', 'Trabajo', 0, icono: 'work');
    await tester.pumpAndSettle();

    expect(_nombres(tester), ['Trabajo', 'Casa']);
    expect(find.byIcon(Icons.work), findsOneWidget);
    expect(find.byIcon(Icons.home), findsOneWidget);
    expect(find.byKey(const Key('sync-indicator')), findsOneWidget);
  });

  testWidgets('el color no es la única pista: sin icono se usa la inicial', (
    tester,
  ) async {
    final e = await _montar(tester);
    await _sembrar(e.db, 'a', 'Ocio', 0);
    await tester.pumpAndSettle();

    expect(find.text('O'), findsOneWidget);
  });

  testWidgets('estado vacío con botón para crear', (tester) async {
    var creado = 0;
    await _montar(tester, onCrear: () => creado++);
    await tester.pumpAndSettle();

    expect(find.text('Aún no tienes grupos'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Crear grupo'));
    expect(creado, 1);
  });

  testWidgets('en Windows las asas son visibles y arrastrar llama a reorder', (
    tester,
  ) async {
    final e = await _montar(tester);
    await _sembrar(e.db, 'a', 'Uno', 0);
    await _sembrar(e.db, 'b', 'Dos', 1);
    await _sembrar(e.db, 'c', 'Tres', 2);
    await tester.pumpAndSettle();

    final asas = find.byIcon(Icons.drag_indicator);
    expect(asas, findsNWidgets(3));

    final g = await tester.startGesture(tester.getCenter(asas.first));
    await tester.pump(const Duration(milliseconds: 100));
    await g.moveBy(const Offset(0, 130));
    await tester.pump();
    await g.up();
    await tester.pumpAndSettle();

    expect(e.repo.llamadas, [
      ['b', 'a', 'c'],
    ]);
    expect(_nombres(tester), ['Dos', 'Uno', 'Tres']);
  });

  testWidgets('en Android no hay asas y se reordena con pulsación larga', (
    tester,
  ) async {
    final e = await _montar(tester, plataforma: TargetPlatform.android);
    await _sembrar(e.db, 'a', 'Uno', 0);
    await _sembrar(e.db, 'b', 'Dos', 1);
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.drag_indicator), findsNothing);

    final g = await tester.startGesture(
      tester.getCenter(find.text('Uno')),
      kind: PointerDeviceKind.touch,
    );
    await tester.pump(const Duration(milliseconds: 700));
    await g.moveBy(const Offset(0, 120));
    await tester.pump();
    await g.up();
    await tester.pumpAndSettle();

    expect(e.repo.llamadas, [
      ['b', 'a'],
    ]);
  });

  testWidgets(
    'con una lista obsoleta (un pull crea un grupo al arrastrar) avisa y refresca sin romperse',
    (tester) async {
      final e = await _montar(tester);
      await _sembrar(e.db, 'a', 'Uno', 0);
      await _sembrar(e.db, 'b', 'Dos', 1);
      await tester.pumpAndSettle();
      e.repo.antesDeReordenar = () => _sembrar(e.db, 'c', 'Nuevo', 2);

      final g = await tester.startGesture(
        tester.getCenter(find.byIcon(Icons.drag_indicator).first),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await g.moveBy(const Offset(0, 130));
      await tester.pump();
      await g.up();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        find.text('La lista ha cambiado; se ha actualizado.'),
        findsOneWidget,
      );
      // Orden real de la base, con el grupo nuevo y sin el reorden obsoleto.
      expect(_nombres(tester), ['Uno', 'Dos', 'Nuevo']);
    },
  );
}
