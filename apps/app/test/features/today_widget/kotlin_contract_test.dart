// Los nombres que Dart y Kotlin escriben cada uno por su lado
// (contracts/widget-snapshot.md de la spec 006): si uno cambia solo, ningún
// compilador lo nota.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/background/background_tasks.dart';
import 'package:taskillo/features/today_widget/today_surface.dart';

String _kotlin(String fichero) => File(
  'android/app/src/main/kotlin/dev/devkomp/taskillo/today/$fichero',
).readAsStringSync();

void main() {
  test('Kotlin lee la instantánea con la clave con la que Dart la guarda', () {
    expect(_kotlin('TodayStore.kt'), contains('"$kTodaySnapshotKey"'));
  });

  test('el widget que repinta Dart es la clase que existe', () {
    final partes = kTodayWidgetProvider.split('.');
    final fuente = _kotlin('${partes.last}.kt');
    final paquete = partes.sublist(0, partes.length - 1).join('.');
    expect(fuente, contains('package $paquete'));
    expect(fuente, contains('class ${partes.last} '));
  });

  // QA del bloque 6 de la 006, hallazgo 2: `set` y `setAndAllowWhileIdle`,
  // programadas con horas de antelación, pueden llegar una hora tarde.
  test('el cambio de día se programa con una ventana de 10 minutos', () {
    final fuente = _kotlin('TodayRefresh.kt');
    expect(fuente, contains('alarms.setWindow('));
    expect(fuente, contains('10 * 60 * 1000L'));
    expect(fuente, isNot(contains('alarms.set(')));
    expect(fuente, isNot(contains('alarms.setAndAllowWhileIdle(')));
  });

  // Segunda revisión de ese QA: el JUnit prueba `acceptsTap`, no que el
  // receptor la use.
  test('el receptor filtra el doble toque antes de ocultar la tarea', () {
    final fuente = _kotlin('TodayActionReceiver.kt');
    final filtro = fuente.indexOf('if (!TodayStore.acceptsTap(context)) return');
    final ocultar = fuente.indexOf('TodayStore.hide(');
    expect(filtro, isNonNegative);
    expect(ocultar, greaterThan(filtro));
    expect('TodayStore.markTap('.allMatches(fuente), hasLength(2));
  });

  test('Kotlin encola la tarea que despacha el callbackDispatcher', () {
    expect(_kotlin('BackgroundWork.kt'), contains('"$kWidgetActionTask"'));
  });
}
