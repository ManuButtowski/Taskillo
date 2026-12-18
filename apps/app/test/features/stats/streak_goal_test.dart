// Tarjeta de racha y diálogo de la meta diaria (spec 007, T018; research R4 y R12): valores de 1
// al tope, "Se aplica desde mañana", meta guardada y errores sin red. Los ajustes son un
// controlador de prueba (el repositorio real y su red ya los cubre `gamification_repository_test`);
// la racha sale de los completados reales de una base en memoria. Hoy es el martes 15 de diciembre
// de 2026.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/cups/streaks.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/auth/auth_repository.dart';
import 'package:taskillo/features/stats/gamification_repository.dart';
import 'package:taskillo/features/stats/streak_goal_dialog.dart';

import '../../support/copas.dart';
import '../../support/stats_harness.dart';

final _hoy = LocalDate(2026, 12, 15);

/// Ajustes de prueba: guardan lo que se pide (o lanzan [error]) y lo anotan.
class _Ajustes extends GamificationSettingsController {
  _Ajustes({this.metas = const [], this.tope = 20, this.error});

  final List<StreakGoal> metas;
  final int tope;
  final AuthException? error;
  final guardadas = <int>[];

  @override
  GamificationSettings build() =>
      GamificationSettings(dailyCupCap: tope, streakGoals: metas);

  @override
  Future<void> refresh(String owner) async {}

  @override
  Future<void> updateStreakGoal(String owner, int goal) async {
    await Future<void>.delayed(const Duration(milliseconds: 10));
    if (error != null) throw error!;
    guardadas.add(goal);
    state = GamificationSettings(
      dailyCupCap: tope,
      streakGoals: [
        ...metas,
        StreakGoal(effectiveFrom: _hoy.addDays(1), goal: goal),
      ],
    );
  }
}

void main() {
  setUpAll(initTimeZones);

  Future<_Ajustes> montar(
    WidgetTester tester, {
    _Ajustes? ajustes,
    Future<void> Function(AppDatabase db)? datos,
    Size tamano = const Size(400, 900),
    double letra = 1,
  }) async {
    final a = ajustes ?? _Ajustes();
    final base = baseEnMemoria();
    addTearDown(base.close);
    if (datos != null) await datos(base);
    await montarEstadisticas(
      tester,
      const StreakCard(),
      db: base,
      ahora: DateTime.utc(2026, 12, 15, 11),
      tamano: tamano,
      letra: letra,
      overrides: [gamificationSettingsProvider.overrideWith(() => a)],
    );
    return a;
  }

  String texto(WidgetTester tester, String clave) =>
      tester.widget<Text>(find.byKey(Key(clave))).data!;

  group('tarjeta de racha', () {
    testWidgets('racha actual, máxima y meta de hoy', (tester) async {
      await montar(
        tester,
        datos: (db) async {
          for (final d in ['2026-12-13', '2026-12-14', '2026-12-15']) {
            await sembrarCompletado(db, d);
          }
          for (final d in [
            '2026-12-01',
            '2026-12-02',
            '2026-12-03',
            '2026-12-04',
          ]) {
            await sembrarCompletado(db, d);
          }
        },
      );

      expect(texto(tester, 'racha-actual'), '3 días');
      expect(texto(tester, 'racha-maxima'), 'Máxima: 4 días');
      expect(texto(tester, 'meta-de-hoy'), 'Meta diaria: 1 copa');
      expect(find.byKey(const Key('meta-de-manana')), findsNothing);
      expect(find.byKey(const Key('racha-pendiente')), findsNothing);
    });

    testWidgets('una racha provisional lo dice', (tester) async {
      await montar(
        tester,
        datos: (db) async {
          await sembrarCompletado(db, '2026-12-14');
          await sembrarCompletado(db, '2026-12-15', confirmado: false);
        },
      );

      expect(texto(tester, 'racha-actual'), '2 días');
      expect(find.byKey(const Key('racha-pendiente')), findsOneWidget);
    });

    testWidgets('una meta que cambia mañana se muestra aparte', (tester) async {
      await montar(
        tester,
        ajustes: _Ajustes(
          metas: [
            StreakGoal(effectiveFrom: LocalDate(2026, 11, 1), goal: 2),
            StreakGoal(effectiveFrom: _hoy.addDays(1), goal: 5),
          ],
        ),
      );

      expect(texto(tester, 'meta-de-hoy'), 'Meta diaria: 2 copas');
      expect(texto(tester, 'meta-de-manana'), 'Desde mañana: 5 copas');
    });
  });

  group('diálogo de la meta', () {
    Future<void> abrir(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('cambiar-meta')));
      await tester.pumpAndSettle();
    }

    testWidgets('abre con la meta de mañana y explica el rango y cuándo rige', (
      tester,
    ) async {
      await montar(
        tester,
        ajustes: _Ajustes(
          metas: [StreakGoal(effectiveFrom: LocalDate(2026, 11, 1), goal: 3)],
        ),
      );
      await abrir(tester);

      expect(texto(tester, 'meta-valor'), '3');
      expect(
        texto(tester, 'meta-ayuda'),
        'De 1 a 20 copas. Se aplica desde mañana.',
      );
      expect(find.byKey(const Key('meta-error')), findsNothing);
    });

    testWidgets('sube y baja de 1 al tope, sin salirse', (tester) async {
      await montar(tester, ajustes: _Ajustes(tope: 3));
      await abrir(tester);
      IconButton boton(String k) =>
          tester.widget<IconButton>(find.byKey(Key(k)));

      // Meta 1: no se puede bajar.
      expect(texto(tester, 'meta-valor'), '1');
      expect(boton('meta-menos').onPressed, isNull);
      await tester.tap(find.byKey(const Key('meta-mas')));
      await tester.tap(find.byKey(const Key('meta-mas')));
      await tester.pump();
      expect(texto(tester, 'meta-valor'), '3');
      // En el tope: no se puede subir.
      expect(boton('meta-mas').onPressed, isNull);
      expect(
        texto(tester, 'meta-ayuda'),
        'De 1 a 3 copas. Se aplica desde mañana.',
      );
      await tester.tap(find.byKey(const Key('meta-menos')));
      await tester.pump();
      expect(texto(tester, 'meta-valor'), '2');
    });

    testWidgets('una meta mayor que el tope se recorta al abrir', (
      tester,
    ) async {
      await montar(
        tester,
        ajustes: _Ajustes(
          tope: 5,
          metas: [StreakGoal(effectiveFrom: LocalDate(2026, 11, 1), goal: 9)],
        ),
      );
      await abrir(tester);

      expect(texto(tester, 'meta-valor'), '5');
    });

    testWidgets(
      'guardar envía la meta, cierra el diálogo y la tarjeta muestra "desde mañana"',
      (tester) async {
        final ajustes = await montar(tester);
        await abrir(tester);
        await tester.tap(find.byKey(const Key('meta-mas')));
        await tester.tap(find.byKey(const Key('meta-mas')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('meta-guardar')));
        await tester.pump();
        // Mientras guarda no se puede tocar nada.
        expect(find.text('Guardando…'), findsOneWidget);
        expect(
          tester
              .widget<TextButton>(find.byKey(const Key('meta-cancelar')))
              .onPressed,
          isNull,
        );
        await tester.pumpAndSettle();

        expect(ajustes.guardadas, [3]);
        expect(find.byType(AlertDialog), findsNothing);
        expect(texto(tester, 'meta-de-hoy'), 'Meta diaria: 1 copa');
        expect(texto(tester, 'meta-de-manana'), 'Desde mañana: 3 copas');
      },
    );

    testWidgets('cancelar no guarda nada', (tester) async {
      final ajustes = await montar(tester);
      await abrir(tester);
      await tester.tap(find.byKey(const Key('meta-mas')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('meta-cancelar')));
      await tester.pumpAndSettle();

      expect(ajustes.guardadas, isEmpty);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byKey(const Key('meta-de-manana')), findsNothing);
    });

    testWidgets(
      'sin red: aviso claro, el diálogo sigue abierto y no cambia nada',
      (tester) async {
        final ajustes = await montar(
          tester,
          ajustes: _Ajustes(error: const AuthException('network', 'sin red')),
        );
        await abrir(tester);
        await tester.tap(find.byKey(const Key('meta-mas')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('meta-guardar')));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.byKey(const Key('meta-error')), findsOneWidget);
        expect(
          find.textContaining('Cambiar la meta necesita conexión'),
          findsOneWidget,
        );
        expect(ajustes.guardadas, isEmpty);
        // Se puede volver a intentar.
        expect(
          tester
              .widget<FilledButton>(find.byKey(const Key('meta-guardar')))
              .onPressed,
          isNotNull,
        );
        expect(texto(tester, 'meta-valor'), '2');
        await tester.tap(find.byKey(const Key('meta-cancelar')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('meta-de-manana')), findsNothing);
      },
    );

    testWidgets('con un error del servidor, el aviso dice qué pasó', (
      tester,
    ) async {
      await montar(
        tester,
        ajustes: _Ajustes(
          error: const AuthException('internal_error', 'x', status: 500),
        ),
      );
      await abrir(tester);
      await tester.tap(find.byKey(const Key('meta-guardar')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('meta-error')), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget);
    });

    testWidgets('a 360 dp con la letra al 130 % cabe y se puede desplazar', (
      tester,
    ) async {
      await montar(
        tester,
        ajustes: _Ajustes(error: const AuthException('network', 'sin red')),
        tamano: const Size(360, 640),
        letra: 1.3,
      );
      await abrir(tester);
      await tester.tap(find.byKey(const Key('meta-guardar')));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('meta-error')), findsOneWidget);
    });
  });
}
