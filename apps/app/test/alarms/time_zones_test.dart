import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fake_async/fake_async.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';

const _madrid = 'Europe/Madrid';

DateTime _utc(int y, int mo, int d, int h, [int mi = 0]) =>
    DateTime.utc(y, mo, d, h, mi);

void main() {
  setUpAll(initTimeZones);

  group('toInstant', () {
    test('09:00 Madrid antes del cambio de hora es UTC+1', () {
      expect(
        toInstant(LocalDate(2027, 3, 27), 9 * 60, _madrid),
        _utc(2027, 3, 27, 8),
      );
    });

    test('09:00 Madrid después del cambio de hora es UTC+2', () {
      expect(
        toInstant(LocalDate(2027, 3, 29), 9 * 60, _madrid),
        _utc(2027, 3, 29, 7),
      );
    });

    test('02:30 del 28-3-2027 (no existe) pasa a las 03:30 CEST', () {
      final t = toInstant(LocalDate(2027, 3, 28), 2 * 60 + 30, _madrid);
      expect(t, _utc(2027, 3, 28, 1, 30));
      // 01:30 UTC = 03:30 en CEST (UTC+2).
      expect(t.add(const Duration(hours: 2)).hour, 3);
    });

    test(
      '02:30 del 31-10-2027 (ocurre dos veces) es el primer instante, CEST',
      () {
        // CEST (UTC+2): 00:30 UTC; el segundo sería 01:30 UTC (CET).
        expect(
          toInstant(LocalDate(2027, 10, 31), 2 * 60 + 30, _madrid),
          _utc(2027, 10, 31, 0, 30),
        );
      },
    );

    test('America/Bogota no tiene cambios de hora (UTC-5)', () {
      for (final f in [
        LocalDate(2027, 3, 28),
        LocalDate(2027, 10, 31),
        LocalDate(2027, 7, 1),
      ]) {
        expect(
          toInstant(f, 9 * 60, 'America/Bogota'),
          _utc(f.year, f.month, f.day, 14),
        );
      }
    });

    test('la misma hora de reloj cambia de instante al cambiar de zona', () {
      final f = LocalDate(2027, 6, 1);
      expect(
        toInstant(f, 600, _madrid),
        isNot(toInstant(f, 600, 'America/Bogota')),
      );
    });
  });

  group('localMinuteIn', () {
    test('un día normal: 00:00 y 23:59 de Madrid', () {
      expect(localMinuteIn(_madrid, _utc(2027, 1, 10, 23)), 0);
      expect(localMinuteIn(_madrid, _utc(2027, 1, 11, 22, 59)), 23 * 60 + 59);
    });

    test('28-3-2027 (cambio a verano): 00:00 y 23:59 locales, y el salto', () {
      // 00:00 CET = 23:00 UTC del día anterior; 23:59 CEST (UTC+2) = 21:59 UTC.
      expect(localMinuteIn(_madrid, _utc(2027, 3, 27, 23)), 0);
      expect(localMinuteIn(_madrid, _utc(2027, 3, 28, 21, 59)), 23 * 60 + 59);
      // A la 01:00 UTC los relojes pasan de las 01:59 a las 03:00.
      expect(localMinuteIn(_madrid, _utc(2027, 3, 28, 0, 59)), 1 * 60 + 59);
      expect(localMinuteIn(_madrid, _utc(2027, 3, 28, 1)), 3 * 60);
    });

    test('31-10-2027 (cambio a invierno): 00:00 y 23:59 locales, y el salto', () {
      // 00:00 CEST = 22:00 UTC del día anterior; 23:59 CET (UTC+1) = 22:59 UTC.
      expect(localMinuteIn(_madrid, _utc(2027, 10, 30, 22)), 0);
      expect(localMinuteIn(_madrid, _utc(2027, 10, 31, 22, 59)), 23 * 60 + 59);
      // A la 01:00 UTC los relojes pasan de las 02:59 a las 02:00.
      expect(localMinuteIn(_madrid, _utc(2027, 10, 31, 0, 59)), 2 * 60 + 59);
      expect(localMinuteIn(_madrid, _utc(2027, 10, 31, 1)), 2 * 60);
    });
  });

  group('localDateIn', () {
    test('a las 23:30 UTC ya es el día siguiente en Madrid, no en Bogotá', () {
      final t = _utc(2027, 1, 10, 23, 30);
      expect(localDateIn(_madrid, t), LocalDate(2027, 1, 11));
      expect(localDateIn('America/Bogota', t), LocalDate(2027, 1, 10));
    });
  });

  group('userTimeZoneProvider', () {
    test('sin sesión usa la zona del dispositivo', () async {
      final c = ProviderContainer(
        overrides: [
          deviceTimeZoneProvider.overrideWith((_) async => 'America/Bogota'),
        ],
      );
      addTearDown(c.dispose);
      await c.read(deviceTimeZoneProvider.future);
      expect(c.read(userTimeZoneProvider), 'America/Bogota');
    });

    test('mientras no se conoce la del dispositivo usa la de por defecto', () {
      final c = ProviderContainer(
        overrides: [
          deviceTimeZoneProvider.overrideWith(
            (_) => Completer<String>().future,
          ),
        ],
      );
      addTearDown(c.dispose);
      expect(c.read(userTimeZoneProvider), kZonaPorDefecto);
    });
  });

  // cableado: todayProvider (zona del perfil, reloj de la app y medianoche)
  group('todayProvider', () {
    test('usa la zona del usuario, no la del reloj del dispositivo', () {
      var ahora = _utc(2027, 1, 10, 23, 30);
      final c = ProviderContainer(
        overrides: [
          userTimeZoneProvider.overrideWithValue(_madrid),
          clockProvider.overrideWithValue(() => ahora),
        ],
      );
      addTearDown(c.dispose);
      expect(c.read(todayProvider)(), LocalDate(2027, 1, 11));

      final b = ProviderContainer(
        overrides: [
          userTimeZoneProvider.overrideWithValue('America/Bogota'),
          clockProvider.overrideWithValue(() => ahora),
        ],
      );
      addTearDown(b.dispose);
      expect(b.read(todayProvider)(), LocalDate(2027, 1, 10));
    });

    test('cambia de día al pasar la medianoche con la app abierta', () {
      fakeAsync((fa) {
        var ahora = _utc(2027, 1, 10, 22, 59); // 23:59 en Madrid
        final c = ProviderContainer(
          overrides: [
            userTimeZoneProvider.overrideWithValue(_madrid),
            clockProvider.overrideWithValue(() => ahora),
          ],
        );
        final vistos = <LocalDate>[];
        c.listen(
          todayProvider,
          (_, f) => vistos.add(f()),
          fireImmediately: true,
        );
        expect(vistos, [LocalDate(2027, 1, 10)]);

        // Pasa la medianoche de Madrid (23:00 UTC).
        ahora = _utc(2027, 1, 10, 23, 0);
        fa.elapse(intervaloCambioDeDia + const Duration(seconds: 1));
        expect(vistos.last, LocalDate(2027, 1, 11));
        expect(vistos.length, 2);

        // Sin cambio de día no se notifica de nuevo.
        fa.elapse(const Duration(minutes: 5));
        expect(vistos.length, 2);
        c.dispose();
      });
    });
  });
}
