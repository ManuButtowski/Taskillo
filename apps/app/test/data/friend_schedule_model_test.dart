// Modelos generados del cuadrante de un amigo (spec 008, T011; contracts/api.md §6). La unión
// visible/ocupado no lleva discriminador en el OpenAPI (es booleano): el modelo elige la variante
// por su forma. Este test fija que las dos variantes se leen y son excluyentes, para que un cambio
// del esquema o del generador no la deje sin leer en silencio.
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/data/generated/exports.dart';

void main() {
  test(
    'lee un elemento visible y uno ocupado, cada uno solo en su variante',
    () {
      final response = FriendScheduleResponse.fromJson({
        'date': '2026-12-16',
        'items': [
          {
            'id': '9b1deb4d-3b7d-4bad-9bdd-2b0d7b3dcb6d',
            'masked': false,
            'title': 'Pádel',
            'date': '2026-12-16',
            'startTime': '18:00',
            'durationMinutes': 90,
            'groupName': 'Deporte',
            'colorHex': '#22C55E',
          },
          {
            'id': '1b9d6bcd-bbfd-4b2d-9b5d-ab8dfbbd4bed',
            'masked': true,
            'title': 'OCUPADO',
            'date': '2026-12-16',
            'startTime': '10:00',
            'durationMinutes': null,
            'colorHex': '#9CA3AF',
          },
        ],
      });
      final [visible, busy] = response.items;
      expect(visible.hasFriendScheduleVisible, isTrue);
      expect(visible.hasFriendScheduleBusy, isFalse);
      expect(visible.asFriendScheduleVisible!.groupName, 'Deporte');
      expect(busy.hasFriendScheduleBusy, isTrue);
      expect(busy.hasFriendScheduleVisible, isFalse);
      expect(busy.asFriendScheduleBusy!.title, FriendScheduleBusyTitle.ocupado);
      expect(busy.asFriendScheduleBusy!.durationMinutes, isNull);
    },
  );

  test('un elemento visible con un campo desconocido no se lee', () {
    expect(
      () => FriendScheduleItem.fromJson({
        'id': '9b1deb4d-3b7d-4bad-9bdd-2b0d7b3dcb6d',
        'masked': false,
        'title': 'Pádel',
        'date': '2026-12-16',
        'startTime': '18:00',
        'durationMinutes': 90,
        'groupName': 'Deporte',
        'colorHex': '#22C55E',
        'notes': 'x',
      }),
      throwsFormatException,
    );
  });

  test('un elemento ocupado con un campo desconocido no se lee', () {
    expect(
      () => FriendScheduleItem.fromJson({
        'id': '1b9d6bcd-bbfd-4b2d-9b5d-ab8dfbbd4bed',
        'masked': true,
        'title': 'OCUPADO',
        'date': '2026-12-16',
        'startTime': '10:00',
        'durationMinutes': null,
        'colorHex': '#9CA3AF',
        'notes': 'x',
      }),
      throwsFormatException,
    );
  });
}
