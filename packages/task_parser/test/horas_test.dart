import 'package:task_parser/src/hours.dart';
import 'package:task_parser/src/text.dart';
import 'package:task_parser/task_parser.dart';
import 'package:test/test.dart';

ParsedTask p(String s, {int now = 600}) =>
    parseTask(s, today: '2026-12-22', nowMinutes: now);

HourResult? h(String s, {int now = 600}) => findHour(normalizeText(s), now);

void main() {
  group('formas de hora (G2)', () {
    final casos = <String, int>{
      'a las 9:30': 570,
      'a las 9.30': 570,
      'a las 9h': 540,
      'a las 9h30': 570,
      'a las 21:30': 1290,
      'a las nueve y media': 570,
      'a las nueve y cuarto': 555,
      'a las diez menos cuarto': 585,
      'a las ocho y diez': 490,
      'a las ocho menos diez': 470,
      'a las doce en punto': 720,
      'a las doce': 720,
      'sobre las 11': 660,
      'desde las 8': 480,
      'al mediodía': 720,
      'a mediodía': 720,
      '9:30': 570,
      'A LAS 9:30': 570,
      'a las 23:59': 1439,
      'a las 0:00': 0,
    };
    casos.forEach((frase, minuto) {
      test(frase, () => expect(p(frase).startMinute, minuto));
    });

    test('un número solo o con punto sin «a las» no es hora', () {
      for (final s in ['9', 'versión 2.5', 'sala 9.30', 'capítulo 9']) {
        expect(p(s).startMinute, isNull, reason: s);
      }
    });

    test('horas imposibles no son hora', () {
      for (final s in ['a las 24', 'a las 25', 'a las 9:75', 'a las 24:00']) {
        expect(p(s).startMinute, isNull, reason: s);
      }
    });

    test('un número seguido de un nombre contable no es hora (G0.5)', () {
      expect(p('a las 3 tiendas').startMinute, isNull);
      expect(p('a las 9 personas').startMinute, isNull);
      expect(p('a las 9 reunión').startMinute, 540);
    });
  });

  group('franjas', () {
    final casos = <String, int>{
      'a las 9 de la mañana': 540,
      'a las 12 de la mañana': 720,
      'a las 12 de la tarde': 720,
      'a las 3 de la tarde': 900,
      'a las 11 de la tarde': 1380,
      'a las 6 de la noche': 1080,
      'a las 11 de la noche': 1380,
      'a las 12 de la noche': 0,
      'a las 1 de la noche': 60,
      'a las 5 de la noche': 300,
      'a las 12 de la madrugada': 0,
      'a las 3 de la madrugada': 180,
      'a las 6 por la mañana': 360,
      'a las 6 por la tarde': 1080,
      'a las 9 am': 540,
      'a las 9 pm': 1260,
      'a las 9 p.m.': 1260,
      'esta tarde a las 6': 1080,
      'esta noche a las 10': 1320,
      'a las 15 de la tarde': 900,
    };
    casos.forEach((frase, minuto) {
      test(frase, () => expect(p(frase).startMinute, minuto));
    });

    test('la noche de las 12 a las 5 cae en el día siguiente', () {
      expect(h('a las 12 de la noche')!.dayShift, 1);
      expect(h('a las 2 de la noche')!.dayShift, 1);
      expect(h('a las 10 de la noche')!.dayShift, 0);
      expect(h('a las 2 de la madrugada')!.dayShift, 0);
      expect(h('a medianoche')!.dayShift, 1);
      expect(h('a medianoche')!.minute, 0);
    });
  });

  group('hora ambigua', () {
    test('de 1 a 6 sin franja es la tarde y avisa', () {
      for (var i = 1; i <= 6; i++) {
        final r = p('a las $i');
        expect(r.startMinute, (i + 12) * 60);
        expect(r.alternativeStartMinute, i * 60);
        expect(r.issues, {ParseIssue.ambiguousHour});
      }
    });
    test('de 7 a 12 y de 13 a 23 no avisan', () {
      for (var i = 7; i <= 23; i++) {
        final r = p('a las $i');
        expect(r.startMinute, i * 60);
        expect(r.alternativeStartMinute, isNull);
        expect(r.issues, isEmpty);
      }
    });
    test('con cero delante o con franja no avisa', () {
      expect(p('a las 05:30').issues, isEmpty);
      expect(p('a las 05:30').startMinute, 330);
      expect(p('a las 5 de la mañana').issues, isEmpty);
      expect(p('a las 5 de la tarde').issues, isEmpty);
    });
    test('la hora con minutos conserva la alternativa', () {
      final r = p('a las cinco y diez');
      expect(r.startMinute, 17 * 60 + 10);
      expect(r.alternativeStartMinute, 5 * 60 + 10);
    });
    test('a la una', () {
      final r = p('a la una');
      expect(r.startMinute, 13 * 60);
      expect(r.alternativeStartMinute, 60);
    });
  });

  group('hora relativa', () {
    test('suma a ahora', () {
      expect(p('en 2 horas').startMinute, 720);
      expect(p('dentro de 3 horas').startMinute, 780);
      expect(p('en media hora').startMinute, 630);
      expect(p('en una hora y media').startMinute, 690);
      expect(h('en 2 horas')!.relative, isTrue);
    });
    test('cruza la medianoche', () {
      final r = h('en 1 hora', now: 1410)!;
      expect(r.minute, 30);
      expect(r.dayShift, 1);
      expect(h('en media hora', now: 1430)!.minute, 20);
    });
    test('no es duración', () {
      expect(p('en 2 horas').durationMinutes, isNull);
      expect(p('a las 9 y luego en media hora').durationMinutes, isNull);
    });
  });

  group('tramos', () {
    void tramo(String s, int inicio, int dur) {
      final r = p(s);
      expect(r.startMinute, inicio, reason: s);
      expect(r.durationMinutes, dur, reason: s);
    }

    test('formas', () {
      tramo('de 9 a 9:30', 540, 30);
      tramo('de las 9 a las 10', 540, 60);
      tramo('desde las 9 hasta las 10', 540, 60);
      tramo('entre las 9 y las 10', 540, 60);
      tramo('9:00-9:30', 540, 30);
      tramo('9:00 - 9:30', 540, 30);
      tramo('de nueve a diez', 540, 60);
    });
    test('el fin sin franja es el primero posterior al inicio', () {
      tramo('de 9 a 5', 540, 480);
      tramo('de 11 a 1', 660, 120);
      tramo('de 22 a 2', 1320, 240);
      tramo('de 23 a 1', 1380, 120);
    });
    test('una franja al final vale también para el inicio si sigue siendo anterior', () {
      tramo('de 9 a 10 de la noche', 1260, 60);
      tramo('de 11 a 2 de la tarde', 660, 180);
      tramo('de 12 a 2 de la tarde', 720, 120);
      tramo('de 8 a 9 de la noche', 1200, 60);
      tramo('de 11 a 2 de la noche', 1380, 180);
    });
    test('límites: 23:59, medianoche y el máximo de 1440', () {
      tramo('de 22:30 a 23:59', 1350, 89);
      tramo('de 0:00 a 23:59', 0, 1439);
      tramo('de 23:00 a 0:00', 1380, 60);
      // El fin que ya pasó se lee en el día siguiente (G2).
      tramo('de 9:00 a 8:59', 540, 719);
      tramo('de 13:00 a 12:59', 780, 1439);
    });
    test('inicio igual al fin no es un tramo', () {
      expect(p('de 9 a 9').startMinute, isNull);
      // Sin tramo, queda la primera hora suelta.
      expect(p('de 9:00 a 9:00').startMinute, 540);
      expect(p('de 9:00 a 9:00').durationMinutes, isNull);
      expect(p('9:00-9:00').startMinute, 540); // solo queda «9:00» como hora
      expect(p('9:00-9:00').durationMinutes, isNull);
    });
    test('un tramo de personas no es hora', () {
      expect(p('cena de 3 a 5 personas').startMinute, isNull);
    });
    test('un tramo con inicio ambiguo avisa y la duración no cambia', () {
      final r = p('de 2 a 4');
      expect(r.startMinute, 14 * 60);
      expect(r.alternativeStartMinute, 2 * 60);
      expect(r.durationMinutes, 120);
      expect(r.issues, {ParseIssue.ambiguousHour});
    });
    test('el tramo manda sobre una duración dicha aparte', () {
      expect(p('de 9 a 10 durante 2 horas').durationMinutes, 60);
    });
    test('el primero gana', () {
      expect(p('a las 9 y luego a las 11').startMinute, 540);
      expect(p('de 9 a 10 y de 11 a 12').durationMinutes, 60);
    });
  });
}
