// Guardias de la voz (spec 010, principio IX): por dónde puede entrar el audio.
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/features/assistant/speech/voice_controller.dart';

String _sinComentarios(String s) => s
    .replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '')
    .replaceAll(RegExp(r'(^|\s)//.*$', multiLine: true), r'$1');

/// Ficheros de `lib/` cuyo código cumple [patron].
Set<String> _ficherosCon(RegExp patron) => {
  for (final f
      in Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart')))
    if (patron.hasMatch(_sinComentarios(f.readAsStringSync())))
      f.path.replaceAll(r'\', '/').split('/').last,
};

void main() {
  test('el plugin de voz se importa en un solo fichero', () {
    expect(_ficherosCon(RegExp('package:speech_to_text')), {
      'android_speech_input.dart',
    });
  });

  test('solo VoiceController (que exige el aviso) llega al micrófono', () {
    expect(_ficherosCon(RegExp(r'\bspeechInputProvider\b')), {
      'voice_controller.dart',
    });
    expect(_ficherosCon(RegExp(r'\bAndroidSpeechInput\(')), {
      'android_speech_input.dart',
      'voice_controller.dart',
    });
  });

  test('el reconocimiento solo existe en Android, nunca en Windows', () {
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    for (final p in TargetPlatform.values) {
      debugDefaultTargetPlatformOverride = p;
      final c = ProviderContainer();
      expect(
        c.read(speechInputProvider),
        p == TargetPlatform.android ? isNotNull : isNull,
        reason: '$p',
      );
      c.dispose();
    }
  });

  test('ni registros del plugin ni consulta de idiomas', () {
    final codigo = _sinComentarios(
      File(
        'lib/features/assistant/speech/android_speech_input.dart',
      ).readAsStringSync(),
    );
    expect(codigo, isNot(contains('debugLogging')));
    expect(codigo, isNot(matches(RegExp(r'locales\(|systemLocale\('))));
    expect(codigo, contains('androidNoBluetooth'));
  });

  // La lista completa de permisos la vigila `photo_permissions_test.dart`.
  test('el manifiesto deja ver el servicio de voz del sistema', () {
    final m = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync().replaceAll(RegExp(r'<!--[\s\S]*?-->'), '');
    expect(
      RegExp(r'<queries>[\s\S]*</queries>').stringMatch(m),
      contains('android.speech.RecognitionService'),
    );
  });
}
