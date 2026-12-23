import 'package:flutter/semantics.dart' show SemanticsFlag;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/router.dart';
import 'package:taskillo/features/assistant/speech/speech_input.dart';
import 'package:taskillo/features/assistant/speech/voice_controller.dart';
import 'package:taskillo/features/assistant/speech/voice_notice.dart';
import 'package:taskillo/features/auth/auth_providers.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';

import '../../support/app_harness.dart';
import '../../support/fake_adapter.dart';
import '../../support/fake_speech_input.dart';
import '../../support/fakes.dart';

/// Martes 22 de diciembre de 2026, 10:00 en Madrid (09:00 UTC).
final ahora = DateTime.utc(2026, 12, 22, 9);

void main() {
  late FakeSpeechInput voz;

  Finder k(String clave) => find.byKey(Key(clave));

  Future<AppDePrueba> abrir(WidgetTester tester, {bool aceptado = true}) async {
    voz = FakeSpeechInput();
    final a = await montarApp(
      tester,
      usuario: usuarioEjemplo(),
      handler: rutas({
        'GET /me/sessions': (o) async => json(200, {'sessions': []}),
      }),
      overrides: [
        clockProvider.overrideWithValue(() => ahora),
        speechInputProvider.overrideWithValue(voz),
      ],
    );
    if (aceptado) {
      await a.container.read(voiceConsentProvider.notifier).accept('u1');
    }
    a.container.read(routerProvider).push('/asistente');
    await tester.pumpAndSettle();
    return a;
  }

  String campo(WidgetTester tester) =>
      tester.widget<TextField>(k('asistente-campo')).controller!.text;

  Future<void> micro(WidgetTester tester) async {
    await tester.tap(k('asistente-microfono'));
    await tester.pumpAndSettle();
  }

  Future<void> llega(WidgetTester tester, SpeechEvent e) async {
    voz.emit(e);
    await tester.pumpAndSettle();
  }

  /// Micrófono abierto y, con [oido], algo entendido.
  Future<void> dictar(WidgetTester tester, [String? oido]) async {
    await micro(tester);
    await llega(tester, const SpeechListening());
    if (oido != null) await llega(tester, SpeechPartial(oido));
    expect(voz.micOpen, isTrue);
  }

  testWidgets('el recordatorio está junto al campo antes de usar la voz y el '
      'micrófono está apagado', (tester) async {
    await abrir(tester);
    expect(
      find.text('La voz la reconoce Android y puede pasar por Google.'),
      findsOneWidget,
    );
    expect(find.byTooltip('Dictar'), findsOneWidget);
    expect(k('asistente-voz-estado'), findsNothing);
    expect(voz.starts, 0);
  });

  testWidgets('escenario 1: el primer toque explica adónde va el audio y solo '
      'escucha si se acepta', (tester) async {
    await abrir(tester, aceptado: false);
    await micro(tester);
    expect(k('voz-aviso'), findsOneWidget);
    expect(voz.starts, 0);
    await tester.tap(k('voz-aviso-no'));
    await tester.pumpAndSettle();
    expect(voz.starts, 0);
    expect(k('asistente-voz-estado'), findsNothing);

    await micro(tester);
    await tester.tap(k('voz-aviso-aceptar'));
    await tester.pumpAndSettle();
    expect(voz.starts, 1);
    expect(voz.micOpen, isTrue, reason: 'cerrar el aviso no lo apaga');
    await llega(tester, const SpeechListening());
    expect(find.textContaining('Escuchando'), findsOneWidget);
  });

  testWidgets('escenario 2: el texto sale mientras se habla, se añade a lo '
      'escrito, actualiza la tarjeta y nunca crea la tarea', (tester) async {
    final a = await abrir(tester);
    final claves = a.container.read(sharedPreferencesProvider).getKeys();
    await tester.enterText(k('asistente-campo'), 'mañana');
    await dictar(tester, 'a las');
    expect(campo(tester), 'mañana a las');
    await llega(tester, const SpeechPartial('a las 9 dentista'));
    expect(campo(tester), 'mañana a las 9 dentista');
    expect(find.text('Dentista'), findsOneWidget);
    expect(find.text('09:00'), findsOneWidget);
    await llega(tester, const SpeechDone('a las 9:30 dentista'));
    expect(campo(tester), 'mañana a las 9:30 dentista');
    expect(find.text('09:30'), findsOneWidget);
    expect(k('asistente-voz-estado'), findsNothing);
    expect(k('pantalla-asistente'), findsOneWidget);
    // Nada de lo dicho se guarda ni sale de la app.
    expect(await a.db.select(a.db.tasks).get(), isEmpty);
    expect(await a.db.select(a.db.syncOutbox).get(), isEmpty);
    expect(a.container.read(sharedPreferencesProvider).getKeys(), claves);
    expect(
      a.adapter.requests.where((r) => '${r.data}'.contains('dentista')),
      isEmpty,
    );
    // Y se puede corregir.
    await tester.enterText(k('asistente-campo'), 'mañana a las 10 dentista');
    await tester.pumpAndSettle();
    expect(find.text('10:00'), findsOneWidget);
  });

  testWidgets('escenario 3: cada fallo se dice, deja el texto intacto y se '
      'puede seguir escribiendo', (tester) async {
    await abrir(tester);
    for (final f in SpeechFailure.values) {
      await tester.enterText(k('asistente-campo'), 'comprar pan');
      await micro(tester);
      await llega(tester, SpeechFailed(f));
      expect(find.text(speechFailureText(f)), findsOneWidget, reason: '$f');
      expect(campo(tester), 'comprar pan');
      expect(k('asistente-voz-estado'), findsNothing);
      await tester.enterText(k('asistente-campo'), 'comprar pan mañana');
      await tester.pumpAndSettle();
      expect(find.text(speechFailureText(f)), findsNothing);
      expect(campo(tester), 'comprar pan mañana');
    }
    // Un fallo a mitad conserva también lo entendido.
    await dictar(tester, 'a las 9');
    await llega(tester, const SpeechFailed(SpeechFailure.network));
    expect(campo(tester), 'comprar pan mañana a las 9');
    // Reintentar quita el mensaje.
    await micro(tester);
    expect(k('asistente-voz-fallo'), findsNothing);
  });

  testWidgets('otro toque para y espera el resultado', (tester) async {
    await abrir(tester);
    await dictar(tester, 'comprar');
    await tester.tap(find.byTooltip('Parar'));
    await tester.pumpAndSettle();
    expect(voz.stops, 1);
    expect(voz.micOpen, isFalse);
    expect(find.textContaining('Escuchando'), findsNothing);
    await llega(tester, const SpeechDone('comprar pan'));
    expect(campo(tester), 'comprar pan');
    expect(find.byTooltip('Dictar'), findsOneWidget);
  });

  testWidgets('«Cancelar» apaga el micrófono y descarta lo entendido', (
    tester,
  ) async {
    await abrir(tester);
    await tester.enterText(k('asistente-campo'), 'mañana');
    await dictar(tester, 'comprar pan');
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(voz.micOpen, isFalse);
    expect(campo(tester), 'mañana');
    await llega(tester, const SpeechDone('comprar pan'));
    expect(campo(tester), 'mañana');
  });

  testWidgets('doble toque: una sola sesión y un solo aviso', (tester) async {
    await abrir(tester);
    final centro = tester.getCenter(k('asistente-microfono'));
    await tester.tapAt(centro);
    await tester.tapAt(centro);
    await tester.pumpAndSettle();
    expect(voz.starts, 1);
  });

  testWidgets('escribir mientras escucha apaga el micrófono y vale lo '
      'escrito', (tester) async {
    await abrir(tester);
    await dictar(tester, 'comprar');
    await tester.enterText(k('asistente-campo'), 'comprar leche');
    await tester.pumpAndSettle();
    expect(voz.micOpen, isFalse);
    await llega(tester, const SpeechDone('comprar pan'));
    expect(campo(tester), 'comprar leche');
  });

  group('escenario 4: el micrófono nunca queda abierto', () {
    testWidgets('al cerrar sin texto; un resultado tardío no hace nada', (
      tester,
    ) async {
      await abrir(tester);
      await dictar(tester);
      await tester.tap(k('asistente-cerrar'));
      await tester.pump();
      expect(voz.micOpen, isFalse, reason: 'ya antes de acabar la animación');
      await tester.pumpAndSettle();
      expect(k('pantalla-asistente'), findsNothing);
      await llega(tester, const SpeechDone('tarde'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('con el Atrás del sistema y texto dictado: se apaga, pregunta '
        'y no pierde lo entendido', (tester) async {
      await abrir(tester);
      await dictar(tester, 'comprar pan');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(voz.micOpen, isFalse);
      expect(find.text('¿Descartar los cambios?'), findsOneWidget);
      await tester.tap(find.text('Seguir editando'));
      await tester.pumpAndSettle();
      expect(campo(tester), 'comprar pan');
      expect(voz.micOpen, isFalse);
    });

    testWidgets('al pasar a segundo plano', (tester) async {
      await abrir(tester);
      await dictar(tester, 'comprar');
      for (final s in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      expect(voz.micOpen, isFalse);
      for (final s in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await tester.pumpAndSettle();
      expect(voz.starts, 1);
      expect(k('asistente-voz-estado'), findsNothing);
    });

    testWidgets('a los 60 segundos, con lo dicho en el campo', (tester) async {
      await abrir(tester);
      await dictar(tester, 'comprar pan');
      await tester.pump(voiceLimit);
      expect(voz.micOpen, isFalse);
      await tester.pumpAndSettle();
      expect(campo(tester), 'comprar pan');
    });

    testWidgets('al perder la sesión', (tester) async {
      final a = await abrir(tester);
      await dictar(tester, 'comprar');
      await a.container.read(sessionProvider.notifier).sesionCaducada();
      await tester.pumpAndSettle();
      expect(voz.micOpen, isFalse);
      expect(k('pantalla-asistente'), findsNothing);
    });

    testWidgets('al girar la pantalla sigue la misma sesión, y al salir se '
        'apaga', (tester) async {
      await abrir(tester);
      tester.view.physicalSize = const Size(400, 860);
      await tester.pumpAndSettle();
      await dictar(tester, 'comprar');
      tester.view.physicalSize = const Size(860, 400);
      await tester.pumpAndSettle();
      expect(voz.starts, 1);
      await llega(tester, const SpeechPartial('comprar pan'));
      expect(campo(tester), 'comprar pan');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(voz.micOpen, isFalse);
    });

    testWidgets('al abrir algo encima (diálogo o «Más opciones»): lo entendido '
        'se queda', (tester) async {
      await abrir(tester);
      await dictar(tester, 'comprar pan');
      await tester.tap(k('asistente-titulo'));
      await tester.pumpAndSettle();
      expect(k('asistente-titulo-campo'), findsOneWidget);
      expect(voz.micOpen, isFalse);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(campo(tester), 'comprar pan');

      await dictar(tester, 'mañana');
      await tocar(tester, k('asistente-mas-opciones'));
      expect(voz.micOpen, isFalse);
      expect(k('tarea-form-titulo'), findsOneWidget);
    });

    testWidgets('al crear la tarea, que lleva lo que se ve', (tester) async {
      final a = await abrir(tester);
      await dictar(tester, 'comprar pan');
      await tester.tap(k('asistente-crear'));
      expect(voz.micOpen, isFalse, reason: 'antes de guardar');
      await tester.pumpAndSettle();
      final t = (await a.db.select(a.db.tasks).get()).single;
      expect(t.title, 'Comprar pan');
    });
  });

  testWidgets('los estados se anuncian al lector de pantalla y el botón dice '
      'qué hace', (tester) async {
    final semantica = tester.ensureSemantics();
    await abrir(tester);
    bool anunciado(String clave) => tester
        .getSemantics(k(clave))
        // ignore: deprecated_member_use
        .hasFlag(SemanticsFlag.isLiveRegion);
    await micro(tester);
    expect(anunciado('asistente-voz-estado'), isTrue);
    expect(find.text('Preparando el micrófono…'), findsOneWidget);
    await llega(tester, const SpeechListening());
    expect(find.byTooltip('Parar'), findsOneWidget);
    await llega(tester, const SpeechClosing());
    expect(find.text('Terminando…'), findsOneWidget);
    await llega(tester, const SpeechFailed(SpeechFailure.noSpeech));
    expect(anunciado('asistente-voz-fallo'), isTrue);
    semantica.dispose();
  });

  testWidgets('sin reconocimiento en la plataforma no hay micrófono ni '
      'recordatorio', (tester) async {
    final a = await montarApp(
      tester,
      usuario: usuarioEjemplo(),
      handler: rutas({
        'GET /me/sessions': (o) async => json(200, {'sessions': []}),
      }),
      overrides: [speechInputProvider.overrideWithValue(null)],
    );
    a.container.read(routerProvider).push('/asistente');
    await tester.pumpAndSettle();
    expect(k('pantalla-asistente'), findsOneWidget);
    expect(k('asistente-microfono'), findsNothing);
    expect(find.textContaining('Google'), findsNothing);
  });
}
