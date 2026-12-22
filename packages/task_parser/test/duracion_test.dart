import 'package:task_parser/task_parser.dart';
import 'package:test/test.dart';

int? dur(String s) =>
    parseTask(s, today: '2026-12-22', nowMinutes: 600).durationMinutes;

void main() {
  group('formas de duración (G3)', () {
    final casos = <String, int>{
      'a las 9 estudiar 30 minutos': 30,
      'a las 9 estudiar 45 min': 45,
      'a las 9 estudiar 45 mins': 45,
      'a las 9 clase 1h': 60,
      'a las 9 clase durante 1h': 60,
      'a las 9 clase 1h30': 90,
      'a las 9 clase una hora y media': 90,
      'a las 9 clase hora y media': 90,
      'a las 9 clase media hora': 30,
      'a las 9 clase tres cuartos de hora': 45,
      'a las 9 clase 2 horas': 120,
      'a las 9 clase dos horas': 120,
      'a las 9 clase durante 2 horas': 120,
      'a las 9 clase 2 horas y media': 150,
      'a las 9 clase 1 hora y 15 minutos': 75,
      'a las 9 clase treinta minutos': 30,
      'a las 9 clase 1440 minutos': 1440,
      'a las 9 clase 24 horas': 1440,
      'a las 9 clase 1 minuto': 1,
    };
    casos.forEach((frase, minutos) {
      test(frase, () => expect(dur(frase), minutos));
    });
  });

  group('límites', () {
    test('de 1 a 1440; fuera no es duración', () {
      expect(dur('a las 9 clase 1441 minutos'), isNull);
      expect(dur('a las 9 clase 25 horas'), isNull);
      expect(dur('a las 9 clase 0 minutos'), isNull);
      expect(dur('a las 9 clase 0 horas'), isNull);
    });
    test('sin hora de inicio no se aplica', () {
      expect(dur('estudiar 30 minutos'), isNull);
      expect(dur('mañana estudiar 2 horas'), isNull);
    });
    test('con tramo manda el tramo', () {
      expect(dur('de 9 a 9:30 durante 3 horas'), 30);
    });
    test('el primero gana', () {
      expect(dur('a las 9 clase 30 minutos y luego 2 horas'), 30);
    });
    test('«N minutos antes» es una alarma, no una duración', () {
      expect(dur('a las 9 reunión avísame 10 minutos antes'), isNull);
      expect(dur('a las 9 reunión recuérdame 2 horas antes'), isNull);
    });
    test('«en N horas» es hora relativa, no duración', () {
      expect(dur('reunión en 2 horas'), isNull);
    });
    test('un 1h con hora a las: duración; sin ella, hora', () {
      expect(dur('a las 9 clase 1h'), 60);
      expect(
        parseTask('clase 1h', today: '2026-12-22', nowMinutes: 0).startMinute,
        60 * 13,
      );
      expect(dur('clase durante 1h'), isNull);
    });
  });
}
