// Guardia: el texto del periodo del Cuadrante (fecha de la cabecera) nunca se
// corta, a 360 dp con la letra al 130 %, 600, 900 y 1280 dp, en una semana que
// cruza de mes y en otra que cruza de año. Además, con el armazón real (raíl) y
// "Error al sincronizar", la cabecera de días, el periodo y el título con la letra al
// 150 y 200 %: ningún número ni palabra cortado o partido.
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/schedule/day_screen.dart';
import 'package:taskillo/features/schedule/schedule_providers.dart';
import 'package:taskillo/sync/sync_status.dart';

import '../../goldens/laminas.dart';
import '../../support/app_harness.dart';
import '../../support/fake_adapter.dart';
import '../../support/fake_tasks_repo.dart';
import '../../support/fakes.dart';

DateTime _reloj() => DateTime.utc(2026, 12, 9, 9, 15);

class _ConError extends SyncStatusNotifier {
  @override
  SyncStatus build() => const SyncStatus(SyncKind.error, pending: 1);
}

/// Cuadrante en Semana dentro de la app entera (con raíl o barra inferior).
Future<void> _montarSemana(
  WidgetTester tester,
  double ancho,
  double letra,
  LocalDate dia,
) async {
  final a = await montarApp(
    tester,
    usuario: usuarioEjemplo(),
    handler: rutas({
      'GET /me/sessions': (o) async => json(200, {'sessions': []}),
    }),
    overrides: [syncStatusProvider.overrideWith(_ConError.new)],
  );
  tester.view.physicalSize = Size(ancho, 900);
  await tester.pumpAndSettle();
  await irAPestana(tester, 'Cuadrante');
  a.container.read(scheduleModeProvider.notifier).set(ScheduleMode.week);
  a.container.read(selectedDayProvider.notifier).select(dia);
  tester.platformDispatcher.textScaleFactorTestValue = letra;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpAndSettle();
}

/// El párrafo se lee entero: sin líneas de más, sin alto ni ancho recortados, sin
/// partir un número ni una palabra y con al menos 11 sp reales. Con [unaLinea],
/// además, en una sola línea.
void _seLeeEntero(
  WidgetTester tester,
  Finder parrafo, {
  required bool unaLinea,
}) {
  final p = tester.renderObject<RenderParagraph>(parrafo);
  final texto = p.text.toPlainText();
  expect(p.didExceedMaxLines, isFalse, reason: '"$texto" excede líneas');
  expect(
    p.size.height,
    greaterThanOrEqualTo(p.getMinIntrinsicHeight(p.size.width) - 0.5),
    reason: '"$texto" recortado en alto',
  );
  if (unaLinea) {
    expect(
      p.size.width,
      greaterThanOrEqualTo(p.getMaxIntrinsicWidth(double.infinity) - 0.5),
      reason: '"$texto" no cabe en una línea',
    );
  }
  for (final palabra in RegExp(r'[^ ]+').allMatches(texto)) {
    final cajas = p.getBoxesForSelection(
      TextSelection(baseOffset: palabra.start, extentOffset: palabra.end),
    );
    expect(
      {for (final c in cajas) c.top.round()},
      hasLength(1),
      reason: '"${palabra[0]}" partido en "$texto"',
    );
  }
  final escala = tester.getRect(parrafo).width / p.size.width;
  final fuente = p.textScaler.scale(p.text.style!.fontSize!) * escala;
  expect(fuente, greaterThanOrEqualTo(11), reason: '"$texto" ilegible');
}

void main() {
  const grandes = [
    (320.0, 2.0),
    (360.0, 2.0),
    (700.0, 2.0),
    (1100.0, 1.0),
    (1100.0, 1.15),
    (1100.0, 1.3),
    (1100.0, 1.5),
    (1100.0, 2.0),
    (1150.0, 1.0),
    (1150.0, 1.5),
    // Justo en el límite: el periodo sigue en la barra.
    (1210.0, 1.1),
    (1270.0, 1.15),
    (1440.0, 1.3),
    (1660.0, 1.5),
    (2210.0, 2.0),
    (1150.0, 2.0),
    (1280.0, 1.5),
    (1280.0, 2.0),
  ];
  for (final (ancho, letra) in grandes) {
    for (final e in {
      'del 7 al 13': LocalDate(2026, 12, 9),
      'que cruza de año': LocalDate(2026, 12, 30),
    }.entries) {
      testWidgets('semana ${e.key} a $ancho dp y letra $letra: nada cortado', (
        tester,
      ) async {
        await _montarSemana(tester, ancho, letra, e.value);
        expect(tester.takeException(), isNull);

        final textos = find.descendant(
          of: find.byKey(const Key('semana-cabecera')),
          matching: find.byType(RichText),
        );
        // Compacto y medio: letra y número por día; amplio: un texto por día.
        expect(textos, findsNWidgets(ancho >= 1100 ? 7 : 14));
        for (var i = 0; i < textos.evaluate().length; i++) {
          final t = textos.at(i);
          _seLeeEntero(tester, t, unaLinea: true);
          final r = tester.getRect(t);
          expect(r.left, greaterThanOrEqualTo(0));
          expect(r.right, lessThanOrEqualTo(ancho));
        }

        _seLeeEntero(
          tester,
          find.byKey(const Key('cuadrante-periodo')),
          unaLinea: ancho >= 1100,
        );

        final barra = find.descendant(
          of: find.byKey(const Key('pantalla-cuadrante')),
          matching: find.byType(AppBar),
        );
        _seLeeEntero(
          tester,
          find.descendant(of: barra, matching: find.text('Cuadrante')),
          unaLinea: true,
        );

        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
    }
  }

  for (final ancho in [360.0, 1280.0]) {
    testWidgets('a $ancho dp y 200 %: horas del eje en Semana y Día', (
      tester,
    ) async {
      await _montarSemana(tester, ancho, 2, LocalDate(2026, 12, 9));
      final hora = find.descendant(
        of: find.byKey(const Key('pantalla-cuadrante')),
        matching: find.text('09:00'),
      );
      _seLeeEntero(tester, hora, unaLinea: true);
      await tester.tap(find.text('Día'));
      await tester.pumpAndSettle();
      _seLeeEntero(tester, hora, unaLinea: true);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });

    // La tira de días del Calendario (mes y semana) usa círculos de 40 dp.
    testWidgets('a $ancho dp y 200 %: números de la tira del Calendario', (
      tester,
    ) async {
      await _montarSemana(tester, ancho, 2, LocalDate(2026, 12, 9));
      await irAPestana(tester, 'Calendario');
      final numeros = find.descendant(
        of: find.byWidgetPredicate((w) {
          final k = w.key;
          return k is ValueKey<String> && k.value.startsWith('dia-2026-');
        }),
        matching: find.byType(RichText),
      );
      expect(numeros.evaluate().length, greaterThanOrEqualTo(7));
      for (var i = 0; i < numeros.evaluate().length; i++) {
        _seLeeEntero(tester, numeros.at(i), unaLinea: true);
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }

  for (final ancho in [360.0, 800.0, 1280.0]) {
    testWidgets('tocar la fecha abre el selector a $ancho dp', (tester) async {
      await _montarSemana(tester, ancho, 1, LocalDate(2026, 12, 9));
      expect(find.byType(DatePickerDialog), findsNothing);
      await tester.tap(find.byKey(const Key('cuadrante-fecha')));
      await tester.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }

  const anchos = [(360.0, 1.3), (600.0, 1.0), (900.0, 1.0), (1280.0, 1.0)];
  final semanas = {
    'cruza de mes': LocalDate(2026, 12, 2), // 30 nov – 6 dic
    'cruza de año': LocalDate(2026, 12, 30), // 28 dic 2026 – 3 ene 2027
  };

  for (final (ancho, letra) in anchos) {
    for (final e in semanas.entries) {
      testWidgets('periodo sin cortar a $ancho dp, semana ${e.key}', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = letra;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await montarVista(
          tester,
          pantalla: const DayScreen(),
          preparar: laminaTrece,
          grupos: gruposLamina,
          reloj: _reloj,
          tamano: Size(ancho, 900),
        );
        final c = ProviderScope.containerOf(
          tester.element(find.byType(DayScreen)),
        );
        c.read(scheduleModeProvider.notifier).set(ScheduleMode.week);
        c.read(selectedDayProvider.notifier).select(e.value);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final finder = find.byKey(const Key('cuadrante-periodo'));
        final p = tester.renderObject<RenderParagraph>(finder);
        expect(p.didExceedMaxLines, isFalse, reason: 'recortado');
        // Dentro de su botón, que no se pasa del ancho de la ventana.
        final texto = tester.getRect(finder);
        final boton = tester.getRect(find.byKey(const Key('cuadrante-fecha')));
        expect(boton.left, greaterThanOrEqualTo(0));
        expect(boton.right, lessThanOrEqualTo(ancho));
        expect(texto.left, greaterThanOrEqualTo(boton.left - 0.5));
        expect(texto.right, lessThanOrEqualTo(boton.right + 0.5));
        expect(texto.top, greaterThanOrEqualTo(boton.top - 0.5));
        expect(texto.bottom, lessThanOrEqualTo(boton.bottom + 0.5));
        if (ancho >= 1100) {
          // En la barra (alto fijo): una sola línea y legible (>= 11 sp reales).
          expect(
            p.size.height,
            lessThan(30 * letra),
            reason: "más de una línea",
          );
          final escala = texto.width / p.size.width;
          expect(16 * escala, greaterThanOrEqualTo(11), reason: 'ilegible');
          final barra = tester.getRect(find.byType(AppBar));
          expect(texto.bottom, lessThanOrEqualTo(barra.bottom));
        }
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
    }
  }
}
