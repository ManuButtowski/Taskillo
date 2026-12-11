// T019: Cuadrante en amplio (FR-014; lámina 13) y estado al cambiar de pestaña (SC-003).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/features/schedule/calendar_screen.dart';
import 'package:taskillo/features/schedule/day_screen.dart';
import 'package:taskillo/features/schedule/day_timeline.dart';
import 'package:taskillo/features/schedule/schedule_providers.dart';

import '../../goldens/laminas.dart';
import '../../support/fake_tasks_repo.dart';

final _hoy = hoyLamina; // miércoles 9 de diciembre de 2026

/// 10:15 en Madrid.
DateTime _reloj() => DateTime.utc(2026, 12, 9, 9, 15);

Future<void> _montar(
  WidgetTester tester,
  Size tamano, {
  ScheduleMode modo = ScheduleMode.day,
}) async {
  await montarVista(
    tester,
    pantalla: const DayScreen(),
    preparar: laminaTrece,
    grupos: gruposLamina,
    reloj: _reloj,
    tamano: tamano,
  );
  ProviderScope.containerOf(
    tester.element(find.byType(DayScreen)),
  ).read(scheduleModeProvider.notifier).set(modo);
  await tester.pumpAndSettle();
}

Rect _rect(WidgetTester tester, String clave) =>
    tester.getRect(find.byKey(Key(clave)));

Finder _enLaBarra(String clave) => find.descendant(
  of: find.byType(AppBar),
  matching: find.byKey(Key(clave)),
);

double _desplazamiento(WidgetTester tester, String clave) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byKey(Key(clave)),
            matching: find.byType(Scrollable),
          )
          .first,
    )
    .position
    .pixels;

void main() {
  group('amplio, 1280 dp (lámina 13)', () {
    for (final (modo, eje) in [
      (ScheduleMode.day, 'cuadrante-eje'),
      (ScheduleMode.week, 'semana-eje'),
    ]) {
      pruebaDeVista('${modo.name}: bandeja "Sin hora" a la izquierda con '
          'título y ayuda', (tester) async {
        await _montar(tester, const Size(1280, 900), modo: modo);
        final bandeja = _rect(tester, 'bandeja-sin-hora');
        expect(bandeja.right, lessThan(_rect(tester, eje).left));
        expect(bandeja.top, lessThan(_rect(tester, 'cuadrante-scroll').top + 100));
        expect(find.text('Sin hora'), findsOneWidget);
        expect(
          find.text('Arrastra una tarea a una franja para darle hora.'),
          findsOneWidget,
        );
        expect(find.byKey(const Key('sinhora-s1')), findsOneWidget);
        expect(find.byKey(const Key('sinhora-s2')), findsOneWidget);
      });
    }

    pruebaDeVista('periodo y modo en la barra superior', (tester) async {
      await _montar(tester, const Size(1280, 900), modo: ScheduleMode.week);
      expect(_enLaBarra('cuadrante-modo'), findsOneWidget);
      expect(_enLaBarra('cuadrante-anterior'), findsOneWidget);
      expect(_enLaBarra('cuadrante-siguiente'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('7 – 13 de diciembre de 2026'),
        ),
        findsOneWidget,
      );
      await tester.tap(_enLaBarra('cuadrante-siguiente'));
      await tester.pumpAndSettle();
      expect(find.text('14 – 20 de diciembre de 2026'), findsOneWidget);
      await tester.tap(
        find.descendant(of: find.byType(AppBar), matching: find.text('Día')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Miércoles, 16 de diciembre'), findsOneWidget);
    });

    pruebaDeVista('tocar un bloque abre el detalle como panel lateral', (
      tester,
    ) async {
      await _montar(tester, const Size(1280, 900), modo: ScheduleMode.week);
      await tester.tap(find.byKey(Key('bloque-h-${_hoy.addDays(1)}')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('detalle-panel')), findsOneWidget);
      expect(find.byKey(const Key('detalle-hoja')), findsNothing);
      final panel = _rect(tester, 'detalle-panel');
      expect(panel.right, closeTo(1280, 1));
      // El panel queda al lado: el eje sigue visible a su izquierda.
      expect(_rect(tester, 'semana-eje').right, lessThanOrEqualTo(panel.left + 1));
    });
  });

  group('compacto, 400 dp', () {
    pruebaDeVista('Día: bandeja arriba, con periodo y modo en el cuerpo', (
      tester,
    ) async {
      await _montar(tester, const Size(400, 900));
      final bandeja = _rect(tester, 'bandeja-sin-hora');
      expect(
        bandeja.bottom,
        lessThanOrEqualTo(_rect(tester, 'cuadrante-scroll').top),
      );
      expect(bandeja.width, greaterThan(360));
      expect(_enLaBarra('cuadrante-modo'), findsNothing);
      expect(find.byKey(const Key('cuadrante-modo')), findsOneWidget);
      expect(find.text('SIN HORA · 2'), findsOneWidget);
    });

    pruebaDeVista('Semana: sin bandeja', (tester) async {
      await _montar(tester, const Size(400, 900), modo: ScheduleMode.week);
      expect(find.byKey(const Key('bandeja-sin-hora')), findsNothing);
      expect(find.byKey(const Key('semana-eje')), findsOneWidget);
    });
  });

  pruebaDeVista('al cambiar de pestaña y volver se conservan día, modo y '
      'desplazamiento del Cuadrante y el de la lista del Calendario (SC-003, '
      'pantallas reales)', (tester) async {
    await montarVista(
      tester,
      ramas: const {
        '/': CalendarScreen(),
        '/cuadrante': DayScreen(),
        '/grupos': Center(child: Text('Pantalla grupos')),
      },
      preparar: (r) {
        laminaTrece(r);
        // Lista del Calendario larga, para poder desplazarla.
        for (var i = 0; i < 20; i++) {
          r.anadir('l$i', 'Recado $i', fecha: _hoy, hora: 360 + i * 30);
        }
      },
      grupos: gruposLamina,
      reloj: _reloj,
      tamano: const Size(400, 800),
    );

    Future<void> irA(String destino) async {
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('nav-bar')),
          matching: find.text(destino),
        ),
      );
      await tester.pumpAndSettle();
    }

    // Calendario: desplazar la lista.
    await tester.drag(
      find.byKey(const Key('pantalla-calendario')),
      const Offset(0, -400),
    );
    await tester.pumpAndSettle();
    final listaAntes = _desplazamiento(tester, 'pantalla-calendario');
    expect(listaAntes, greaterThan(0));

    // Cuadrante: día siguiente, Semana y otra hora.
    await irA('Cuadrante');
    await tester.tap(find.byKey(const Key('cuadrante-siguiente')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Semana'));
    await tester.pumpAndSettle();
    final scroll = tester.state<ScrollableState>(
      find.descendant(
        of: find.byKey(const Key('cuadrante-scroll')),
        matching: find.byType(Scrollable),
      ),
    );
    scroll.position.jumpTo(6 * alturaDeHora);
    await tester.pumpAndSettle();

    await irA('Grupos');
    expect(find.text('Pantalla grupos'), findsOneWidget);
    await irA('Cuadrante');
    final c = ProviderScope.containerOf(
      tester.element(find.byType(DayScreen)),
    );
    expect(c.read(viewedDayProvider), _hoy.addDays(1));
    expect(c.read(scheduleModeProvider), ScheduleMode.week);
    expect(find.byKey(const Key('semana-eje')), findsOneWidget);
    expect(
      _desplazamiento(tester, 'cuadrante-scroll'),
      closeTo(6 * alturaDeHora, 1),
    );

    await irA('Calendario');
    expect(
      _desplazamiento(tester, 'pantalla-calendario'),
      closeTo(listaAntes, 1),
    );
  });
}
