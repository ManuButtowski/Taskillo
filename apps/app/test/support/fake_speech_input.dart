import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:taskillo/features/assistant/speech/speech_input.dart';
import 'package:taskillo/features/assistant/speech/voice_controller.dart';
import 'package:taskillo/features/assistant/speech/voice_notice.dart';

class _Aceptado extends VoiceConsent {
  @override
  bool build() => true;
}

/// Para las vistas sin sesión (`montarVista`): usuario `u1` con el aviso
/// aceptado y el reconocimiento [voz].
List<Override> conVoz(FakeSpeechInput voz) => [
  speechInputProvider.overrideWithValue(voz),
  voiceUserProvider.overrideWithValue('u1'),
  voiceConsentProvider.overrideWith(_Aceptado.new),
];

/// Reconocimiento de voz falso: el test decide qué eventos llegan y puede
/// comprobar si el micrófono está abierto.
class FakeSpeechInput implements SpeechInput {
  /// Sesiones pedidas.
  int starts = 0;
  int stops = 0;
  int cancels = 0;

  /// Abierto desde que se pide escuchar hasta que se para, se cancela o acaba.
  bool micOpen = false;

  /// Todas las sesiones, también las ya sustituidas (para resultados tardíos).
  final sinks = <void Function(SpeechEvent)>[];

  void emit(SpeechEvent e, {int? session}) {
    if (e is SpeechClosing || e is SpeechDone || e is SpeechFailed) {
      micOpen = false;
    }
    sinks[session ?? sinks.length - 1](e);
  }

  @override
  Future<void> start(void Function(SpeechEvent event) onEvent) async {
    starts++;
    micOpen = true;
    sinks.add(onEvent);
  }

  @override
  Future<void> stop() async {
    stops++;
    micOpen = false;
  }

  @override
  Future<void> cancel() async {
    cancels++;
    micOpen = false;
  }
}
