@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/shared/marca/taskillo_logo.dart';

/// Logo a 48 y 128 px sobre blanco y la variante monocroma sobre el fondo del
/// icono de la app. En la revisión de QA se compara a ojo con
/// `specs/005-diseno-interfaz/marca/logo-transparente.png`.
void main() {
  testWidgets('logo a 48 y 128 px y monocromo', (tester) async {
    tester.view.physicalSize = const Size(360, 160);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: ColoredBox(
          key: Key('muestrario'),
          color: Color(0xFFFFFFFF),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(width: 16),
              TaskilloLogo(size: 48),
              SizedBox(width: 16),
              TaskilloLogo(size: 128),
              SizedBox(width: 16),
              ColoredBox(
                color: Color(0xFF0B121F),
                child: TaskilloLogo(size: 128, color: Color(0xFFFFFFFF)),
              ),
            ],
          ),
        ),
      ),
    );
    await expectLater(
      find.byKey(const Key('muestrario')),
      matchesGoldenFile('referencias/logo.png'),
    );
  });
}
