import 'dart:async';
import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:flutter/services.dart' show PlatformException;
import 'package:speech_to_text/speech_to_text.dart';

import 'speech_input.dart';

/// Reconocimiento de voz de Android con el plugin `speech_to_text` (research
/// R3). Es el único fichero que lo importa, y nunca se usa en Windows (R4): lo
/// vigila `voice_guard_test.dart`.
///
/// - Prefiere el reconocedor del dispositivo. Si le falta el español, reintenta
///   **una** vez con el servicio del sistema, que puede enviar el audio a
///   Google: lo cubre el aviso que se acepta antes ([SpeechInput] no lo
///   comprueba; lo hace `VoiceController`).
/// - No pide Bluetooth, no activa los registros del plugin y no llama a
///   `locales()`, que puede no responder nunca.
/// - El plugin avisa en este orden: estados y, **después**, el error o el
///   resultado. Por eso «ya no escucho» no es el final: se espera
///   [resultTimeout] a lo que falte.
class AndroidSpeechInput implements SpeechInput {
  AndroidSpeechInput({SpeechToText? engine, Locale Function()? locale})
    : _engine = engine ?? SpeechToText(),
      _locale = locale ?? (() => PlatformDispatcher.instance.locale);

  /// Espera del resultado con el micrófono ya apagado.
  static const resultTimeout = Duration(seconds: 5);

  final SpeechToText _engine;
  final Locale Function() _locale;
  _Session? _session;

  @override
  Future<void> start(void Function(SpeechEvent event) onEvent) async {
    _session?.closing?.cancel();
    final s = _session = _Session(onEvent);
    try {
      await _engine.cancel();
      if (s != _session) return;
      final permitted = await _engine.initialize(
        options: [SpeechToText.androidNoBluetooth],
      );
      // Se ha cancelado con la petición de permiso abierta: no se escucha.
      if (s != _session) return;
      if (!permitted) return _fail(s, SpeechFailure.permissionDenied);
      // `initialize` solo guarda los oyentes la primera vez.
      _engine
        ..errorListener = ((e) => _onError(e.errorMsg))
        ..statusListener = _onStatus;
      await _listen(s, onDevice: true);
    } on PlatformException catch (e) {
      _fail(s, switch (e.code) {
        'recognizerNotAvailable' => SpeechFailure.unavailable,
        'multipleRequests' => SpeechFailure.restartNeeded,
        _ => SpeechFailure.other,
      });
    } on Object {
      // Sin registrar el error: podría llevar lo reconocido.
      _fail(s, SpeechFailure.other);
    }
  }

  Future<void> _listen(_Session s, {required bool onDevice}) async {
    s
      ..onDevice = onDevice
      ..started = false;
    final locale = _locale();
    await _engine.listen(
      onResult: (r) => _onResult(s, r.recognizedWords, last: r.finalResult),
      listenOptions: SpeechListenOptions(
        onDevice: onDevice,
        partialResults: true,
        listenMode: ListenMode.dictation,
        localeId: locale.languageCode == 'es' && locale.countryCode != null
            ? locale.toLanguageTag()
            : 'es-ES',
      ),
    );
    // El plugin no dice si el nativo se ha negado a empezar.
    if (s == _session && !s.started) _fail(s, SpeechFailure.busy);
  }

  void _onStatus(String status) {
    final s = _session;
    if (s == null) return;
    if (status == SpeechToText.listeningStatus) {
      s
        ..started = true
        ..onEvent(const SpeechListening());
    } else {
      _awaitResult(s);
    }
  }

  void _onResult(_Session s, String text, {required bool last}) {
    if (s != _session) return;
    if (text.trim().isNotEmpty) s.text = text;
    if (last) {
      _finish(s);
    } else if (s.text.isNotEmpty) {
      s.onEvent(SpeechPartial(s.text));
    }
  }

  void _onError(String code) {
    final s = _session;
    if (s == null) return;
    switch (code) {
      case 'error_language_not_supported' || 'error_language_unavailable':
        if (s.onDevice && !s.stopped) {
          s.closing?.cancel();
          s.closing = null;
          unawaited(_retry(s));
        } else {
          _fail(s, SpeechFailure.languageMissing);
        }
      // «No hay nada más» tras haber entendido algo es un final normal.
      case 'error_no_match' || 'error_speech_timeout':
        _finish(s);
      case 'error_permission':
        _fail(s, SpeechFailure.permissionDenied);
      case 'error_network' || 'error_network_timeout':
        _fail(s, SpeechFailure.network);
      case 'error_busy' || 'error_too_many_requests':
        _fail(s, SpeechFailure.busy);
      default:
        _fail(s, SpeechFailure.other);
    }
  }

  Future<void> _retry(_Session s) async {
    try {
      await _listen(s, onDevice: false);
    } on Object {
      _fail(s, SpeechFailure.other);
    }
  }

  void _awaitResult(_Session s) {
    if (s.closing != null) return;
    s
      ..closing = Timer(resultTimeout, () => _finish(s))
      ..onEvent(const SpeechClosing());
  }

  void _finish(_Session s) => _end(
    s,
    s.text.isEmpty
        ? const SpeechFailed(SpeechFailure.noSpeech)
        : SpeechDone(s.text),
  );

  void _fail(_Session s, SpeechFailure f) => _end(s, SpeechFailed(f));

  void _end(_Session s, SpeechEvent last) {
    if (s != _session) return;
    unawaited(cancel());
    s.onEvent(last);
  }

  @override
  Future<void> stop() async {
    final s = _session;
    if (s == null) return;
    s.stopped = true;
    _awaitResult(s);
    try {
      await _engine.stop();
    } on Object {
      _fail(s, SpeechFailure.other);
    }
  }

  @override
  Future<void> cancel() async {
    _session?.closing?.cancel();
    _session = null;
    try {
      await _engine.cancel();
    } on Object {
      // No hay sesión que avisar.
    }
  }
}

class _Session {
  _Session(this.onEvent);

  final void Function(SpeechEvent event) onEvent;
  String text = '';
  bool onDevice = true;
  bool started = false;
  bool stopped = false;
  Timer? closing;
}
