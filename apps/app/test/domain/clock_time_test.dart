import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/domain/clock_time.dart';

void main() {
  test('HH:MM a minutos del día', () {
    expect(parseClockTime('00:00'), 0);
    expect(parseClockTime('09:05'), 545);
    expect(parseClockTime('23:59'), 1439);
  });

  test('minutos del día a HH:MM con ceros a la izquierda', () {
    expect(formatClockTime(0), '00:00');
    expect(formatClockTime(545), '09:05');
    expect(formatClockTime(1439), '23:59');
  });

  test('ida y vuelta en todo el día', () {
    for (var m = 0; m < 1440; m++) {
      expect(parseClockTime(formatClockTime(m)), m);
    }
  });

  test('rechaza horas fuera del patrón del contrato', () {
    for (final s in ['24:00', '9:05', '12:60', 'aa:bb', '12:3', '12:345', '']) {
      expect(() => parseClockTime(s), throwsFormatException, reason: s);
    }
  });
}
