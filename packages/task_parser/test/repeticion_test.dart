import 'dart:math';

import 'package:task_parser/src/calendar.dart';
import 'package:task_parser/task_parser.dart';
import 'package:test/test.dart';

ParsedTask p(String s, {String hoy = '2026-12-22', int ahora = 600}) =>
    parseTask(s, today: hoy, nowMinutes: ahora);

/// Escrita aparte del parser: ¿cumple [d] la regla de [r]?
bool cumple(ParsedRecurrence r, DateTime d) => switch (r.type) {
  ParsedRecurrenceType.daily => r.days.isEmpty,
  ParsedRecurrenceType.weekly => r.days.contains(d.weekday),
  ParsedRecurrenceType.monthly =>
    d.day == min(r.days.single, DateTime.utc(d.year, d.month + 1, 0).day),
};

void main() {
  test(
    'propiedad: el inicio cumple la regla, no ha pasado y es el primero',
    () {
      const reglas = [
        'todos los días', 'cada día', 'los lunes', 'cada martes', //
        'lunes y jueves', 'lunes, miércoles y viernes', 'entre semana',
        'de martes a jueves', 'de viernes a lunes', 'los fines de semana',
        'cada semana', 'todas las semanas', 'cada mes', 'el 1 de cada mes',
        'el 15 de cada mes', 'el 28 de cada mes', 'el 29 de cada mes',
        'cada mes el día 30', 'todos los meses el 31', 'todas las noches',
        'el último día de cada mes',
      ];
      const horas = [
        '', 'a las 9', 'a las 00:00', 'a las 23:59', 'a medianoche', //
        'a las 2 de la noche', 'de 22 a 2', 'a las 5',
      ];
      const limites = [
        '', 'desde el 1 de febrero', 'a partir de mañana', //
        'hasta el 30 de junio',
        'desde el 29 de febrero hasta el 31 de diciembre',
      ];
      final azar = Random(10);
      var conRegla = 0;
      for (var i = 0; i < 6000; i++) {
        final hoy = addDays(DateTime.utc(2026, 1, 1), azar.nextInt(1500));
        final ahora = azar.nextInt(1440);
        final partes = [
          reglas[azar.nextInt(reglas.length)],
          horas[azar.nextInt(horas.length)],
          limites[azar.nextInt(limites.length)],
          'pesas',
        ]..shuffle(azar);
        final frase = partes.where((x) => x.isNotEmpty).join(' ');
        final r = p(frase, hoy: formatYmd(hoy), ahora: ahora);
        final contexto = '"$frase" hoy=${formatYmd(hoy)} ahora=$ahora';
        final rep = r.recurrence;
        if (rep == null) {
          // Solo la noche de un mensual 28 a 30 deja de ser representable.
          expect(
            r.issues,
            contains(ParseIssue.unsupportedRecurrence),
            reason: contexto,
          );
          continue;
        }
        conRegla++;
        expect(r.date, isNull, reason: contexto);
        final inicio = parseYmd(rep.start)!;
        expect(cumple(rep, inicio), isTrue, reason: contexto);
        expect(inicio.isBefore(hoy), isFalse, reason: contexto);
        if (inicio == hoy && r.startMinute != null) {
          expect(r.startMinute, greaterThanOrEqualTo(ahora), reason: contexto);
        }
        if (rep.end != null) {
          expect(rep.end!.compareTo(rep.start) >= 0, isTrue, reason: contexto);
        }
        if (!frase.contains('desde') && !frase.contains('partir')) {
          for (var d = hoy; d.isBefore(inicio); d = addDays(d, 1)) {
            final pasada =
                d == hoy && r.startMinute != null && r.startMinute! < ahora;
            expect(cumple(rep, d) && !pasada, isFalse, reason: contexto);
          }
        }
      }
      expect(conRegla, greaterThan(5000));
    },
  );

  test('una repetición no admitida nunca se convierte en otra', () {
    for (final s in [
      'cada 2 semanas', 'cada dos semanas', 'cada 3 días', 'cada 2 meses', //
      'cada quince días', 'cada 2 años', 'cada 2 lunes', 'cada 8 horas',
      'cada media hora', 'cada hora', 'semanas alternas', 'días alternos',
      'quincenal', 'quincenalmente', 'cada quincena', 'cada trimestre',
      'anualmente', 'todos los años', 'cada otra semana',
      'una semana sí y otra no', 'el primer lunes de cada mes',
      'cada mes el primer lunes', 'todos los meses el último viernes',
      'el primer y tercer lunes de cada mes', 'el lunes de cada mes',
      'los primeros lunes de cada mes', 'los días 1 y 15 de cada mes',
      'cada mes el 1 y el 15', 'el 1, el 10 y el 20 de cada mes',
      'la primera semana de cada mes', 'los lunes cada 2 semanas',
      'todos los lunes de semanas alternas', 'cada 25 de diciembre',
    ]) {
      for (final frase in [
        '$s limpiar',
        'limpiar $s',
        'limpiar $s a las 18:00',
      ]) {
        final r = p(frase);
        expect(r.recurrence, isNull, reason: frase);
        expect(
          r.issues,
          contains(ParseIssue.unsupportedRecurrence),
          reason: frase,
        );
      }
    }
  });

  test('«cada 1 semana» y «cada un mes» sí son las normales', () {
    expect(p('cada 1 semana').recurrence!.type, ParsedRecurrenceType.weekly);
    expect(p('cada un mes').recurrence!.type, ParsedRecurrenceType.monthly);
  });

  test('«cada mañana» no es la fecha de mañana', () {
    final r = p('correr cada mañana');
    expect(r.date, isNull);
    expect(r.recurrence!.type, ParsedRecurrenceType.daily);
  });

  test('la hora dicha en su minuto exacto todavía es hoy', () {
    expect(p('los martes a las 10').recurrence!.start, '2026-12-22');
    expect(p('a las 10 pan').date, '2026-12-22');
    expect(p('a las 10 pan', ahora: 601).date, '2026-12-23');
  });

  test('un límite sin repetición no inventa un final', () {
    final r = p('entregar hasta el 30 de junio');
    expect(r.date, isNull);
    expect(r.recurrence, isNull);
  });
}
