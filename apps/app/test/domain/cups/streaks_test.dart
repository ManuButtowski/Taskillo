// Racha actual y máxima (spec 007, research R3 y R4) contra la batería compartida
// `packages/contrato/casos/rachas.json` (principio VIII). Se lee el fichero del contrato, no una
// copia: `flutter test` corre con `apps/app` como directorio actual, en local y en la CI.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/domain/cups/streaks.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';

final File _fichero = File(
  '${Directory.current.path}/../../packages/contrato/casos/rachas.json',
);

List<Map<String, Object?>> _casos() {
  if (!_fichero.existsSync()) {
    throw StateError('No se encuentra la batería en ${_fichero.path}');
  }
  final json = jsonDecode(_fichero.readAsStringSync()) as Map<String, Object?>;
  return (json['casos']! as List).cast<Map<String, Object?>>();
}

LocalDate _d(String s) => LocalDate.parse(s);

void main() {
  group('batería compartida rachas.json', () {
    final casos = _casos();

    test('no está vacía', () => expect(casos, isNotEmpty));

    for (final caso in casos) {
      test('${caso['categoria']}: ${caso['nombre']}', () {
        final totales = {
          for (final MapEntry(:key, :value)
              in (caso['totales']! as Map<String, Object?>).entries)
            _d(key): value! as int,
        };
        final metas = [
          for (final m in (caso['metas']! as List).cast<Map<String, Object?>>())
            StreakGoal(
              effectiveFrom: _d(m['effectiveFrom']! as String),
              goal: m['goal']! as int,
            ),
        ];
        final esperado = caso['esperado']! as Map<String, Object?>;

        final racha = computeStreak(totales, metas, _d(caso['hoy']! as String));

        expect(racha.current, esperado['current'], reason: 'actual');
        expect(racha.longest, esperado['longest'], reason: 'máxima');
      });
    }
  });

  group('goalFor', () {
    final metas = [
      StreakGoal(effectiveFrom: _d('2026-12-01'), goal: 3),
      StreakGoal(effectiveFrom: _d('2026-12-10'), goal: 5),
    ];

    test('sin metas, 1', () {
      expect(goalFor(_d('2026-12-15'), const []), 1);
    });

    test('antes de la primera meta, 1', () {
      expect(goalFor(_d('2026-11-30'), metas), 1);
    });

    test('el día de efecto ya rige la meta nueva', () {
      expect(goalFor(_d('2026-12-01'), metas), 3);
      expect(goalFor(_d('2026-12-09'), metas), 3);
      expect(goalFor(_d('2026-12-10'), metas), 5);
      expect(goalFor(_d('2027-06-01'), metas), 5);
    });

    test('no depende del orden de la lista', () {
      expect(goalFor(_d('2026-12-05'), metas.reversed.toList()), 3);
      expect(goalFor(_d('2026-12-12'), metas.reversed.toList()), 5);
    });
  });

  group('computeStreak', () {
    test('sin datos: 0 y 0', () {
      final racha = computeStreak(const {}, const [], _d('2026-12-15'));
      expect(racha.current, 0);
      expect(racha.longest, 0);
    });

    test('solo días futuros: 0 y 0', () {
      final racha = computeStreak(
        {_d('2026-12-16'): 3},
        const [],
        _d('2026-12-15'),
      );
      expect((racha.current, racha.longest), (0, 0));
    });

    test('1100 días seguidos hasta hoy', () {
      final hoy = _d('2026-12-15');
      final totales = {for (var i = 0; i < 1100; i++) hoy.addDays(-i): 1};
      final racha = computeStreak(totales, const [], hoy);
      expect((racha.current, racha.longest), (1100, 1100));
    });

    test('1100 días seguidos hasta ayer y hoy aún sin copas', () {
      final hoy = _d('2026-12-15');
      final totales = {for (var i = 1; i <= 1100; i++) hoy.addDays(-i): 20};
      final racha = computeStreak(totales, const [], hoy);
      expect((racha.current, racha.longest), (1100, 1100));
    });
  });
}
