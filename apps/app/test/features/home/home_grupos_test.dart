import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_harness.dart';
import '../../support/fakes.dart';

void main() {
  testWidgets('la pestaña Grupos abre la lista de grupos', (tester) async {
    await montarApp(tester, usuario: usuarioEjemplo());
    await irAPestana(tester, 'Grupos', asentar: false);
    await tester.pump(const Duration(milliseconds: 500));
    // Título de la barra de la pantalla de grupos.
    expect(
      find.descendant(of: find.byType(AppBar), matching: find.text('Grupos')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('pantalla-calendario')).hitTestable(),
      findsNothing,
    );
  });
}
