@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/features/templates/templates_screen.dart';

import '../support/fake_tasks_repo.dart';
import 'laminas.dart';

/// Plantillas en compacto (lámina 6), en claro y oscuro. Referencias generadas
/// en Linux con `scripts/goldens.sh`.
void main() {
  for (final (nombre, tema) in [
    ('claro', temaClaro()),
    ('oscuro', temaOscuro()),
  ]) {
    testWidgets('plantillas, $nombre', (tester) async {
      // Sombras de verdad (en los tests se dibujan como un borde negro).
      debugDisableShadows = false;
      await montarVista(
        tester,
        pantalla: const TemplatesScreen(),
        tamano: const Size(400, 860),
        tema: tema,
        // 10:15 en Madrid.
        reloj: () => DateTime.utc(2026, 12, 9, 9, 15),
        grupos: gruposLamina,
        preparar: laminaPlantillas,
        overrides: sincronizado,
      );
      await expectLater(
        find.byType(TemplatesScreen),
        matchesGoldenFile('referencias/plantillas_$nombre.png'),
      );
      debugDisableShadows = true;
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }
}
