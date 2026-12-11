@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/features/schedule/day_screen.dart';

import '../support/fake_tasks_repo.dart';
import 'laminas.dart';

/// Las tareas de la lámina 8: las de la 6 y "Repasar TypeScript" sin hora.
void _laminaOcho(FakeTasksRepo r) {
  laminaSeis(r);
  r.anadir('t', 'Repasar TypeScript', fecha: hoyLamina, grupo: 'estudios');
}

/// Cuadrante en compacto (lámina 8), en claro y oscuro. Referencias generadas en
/// Linux con `scripts/goldens.sh`.
void main() {
  for (final (nombre, tema) in [
    ('claro', temaClaro()),
    ('oscuro', temaOscuro()),
  ]) {
    testWidgets('día en compacto, $nombre', (tester) async {
      // Sombras de verdad (en los tests se dibujan como un borde negro).
      debugDisableShadows = false;
      await montarVista(
        tester,
        pantalla: const DayScreen(),
        tamano: const Size(400, 860),
        tema: tema,
        // 10:15 en Madrid.
        reloj: () => DateTime.utc(2026, 12, 9, 9, 15),
        grupos: gruposLamina,
        preparar: _laminaOcho,
        overrides: sincronizado,
      );
      await expectLater(
        find.byType(DayScreen),
        matchesGoldenFile('referencias/cuadrante_dia_$nombre.png'),
      );
      debugDisableShadows = true;
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }

  testWidgets('semana en compacto (lámina 8), claro', (tester) async {
    debugDisableShadows = false;
    await montarVista(
      tester,
      pantalla: const DayScreen(),
      tamano: const Size(400, 860),
      tema: temaClaro(),
      reloj: () => DateTime.utc(2026, 12, 9, 9, 15),
      grupos: gruposLamina,
      preparar: laminaTrece,
      overrides: sincronizado,
    );
    await tester.tap(find.text('Semana'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(DayScreen),
      matchesGoldenFile('referencias/cuadrante_semana_compacto_claro.png'),
    );
    debugDisableShadows = true;
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('semana en amplio (lámina 13), claro', (tester) async {
    debugDisableShadows = false;
    await montarVista(
      tester,
      ramas: const {
        '/': SizedBox(),
        '/cuadrante': DayScreen(),
        '/grupos': SizedBox(),
        '/social': SizedBox(),
        '/perfil': SizedBox(),
      },
      inicial: '/cuadrante',
      tamano: const Size(1280, 800),
      tema: temaClaro(),
      reloj: () => DateTime.utc(2026, 12, 9, 9, 15),
      grupos: gruposLamina,
      preparar: laminaTrece,
      overrides: sincronizado,
    );
    await tester.tap(find.text('Semana'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('referencias/cuadrante_semana_amplio_claro.png'),
    );
    debugDisableShadows = true;
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
