@Tags(['golden'])
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/features/groups/group_form.dart';
import 'package:taskillo/features/groups/groups_providers.dart';
import 'package:taskillo/features/groups/groups_screen.dart';

import '../support/fake_tasks_repo.dart';
import 'laminas.dart';

/// Grupos (láminas 9 y 14, T026): lista y editor en compacto y los dos juntos
/// en amplio. Referencias generadas en Linux con `scripts/goldens.sh`.
final _cuentas = groupTaskCountsProvider.overrideWithValue(
  const AsyncValue<Map<String?, int>>.data({
    'trabajo': 8,
    'gimnasio': 3,
    'casa': 5,
    'estudios': 4,
    null: 2,
  }),
);

final _ordenados = [...gruposLamina]
  ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

Future<void> _foto(
  WidgetTester tester,
  Widget pantalla,
  Size tamano,
  String nombre,
) async {
  // Sombras de verdad (en los tests se dibujan como un borde negro).
  debugDisableShadows = false;
  await montarVista(
    tester,
    pantalla: pantalla,
    tamano: tamano,
    tema: temaClaro(),
    grupos: _ordenados,
    overrides: [...sincronizado, _cuentas],
  );
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('referencias/$nombre.png'),
  );
  debugDisableShadows = true;
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  testWidgets('Grupos en compacto (lámina 9)', (tester) async {
    await _foto(
      tester,
      const GroupsScreen(),
      const Size(400, 800),
      'grupos_compacto',
    );
  });

  testWidgets('editor de grupo en compacto (lámina 9)', (tester) async {
    await _foto(
      tester,
      GroupFormScreen(grupo: _ordenados.first),
      const Size(400, 860),
      'grupos_editor_compacto',
    );
  });

  testWidgets('Grupos en amplio con el editor al lado (lámina 14)', (
    tester,
  ) async {
    await _foto(
      tester,
      const GroupsScreen(),
      const Size(1280, 720),
      'grupos_amplio',
    );
  });
}
