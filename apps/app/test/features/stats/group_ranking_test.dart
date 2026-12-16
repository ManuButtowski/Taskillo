// Ranking de mis grupos (spec 007, T018; research R4 y R12): orden por copas, cambio de periodo,
// "Sin grupo", grupos sin copas fuera y provisionales, con los providers reales y una base en
// memoria. Hoy es el miércoles 9 de diciembre de 2026.
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/features/stats/group_ranking.dart';
import 'package:taskillo/features/stats/stats_providers.dart';
import 'package:taskillo/features/stats/stats_queries.dart';

import '../../goldens/laminas.dart';
import '../../support/copas.dart';
import '../../support/stats_harness.dart';

/// Casa, Trabajo y Estudios (sin copas) con una tarea cada uno y una tarea libre.
Future<void> _datos(AppDatabase db) async {
  await db.batch((b) {
    b.insertAll(db.taskGroups, [
      for (final (id, nombre, color) in [
        ('casa', 'Casa', '#168F3F'),
        ('trabajo', 'Trabajo', '#2F6FEB'),
        ('estudios', 'Estudios', '#8B5CF6'),
      ])
        TaskGroupsCompanion.insert(
          id: id,
          name: nombre,
          colorHex: color,
          sortOrder: 0,
        ),
    ]);
    b.insertAll(db.tasks, [
      TasksCompanion.insert(
        id: 'tc',
        title: 'tc',
        groupId: const Value('casa'),
      ),
      TasksCompanion.insert(
        id: 'tt',
        title: 'tt',
        groupId: const Value('trabajo'),
      ),
      TasksCompanion.insert(
        id: 'te',
        title: 'te',
        groupId: const Value('estudios'),
      ),
      TasksCompanion.insert(id: 'tl', title: 'tl'),
    ]);
  });
  Future<void> veces(int n, String dia, String tarea) async {
    for (var i = 0; i < n; i++) {
      await sembrarCompletado(db, dia, taskId: tarea);
    }
  }

  // Semana del 7 al 13 de diciembre: Casa 3, Trabajo 4.
  await veces(1, '2026-12-07', 'tc');
  await veces(2, '2026-12-08', 'tc');
  await veces(4, '2026-12-08', 'tt');
  // Mes: Casa 2 más (5), Trabajo igual (4).
  await veces(2, '2026-12-01', 'tc');
  // Año: Casa 5 más (10), Trabajo 1 más (5), Sin grupo 1.
  await veces(5, '2026-05-10', 'tc');
  await veces(1, '2026-11-10', 'tt');
  await veces(1, '2026-05-11', 'tl');
  // Siempre: Casa 10 más (20).
  await veces(10, '2025-03-03', 'tc');
}

/// Las filas del ranking, de arriba abajo: (clave, texto de las copas).
List<(String, String)> _filas(WidgetTester tester) {
  final filas =
      [
        for (final e in find.byWidgetPredicate((w) {
          final k = w.key;
          return k is ValueKey<String> &&
              k.value.startsWith('ranking-') &&
              !k.value.startsWith('ranking-periodo') &&
              k.value != 'ranking-de-grupos' &&
              k.value != 'ranking-vacio';
        }).evaluate())
          e,
      ]..sort(
        (a, b) => tester
            .getTopLeft(find.byWidget(a.widget))
            .dy
            .compareTo(tester.getTopLeft(find.byWidget(b.widget)).dy),
      );
  return [
    for (final e in filas)
      (
        (e.widget.key! as ValueKey<String>).value.substring('ranking-'.length),
        tester
            .widgetList<Text>(
              find.descendant(
                of: find.byWidget(e.widget),
                matching: find.byType(Text),
              ),
            )
            .map((t) => t.data!)
            .firstWhere((t) => t.contains('copa')),
      ),
  ];
}

void main() {
  setUpAll(initTimeZones);

  Future<AppDatabase> montar(
    WidgetTester tester, {
    Future<void> Function(AppDatabase db)? datos,
  }) async {
    final db = baseEnMemoria();
    addTearDown(db.close);
    await (datos ?? _datos)(db);
    await montarEstadisticas(
      tester,
      const GroupRanking(),
      db: db,
      ahora: relojLamina(),
    );
    return db;
  }

  testWidgets(
    'abre en "Siempre", ordenado por copas, con "Sin grupo" y sin los grupos de 0 copas',
    (tester) async {
      await montar(tester);

      expect(_filas(tester), [
        ('casa', '20 copas'),
        ('trabajo', '5 copas'),
        ('sin-grupo', '1 copa'),
      ]);
      expect(find.text('Estudios'), findsNothing);
      expect(find.text('Casa'), findsOneWidget);
      expect(find.text('Sin grupo'), findsOneWidget);
      expect(
        tester
            .widget<ChoiceChip>(
              find.byKey(const Key('ranking-periodo-allTime')),
            )
            .selected,
        isTrue,
      );
    },
  );

  testWidgets('cambiar de periodo reordena: semana, mes, año y siempre', (
    tester,
  ) async {
    await montar(tester);
    Future<void> periodo(String clave) async {
      await tester.tap(find.byKey(Key('ranking-periodo-$clave')));
      await tester.pumpAndSettle();
    }

    await periodo('week');
    expect(_filas(tester), [('trabajo', '4 copas'), ('casa', '3 copas')]);
    await periodo('month');
    expect(_filas(tester), [('casa', '5 copas'), ('trabajo', '4 copas')]);
    await periodo('year');
    expect(_filas(tester), [
      ('casa', '10 copas'),
      ('trabajo', '5 copas'),
      ('sin-grupo', '1 copa'),
    ]);
    await periodo('allTime');
    expect(_filas(tester).first, ('casa', '20 copas'));
    expect(find.text('Semana'), findsOneWidget);
    expect(find.text('Mes'), findsOneWidget);
    expect(find.text('Año'), findsOneWidget);
    expect(find.text('Siempre'), findsOneWidget);
  });

  testWidgets('"Sin grupo" no sale si no tiene copas en el periodo', (
    tester,
  ) async {
    await montar(tester);
    await tester.tap(find.byKey(const Key('ranking-periodo-month')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('ranking-sin-grupo')), findsNothing);
    expect(find.text('Sin grupo'), findsNothing);
  });

  testWidgets(
    'una tarea borrada y la de un grupo borrado cuentan en "Sin grupo"',
    (tester) async {
      await montar(
        tester,
        datos: (db) async {
          await db
              .into(db.tasks)
              .insert(
                TasksCompanion.insert(
                  id: 'tg',
                  title: 'tg',
                  groupId: const Value('grupo-borrado'),
                ),
              );
          await sembrarCompletado(db, '2026-12-08', taskId: 'tg');
          await sembrarCompletado(db, '2026-12-08', taskId: 'tarea-borrada');
        },
      );

      expect(_filas(tester), [('sin-grupo', '2 copas')]);
    },
  );

  testWidgets('un periodo sin copas muestra el texto vacío', (tester) async {
    await montar(tester, datos: (db) async {});

    expect(find.byKey(const Key('ranking-vacio')), findsOneWidget);
    expect(
      find.text('Ningún grupo tiene copas en este periodo.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'una fila con copas provisionales lo dice, y el lector de pantalla también',
    (tester) async {
      final semantica = tester.ensureSemantics();
      await montar(
        tester,
        datos: (db) async {
          await db
              .into(db.taskGroups)
              .insert(
                TaskGroupsCompanion.insert(
                  id: 'casa',
                  name: 'Casa',
                  colorHex: '#168F3F',
                  sortOrder: 0,
                ),
              );
          await db
              .into(db.tasks)
              .insert(
                TasksCompanion.insert(
                  id: 'tc',
                  title: 'tc',
                  groupId: const Value('casa'),
                ),
              );
          await sembrarCompletado(
            db,
            '2026-12-09',
            taskId: 'tc',
            confirmado: false,
          );
          await sembrarCompletado(db, '2026-12-08', taskId: 'tc');
        },
      );

      expect(_filas(tester), [('casa', '2 copas · pendiente')]);
      expect(
        find.bySemanticsLabel(
          'Puesto 1, Casa: 2 copas, pendiente de confirmar',
        ),
        findsOneWidget,
      );
      semantica.dispose();
    },
  );

  testWidgets('la etiqueta de cada fila dice puesto, grupo y copas', (
    tester,
  ) async {
    final semantica = tester.ensureSemantics();
    await montar(tester);

    expect(find.bySemanticsLabel('Puesto 1, Casa: 20 copas'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Puesto 3, Sin grupo: 1 copa'),
      findsOneWidget,
    );
    semantica.dispose();
  });

  testWidgets('el filtro de grupo de la pantalla no cambia el ranking', (
    tester,
  ) async {
    await montar(tester);
    final c = ProviderScope.containerOf(
      tester.element(find.byType(GroupRanking)),
    );
    c.read(statsGroupFilterProvider.notifier).set(const OneGroup('trabajo'));
    await tester.pumpAndSettle();

    expect(_filas(tester).map((f) => f.$1), ['casa', 'trabajo', 'sin-grupo']);
  });

  testWidgets('a 360 dp con la letra al 130 % no hay desbordes', (
    tester,
  ) async {
    final db = baseEnMemoria();
    addTearDown(db.close);
    await _datos(db);
    await db
        .into(db.taskGroups)
        .insert(
          TaskGroupsCompanion.insert(
            id: 'largo',
            name: 'Proyectos personales de bricolaje y reformas del hogar',
            colorHex: '#0E7490',
            sortOrder: 9,
          ),
        );
    await db
        .into(db.tasks)
        .insert(
          TasksCompanion.insert(
            id: 'tg',
            title: 'tg',
            groupId: const Value('largo'),
          ),
        );
    await sembrarCompletado(db, '2026-12-08', taskId: 'tg', confirmado: false);
    await montarEstadisticas(
      tester,
      const GroupRanking(),
      db: db,
      ahora: relojLamina(),
      tamano: const Size(360, 900),
      letra: 1.3,
    );

    expect(tester.takeException(), isNull);
    expect(
      find.text('Proyectos personales de bricolaje y reformas del hogar'),
      findsOneWidget,
    );
  });
}
