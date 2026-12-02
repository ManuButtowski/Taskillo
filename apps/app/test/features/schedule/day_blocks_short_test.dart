// T042 y T043: bloques cortos del cuadrante con letra al 100 % y al 130 %.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/schedule/day_screen.dart';

import '../../support/fake_tasks_repo.dart';

final _hoy = hoyDePrueba;
const _alturaHora = 56.0;

DateTime _reloj() => DateTime.utc(2027, 3, 10, 9, 30);

Future<void> _montar(
  WidgetTester tester,
  double letra,
  void Function(FakeTasksRepo) preparar,
) async {
  tester.platformDispatcher.textScaleFactorTestValue = letra;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await montarVista(
    tester,
    pantalla: const DayScreen(),
    preparar: preparar,
    reloj: _reloj,
  );
}

Rect _rect(WidgetTester tester, String clave) {
  final eje = tester.getTopLeft(find.byKey(const Key('cuadrante-eje')));
  return tester.getRect(find.byKey(Key(clave))).shift(-eje);
}

void main() {
  for (final letra in [1.0, 1.3]) {
    final etiqueta = '${(letra * 100).round()} %';

    pruebaDeVista('T042 dos bloques contiguos de 15 min no desbordan ($etiqueta)',
        (tester) async {
      await _montar(tester, letra, (r) {
        r.anadir('c', 'Alarma C', fecha: _hoy, hora: 16 * 60 + 26, duracion: 15);
        r.anadir('g', 'Alarma G', fecha: _hoy, hora: 16 * 60 + 42, duracion: 15);
      });
      expect(tester.takeException(), isNull);
      expect(find.text('Alarma C'), findsOneWidget);
      expect(find.text('Alarma G'), findsOneWidget);
    });

    pruebaDeVista('T042 bloques de 30 y 60 min con título largo no desbordan '
        '($etiqueta)', (tester) async {
      const largo = 'Revisión trimestral con todo el equipo de producto y diseño';
      await _montar(tester, letra, (r) {
        r.anadir('a', largo, fecha: _hoy, hora: 9 * 60, duracion: 30);
        r.anadir('b', largo, fecha: _hoy, hora: 11 * 60, duracion: 60);
      });
      expect(tester.takeException(), isNull);
    });

    pruebaDeVista('T042 el título completo queda en Semantics ($etiqueta)',
        (tester) async {
      const largo = 'Revisión trimestral con todo el equipo de producto y diseño';
      final semantica = tester.ensureSemantics();
      await _montar(tester, letra, (r) {
        r.anadir('c', 'Alarma C', fecha: _hoy, hora: 16 * 60 + 26, duracion: 15);
        r.anadir('g', 'Alarma G', fecha: _hoy, hora: 16 * 60 + 42, duracion: 15);
        r.anadir('a', largo, fecha: _hoy, hora: 9 * 60, duracion: 30);
      });
      expect(find.bySemanticsLabel(RegExp('^Alarma C, 16:26')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^Alarma G, 16:42')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^$largo, 09:00')), findsOneWidget);
      semantica.dispose();
    });

    pruebaDeVista('T043 tres bloques contiguos de 15 min se separan y siguen en '
        'su hora ($etiqueta)', (tester) async {
      final horas = [16 * 60 + 26, 16 * 60 + 42, 16 * 60 + 57];
      await _montar(tester, letra, (r) {
        for (var i = 0; i < horas.length; i++) {
          r.anadir('t$i', 'Tarea $i', fecha: _hoy, hora: horas[i], duracion: 15);
        }
      });
      expect(tester.takeException(), isNull);
      final rects = [for (var i = 0; i < 3; i++) _rect(tester, 'bloque-t$i')];
      for (var i = 0; i < 3; i++) {
        expect(rects[i].top, closeTo(horas[i] / 60 * _alturaHora, 0.5));
        expect(rects[i].left, rects[0].left);
      }
      for (var i = 0; i < 2; i++) {
        expect(rects[i].bottom, lessThan(rects[i + 1].top));
        expect(rects[i + 1].top - rects[i].bottom, greaterThanOrEqualTo(1));
      }
    });
  }
}
