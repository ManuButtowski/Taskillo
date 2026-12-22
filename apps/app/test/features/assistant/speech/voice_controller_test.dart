import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taskillo/features/auth/auth_providers.dart';
import 'package:taskillo/features/assistant/speech/speech_input.dart';
import 'package:taskillo/features/assistant/speech/voice_controller.dart';
import 'package:taskillo/features/assistant/speech/voice_notice.dart';

import '../../../support/fake_speech_input.dart';

class _Usuario extends Notifier<String?> {
  @override
  String? build() => 'u1';
  void cambiar(String? id) => state = id;
}

final _usuario = NotifierProvider<_Usuario, String?>(_Usuario.new);

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  late FakeSpeechInput voz;
  late SharedPreferences prefs;
  late ProviderContainer c;
  late ProviderSubscription<VoiceState> escucha;
  late int avisos;

  Future<void> preparar({bool aceptado = true}) async {
    SharedPreferences.setMockInitialValues({
      if (aceptado) 'assistant_voice_notice:u1': true,
    });
    prefs = await SharedPreferences.getInstance();
    voz = FakeSpeechInput();
    avisos = 0;
    c = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        speechInputProvider.overrideWithValue(voz),
        voiceUserProvider.overrideWith((ref) => ref.watch(_usuario)),
      ],
    );
    addTearDown(c.dispose);
    escucha = c.listen(voiceProvider, (_, _) {});
  }

  VoiceController control() => c.read(voiceProvider.notifier);
  VoiceState estado() => c.read(voiceProvider);

  Future<void> empezar({String base = '', Future<bool> Function()? aviso}) =>
      control().start(
        c.read(_usuario) ?? 'u1',
        base: base,
        askNotice: () {
          avisos++;
          return (aviso ?? () async => true)();
        },
      );

  void ciclo(AppLifecycleState s) => binding.handleAppLifecycleStateChanged(s);

  tearDown(() {
    ciclo(AppLifecycleState.resumed);
  });

  group('aviso de privacidad', () {
    test('la primera vez se enseña y sin aceptar nunca se escucha', () async {
      await preparar(aceptado: false);
      await empezar(aviso: () async => false);
      expect(avisos, 1);
      expect(voz.starts, 0);
      expect(estado().phase, VoicePhase.idle);
      expect(prefs.getKeys(), isEmpty);
      // Y vuelve a preguntar.
      await empezar(aviso: () async => false);
      expect(avisos, 2);
      expect(voz.starts, 0);
    });

    test('mientras se lee el aviso el micrófono está apagado', () async {
      await preparar(aceptado: false);
      final respuesta = Completer<bool>();
      final inicio = empezar(aviso: () => respuesta.future);
      await pumpEventQueue();
      expect(estado().phase, VoicePhase.notice);
      expect(voz.starts, 0);
      respuesta.complete(true);
      await inicio;
      expect(voz.starts, 1);
    });

    test('aceptado: se recuerda por usuario y no se repite', () async {
      await preparar(aceptado: false);
      await empezar();
      expect(prefs.getKeys(), {'assistant_voice_notice:u1'});
      control().cancel();
      await empezar();
      expect(avisos, 1);
      expect(voz.starts, 2);
    });

    test('otro usuario del mismo dispositivo tiene que aceptarlo', () async {
      await preparar();
      c.read(_usuario.notifier).cambiar('u2');
      await empezar(aviso: () async => false);
      expect(avisos, 1);
      expect(voz.starts, 0);
      c.read(_usuario.notifier).cambiar('u1');
      await empezar(aviso: () async => false);
      expect(avisos, 1, reason: 'u1 ya había aceptado');
      expect(voz.starts, 1);
    });

    test('retirarlo hace que se vuelva a preguntar', () async {
      await preparar();
      await c.read(voiceConsentProvider.notifier).revoke('u1');
      expect(prefs.getKeys(), isEmpty);
      await empezar(aviso: () async => false);
      expect(avisos, 1);
      expect(voz.starts, 0);
    });

    test('si cambia la cuenta con el aviso abierto, aceptar no vale para '
        'nadie', () async {
      await preparar(aceptado: false);
      final respuesta = Completer<bool>();
      final inicio = empezar(aviso: () => respuesta.future);
      await pumpEventQueue();
      c.read(_usuario.notifier).cambiar('u2');
      await pumpEventQueue();
      respuesta.complete(true);
      await inicio;
      expect(voz.starts, 0);
      expect(prefs.getKeys(), isEmpty);
    });

    test('sin sesión, o para una cuenta que ya no es la actual, no se escucha '
        'ni se apunta nada', () async {
      await preparar();
      for (final otra in [null, 'u2']) {
        c.read(_usuario.notifier).cambiar(otra);
        await control().start('u1', base: '', askNotice: () async => true);
        await c.read(voiceConsentProvider.notifier).revoke('u1');
        await c.read(voiceConsentProvider.notifier).accept('u3');
        expect(voz.starts, 0);
        expect(prefs.getKeys(), {'assistant_voice_notice:u1'});
      }
    });
  });

  group('sesión de voz', () {
    test(
      'el texto se añade a lo que había, con los parciales en vivo',
      () async {
        await preparar();
        await empezar(base: 'mañana');
        expect(estado().phase, VoicePhase.starting);
        voz.emit(const SpeechListening());
        expect(estado().phase, VoicePhase.listening);
        voz.emit(const SpeechPartial('comprar'));
        expect(estado().text, 'mañana comprar');
        voz.emit(const SpeechPartial('comprar pan'));
        expect(estado().text, 'mañana comprar pan');
        voz.emit(const SpeechDone('comprar pan integral'));
        expect(estado().text, 'mañana comprar pan integral');
        expect(estado().phase, VoicePhase.idle);
      },
    );

    test('parar pide el resultado y espera a tenerlo', () async {
      await preparar();
      await empezar();
      voz.emit(const SpeechListening());
      await control().stop();
      expect(voz.stops, 1);
      expect(voz.micOpen, isFalse);
      expect(estado().phase, VoicePhase.finishing);
      voz.emit(const SpeechDone('pan'));
      expect(estado().text, 'pan');
    });

    test('cancelar apaga el micrófono y deja el texto de antes', () async {
      await preparar();
      await empezar(base: 'mañana');
      voz
        ..emit(const SpeechListening())
        ..emit(const SpeechPartial('comprar pan'));
      control().cancel();
      expect(voz.micOpen, isFalse);
      expect(estado().text, 'mañana');
      expect(estado().phase, VoicePhase.idle);
      voz.emit(const SpeechDone('comprar pan'));
      expect(estado().text, 'mañana', reason: 'el resultado tardío no entra');
    });

    test('keep apaga el micrófono sin tocar el texto del campo', () async {
      await preparar();
      await empezar(base: 'mañana');
      voz
        ..emit(const SpeechListening())
        ..emit(const SpeechPartial('comprar'));
      control().keep();
      expect(voz.micOpen, isFalse);
      expect(estado().text, isNull);
      expect(estado().phase, VoicePhase.idle);
    });

    test('un fallo conserva lo escrito y lo ya entendido', () async {
      for (final f in SpeechFailure.values) {
        await preparar();
        await empezar(base: 'mañana');
        voz.emit(SpeechFailed(f));
        expect(estado().failure, f);
        expect(estado().text ?? 'mañana', 'mañana');
        expect(estado().phase, VoicePhase.idle);

        await empezar(base: 'mañana');
        expect(estado().failure, isNull, reason: 'al reintentar se quita');
        voz
          ..emit(const SpeechListening())
          ..emit(const SpeechPartial('comprar pan'))
          ..emit(SpeechFailed(f));
        expect(estado().text, 'mañana comprar pan');
      }
    });

    test('dos toques seguidos abren una sola sesión', () async {
      await preparar();
      await Future.wait([empezar(), empezar()]);
      expect(voz.starts, 1);
      await empezar();
      expect(voz.starts, 1);
    });

    test('dos toques con el aviso pendiente enseñan un solo aviso', () async {
      await preparar(aceptado: false);
      await Future.wait([empezar(), empezar()]);
      expect(avisos, 1);
      expect(voz.starts, 1);
    });

    test('los eventos de una sesión vieja no tocan la nueva', () async {
      await preparar();
      await empezar();
      control().cancel();
      await empezar();
      voz
        ..emit(const SpeechListening())
        ..emit(const SpeechPartial('viejo'), session: 0);
      expect(estado().text, isNot(contains('viejo')));
      voz.sinks[0](const SpeechFailed(SpeechFailure.network));
      expect(estado().phase, VoicePhase.listening);
    });
  });

  group('el micrófono nunca queda abierto', () {
    test('a los 60 segundos se para y lo dicho se queda', () async {
      await preparar();
      fakeAsync((t) {
        unawaited(empezar());
        t.flushMicrotasks();
        voz
          ..emit(const SpeechListening())
          ..emit(const SpeechPartial('comprar pan'));
        t.elapse(voiceLimit - const Duration(seconds: 1));
        expect(voz.micOpen, isTrue);
        t.elapse(const Duration(seconds: 1));
        expect(voz.micOpen, isFalse);
        expect(voz.stops, 1);
        expect(estado().text, 'comprar pan');
      });
      expect(voiceLimit, const Duration(seconds: 60));
    });

    test('el límite cuenta desde el principio aunque haya reintento', () async {
      await preparar();
      fakeAsync((t) {
        unawaited(empezar());
        t.flushMicrotasks();
        voz.emit(const SpeechListening());
        t.elapse(const Duration(seconds: 40));
        voz.emit(const SpeechListening());
        t.elapse(const Duration(seconds: 20));
        expect(voz.micOpen, isFalse);
      });
    });

    test('al salir de la pantalla', () async {
      await preparar();
      await empezar();
      voz.emit(const SpeechListening());
      escucha.close();
      await pumpEventQueue();
      expect(voz.micOpen, isFalse);
      expect(voz.cancels, 1);
      voz.emit(const SpeechDone('tarde'));
    });

    test(
      'al pasar a segundo plano, también mientras se pide el permiso',
      () async {
        for (final oyendo in [true, false]) {
          await preparar();
          await empezar(base: 'mañana');
          if (oyendo) {
            voz
              ..emit(const SpeechListening())
              ..emit(const SpeechPartial('comprar'));
          }
          // El diálogo de permiso de Android solo deja la app inactiva.
          ciclo(AppLifecycleState.inactive);
          expect(voz.micOpen, isTrue);
          ciclo(AppLifecycleState.hidden);
          expect(voz.micOpen, isFalse, reason: 'oyendo: $oyendo');
          expect(estado().phase, VoicePhase.idle);
          expect(estado().text ?? 'mañana', 'mañana');
          ciclo(AppLifecycleState.inactive);
          ciclo(AppLifecycleState.resumed);
          expect(voz.starts, 1, reason: 'al volver no se reabre solo');
          c.dispose();
        }
      },
    );

    test('al cambiar de cuenta o cerrar la sesión', () async {
      for (final nuevo in ['u2', null]) {
        await preparar();
        await empezar(base: 'mañana');
        voz
          ..emit(const SpeechListening())
          ..emit(const SpeechPartial('comprar'));
        c.read(_usuario.notifier).cambiar(nuevo);
        await pumpEventQueue();
        expect(voz.micOpen, isFalse, reason: '$nuevo');
        expect(estado().phase, VoicePhase.idle);
        expect(estado().text, isNull);
      }
    });
  });

  test('joinHeard: un espacio entre lo escrito y lo dicho, y 500 caracteres '
      'como mucho sin tocar lo escrito', () {
    expect(joinHeard('', 'pan'), 'pan');
    expect(joinHeard('comprar', 'pan'), 'comprar pan');
    expect(joinHeard('comprar ', 'pan'), 'comprar pan');
    expect(joinHeard('comprar', ''), 'comprar');
    expect(joinHeard('a' * 495, 'b' * 20), '${'a' * 495} ${'b' * 4}');
    expect(joinHeard('a' * 500, 'pan'), 'a' * 500);
  });
}
