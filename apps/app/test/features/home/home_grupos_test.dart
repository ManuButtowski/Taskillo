import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_harness.dart';
import '../../support/fakes.dart';

void main() {
  testWidgets('desde el inicio se llega a la lista de grupos', (tester) async {
    await montarApp(tester, usuario: usuarioEjemplo());
    await tocar(tester, find.byTooltip('Grupos'));
    expect(find.text('Aún no tienes grupos'), findsOneWidget);
    expect(find.byKey(const Key('sync-indicator')), findsOneWidget);
  });
}
