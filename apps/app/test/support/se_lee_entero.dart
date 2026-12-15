import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// El párrafo se lee entero: sin líneas de más, sin alto ni ancho recortados, sin
/// partir un número ni una palabra y con al menos 11 sp reales. Con [unaLinea],
/// además, en una sola línea.
void seLeeEntero(
  WidgetTester tester,
  Finder parrafo, {
  required bool unaLinea,
}) {
  final p = tester.renderObject<RenderParagraph>(parrafo);
  final texto = p.text.toPlainText();
  expect(p.didExceedMaxLines, isFalse, reason: '"$texto" excede líneas');
  expect(
    p.size.height,
    greaterThanOrEqualTo(p.getMinIntrinsicHeight(p.size.width) - 0.5),
    reason: '"$texto" recortado en alto',
  );
  if (unaLinea) {
    expect(
      p.size.width,
      greaterThanOrEqualTo(p.getMaxIntrinsicWidth(double.infinity) - 0.5),
      reason: '"$texto" no cabe en una línea',
    );
  }
  for (final palabra in RegExp(r'[^ ]+').allMatches(texto)) {
    final cajas = p.getBoxesForSelection(
      TextSelection(baseOffset: palabra.start, extentOffset: palabra.end),
    );
    expect(
      {for (final c in cajas) c.top.round()},
      hasLength(1),
      reason: '"${palabra[0]}" partido en "$texto"',
    );
  }
  final escala = tester.getRect(parrafo).width / p.size.width;
  final fuente = p.textScaler.scale(p.text.style!.fontSize!) * escala;
  expect(fuente, greaterThanOrEqualTo(11), reason: '"$texto" ilegible');
}
