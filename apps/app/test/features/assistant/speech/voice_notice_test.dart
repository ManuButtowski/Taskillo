import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/router.dart';
import 'package:taskillo/features/assistant/speech/voice_notice.dart';
import 'package:taskillo/features/auth/auth_providers.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_adapter.dart';
import '../../../support/fakes.dart';

void main() {
  Finder k(String clave) => find.byKey(Key(clave));

  Future<AppDePrueba> abrir(WidgetTester tester) => montarApp(
    tester,
    usuario: usuarioEjemplo(),
    handler: rutas({
      'GET /me/sessions': (o) async => json(200, {'sessions': []}),
    }),
  );

  testWidgets('el aviso dice quién reconoce, adónde puede ir el audio y qué no '
      'se guarda; solo «Aceptar» acepta', (tester) async {
    await abrir(tester);
    final contexto = tester.element(find.byType(Navigator).last);
    for (final (cerrar, esperado) in [
      (() => tester.tap(k('voz-aviso-aceptar')), true),
      (() => tester.tap(k('voz-aviso-no')), false),
      (() => tester.tapAt(const Offset(5, 5)), false),
      (() => tester.binding.handlePopRoute(), false),
    ]) {
      final r = askVoiceNotice(contexto);
      await tester.pumpAndSettle();
      expect(find.textContaining('puede enviar el audio a Google'), findsOne);
      expect(find.textContaining('no guarda el audio'), findsOne);
      expect(find.textContaining('permiso para usar el micrófono'), findsOne);
      expect(
        find.textContaining('Android 11 o anterior, siempre se usa el servicio'),
        findsOne,
      );
      await cerrar();
      await tester.pumpAndSettle();
      expect(await r, esperado);
      expect(k('voz-aviso'), findsNothing);
    }
  });

  testWidgets('cableado real: la aceptación es del usuario de la sesión y se '
      'retira en Perfil', (tester) async {
    final a = await abrir(tester);
    final prefs = a.container.read(sharedPreferencesProvider);
    a.container.read(routerProvider).go('/perfil');
    await tester.pumpAndSettle();
    expect(k('perfil-voz-retirar'), findsNothing);

    await a.container.read(voiceConsentProvider.notifier).accept('u1');
    await tester.pumpAndSettle();
    expect(prefs.getBool('assistant_voice_notice:u1'), isTrue);

    for (final tamano in [const Size(400, 3000), const Size(1300, 3000)]) {
      tester.view.physicalSize = tamano;
      await tester.pumpAndSettle();
      expect(k('perfil-voz-retirar'), findsOneWidget, reason: '$tamano');
    }
    await tocar(tester, k('perfil-voz-retirar'));
    expect(prefs.containsKey('assistant_voice_notice:u1'), isFalse);
    expect(a.container.read(voiceConsentProvider), isFalse);
    expect(k('perfil-voz-retirar'), findsNothing);
  });
}
