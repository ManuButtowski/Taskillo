import 'package:task_parser/src/dates.dart';
import 'package:task_parser/src/text.dart';
import 'package:task_parser/task_parser.dart';
import 'package:test/test.dart';

/// Fecha dicha (sin la que implica una hora) en [s] con hoy = [hoy] (martes 2026-12-22 por defecto).
String? f(String s, {String hoy = '2026-12-22'}) =>
    pickDate(findDates(normalizeText(s), hoy))?.date;

Set<ParseIssue> avisos(String s, {String hoy = '2026-12-22'}) =>
    parseTask(s, today: hoy, nowMinutes: 600).issues;

void main() {
  group('relativas (G1)', () {
    final casos = <String, String>{
      'hoy': '2026-12-22',
      'mañana': '2026-12-23',
      'pasado mañana': '2026-12-24',
      'ayer': '2026-12-21',
      'en 3 días': '2026-12-25',
      'dentro de 3 días': '2026-12-25',
      'dentro de una semana': '2026-12-29',
      'dentro de 2 semanas': '2027-01-05',
      'en un día': '2026-12-23',
      'en dos semanas': '2027-01-05',
      'MAÑANA': '2026-12-23',
    };
    casos.forEach((s, d) => test(s, () => expect(f(s), d)));

    test('«de la mañana» y «por la mañana» no son mañana', () {
      expect(f('a las 9 de la mañana'), isNull);
      expect(f('a las 9 por la mañana'), isNull);
      expect(f('esta mañana'), isNull);
    });
  });

  group('día del mes (G1)', () {
    test('el próximo desde hoy incluido', () {
      expect(f('el 27'), '2026-12-27');
      expect(f('el día 27'), '2026-12-27');
      expect(f('día 27'), '2026-12-27');
      expect(f('el 22'), '2026-12-22');
      expect(f('el 21'), '2027-01-21');
    });
    test('el 31 salta los meses sin 31', () {
      expect(f('el 31', hoy: '2027-02-01'), '2027-03-31');
      expect(f('el 31', hoy: '2026-12-22'), '2026-12-31');
      expect(f('el 30', hoy: '2027-01-31'), '2027-03-30');
    });
    test('fin de año', () {
      expect(f('el 1', hoy: '2026-12-31'), '2027-01-01');
      expect(f('mañana', hoy: '2026-12-31'), '2027-01-01');
    });
    test('un número seguido de un contable o de una unidad no es fecha', () {
      expect(f('pagar el 27 euros'), isNull);
      expect(f('quedan el 27 horas'), isNull);
      expect(f('27 euros'), isNull);
    });
  });

  group('mes con nombre y numéricas (G1)', () {
    final casos = <String, String>{
      'el 3 de marzo': '2027-03-03',
      '3 de marzo': '2027-03-03',
      'el 3 de Marzo': '2027-03-03',
      'el tres de marzo': '2027-03-03',
      '3/3': '2027-03-03',
      'el 3/3': '2027-03-03',
      'el 3 de marzo de 2025': '2025-03-03',
      '3/3/2025': '2025-03-03',
      '3-3-25': '2025-03-03',
      '3-3-2025': '2025-03-03',
      '2025-03-03': '2025-03-03',
      'el 22 de diciembre': '2026-12-22',
      'el 21 de diciembre': '2027-12-21',
      'el 31 de diciembre': '2026-12-31',
    };
    casos.forEach((s, d) => test(s, () => expect(f(s), d)));

    test('siempre día/mes', () {
      expect(f('12/3'), '2027-03-12');
      expect(f('3/12'), '2026-12-03'.replaceFirst('2026', '2027'));
    });
    test('el 29 de febrero espera al próximo bisiesto', () {
      expect(f('el 29 de febrero', hoy: '2027-01-10'), '2028-02-29');
      expect(f('el 29 de febrero', hoy: '2028-02-29'), '2028-02-29');
      expect(f('el 29 de febrero', hoy: '2028-03-01'), '2032-02-29');
    });
    test('años de 2000 a 2100', () {
      expect(f('3/3/1999'), isNull);
      expect(f('3/3/2101'), isNull);
      expect(f('el 3 de marzo de 2100'), '2100-03-03');
      // Un año fuera de rango no entra en la fecha: queda la próxima.
      expect(f('el 3 de marzo de 1999'), '2027-03-03');
    });
    test('1/2 kilo no es fecha', () {
      expect(f('comprar 1/2 kilo'), isNull);
    });
  });

  group('fechas que no existen (G1)', () {
    for (final s in [
      'el 31 de febrero',
      'el 30 de febrero',
      'el 31 de abril',
      'el 31 de junio',
      'el 31 de septiembre',
      'el 31 de noviembre',
      '31/02',
      '31/4',
      'el 29 de febrero de 2027',
      '29/2/2027',
      '2027-02-29',
    ]) {
      test(s, () {
        expect(f('dentista $s'), isNull);
        expect(avisos('dentista $s'), {ParseIssue.nonexistentDate});
      });
    }
    test('no inventa el aviso en fechas que sí existen', () {
      expect(avisos('el 29 de febrero'), isEmpty);
      expect(avisos('el 31 de enero'), isEmpty);
    });
  });

  group('días de la semana (G1)', () {
    test('«el lunes» es el primero después de hoy', () {
      expect(f('el lunes'), '2026-12-28');
      expect(f('lunes'), '2026-12-28');
      expect(f('el martes'), '2026-12-29');
      expect(f('el próximo lunes'), '2026-12-28');
      expect(f('el lunes que viene'), '2026-12-28');
      expect(f('el próximo viernes'), '2026-12-25');
      expect(f('el miércoles'), '2026-12-23');
    });
    test('«este martes» cuenta hoy', () {
      expect(f('este martes'), '2026-12-22');
      expect(f('este miércoles'), '2026-12-23');
    });
    test('los siete días de la semana como hoy', () {
      // hoy, «el X» (+7) y «este X» (hoy).
      final hoys = {
        '2026-12-21': ('lunes', '2026-12-28'),
        '2026-12-22': ('martes', '2026-12-29'),
        '2026-12-23': ('miércoles', '2026-12-30'),
        '2026-12-24': ('jueves', '2026-12-31'),
        '2026-12-25': ('viernes', '2027-01-01'),
        '2026-12-26': ('sábado', '2027-01-02'),
        '2026-12-27': ('domingo', '2027-01-03'),
      };
      hoys.forEach((hoy, v) {
        expect(f('el ${v.$1}', hoy: hoy), v.$2, reason: 'el ${v.$1}');
        expect(f('este ${v.$1}', hoy: hoy), hoy, reason: 'este ${v.$1}');
      });
    });
    test('el lunes de la semana que viene y la semana que viene', () {
      expect(f('el lunes de la semana que viene'), '2026-12-28');
      expect(f('el viernes de la semana que viene'), '2027-01-01');
      expect(f('la semana que viene'), '2026-12-28');
      expect(f('la próxima semana'), '2026-12-28');
      expect(f('la semana que viene', hoy: '2026-12-27'), '2026-12-28');
      expect(f('la semana que viene', hoy: '2026-12-21'), '2026-12-28');
    });
    test('el fin de semana es el sábado; en sábado o domingo, hoy', () {
      expect(f('el fin de semana'), '2026-12-26');
      expect(f('este finde'), '2026-12-26');
      expect(f('el fin de semana', hoy: '2026-12-26'), '2026-12-26');
      expect(f('el fin de semana', hoy: '2026-12-27'), '2026-12-27');
      expect(f('el fin de semana', hoy: '2026-12-28'), '2027-01-02');
    });
    test('lunes 27: manda el número y avisa si no coincide', () {
      expect(f('lunes 27'), '2026-12-27');
      expect(avisos('lunes 27'), {ParseIssue.weekdayMismatch});
      expect(f('el martes 23'), '2026-12-23');
      expect(avisos('el martes 23'), {ParseIssue.weekdayMismatch});
      expect(f('miércoles 23'), '2026-12-23');
      expect(avisos('miércoles 23'), isEmpty);
      expect(f('domingo 27 de diciembre'), '2026-12-27');
      expect(avisos('domingo 27 de diciembre'), isEmpty);
      expect(avisos('lunes 27 de diciembre'), {ParseIssue.weekdayMismatch});
    });
  });

  group('lo que es repetición no es fecha', () {
    for (final s in [
      'pesas los lunes',
      'pesas cada lunes',
      'pesas todos los lunes',
      'pesas lunes y jueves',
      'natación lunes, miércoles y viernes',
      'trabajo de lunes a viernes',
      'clase de martes a jueves',
      'paseo los sábados',
      'pagar el 15 de cada mes',
      'pagar cada mes el día 15',
      'pagar todos los meses el 15',
      'paseo cada fin de semana',
    ]) {
      test(s, () => expect(f(s), isNull));
    }
    test('el límite de una repetición no es la fecha', () {
      expect(f('todos los lunes hasta el 30 de junio'), isNull);
      expect(f('todos los días a partir del 1 de enero'), isNull);
      expect(f('todos los días desde el 1 de enero'), isNull);
    });
    test('los límites se ven con su tipo', () {
      final l = findDates(
        normalizeText('todos los lunes hasta el 30 de junio'),
        '2026-12-22',
      );
      expect(l.single.date, '2027-06-30');
      expect(l.single.bound, DateBound.until);
      final d = findDates(
        normalizeText('a partir del 1 de enero'),
        '2026-12-22',
      );
      expect(d.single.date, '2027-01-01');
      expect(d.single.bound, DateBound.from);
      final m = findDates(normalizeText('el 15 de cada mes'), '2026-12-22');
      expect(m.single.monthly, isTrue);
    });
    test('los días de la semana en repetición se marcan', () {
      bool rec(String s) =>
          weekdayMentions(normalizeText(s)).every((w) => w.recurring);
      expect(rec('los lunes'), isTrue);
      expect(rec('lunes y jueves'), isTrue);
      expect(rec('lunes, miércoles y viernes'), isTrue);
      expect(rec('de lunes a viernes'), isTrue);
      expect(rec('cada martes'), isTrue);
      expect(rec('los sábados'), isTrue);
      expect(rec('el lunes'), isFalse);
      expect(rec('lunes 27'), isFalse);
    });
  });

  group('combinaciones y primero gana', () {
    test('la primera fecha manda', () {
      expect(f('mañana y luego el viernes'), '2026-12-23');
      expect(f('el viernes o mañana'), '2026-12-25');
    });
    test('una fecha con hora', () {
      expect(f('mañana a las 9'), '2026-12-23');
      expect(f('el 3 de marzo a las 9'), '2027-03-03');
    });
    test('sin fechas no hay fecha', () {
      expect(f('comprar pan'), isNull);
      expect(f(''), isNull);
    });
  });
}
