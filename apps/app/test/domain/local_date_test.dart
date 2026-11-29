// Fecha de reloj sin zona del motor de ocurrencias (T008).
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';

LocalDate _d(String s) => LocalDate.parse(s);

void main() {
  test('parse y toString con ceros a la izquierda', () {
    final d = _d('2027-03-05');
    expect((d.year, d.month, d.day), (2027, 3, 5));
    expect(d.toString(), '2027-03-05');
    expect(LocalDate(2026, 1, 9).toString(), '2026-01-09');
  });

  test('rechaza fechas que no existen o mal formadas', () {
    expect(() => _d('2027-02-29'), throwsFormatException);
    expect(() => _d('2026-13-01'), throwsFormatException);
    expect(() => _d('2026-1-01'), throwsFormatException);
    expect(() => LocalDate(2100, 2, 29), throwsArgumentError);
  });

  test('años bisiestos: 2028 sí, 2100 no, 2000 sí', () {
    expect(LocalDate.isLeapYear(2028), isTrue);
    expect(LocalDate.isLeapYear(2100), isFalse);
    expect(LocalDate.isLeapYear(2000), isTrue);
    expect(LocalDate.isLeapYear(2027), isFalse);
    expect(LocalDate.daysInMonth(2028, 2), 29);
    expect(LocalDate.daysInMonth(2100, 2), 28);
    expect(_d('2028-02-28').addDays(1), _d('2028-02-29'));
    expect(_d('2100-02-28').addDays(1), _d('2100-03-01'));
    expect(_d('2028-02-10').lastDayOfMonth, 29);
    expect(_d('2027-04-10').lastDayOfMonth, 30);
    expect(_d('2027-12-10').lastDayOfMonth, 31);
  });

  test('suma de días con cambio de año y de mes', () {
    expect(_d('2026-12-31').addDays(1), _d('2027-01-01'));
    expect(_d('2027-01-01').addDays(-1), _d('2026-12-31'));
    expect(_d('2027-01-31').addDays(1), _d('2027-02-01'));
    expect(_d('2028-01-01').addDays(366), _d('2029-01-01'));
  });

  test('día del epoch, ida y vuelta', () {
    expect(_d('1970-01-01').epochDay, 0);
    expect(_d('1969-12-31').epochDay, -1);
    expect(LocalDate.fromEpochDay(_d('2100-03-01').epochDay), _d('2100-03-01'));
    expect(_d('2027-01-01').epochDay - _d('2026-12-31').epochDay, 1);
  });

  test('día ISO de la semana', () {
    expect(_d('2026-11-30').isoWeekday, 1); // lunes
    expect(_d('2026-12-03').isoWeekday, 4); // jueves
    expect(_d('2026-11-29').isoWeekday, 7); // domingo
    expect(_d('2028-02-29').isoWeekday, 2); // martes
  });

  test('orden e igualdad', () {
    expect(_d('2026-12-31').compareTo(_d('2027-01-01')), lessThan(0));
    expect(_d('2027-01-01') == LocalDate(2027, 1, 1), isTrue);
    expect({_d('2027-01-01'), LocalDate(2027, 1, 1)}.length, 1);
  });
}
