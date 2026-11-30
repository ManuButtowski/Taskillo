import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_harness.dart';
import '../../support/fakes.dart';

void main() {
  testWidgets('el menú de la barra superior abre la lista de grupos', (
    tester,
  ) async {
    await montarApp(tester, usuario: usuarioEjemplo());
    await elegirDelMenu(tester, 'Grupos', asentar: false);
    await tester.pump(const Duration(milliseconds: 500));
    // Título de la barra de la pantalla de grupos.
    expect(find.text('Grupos'), findsOneWidget);
    expect(find.byKey(const Key('pantalla-hoy')).hitTestable(), findsNothing);
  });
}
