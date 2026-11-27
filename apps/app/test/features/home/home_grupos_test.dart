import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';
import '../../support/fakes.dart';

void main() {
  testWidgets('el inicio tiene un acceso a la lista de grupos', (tester) async {
    await montarApp(tester, usuario: usuarioEjemplo());
    await tester.tap(find.byTooltip('Grupos'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    // Título de la barra de la pantalla de grupos.
    expect(find.text('Grupos'), findsOneWidget);
    expect(find.text('Hola, Ana'), findsNothing);
  });
}
