import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Locale;

import 'package:fake_async/fake_async.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:taskillo/features/assistant/speech/android_speech_input.dart';
import 'package:taskillo/features/assistant/speech/speech_input.dart';

/// El lado nativo del plugin 7.5.0 simulado por su canal: mismos mensajes y en
/// el mismo orden que `SpeechToTextPlugin.kt` (en un error, primero los estados
/// y después el error).
class PluginNativo {
  PluginNativo() {
    _m.setMockMethodCallHandler(_canal, _atender);
  }

  static const _canal = MethodChannel('plugin.csdcorp.com/speech_to_text');
  static final _m =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  final llamadas = <MethodCall>[];
  bool escuchando = false;

  /// Respuesta de `initialize`: el permiso.
  Future<bool> Function() permiso = () async => true;

  /// Respuesta de `listen` (falso: el nativo no ha podido empezar).
  bool puedeEscuchar = true;

  Iterable<MethodCall> de(String metodo) =>
      llamadas.where((l) => l.method == metodo);

  List<bool> get enDispositivo => [
    for (final l in de('listen')) (l.arguments as Map)['onDevice'] as bool,
  ];

  Future<Object?> _atender(MethodCall c) async {
    llamadas.add(c);
    switch (c.method) {
      case 'initialize':
        return permiso();
      case 'listen':
        if (!puedeEscuchar || escuchando) return false;
        escuchando = true;
        enviar('notifyStatus', 'listening');
        return true;
      case 'stop' || 'cancel':
        if (!escuchando) return false;
        dejarDeEscuchar(conResultado: false);
        return true;
    }
    return null;
  }

  void dejarDeEscuchar({required bool conResultado}) {
    escuchando = false;
    enviar('notifyStatus', 'notListening');
    enviar('notifyStatus', conResultado ? 'done' : 'doneNoResult');
  }

  void error(String codigo) {
    if (escuchando) dejarDeEscuchar(conResultado: false);
    enviar('notifyError', jsonEncode({'errorMsg': codigo, 'permanent': true}));
  }

  void oido(String texto, {bool fin = false}) => enviar(
    'textRecognition',
    jsonEncode({
      'resultType': fin ? 2 : 0,
      'alternates': [
        {'recognizedWords': texto, 'confidence': 0.9},
      ],
    }),
  );

  void enviar(String metodo, String dato) => unawaited(
    _m.handlePlatformMessage(
      _canal.name,
      _canal.codec.encodeMethodCall(MethodCall(metodo, dato)),
      (_) {},
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late PluginNativo nativo;
  late AndroidSpeechInput voz;
  late List<SpeechEvent> eventos;

  setUp(() {
    nativo = PluginNativo();
    voz = AndroidSpeechInput(
      engine: SpeechToText.withMethodChannel(),
      locale: () => const Locale('es', 'ES'),
    );
    eventos = [];
  });

  /// Ejecuta [cuerpo] con el reloj simulado, con la sesión ya escuchando.
  void escuchando(void Function(FakeAsync t) cuerpo) => fakeAsync((t) {
    unawaited(voz.start(eventos.add));
    t.flushMicrotasks();
    cuerpo(t);
    unawaited(voz.cancel());
    t.flushMicrotasks();
    t.elapse(const Duration(minutes: 2));
  });

  List<Type> tipos() => [for (final e in eventos) e.runtimeType];
  SpeechFailure? fallo() => switch (eventos.last) {
    SpeechFailed(:final failure) => failure,
    _ => null,
  };

  test('escucha sin registros del plugin, sin Bluetooth, con parciales, en '
      'español y prefiriendo el dispositivo; nunca pide los idiomas', () {
    escuchando((t) {
      final inicio = nativo.de('initialize').single.arguments as Map;
      expect(inicio['debugLogging'], isFalse);
      expect(inicio['noBluetooth'], isTrue);
      final escucha = nativo.de('listen').single.arguments as Map;
      expect(escucha['onDevice'], isTrue);
      expect(escucha['partialResults'], isTrue);
      expect(escucha['localeId'], 'es-ES');
      expect(nativo.de('locales'), isEmpty);
      expect(eventos.single, isA<SpeechListening>());
    });
  });

  test('el idioma es el del dispositivo si es español; si no, es-ES', () {
    for (final (dispositivo, pedido) in [
      (const Locale('es', 'MX'), 'es-MX'),
      (const Locale('es'), 'es-ES'),
      (const Locale('en', 'US'), 'es-ES'),
      (const Locale('ca', 'ES'), 'es-ES'),
    ]) {
      nativo = PluginNativo();
      voz = AndroidSpeechInput(
        engine: SpeechToText.withMethodChannel(),
        locale: () => dispositivo,
      );
      escuchando((t) {
        expect(
          (nativo.de('listen').single.arguments as Map)['localeId'],
          pedido,
        );
      });
    }
  });

  test('parciales y resultado final; al acabar el micrófono queda apagado', () {
    escuchando((t) {
      nativo.oido('comprar');
      t.flushMicrotasks();
      nativo.oido('comprar pan');
      t.flushMicrotasks();
      nativo.oido('comprar pan mañana', fin: true);
      t.flushMicrotasks();
      expect(tipos(), [
        SpeechListening,
        SpeechPartial,
        SpeechPartial,
        SpeechDone,
      ]);
      expect((eventos[2] as SpeechPartial).text, 'comprar pan');
      expect((eventos.last as SpeechDone).text, 'comprar pan mañana');
      expect(nativo.escuchando, isFalse);
    });
  });

  test('permiso denegado: no escucha y lo dice; al volver a pulsar se pide '
      'otra vez', () {
    nativo.permiso = () async => false;
    escuchando((t) {
      expect(fallo(), SpeechFailure.permissionDenied);
      expect(nativo.de('listen'), isEmpty);
      nativo.permiso = () async => true;
      unawaited(voz.start(eventos.add));
      t.flushMicrotasks();
      expect(nativo.escuchando, isTrue);
    });
  });

  test('sin servicio de reconocimiento, ocupado y excepción del plugin', () {
    for (final (codigo, esperado) in [
      ('recognizerNotAvailable', SpeechFailure.unavailable),
      ('multipleRequests', SpeechFailure.restartNeeded),
      ('unknown', SpeechFailure.other),
    ]) {
      nativo.permiso = () async => throw PlatformException(code: codigo);
      escuchando((t) => expect(fallo(), esperado, reason: codigo));
    }
    expect(nativo.de('listen'), isEmpty);
  });

  test('permiso sin responder tras destruirse la actividad: pide reiniciar', () {
    final texto = speechFailureText(SpeechFailure.restartNeeded);
    expect(texto, contains('Reinicia Taskillo para volver a usar la voz'));
    expect(texto, isNot(contains('ocupados')));
  });

  test('cada error del reconocedor tiene su fallo y apaga el micrófono', () {
    for (final (codigo, esperado) in [
      ('error_permission', SpeechFailure.permissionDenied),
      ('error_network', SpeechFailure.network),
      ('error_network_timeout', SpeechFailure.network),
      ('error_no_match', SpeechFailure.noSpeech),
      ('error_speech_timeout', SpeechFailure.noSpeech),
      ('error_busy', SpeechFailure.busy),
      ('error_too_many_requests', SpeechFailure.busy),
      ('error_audio_error', SpeechFailure.other),
      ('error_client', SpeechFailure.other),
      ('error_server', SpeechFailure.other),
      ('error_server_disconnected', SpeechFailure.other),
      ('error_unknown (14)', SpeechFailure.other),
    ]) {
      eventos.clear();
      nativo.llamadas.clear();
      escuchando((t) {
        nativo.error(codigo);
        t.flushMicrotasks();
        expect(fallo(), esperado, reason: codigo);
        expect(nativo.escuchando, isFalse, reason: codigo);
        expect(nativo.enDispositivo, [true], reason: 'sin reintento: $codigo');
      });
    }
  });

  test('sin el idioma en el dispositivo, un solo reintento con el servicio del '
      'sistema', () {
    for (final codigo in [
      'error_language_not_supported',
      'error_language_unavailable',
    ]) {
      eventos.clear();
      nativo.llamadas.clear();
      escuchando((t) {
        nativo.error(codigo);
        t.flushMicrotasks();
        expect(nativo.enDispositivo, [true, false], reason: codigo);
        expect(nativo.escuchando, isTrue);
        expect(eventos.whereType<SpeechFailed>(), isEmpty);
        // El aviso de cierre del primer intento no corta el segundo.
        t.elapse(AndroidSpeechInput.resultTimeout * 2);
        expect(nativo.escuchando, isTrue);

        nativo.error(codigo);
        t.flushMicrotasks();
        expect(nativo.enDispositivo, [true, false], reason: 'solo uno');
        expect(fallo(), SpeechFailure.languageMissing);
        expect(nativo.escuchando, isFalse);
      });
    }
  });

  test('si el nativo no puede empezar, se dice (nunca un fallo mudo)', () {
    nativo.puedeEscuchar = false;
    escuchando((t) => expect(fallo(), SpeechFailure.busy));
  });

  test('parar espera el resultado; si no llega, vale lo último entendido', () {
    escuchando((t) {
      nativo.oido('llamar a Ana');
      t.flushMicrotasks();
      unawaited(voz.stop());
      t.flushMicrotasks();
      expect(nativo.escuchando, isFalse);
      expect(eventos.last, isA<SpeechClosing>());
      t.elapse(AndroidSpeechInput.resultTimeout);
      expect((eventos.last as SpeechDone).text, 'llamar a Ana');
      expect(eventos.whereType<SpeechDone>(), hasLength(1));
    });
  });

  test('parar sin haber dicho nada acaba en «no he entendido nada»', () {
    escuchando((t) {
      unawaited(voz.stop());
      t.elapse(AndroidSpeechInput.resultTimeout);
      expect(fallo(), SpeechFailure.noSpeech);
    });
  });

  test('un resultado que llega después de apagarse el micrófono solo aún '
      'vale', () {
    escuchando((t) {
      nativo.dejarDeEscuchar(conResultado: false);
      t.flushMicrotasks();
      expect(eventos.last, isA<SpeechClosing>());
      t.elapse(const Duration(seconds: 2));
      nativo.oido('comprar pan', fin: true);
      t.flushMicrotasks();
      expect((eventos.last as SpeechDone).text, 'comprar pan');
    });
  });

  test('un error después de haber entendido algo no lo pierde: «no hay nada '
      'más» es un final normal', () {
    escuchando((t) {
      nativo.oido('comprar pan');
      t.flushMicrotasks();
      nativo.error('error_no_match');
      t.flushMicrotasks();
      expect((eventos.last as SpeechDone).text, 'comprar pan');
    });
  });

  test('cancelar apaga el micrófono y no llega nada más', () {
    escuchando((t) {
      nativo.oido('comprar');
      t.flushMicrotasks();
      final antes = eventos.length;
      unawaited(voz.cancel());
      t.flushMicrotasks();
      expect(nativo.escuchando, isFalse);
      nativo
        ..oido('comprar pan', fin: true)
        ..error('error_network');
      t.elapse(const Duration(minutes: 2));
      expect(eventos, hasLength(antes));
    });
  });

  test('cancelar con la petición de permiso abierta: al concederlo no '
      'escucha', () {
    // Dentro del reloj simulado: si se crea fuera, su resultado nunca llega y el
    // test pasaría siempre.
    late Completer<bool> permiso;
    nativo.permiso = () => (permiso = Completer<bool>()).future;
    escuchando((t) {
      unawaited(voz.cancel());
      t.flushMicrotasks();
      permiso.complete(true);
      t.flushMicrotasks();
      expect(nativo.de('listen'), isEmpty);
      expect(eventos, isEmpty);
    });
  });

  test('una segunda sesión recibe sus propios errores (el plugin solo se '
      'inicializa una vez)', () {
    escuchando((t) {
      nativo.oido('uno', fin: true);
      t.flushMicrotasks();
      final segunda = <SpeechEvent>[];
      unawaited(voz.start(segunda.add));
      t.flushMicrotasks();
      final primera = eventos.length;
      nativo.error('error_network');
      t.flushMicrotasks();
      expect(segunda.last, isA<SpeechFailed>());
      expect(eventos, hasLength(primera));
    });
  });
}
