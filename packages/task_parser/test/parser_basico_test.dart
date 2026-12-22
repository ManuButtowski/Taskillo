import 'package:task_parser/task_parser.dart';
import 'package:test/test.dart';

void main() {
  test('sin reconocer nada, la frase es el título, con mayúscula', () {
    final r = parseTask('comprar pan', today: '2026-12-22', nowMinutes: 600);
    expect(r.title, 'Comprar pan');
    expect(r.notes, isNull);
    expect(r.date, isNull);
    expect(r.issues, isEmpty);
  });
}
