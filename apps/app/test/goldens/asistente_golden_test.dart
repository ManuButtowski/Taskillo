@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/features/assistant/assistant_screen.dart';
import 'package:taskillo/features/assistant/speech/speech_input.dart';
import 'package:taskillo/features/assistant/speech/voice_controller.dart';
import 'package:taskillo/features/assistant/speech/voice_notice.dart';

import '../support/fake_speech_input.dart';
import '../support/fake_tasks_repo.dart';
import 'laminas.dart';

/// Asistente (spec 010) con la tarjeta llena y avisos, en compacto y en amplio,
/// claro y oscuro. Referencias generadas en Linux con `scripts/goldens.sh`.
void main() {
  const frase =
      'mañana de 9 a 9:30 dentista en trabajo avísame 10 minutos antes y '
      'cada 2 semanas';
  for (final (nombre, tema) in [
    ('claro', temaClaro()),
    ('oscuro', temaOscuro()),
  ]) {
    for (final (ancho, tamano) in [
      ('compacto', const Size(400, 860)),
      ('amplio', const Size(1280, 800)),
    ]) {
      testWidgets('asistente $ancho con la tarjeta, $nombre', (tester) async {
        debugDisableShadows = false;
        await montarVista(
          tester,
          pantalla: const AssistantScreen(),
          tamano: tamano,
          tema: tema,
          // 10:15 en Madrid.
          reloj: () => DateTime.utc(2026, 12, 9, 9, 15),
          grupos: gruposLamina,
          preparar: laminaSeis,
          overrides: sincronizado,
        );
        await tester.enterText(find.byKey(const Key('asistente-campo')), frase);
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(AssistantScreen),
          matchesGoldenFile('referencias/asistente_${ancho}_$nombre.png'),
        );
        debugDisableShadows = true;
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
    }

    testWidgets('asistente dictando, con fallo y aviso, $nombre', (
      tester,
    ) async {
      debugDisableShadows = false;
      final voz = FakeSpeechInput();
      await montarVista(
        tester,
        pantalla: const AssistantScreen(),
        tamano: const Size(400, 860),
        tema: tema,
        reloj: () => DateTime.utc(2026, 12, 9, 9, 15),
        grupos: gruposLamina,
        overrides: [...sincronizado, ...conVoz(voz)],
      );
      Future<void> comparar(String que) => expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('referencias/asistente_voz_${que}_$nombre.png'),
      );
      await tester.tap(find.byKey(const Key('asistente-microfono')));
      await tester.pumpAndSettle();
      voz
        ..emit(const SpeechListening())
        ..emit(const SpeechPartial('mañana a las 9 dentista'));
      await tester.pumpAndSettle();
      await comparar('escuchando');
      voz.emit(const SpeechFailed(SpeechFailure.permissionDenied));
      await tester.pumpAndSettle();
      await comparar('fallo');
      final aviso = askVoiceNotice(
        tester.element(find.byType(AssistantScreen)),
      );
      await tester.pumpAndSettle();
      await comparar('aviso');
      await tester.tap(find.byKey(const Key('voz-aviso-no')));
      await tester.pumpAndSettle();
      await aviso;
      debugDisableShadows = true;
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('asistente en el PC con la ayuda del dictado, $nombre', (
      tester,
    ) async {
      debugDisableShadows = false;
      await montarVista(
        tester,
        pantalla: const AssistantScreen(),
        tamano: const Size(1280, 800),
        tema: tema,
        reloj: () => DateTime.utc(2026, 12, 9, 9, 15),
        grupos: gruposLamina,
        overrides: [
          ...sincronizado,
          voiceModeProvider.overrideWithValue(VoiceMode.windowsDictation),
        ],
      );
      await tester.tap(find.byKey(const Key('asistente-microfono')));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(AssistantScreen),
        matchesGoldenFile('referencias/asistente_voz_windows_$nombre.png'),
      );
      debugDisableShadows = true;
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('asistente vacío con ejemplos, $nombre', (tester) async {
      debugDisableShadows = false;
      await montarVista(
        tester,
        pantalla: const AssistantScreen(),
        tamano: const Size(400, 860),
        tema: tema,
        reloj: () => DateTime.utc(2026, 12, 9, 9, 15),
        grupos: gruposLamina,
        preparar: laminaSeis,
        overrides: sincronizado,
      );
      await expectLater(
        find.byType(AssistantScreen),
        matchesGoldenFile('referencias/asistente_vacio_$nombre.png'),
      );
      debugDisableShadows = true;
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }
}
