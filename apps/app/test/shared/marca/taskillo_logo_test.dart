import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/shared/marca/taskillo_logo.dart';

void main() {
  Future<void> montar(WidgetTester tester, Widget logo) => tester.pumpWidget(
    MaterialApp(home: Scaffold(body: Center(child: logo))),
  );

  testWidgets('pinta con el CustomPainter y respeta el tamaño', (tester) async {
    await montar(tester, const TaskilloLogo(size: 64));
    final pintor = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is TaskilloLogoPainter,
    );
    expect(pintor, findsOneWidget);
    expect(tester.getSize(pintor), const Size(64, 64));
  });

  testWidgets('se anuncia como imagen "Taskillo"', (tester) async {
    final semantica = tester.ensureSemantics();
    await montar(tester, const TaskilloLogo());
    expect(
      tester.getSemantics(find.byType(TaskilloLogo)),
      matchesSemantics(label: 'Taskillo', isImage: true),
    );
    semantica.dispose();
  });

  testWidgets('variante monocroma: un solo color, sin degradado', (
    tester,
  ) async {
    await montar(tester, const TaskilloLogo(color: Color(0xFFFFFFFF)));
    final w = tester.widget<CustomPaint>(
      find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is TaskilloLogoPainter,
      ),
    );
    expect((w.painter! as TaskilloLogoPainter).color, const Color(0xFFFFFFFF));
  });

  test('los trazados ocupan lo mismo que en logo.svg', () {
    // La T va de x 22 a 72 y de y 30 a 70 (sus puntos M y L).
    expect(TaskilloLogoPainter.trazadoT().getBounds(),
        const Rect.fromLTRB(22, 30, 72, 70));
    // La marca pasa por sus puntos extremos (los arcos la abomban un poco).
    final marca = TaskilloLogoPainter.trazadoMarca().getBounds();
    expect(marca.left, lessThanOrEqualTo(29.979));
    expect(marca.top, lessThanOrEqualTo(42.408));
    expect(marca.right, greaterThanOrEqualTo(79.518));
    expect(marca.bottom, greaterThanOrEqualTo(77.868));
    // Todo cabe en el viewBox 13.25 16.5 72 72.
    const vista = Rect.fromLTWH(13.25, 16.5, 72, 72);
    expect(vista.contains(marca.topLeft) && vista.contains(marca.bottomRight),
        isTrue);
  });

  test('assets/marca/logo.svg es la copia exacta del original de la marca', () {
    final copia = File('assets/marca/logo.svg').readAsBytesSync();
    final original =
        File('../../specs/005-diseno-interfaz/marca/logo.svg').readAsBytesSync();
    expect(copia, original);
  });
}
