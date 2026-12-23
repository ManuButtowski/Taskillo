import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../assistant_providers.dart' show maxAssistantText;
import 'android_speech_input.dart';
import 'speech_input.dart';
import 'voice_notice.dart';

/// Máximo de tiempo con el micrófono abierto (FR-013).
const voiceLimit = Duration(seconds: 60);

/// Reconocimiento de voz de este dispositivo; `null` si no lo hay. Solo en
/// Android: el plugin de Windows no admite español y escribe lo reconocido en
/// la salida (research R4). Solo lo usa [VoiceController], que exige antes el
/// aviso aceptado.
final speechInputProvider = Provider<SpeechInput?>(
  (ref) => !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? AndroidSpeechInput()
      : null,
);

/// Qué hace el micrófono del asistente en este dispositivo.
enum VoiceMode {
  /// Escucha con [SpeechInput] (Android).
  recognizer,

  /// Solo recuerda el dictado del sistema, Windows + H (research R4).
  windowsDictation,

  /// Sin micrófono.
  none,
}

final voiceModeProvider = Provider<VoiceMode>((ref) {
  if (ref.watch(speechInputProvider) != null) return VoiceMode.recognizer;
  return !kIsWeb && defaultTargetPlatform == TargetPlatform.windows
      ? VoiceMode.windowsDictation
      : VoiceMode.none;
});

/// Fases de la voz (`data-model.md`, «Estado de la voz»). En `finishing` el
/// micrófono ya está apagado y falta el resultado.
enum VoicePhase { idle, notice, starting, listening, finishing }

@immutable
class VoiceState {
  const VoiceState({this.phase = VoicePhase.idle, this.text, this.failure});

  final VoicePhase phase;

  /// Texto que debe tener el campo: lo escrito antes y lo entendido. `null` si
  /// la voz no tiene nada que decir sobre el campo.
  final String? text;

  /// Por qué acabó mal la última sesión.
  final SpeechFailure? failure;

  bool get isActive => phase != VoicePhase.idle;
}

final voiceProvider = NotifierProvider.autoDispose<VoiceController, VoiceState>(
  VoiceController.new,
);

/// Una sesión de voz cada vez. El micrófono solo se abre con el aviso aceptado
/// por el usuario actual y se apaga al acabar, a los 60 segundos, en segundo
/// plano, al cambiar de cuenta y al dejar de usarse (salir de la pantalla).
class VoiceController extends Notifier<VoiceState> {
  /// Cambia con cada sesión: lo que llegue de otra anterior se ignora.
  int _session = 0;
  SpeechInput? _input;
  Timer? _limit;
  String _base = '';

  @override
  VoiceState build() {
    // Otra cuenta: se reconstruye, y `onDispose` apaga antes el micrófono.
    ref.watch(voiceUserProvider);
    final lifecycle = AppLifecycleListener(onHide: _onHide);
    ref.onDispose(() {
      lifecycle.dispose();
      _close();
    });
    return const VoiceState();
  }

  /// Empieza a escuchar para [owner], el usuario actual; lo que se diga se
  /// añade a [base]. Si no ha aceptado el aviso, [askNotice] se lo enseña, y sin
  /// su «sí» no se escucha. Con otra sesión en marcha no hace nada (doble toque).
  Future<void> start(
    String owner, {
    required String base,
    required Future<bool> Function() askNotice,
  }) async {
    final input = ref.read(speechInputProvider);
    if (state.isActive ||
        input == null ||
        owner != ref.read(voiceUserProvider)) {
      return;
    }
    final session = ++_session;
    if (!ref.read(voiceConsentProvider)) {
      state = const VoiceState(phase: VoicePhase.notice);
      final accepted = await askNotice();
      // Se ha salido o ha cambiado la cuenta: esa respuesta no vale.
      if (session != _session || !ref.mounted) return;
      if (!accepted) {
        state = const VoiceState();
        return;
      }
      await ref.read(voiceConsentProvider.notifier).accept(owner);
      if (session != _session || !ref.mounted) return;
    }
    _base = base;
    _input = input;
    state = const VoiceState(phase: VoicePhase.starting);
    await input.start((e) => _onEvent(session, e));
  }

  /// Apaga el micrófono y espera lo que falte por entender.
  // sesión: no añade datos de cuenta (apaga el micrófono)
  Future<void> stop() async {
    if (state.phase != VoicePhase.listening) return;
    _limit?.cancel();
    state = VoiceState(phase: VoicePhase.finishing, text: state.text);
    await _input?.stop();
  }

  /// Apaga el micrófono y descarta lo entendido: el campo vuelve a como estaba.
  // sesión: no añade datos de cuenta (apaga el micrófono)
  void cancel() {
    if (!state.isActive) return;
    final had = state.text != null;
    _close();
    state = VoiceState(text: had ? _base : null);
  }

  /// Apaga el micrófono sin tocar el campo (se ha escrito a mano o se crea la
  /// tarea) y quita el error anterior.
  // sesión: no añade datos de cuenta (apaga el micrófono)
  void keep() {
    if (!state.isActive && state.failure == null) return;
    _close();
    state = const VoiceState();
  }

  /// En segundo plano. El aviso puede seguir abierto: el micrófono está apagado.
  void _onHide() {
    if (state.phase != VoicePhase.notice) cancel();
  }

  void _onEvent(int session, SpeechEvent e) {
    if (session != _session || !ref.mounted) return;
    switch (e) {
      case SpeechListening():
        // Solo la primera vez: un reintento no alarga el límite.
        _limit ??= Timer(voiceLimit, () => unawaited(_onLimit(session)));
        state = VoiceState(phase: VoicePhase.listening, text: state.text);
      case SpeechPartial(:final text):
        state = VoiceState(phase: state.phase, text: joinHeard(_base, text));
      case SpeechClosing():
        state = VoiceState(phase: VoicePhase.finishing, text: state.text);
      case SpeechDone(:final text):
        _end();
        state = VoiceState(text: joinHeard(_base, text));
      case SpeechFailed(:final failure):
        _end();
        state = VoiceState(text: state.text, failure: failure);
    }
  }

  Future<void> _onLimit(int session) async {
    if (session == _session) await stop();
  }

  /// Olvida la sesión.
  void _end() {
    _session++;
    _limit?.cancel();
    _limit = null;
    _input = null;
  }

  void _close() {
    final input = _input;
    if (input != null) unawaited(input.cancel());
    _end();
  }
}

/// Lo dicho detrás de lo escrito. Hasta [maxAssistantText] caracteres, como el
/// campo; lo escrito nunca se recorta.
String joinHeard(String base, String heard) {
  if (heard.isEmpty) return base;
  final gap = base.isEmpty || base.trimRight() != base ? '' : ' ';
  return '$base$gap$heard'.characters.take(maxAssistantText).string.trimRight();
}
