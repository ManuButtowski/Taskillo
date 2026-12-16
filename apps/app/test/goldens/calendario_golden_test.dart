@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/features/schedule/calendar_screen.dart';
import 'package:taskillo/features/schedule/undated_screen.dart';

import '../support/fake_tasks_repo.dart';
import 'laminas.dart';

/// Calendario en compacto (lámina 6): semana con la lista de hoy y mes con un
/// domingo sin tareas ("Día libre"), en claro y oscuro. Referencias generadas en
/// Linux con `scripts/goldens.sh`.
void main() {
  for (final (nombre, tema) in [
    ('claro', temaClaro()),
    ('oscuro', temaOscuro()),
  ]) {
    testWidgets('semana con la lista de hoy, $nombre', (tester) async {
      // Sombras de verdad (en los tests se dibujan como un borde negro).
      debugDisableShadows = false;
      await montarVista(
        tester,
        pantalla: const CalendarScreen(),
        tamano: const Size(400, 860),
        tema: tema,
        // 10:15 en Madrid.
        reloj: () => DateTime.utc(2026, 12, 9, 9, 15),
        grupos: gruposLamina,
        preparar: laminaSeis,
        overrides: [...sincronizado, ...copasLamina],
      );
      await expectLater(
        find.byType(CalendarScreen),
        matchesGoldenFile('referencias/calendario_semana_$nombre.png'),
      );
      debugDisableShadows = true;
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('mes con "Día libre", $nombre', (tester) async {
      // Sombras de verdad (en los tests se dibujan como un borde negro).
      debugDisableShadows = false;
      await montarVista(
        tester,
        pantalla: const CalendarScreen(),
        tamano: const Size(400, 860),
        tema: tema,
        reloj: () => DateTime.utc(2026, 12, 9, 9, 15),
        grupos: gruposLamina,
        preparar: laminaSeis,
        overrides: sincronizado,
      );
      await tester.tap(find.text('Mes'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dia-2026-12-13')));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(CalendarScreen),
        matchesGoldenFile('referencias/calendario_mes_$nombre.png'),
      );
      debugDisableShadows = true;
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('hoja de detalle, $nombre', (tester) async {
      // Sombras de verdad (en los tests se dibujan como un borde negro).
      debugDisableShadows = false;
      await montarVista(
        tester,
        pantalla: const CalendarScreen(),
        tamano: const Size(400, 860),
        tema: tema,
        reloj: () => DateTime.utc(2026, 12, 9, 9, 15),
        grupos: gruposLamina,
        preparar: laminaSeis,
        overrides: sincronizado,
      );
      await tester.tap(find.text('Revisar API del backend'));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(CalendarScreen),
        matchesGoldenFile('referencias/detalle_hoja_$nombre.png'),
      );
      debugDisableShadows = true;
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });

    // Spec 007: la ficha de una tarea hecha con su copa confirmada.
    testWidgets('hoja de detalle con copa, $nombre', (tester) async {
      debugDisableShadows = false;
      await montarVista(
        tester,
        pantalla: const CalendarScreen(),
        tamano: const Size(400, 860),
        tema: tema,
        reloj: () => DateTime.utc(2026, 12, 9, 9, 15),
        grupos: gruposLamina,
        preparar: laminaSeis,
        overrides: [...sincronizado, ...copasLamina],
      );
      await tester.tap(find.text('Reunión de equipo'));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(CalendarScreen),
        matchesGoldenFile('referencias/detalle_copa_$nombre.png'),
      );
      debugDisableShadows = true;
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }

  testWidgets('amplio con el detalle al lado (lámina 12), claro', (
    tester,
  ) async {
    await montarVista(
      tester,
      ramas: const {
        '/': CalendarScreen(),
        '/cuadrante': SizedBox(),
        '/grupos': SizedBox(),
        '/social': SizedBox(),
        '/perfil': SizedBox(),
      },
      tamano: const Size(1280, 800),
      tema: temaClaro(),
      reloj: () => DateTime.utc(2026, 12, 9, 9, 15),
      grupos: gruposLamina,
      preparar: laminaSeis,
      overrides: [...sincronizado, ...copasLamina],
    );
    await tester.tap(find.text('Mes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Revisar API del backend'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('referencias/calendario_amplio_claro.png'),
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('Sin fecha en compacto (lámina 6), claro', (tester) async {
    debugDisableShadows = false;
    await montarVista(
      tester,
      pantalla: const CalendarScreen(),
      sinFecha: const UndatedScreen(),
      tamano: const Size(400, 860),
      tema: temaClaro(),
      reloj: () => DateTime.utc(2026, 12, 9, 9, 15),
      grupos: gruposLamina,
      overrides: sincronizado,
      preparar: (r) {
        r.anadir('a', 'Actualizar la documentación', grupo: 'trabajo');
        r.anadir('b', 'Cambiar el filtro del agua', grupo: 'casa');
        r.anadir('c', 'Comprar regalo de cumpleaños');
        r.anadir('d', 'Leer apuntes de arquitectura', grupo: 'estudios');
      },
    );
    await tester.tap(find.byKey(const Key('atajo-sin-fecha')));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(UndatedScreen),
      matchesGoldenFile('referencias/sin_fecha_compacto.png'),
    );
    debugDisableShadows = true;
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
