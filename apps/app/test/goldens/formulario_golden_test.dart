@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/features/tasks/task_form.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';

import '../support/fake_tasks_repo.dart';
import 'laminas.dart';

/// Formulario de tarea en compacto (lámina 7), arriba y abajo, con la tarea del
/// escenario independiente de US4. Referencias generadas en Linux con
/// `scripts/goldens.sh`.
void main() {
  final valores = TaskValues(
    title: 'Revisar API del backend',
    groupId: 'trabajo',
    startTime: 9 * 60,
    durationMinutes: 120,
    alarmOffsetMinutes: 15,
    recurrenceType: RecurrenceType.weekly,
    recurrenceDays: const [1, 2, 3, 4, 5],
    recurrenceStartDate: hoyLamina,
    notes: 'Revisar los endpoints de sesiones y los errores 401.',
  );

  Future<void> montar(WidgetTester tester, ThemeData tema) async {
    await montarVista(
      tester,
      pantalla: TaskFormScreen(inicial: valores),
      tamano: const Size(400, 860),
      tema: tema,
      reloj: () => DateTime.utc(2026, 12, 9, 9, 15),
      grupos: gruposLamina,
      overrides: sincronizado,
    );
  }

  Future<void> desmontar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  for (final (nombre, tema) in [
    ('claro', temaClaro()),
    ('oscuro', temaOscuro()),
  ]) {
    testWidgets('formulario arriba, $nombre', (tester) async {
      await montar(tester, tema);
      await expectLater(
        find.byType(TaskFormScreen),
        matchesGoldenFile('referencias/formulario_arriba_$nombre.png'),
      );
      await desmontar(tester);
    });
  }

  testWidgets('formulario abajo, claro', (tester) async {
    await montar(tester, temaClaro());
    await tester.scrollUntilVisible(
      find.byKey(const Key('tarea-form-cancelar')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(TaskFormScreen),
      matchesGoldenFile('referencias/formulario_abajo_claro.png'),
    );
    await desmontar(tester);
  });
}
