// Gráfico de barras de copas (spec 007, T017; research R12): escala del eje, alturas relativas,
// provisionales, semántica por barra, vista mensual con semanas parciales y vista anual, con
// navegación y filtro de grupo. Los datos de tres años son las láminas (`sembrarCopasLamina`).
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/features/stats/cup_bar_chart.dart';
import 'package:taskillo/features/stats/stats_providers.dart';
import 'package:taskillo/features/stats/stats_queries.dart';

import '../../goldens/laminas.dart';
import '../../support/copas.dart';
import '../../support/stats_harness.dart';

CupStats _s(int cups, {int? completed, int? confirmed}) => CupStats(
  cups: cups,
  completed: completed ?? cups,
  confirmedCups: confirmed ?? cups,
  provisional: (confirmed ?? cups) < cups,
);

CupBar _b(String etiqueta, CupStats s) =>
    CupBar(label: etiqueta, semantics: '$etiqueta: ${s.cups}', stats: s);

/// Los rectángulos de todos los textos del gráfico.
List<Rect> _textos(WidgetTester tester) => [
  for (final e
      in find
          .descendant(of: find.byType(CupBarChart), matching: find.byType(Text))
          .evaluate())
    tester.getRect(find.byWidget(e.widget)),
];

/// Ningún texto se pisa con otro ni se sale de la pantalla.
void _sinSolapes(WidgetTester tester, Size pantalla) {
  final r = _textos(tester);
  for (final x in r) {
    expect(x.left, greaterThanOrEqualTo(-0.5));
    expect(x.right, lessThanOrEqualTo(pantalla.width + 0.5));
  }
  for (var i = 0; i < r.length; i++) {
    for (var j = i + 1; j < r.length; j++) {
      expect(
        r[i].deflate(0.5).overlaps(r[j].deflate(0.5)),
        isFalse,
        reason: 'los textos ${r[i]} y ${r[j]} se pisan',
      );
    }
  }
}

/// Las copas de cada fila de semana de la vista mensual, en orden.
List<int> _copasPorSemana(WidgetTester tester) => [
  for (final e in find.byWidgetPredicate((w) {
    final k = w.key;
    return k is ValueKey<String> && k.value.startsWith('semana-');
  }).evaluate())
    int.parse(
      RegExp(r'(\d+) copas?')
          .firstMatch(
            tester
                .widgetList<Text>(
                  find.descendant(
                    of: find.byWidget(e.widget),
                    matching: find.byType(Text),
                  ),
                )
                .last
                .data!,
          )!
          .group(1)!,
    ),
];

void main() {
  setUpAll(initTimeZones);

  group('escalaDelEje', () {
    test(
      'sin copas, de 0 a 4; con pocas, de uno en uno; con 20, 0 / 10 / 20',
      () {
        expect(escalaDelEje(0), (4, 1));
        expect(escalaDelEje(1), (1, 1));
        expect(escalaDelEje(3), (3, 1));
        expect(escalaDelEje(4), (4, 2));
        expect(escalaDelEje(7), (10, 5));
        expect(escalaDelEje(20), (20, 10));
        expect(escalaDelEje(21), (30, 10));
        expect(escalaDelEje(95), (100, 50));
      },
    );

    test('a lo sumo cuatro marcas y el tope cubre el máximo', () {
      for (var m = 1; m <= 700; m++) {
        final (tope, paso) = escalaDelEje(m);
        expect(tope, greaterThanOrEqualTo(m));
        expect(tope % paso, 0);
        expect(tope ~/ paso, lessThanOrEqualTo(3), reason: 'máximo $m');
      }
    });
  });

  group('CupBarChart', () {
    final ahora = DateTime.utc(2026, 12, 15, 11);

    Future<void> montar(
      WidgetTester tester,
      List<CupBar> barras, {
      Size tamano = const Size(400, 900),
      double letra = 1,
    }) async {
      final db = baseEnMemoria();
      addTearDown(db.close);
      await montarEstadisticas(
        tester,
        CupBarChart(bars: barras),
        db: db,
        ahora: ahora,
        tamano: tamano,
        letra: letra,
      );
    }

    testWidgets('las barras son proporcionales a las copas', (tester) async {
      await montar(tester, [_b('a', _s(5)), _b('b', _s(10)), _b('c', _s(20))]);

      final alturas = [
        for (var i = 0; i < 3; i++)
          tester
              .getSize(find.byKey(const Key('barra-confirmada')).at(i))
              .height,
      ];
      // El eje llega a 20: la barra de 20 ocupa los 160 dp del gráfico.
      expect(alturas, [40, 80, 160]);
      expect(find.text('0'), findsOneWidget);
      expect(find.text('10'), findsWidgets);
      expect(find.text('20'), findsWidgets);
    });

    testWidgets('un día sin copas no pinta barra', (tester) async {
      await montar(tester, [_b('a', _s(0)), _b('b', _s(2))]);

      expect(find.byKey(const Key('barra-confirmada')), findsOneWidget);
      expect(find.byKey(const Key('barra-pendiente')), findsNothing);
    });

    testWidgets('la parte provisional va al 50 % con borde y su leyenda', (
      tester,
    ) async {
      await montar(tester, [
        _b('a', _s(4, confirmed: 3)),
        _b('b', _s(2)),
        _b('c', _s(8)),
      ]);

      final pendiente = tester.widget<Container>(
        find.byKey(const Key('barra-pendiente')),
      );
      final deco = pendiente.decoration! as BoxDecoration;
      expect(deco.color!.a, closeTo(0.5, 0.01));
      expect(deco.border, isNotNull);
      // Escala 0 / 5 / 10: una copa pendiente de 10 son 16 dp.
      expect(
        tester.getSize(find.byKey(const Key('barra-pendiente'))).height,
        16,
      );
      expect(
        tester.getSize(find.byKey(const Key('barra-confirmada')).first).height,
        48,
      );
      expect(find.byKey(const Key('leyenda-pendientes')), findsOneWidget);
      expect(find.text('Pendientes de confirmar'), findsOneWidget);
    });

    testWidgets('sin provisionales no hay leyenda', (tester) async {
      await montar(tester, [_b('a', _s(4)), _b('b', _s(2))]);

      expect(find.byKey(const Key('leyenda-pendientes')), findsNothing);
    });

    testWidgets('cada barra tiene su etiqueta para el lector de pantalla', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      await montar(tester, [
        CupBar(
          label: '15',
          semantics: semanticaDeBarra('15 de diciembre', _s(4, completed: 5)),
          stats: _s(4, completed: 5),
        ),
        CupBar(
          label: '16',
          semantics: semanticaDeBarra(
            '16 de diciembre',
            _s(2, completed: 2, confirmed: 1),
          ),
          stats: _s(2, confirmed: 1),
        ),
        CupBar(
          label: '17',
          semantics: semanticaDeBarra('17 de diciembre', CupStats.zero),
          stats: CupStats.zero,
        ),
      ]);

      expect(
        find.bySemanticsLabel('15 de diciembre: 4 copas, 5 completadas'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(
          '16 de diciembre: 2 copas, 2 completadas, pendiente de confirmar',
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('17 de diciembre: sin copas'),
        findsOneWidget,
      );
      semantica.dispose();
    });
  });

  group('con tres años de datos (láminas)', () {
    // Miércoles 9 de diciembre de 2026, 10:15 en Madrid.
    final ahora = relojLamina();

    Future<ProviderContainer> montar(
      WidgetTester tester, {
      Size tamano = const Size(400, 1400),
      double letra = 1,
      Brightness brillo = Brightness.light,
    }) async {
      final db = baseEnMemoria();
      addTearDown(db.close);
      await sembrarCopasLamina(db);
      return montarEstadisticas(
        tester,
        const CupsChartSection(),
        db: db,
        ahora: ahora,
        tamano: tamano,
        letra: letra,
        brillo: brillo,
      );
    }

    testWidgets(
      'mes en curso: título, 31 barras, 20 copas en un día y totales',
      (tester) async {
        final semantica = tester.ensureSemantics();
        await montar(tester);

        expect(find.text('Diciembre de 2026'), findsOneWidget);
        // El día de 20 copas con dos completadas sobre el tope.
        expect(
          find.bySemanticsLabel('3 de diciembre: 20 copas, 22 completadas'),
          findsOneWidget,
        );
        // Hoy tiene una copa provisional.
        expect(
          find.bySemanticsLabel(
            '9 de diciembre: 1 copa, 1 completada, pendiente de confirmar',
          ),
          findsOneWidget,
        );
        // Días futuros: sin copas.
        expect(
          find.bySemanticsLabel('31 de diciembre: sin copas'),
          findsOneWidget,
        );
        // Los 31 días son 31 barras con etiqueta.
        expect(
          find.bySemanticsLabel(RegExp(r'^\d+ de diciembre: ')),
          findsNWidgets(31),
        );
        // Etiquetas de eje: el 1 y los múltiplos de 5.
        for (final d in ['1', '5', '15', '25', '30']) {
          expect(find.text(d), findsOneWidget, reason: 'etiqueta del día $d');
        }
        expect(find.text('3'), findsNothing);
        // Eje a 20 copas: 0, 10 y 20 (el 10 y el 20 también son días).
        expect(find.text('0'), findsOneWidget);
        expect(find.text('10'), findsNWidgets(2));
        expect(find.text('20'), findsNWidgets(2));
        // Leyenda por la barra provisional.
        expect(find.byKey(const Key('leyenda-pendientes')), findsOneWidget);
        semantica.dispose();
      },
    );

    testWidgets(
      'las semanas del mes son parciales en los bordes y suman el total',
      (tester) async {
        await montar(tester);

        // Diciembre de 2026 empieza en martes y acaba en jueves.
        for (final rango in [
          '1–6 dic',
          '7–13 dic',
          '14–20 dic',
          '21–27 dic',
          '28–31 dic',
        ]) {
          expect(find.text(rango), findsOneWidget, reason: rango);
        }
        final porSemana = _copasPorSemana(tester);
        expect(porSemana, hasLength(5));
        final total = int.parse(
          RegExp(r'(\d+) copas')
              .firstMatch(
                tester
                    .widget<Text>(find.byKey(const Key('total-del-mes')))
                    .data!,
              )!
              .group(1)!,
        );
        expect(porSemana.fold(0, (a, b) => a + b), total);
        // La última semana no ha empezado (hoy es el 9): 0 copas.
        expect(porSemana.last, 0);
        expect(porSemana.first, greaterThan(0));
      },
    );

    testWidgets(
      'a 360 dp con la letra al 130 % no hay desbordes ni textos que se pisen',
      (tester) async {
        await montar(tester, tamano: const Size(360, 1500), letra: 1.3);

        expect(tester.takeException(), isNull);
        _sinSolapes(tester, const Size(360, 1500));
      },
    );

    testWidgets(
      'mes sin datos (febrero de 2024): barras vacías, ejes y total a cero',
      (tester) async {
        final semantica = tester.ensureSemantics();
        final c = await montar(
          tester,
          tamano: const Size(360, 1500),
          letra: 1.3,
        );
        // De diciembre de 2026 a febrero de 2024: 34 meses atrás.
        for (var i = 0; i < 34; i++) {
          c.read(statsMonthAnchorProvider.notifier).previous();
        }
        await tester.pumpAndSettle();

        expect(find.text('Febrero de 2024'), findsOneWidget);
        expect(
          find.bySemanticsLabel(RegExp(r'^\d+ de febrero: ')),
          findsNWidgets(29),
        );
        expect(
          find.bySemanticsLabel('29 de febrero: sin copas'),
          findsOneWidget,
        );
        expect(find.byKey(const Key('barra-confirmada')), findsNothing);
        // Eje por defecto sin copas: de 0 a 4.
        expect(find.text('4'), findsOneWidget);
        expect(
          tester.widget<Text>(find.byKey(const Key('total-del-mes'))).data,
          'Total del mes · 0 copas · 0 completadas',
        );
        expect(find.byKey(const Key('leyenda-pendientes')), findsNothing);
        expect(tester.takeException(), isNull);
        _sinSolapes(tester, const Size(360, 1500));
        semantica.dispose();
      },
    );

    testWidgets('mes anterior y siguiente, sin pasar del mes actual', (
      tester,
    ) async {
      await montar(tester);
      IconButton boton(String clave) =>
          tester.widget<IconButton>(find.byKey(Key(clave)));

      expect(boton('periodo-siguiente').onPressed, isNull);
      await tester.tap(find.byKey(const Key('periodo-anterior')));
      await tester.pumpAndSettle();
      expect(find.text('Noviembre de 2026'), findsOneWidget);
      expect(boton('periodo-siguiente').onPressed, isNotNull);
      // Noviembre de 2026: 30 barras y semanas 1–1 nov (domingo) hasta 30 nov.
      expect(find.text('1 nov'), findsOneWidget);
      expect(find.text('30 nov'), findsOneWidget);
      await tester.tap(find.byKey(const Key('periodo-siguiente')));
      await tester.pumpAndSettle();
      expect(find.text('Diciembre de 2026'), findsOneWidget);
      expect(boton('periodo-siguiente').onPressed, isNull);
    });

    testWidgets(
      'el cambio de año de enero a diciembre pasa por el mes anterior',
      (tester) async {
        final c = await montar(tester);
        for (var i = 0; i < 11; i++) {
          c.read(statsMonthAnchorProvider.notifier).previous();
        }
        await tester.pumpAndSettle();
        expect(find.text('Enero de 2026'), findsOneWidget);
        await tester.tap(find.byKey(const Key('periodo-anterior')));
        await tester.pumpAndSettle();
        expect(find.text('Diciembre de 2025'), findsOneWidget);
      },
    );

    testWidgets('año: doce barras, tres letras si caben y total del año', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      final c = await montar(tester, tamano: const Size(900, 1000));
      c.read(statsChartModeProvider.notifier).set(StatsChartMode.year);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('grafico-anual')), findsOneWidget);
      expect(find.text('2026'), findsOneWidget);
      for (final m in [
        'ene',
        'feb',
        'mar',
        'abr',
        'may',
        'jun',
        'jul',
        'ago',
        'sep',
        'oct',
        'nov',
        'dic',
      ]) {
        expect(find.text(m), findsOneWidget, reason: m);
      }
      expect(
        find.bySemanticsLabel(RegExp(r'^[A-Z][a-zé]+: ')),
        findsNWidgets(12),
      );
      // Diciembre tiene la copa provisional de hoy.
      expect(
        find.bySemanticsLabel(RegExp(r'^Diciembre: .*pendiente de confirmar$')),
        findsOneWidget,
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('total-del-anio'))).data,
        startsWith('Total del año · '),
      );
      expect(
        find.byKey(const Key('periodo-siguiente')).evaluate().isNotEmpty,
        isTrue,
      );
      expect(
        tester
            .widget<IconButton>(find.byKey(const Key('periodo-siguiente')))
            .onPressed,
        isNull,
      );
      expect(tester.takeException(), isNull);
      _sinSolapes(tester, const Size(900, 1000));
      semantica.dispose();
    });

    testWidgets(
      'año a 360 dp con la letra al 130 %: iniciales de los meses, sin solapes',
      (tester) async {
        final c = await montar(
          tester,
          tamano: const Size(360, 1200),
          letra: 1.3,
        );
        c.read(statsChartModeProvider.notifier).set(StatsChartMode.year);
        await tester.pumpAndSettle();

        expect(find.text('ene'), findsNothing);
        expect(find.text('E'), findsOneWidget);
        expect(find.text('D'), findsOneWidget);
        expect(tester.takeException(), isNull);
        _sinSolapes(tester, const Size(360, 1200));
      },
    );

    testWidgets(
      'años anteriores: el primer año solo tiene diciembre, y no pasa del actual',
      (tester) async {
        final semantica = tester.ensureSemantics();
        final c = await montar(tester, tamano: const Size(900, 1000));
        c.read(statsChartModeProvider.notifier).set(StatsChartMode.year);
        await tester.pumpAndSettle();
        for (var i = 0; i < 3; i++) {
          await tester.tap(find.byKey(const Key('periodo-anterior')));
          await tester.pumpAndSettle();
        }

        expect(find.text('2023'), findsOneWidget);
        // Los datos empiezan el 10 de diciembre de 2023: once meses vacíos.
        expect(
          find.bySemanticsLabel(RegExp(r': sin copas$')),
          findsNWidgets(11),
        );
        expect(
          find.bySemanticsLabel(RegExp(r'^Diciembre: \d+ copas')),
          findsOneWidget,
        );
        // Año con el mes de febrero a cero y el resto con datos.
        await tester.tap(find.byKey(const Key('periodo-siguiente')));
        await tester.pumpAndSettle();
        expect(find.text('2024'), findsOneWidget);
        expect(find.bySemanticsLabel('Febrero: sin copas'), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp(r': sin copas$')), findsOneWidget);
        semantica.dispose();
      },
    );

    testWidgets('tema oscuro: sin excepciones', (tester) async {
      await montar(
        tester,
        tamano: const Size(360, 1500),
        letra: 1.3,
        brillo: Brightness.dark,
      );

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('grafico-mensual')), findsOneWidget);
    });
  });

  group('filtro por grupo', () {
    testWidgets(
      'mes y año siguen el filtro; "Sin grupo" incluye tarea borrada',
      (tester) async {
        final db = baseEnMemoria();
        addTearDown(db.close);
        await db.batch((b) {
          b.insertAll(db.taskGroups, [
            TaskGroupsCompanion.insert(
              id: 'casa',
              name: 'Casa',
              colorHex: '#168F3F',
              sortOrder: 0,
            ),
          ]);
          b.insertAll(db.tasks, [
            TasksCompanion.insert(
              id: 'tc',
              title: 'tc',
              groupId: const Value('casa'),
            ),
            TasksCompanion.insert(id: 'tl', title: 'tl'),
          ]);
        });
        await sembrarCompletado(db, '2026-12-01', taskId: 'tc');
        await sembrarCompletado(db, '2026-12-02', taskId: 'tc');
        await sembrarCompletado(db, '2026-12-02', taskId: 'tl');
        await sembrarCompletado(db, '2026-12-03', taskId: 'borrada');
        await sembrarCompletado(db, '2026-05-03', taskId: 'tc');
        final c = await montarEstadisticas(
          tester,
          const CupsChartSection(),
          db: db,
          ahora: DateTime.utc(2026, 12, 15, 11),
        );
        Text total(String clave) => tester.widget<Text>(find.byKey(Key(clave)));

        expect(
          total('total-del-mes').data,
          'Total del mes · 4 copas · 4 completadas',
        );
        c.read(statsGroupFilterProvider.notifier).set(const OneGroup('casa'));
        await tester.pumpAndSettle();
        expect(
          total('total-del-mes').data,
          'Total del mes · 2 copas · 2 completadas',
        );
        c.read(statsGroupFilterProvider.notifier).set(const NoGroup());
        await tester.pumpAndSettle();
        expect(
          total('total-del-mes').data,
          'Total del mes · 2 copas · 2 completadas',
        );

        c.read(statsChartModeProvider.notifier).set(StatsChartMode.year);
        c.read(statsGroupFilterProvider.notifier).set(const OneGroup('casa'));
        await tester.pumpAndSettle();
        expect(
          total('total-del-anio').data,
          'Total del año · 3 copas · 3 completadas',
        );
        c.read(statsGroupFilterProvider.notifier).set(const AllGroups());
        await tester.pumpAndSettle();
        expect(
          total('total-del-anio').data,
          'Total del año · 5 copas · 5 completadas',
        );
      },
    );
  });
}
