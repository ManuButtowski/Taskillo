// Pantalla de estadísticas (spec 007, T016; research R12): abre desde el Perfil con el mes en
// curso y todos los grupos, filtro de grupo, Mes / Año, estado vacío, aviso de provisionales, los
// tres anchos y la meta diaria con la red real simulada. App completa con router y base en
// memoria; hoy es el miércoles 9 de diciembre de 2026.
import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/features/stats/stats_providers.dart';
import 'package:taskillo/features/stats/stats_queries.dart';
import 'package:taskillo/features/stats/stats_screen.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';

import '../../goldens/laminas.dart';
import '../../support/app_harness.dart';
import '../../support/copas.dart';
import '../../support/fake_adapter.dart';
import '../../support/fakes.dart';

/// Casa (2 copas el 1 y el 2), Trabajo (1 el 2) y la tarea libre (1 el 3); y una copa de mayo.
Future<void> _pocosDatos(AppDatabase db) async {
  await db.batch((b) {
    b.insertAll(db.taskGroups, [
      TaskGroupsCompanion.insert(
        id: 'casa',
        name: 'Casa',
        colorHex: '#168F3F',
        sortOrder: 0,
      ),
      TaskGroupsCompanion.insert(
        id: 'trabajo',
        name: 'Trabajo',
        colorHex: '#2F6FEB',
        sortOrder: 1,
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
      TasksCompanion.insert(id: 'tl', title: 'tl'),
    ]);
  });
  await sembrarCompletado(db, '2026-12-01', taskId: 'tc');
  await sembrarCompletado(db, '2026-12-02', taskId: 'tc');
  await sembrarCompletado(db, '2026-12-02', taskId: 'tt');
  await sembrarCompletado(db, '2026-12-03', taskId: 'tl');
  await sembrarCompletado(db, '2026-05-03', taskId: 'tc');
}

Handler _red = rutas({
  'GET /me/sessions': (o) async => json(200, {'sessions': []}),
});

Future<AppDePrueba> _abrir(
  WidgetTester tester, {
  Future<void> Function(AppDatabase db)? datos,
  Size tamano = const Size(1000, 1600),
  Handler? handler,
}) async {
  final app = await montarApp(
    tester,
    usuario: usuarioEjemplo(),
    handler: handler ?? _red,
    overrides: [clockProvider.overrideWithValue(relojLamina)],
  );
  if (datos != null) await datos(app.db);
  tester.view.physicalSize = tamano;
  await tester.pumpAndSettle();
  await irAPestana(tester, 'Perfil');
  await tocar(tester, find.byKey(const Key('ver-estadisticas')));
  return app;
}

String _total(WidgetTester tester, String clave) =>
    tester.widget<Text>(find.byKey(Key(clave))).data!;

bool _seleccionado(WidgetTester tester, String clave) =>
    tester
        .getSemantics(find.byKey(Key(clave)))
        .flagsCollection
        .isSelected
        .toBoolOrNull() ??
    false;

void main() {
  setUpAll(initTimeZones);

  testWidgets(
    'desde el Perfil abre el mes en curso, con todos los grupos y la meta',
    (tester) async {
      final semantica = tester.ensureSemantics();
      final app = await _abrir(tester, datos: _pocosDatos);

      expect(find.byKey(const Key('pantalla-estadisticas')), findsOneWidget);
      expect(find.text('Estadísticas'), findsOneWidget);
      expect(find.text('Diciembre de 2026'), findsOneWidget);
      expect(_seleccionado(tester, 'filtro-todos'), isTrue);
      expect(_seleccionado(tester, 'filtro-grupo-casa'), isFalse);
      expect(
        _total(tester, 'total-del-mes'),
        'Total del mes · 4 copas · 4 completadas',
      );
      expect(find.byKey(const Key('tarjeta-de-racha')), findsOneWidget);
      expect(find.byKey(const Key('ranking-de-grupos')), findsOneWidget);
      expect(find.byKey(const Key('estadisticas-pendientes')), findsNothing);
      expect(app.container.read(statsChartModeProvider), StatsChartMode.month);
      semantica.dispose();
    },
  );

  testWidgets('al entrar refresca la meta y el tope', (tester) async {
    final app = await montarApp(
      tester,
      usuario: usuarioEjemplo(),
      handler: _red,
      overrides: [clockProvider.overrideWithValue(relojLamina)],
    );
    await irAPestana(tester, 'Perfil');
    final antes = app.adapter.to('/me/gamification').length;
    await tocar(tester, find.byKey(const Key('ver-estadisticas')));

    expect(app.adapter.to('/me/gamification').length, antes + 1);
  });

  testWidgets(
    'el filtro de grupo cambia el gráfico; "Sin grupo" y "Todos" también',
    (tester) async {
      final semantica = tester.ensureSemantics();
      await _abrir(tester, datos: _pocosDatos);

      await tocar(tester, find.byKey(const Key('filtro-grupo-casa')));
      expect(_seleccionado(tester, 'filtro-grupo-casa'), isTrue);
      expect(_seleccionado(tester, 'filtro-todos'), isFalse);
      expect(
        _total(tester, 'total-del-mes'),
        'Total del mes · 2 copas · 2 completadas',
      );
      await tocar(tester, find.byKey(const Key('filtro-grupo-trabajo')));
      expect(
        _total(tester, 'total-del-mes'),
        'Total del mes · 1 copa · 1 completada',
      );
      await tocar(tester, find.byKey(const Key('filtro-sin-grupo')));
      expect(
        _total(tester, 'total-del-mes'),
        'Total del mes · 1 copa · 1 completada',
      );
      await tocar(tester, find.byKey(const Key('filtro-todos')));
      expect(
        _total(tester, 'total-del-mes'),
        'Total del mes · 4 copas · 4 completadas',
      );
      semantica.dispose();
    },
  );

  testWidgets('Mes / Año cambia la vista y el filtro se mantiene', (
    tester,
  ) async {
    await _abrir(tester, datos: _pocosDatos);
    await tocar(tester, find.byKey(const Key('filtro-grupo-casa')));

    await tocar(
      tester,
      find.descendant(
        of: find.byKey(const Key('selector-mes-anio')),
        matching: find.text('Año'),
      ),
    );
    expect(find.byKey(const Key('grafico-anual')), findsOneWidget);
    expect(find.byKey(const Key('grafico-mensual')), findsNothing);
    expect(
      _total(tester, 'total-del-anio'),
      'Total del año · 3 copas · 3 completadas',
    );

    await tocar(
      tester,
      find.descendant(
        of: find.byKey(const Key('selector-mes-anio')),
        matching: find.text('Mes'),
      ),
    );
    expect(find.byKey(const Key('grafico-mensual')), findsOneWidget);
    expect(
      _total(tester, 'total-del-mes'),
      'Total del mes · 2 copas · 2 completadas',
    );
  });

  testWidgets('un grupo borrado no puede seguir de filtro', (tester) async {
    final app = await _abrir(tester, datos: _pocosDatos);
    await tocar(tester, find.byKey(const Key('filtro-grupo-casa')));
    expect(
      app.container.read(statsGroupFilterProvider),
      const OneGroup('casa'),
    );

    await (app.db.delete(
      app.db.taskGroups,
    )..where((g) => g.id.equals('casa'))).go();
    await tester.pumpAndSettle();

    expect(app.container.read(statsGroupFilterProvider), const AllGroups());
    expect(find.byKey(const Key('filtro-grupo-casa')), findsNothing);
  });

  testWidgets('al volver a entrar abre otra vez en global y vista mensual', (
    tester,
  ) async {
    final app = await _abrir(tester, datos: _pocosDatos);
    await tocar(tester, find.byKey(const Key('ranking-periodo-week')));
    await tocar(tester, find.byKey(const Key('periodo-anterior')));
    await tocar(tester, find.byKey(const Key('filtro-grupo-casa')));
    await tocar(
      tester,
      find.descendant(
        of: find.byKey(const Key('selector-mes-anio')),
        matching: find.text('Año'),
      ),
    );
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tocar(tester, find.byKey(const Key('ver-estadisticas')));

    expect(app.container.read(statsGroupFilterProvider), const AllGroups());
    expect(app.container.read(statsChartModeProvider), StatsChartMode.month);
    expect(find.byKey(const Key('grafico-mensual')), findsOneWidget);
    expect(app.container.read(statsRankingPeriodProvider), StatsPeriod.allTime);
    expect(find.text('Diciembre de 2026'), findsOneWidget);
  });

  testWidgets('sin copas muestra el estado vacío y no el gráfico', (
    tester,
  ) async {
    await _abrir(tester);

    expect(find.byKey(const Key('estadisticas-vacio')), findsOneWidget);
    expect(find.text('Todavía no tienes copas'), findsOneWidget);
    expect(find.text(textoSinCopas), findsOneWidget);
    expect(find.byKey(const Key('grafico-mensual')), findsNothing);
    // La meta diaria se puede fijar antes de la primera copa.
    expect(find.byKey(const Key('tarjeta-de-racha')), findsOneWidget);
    expect(find.byKey(const Key('cambiar-meta')), findsOneWidget);
  });

  testWidgets('con copas provisionales avisa arriba "Pendiente de confirmar"', (
    tester,
  ) async {
    await _abrir(
      tester,
      datos: (db) async {
        await sembrarCompletado(db, '2026-12-08');
        await sembrarCompletado(db, '2026-12-09', confirmado: false);
      },
    );

    expect(find.byKey(const Key('estadisticas-pendientes')), findsOneWidget);
    expect(find.text('Pendiente de confirmar'), findsWidgets);
    expect(find.byKey(const Key('leyenda-pendientes')), findsOneWidget);
    // El total del mes también lo dice (y el del año, al cambiar de modo).
    expect(_total(tester, 'total-del-mes'), endsWith(' · pendiente'));
    await tocar(
      tester,
      find.descendant(
        of: find.byKey(const Key('selector-mes-anio')),
        matching: find.text('Año'),
      ),
    );
    expect(_total(tester, 'total-del-anio'), endsWith(' · pendiente'));
  });

  testWidgets('SC-005: desde el Perfil se ve el mes de un grupo en 2 toques', (
    tester,
  ) async {
    // Móvil (400 dp) con las láminas: seis grupos y filtro visibles sin desplazar la fila.
    final app = await montarApp(
      tester,
      usuario: usuarioEjemplo(),
      handler: _red,
      overrides: [clockProvider.overrideWithValue(relojLamina)],
    );
    await sembrarCopasLamina(app.db);
    tester.view.physicalSize = const Size(400, 900);
    await tester.pumpAndSettle();
    await irAPestana(tester, 'Perfil');

    var toques = 0;
    Future<void> tocarVisible(String clave) async {
      final f = find.byKey(Key(clave));
      expect(f.hitTestable(), findsOneWidget, reason: '$clave a la vista');
      await tester.tap(f);
      toques++;
      await tester.pumpAndSettle();
    }

    await tocarVisible('ver-estadisticas');
    await tocarVisible('filtro-grupo-casa');

    expect(toques, 2);
    expect(
      app.container.read(statsGroupFilterProvider),
      const OneGroup('casa'),
    );
    expect(find.byKey(const Key('grafico-mensual')), findsOneWidget);
    expect(find.text('Diciembre de 2026'), findsOneWidget);
    expect(find.byKey(const Key('barra-confirmada')), findsWidgets);
  });

  group('anchos', () {
    testWidgets('compacto (400 dp): una columna con todo', (tester) async {
      await _abrir(tester, datos: _pocosDatos, tamano: const Size(400, 2400));

      expect(find.byKey(const Key('nav-bar')), findsOneWidget);
      expect(find.byKey(const Key('estadisticas-una-columna')), findsOneWidget);
      expect(find.byKey(const Key('estadisticas-dos-columnas')), findsNothing);
      for (final k in [
        'grafico-mensual',
        'tarjeta-de-racha',
        'ranking-de-grupos',
      ]) {
        expect(find.byKey(Key(k)), findsOneWidget, reason: k);
      }
      // Todo apilado: el gráfico, luego la racha, luego el ranking.
      final y = [
        for (final k in [
          'grafico-mensual',
          'tarjeta-de-racha',
          'ranking-de-grupos',
        ])
          tester.getTopLeft(find.byKey(Key(k))).dy,
      ];
      expect(y, [...y]..sort());
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'las opciones del filtro miden 48 dp como mínimo y se pueden activar con el lector de pantalla',
      (tester) async {
        // La guía de 48 dp de Flutter se salta lo que toca el borde de un desplazable (la fila
        // del filtro lo es): se comprueba aquí.
        final semantica = tester.ensureSemantics();
        await _abrir(tester, datos: _pocosDatos, tamano: const Size(360, 2400));

        for (final k in [
          'filtro-todos',
          'filtro-grupo-casa',
          'filtro-grupo-trabajo',
          'filtro-sin-grupo',
        ]) {
          final tam = tester.getSize(find.byKey(Key(k)));
          expect(tam.height, greaterThanOrEqualTo(48), reason: k);
          expect(tam.width, greaterThanOrEqualTo(48), reason: k);
        }
        final nodo = tester.getSemantics(
          find.byKey(const Key('filtro-grupo-casa')),
        );
        expect(nodo.flagsCollection.isButton, isTrue);
        expect(nodo.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
        expect(nodo.label, 'Filtrar por Casa');
        semantica.dispose();
      },
    );

    testWidgets('medio (900 dp): una columna de 720 dp como mucho', (
      tester,
    ) async {
      await _abrir(tester, datos: _pocosDatos, tamano: const Size(900, 2000));

      final lista = find.byKey(const Key('estadisticas-una-columna'));
      expect(lista, findsOneWidget);
      expect(tester.getSize(lista).width, 720);
      expect(find.byKey(const Key('estadisticas-dos-columnas')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'amplio (1280 dp): gráfico a la izquierda; racha y ranking a la derecha',
      (tester) async {
        await _abrir(tester, datos: _pocosDatos, tamano: const Size(1280, 900));

        expect(
          find.byKey(const Key('estadisticas-dos-columnas')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('estadisticas-una-columna')), findsNothing);
        final grafico = tester.getTopLeft(
          find.byKey(const Key('grafico-mensual')),
        );
        final racha = tester.getTopLeft(
          find.byKey(const Key('tarjeta-de-racha')),
        );
        final ranking = tester.getTopLeft(
          find.byKey(const Key('ranking-de-grupos')),
        );
        expect(racha.dx, greaterThan(grafico.dx + 300));
        expect(ranking.dx, racha.dx);
        expect(ranking.dy, greaterThan(racha.dy));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('amplio con tres años de datos: sin desbordes', (tester) async {
      await _abrir(
        tester,
        datos: sembrarCopasLamina,
        tamano: const Size(1280, 900),
      );

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('grafico-mensual')), findsOneWidget);
    });
  });

  group('meta diaria con la red simulada', () {
    Future<void> abrirDialogo(WidgetTester tester) async {
      await tocar(tester, find.byKey(const Key('cambiar-meta')));
      await tocar(tester, find.byKey(const Key('meta-mas')));
      await tocar(tester, find.byKey(const Key('meta-mas')));
    }

    testWidgets('guardada: envía la meta y la tarjeta muestra "desde mañana"', (
      tester,
    ) async {
      final app = await _abrir(
        tester,
        datos: _pocosDatos,
        handler: rutas({
          'GET /me/sessions': (o) async => json(200, {'sessions': []}),
          'PUT /me/gamification/streak-goal': (o) async => json(200, {
            'dailyCupCap': 20,
            'streakGoals': [
              {'effectiveFrom': '2026-12-10', 'goal': 3},
            ],
          }),
        }),
      );
      await abrirDialogo(tester);
      await tocar(tester, find.byKey(const Key('meta-guardar')));

      final put = app.adapter.requests.singleWhere((r) => r.method == 'PUT');
      expect((put.data as Map)['goal'], 3);
      expect(find.byType(AlertDialog), findsNothing);
      expect(_total(tester, 'meta-de-manana'), 'Desde mañana: 3 copas');
    });

    testWidgets('sin red: aviso, no cambia nada y no hay "desde mañana"', (
      tester,
    ) async {
      await _abrir(
        tester,
        datos: _pocosDatos,
        handler: rutas({
          'GET /me/sessions': (o) async => json(200, {'sessions': []}),
          'PUT /me/gamification/streak-goal': (o) async =>
              throw DioException.connectionError(
                requestOptions: o,
                reason: 'sin red',
              ),
        }),
      );
      await abrirDialogo(tester);
      await tocar(tester, find.byKey(const Key('meta-guardar')));

      expect(find.byKey(const Key('meta-error')), findsOneWidget);
      expect(find.textContaining('necesita conexión'), findsOneWidget);
      await tocar(tester, find.byKey(const Key('meta-cancelar')));
      expect(find.byKey(const Key('meta-de-manana')), findsNothing);
      expect(_total(tester, 'meta-de-hoy'), 'Meta diaria: 1 copa');
    });
  });
}
