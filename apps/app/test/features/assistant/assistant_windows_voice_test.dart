import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/router.dart';

import '../../support/app_harness.dart';
import '../../support/fake_adapter.dart';
import '../../support/fakes.dart';

/// Micrófono en el PC (spec 010, T014; research R4): no escucha, lleva al campo
/// y recuerda el dictado de Windows. Con los providers reales de la voz.
void main() {
  Finder k(String clave) => find.byKey(Key(clave));
  const aviso =
      'Pulsa Windows + H para dictar. El dictado de Windows envía la voz a '
      'Microsoft y necesita Internet.';

  /// Llamadas a los canales del plugin de voz (el de Windows y el común).
  late List<String> llamadas;

  Future<void> en(
    WidgetTester tester,
    TargetPlatform plataforma,
    Future<void> Function() cuerpo,
  ) async {
    llamadas = [];
    for (final canal in [
      'speech_to_text_windows',
      'plugin.csdcorp.com/speech_to_text',
    ]) {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        MethodChannel(canal),
        (c) async {
          llamadas.add(c.method);
          return false;
        },
      );
    }
    debugDefaultTargetPlatformOverride = plataforma;
    try {
      final a = await montarApp(
        tester,
        usuario: usuarioEjemplo(),
        handler: rutas({
          'GET /me/sessions': (o) async => json(200, {'sessions': []}),
        }),
      );
      a.container.read(routerProvider).push('/asistente');
      await tester.pumpAndSettle();
      await cuerpo();
      await tester.pumpWidget(const SizedBox());
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }

  testWidgets('en Windows el micrófono enfoca el campo, sin tocar el texto, y '
      'recuerda Windows + H y adónde va la voz', (tester) async {
    await en(tester, TargetPlatform.windows, () async {
      expect(find.textContaining('Google'), findsNothing);
      expect(find.text(aviso), findsNothing);
      await tester.enterText(k('asistente-campo'), 'mañana');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();

      await tester.tap(k('asistente-microfono'));
      await tester.pumpAndSettle();
      expect(find.text(aviso), findsOneWidget);
      final editable = tester.widget<EditableText>(
        find.descendant(
          of: k('asistente-campo'),
          matching: find.byType(EditableText),
        ),
      );
      expect(editable.focusNode.hasFocus, isTrue);
      expect(editable.controller.text, 'mañana');
      expect(
        editable.controller.selection,
        const TextSelection.collapsed(offset: 6),
        reason: 'lo dictado se añade: no sustituye una selección',
      );
      expect(k('voz-aviso'), findsNothing);

      // Lo que dicta Windows entra como texto escrito y mueve la tarjeta.
      tester.testTextInput.enterText('mañana comprar pan');
      await tester.pumpAndSettle();
      expect(find.text('Comprar pan'), findsOneWidget);
      expect(find.text(aviso), findsOneWidget);
      expect(llamadas, isEmpty, reason: 'el plugin de Windows no se usa');
    });
  });

  testWidgets('en Linux y macOS no hay micrófono', (tester) async {
    for (final p in [TargetPlatform.linux, TargetPlatform.macOS]) {
      await en(tester, p, () async {
        expect(k('pantalla-asistente'), findsOneWidget);
        expect(k('asistente-microfono'), findsNothing);
      });
    }
  });
}
