import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';
import '../../support/fakes.dart';

void main() {
  testWidgets('la barra superior del Calendario (inicio) muestra el indicador de sincronización',
      (tester) async {
    await montarApp(tester, usuario: usuarioEjemplo());
    expect(find.byKey(const Key('pantalla-calendario')), findsOneWidget);
    expect(find.byKey(const Key('sync-indicator')), findsOneWidget);
  });
}
