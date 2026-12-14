// Guardia: el texto del periodo del Cuadrante (fecha de la cabecera) nunca se
// corta, a 360 dp con la letra al 130 %, 600, 900 y 1280 dp, en una semana que
// cruza de mes y en otra que cruza de año.
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/schedule/day_screen.dart';
import 'package:taskillo/features/schedule/schedule_providers.dart';

import '../../goldens/laminas.dart';
import '../../support/fake_tasks_repo.dart';

DateTime _reloj() => DateTime.utc(2026, 12, 9, 9, 15);

void main() {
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
