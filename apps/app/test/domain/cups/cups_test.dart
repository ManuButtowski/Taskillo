// Reparto de copas y día de copas (spec 007, research R1 y R2) contra la batería compartida
// `packages/contrato/casos/copas.json` (principio VIII). Se lee el fichero del contrato, no una
// copia: `flutter test` corre con `apps/app` como directorio actual, en local y en la CI.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/domain/cups/cups.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';

final File _fichero = File(
  '${Directory.current.path}/../../packages/contrato/casos/copas.json',
);

List<Map<String, Object?>> _casos() {
  if (!_fichero.existsSync()) {
    throw StateError('No se encuentra la batería en ${_fichero.path}');
  }
  final json = jsonDecode(_fichero.readAsStringSync()) as Map<String, Object?>;
  return (json['casos']! as List).cast<Map<String, Object?>>();
}

CupRow _fila(String id, String completedAt, {bool deleted = false}) => CupRow(
  id: id,
  completedAtMs: DateTime.parse(completedAt).millisecondsSinceEpoch,
  deleted: deleted,
);

/// Lo que haría la app con las filas de un usuario: día de copas de cada una
/// con la zona y reparto por día.
Map<String, ({String cupDate, int pointsAwarded})> _repartir(
  List<Map<String, Object?>> completados,
  String zona,
  int tope,
) {
  final dias = <String, String>{};
  final porDia = <String, List<CupRow>>{};
  for (final c in completados) {
    final fila = _fila(
      c['id']! as String,
      c['completedAt']! as String,
      deleted: c['deleted']! as bool,
    );
    final dia = localCupDate(
      DateTime.fromMillisecondsSinceEpoch(fila.completedAtMs, isUtc: true),
      zona,
    ).toString();
    dias[fila.id] = dia;
    porDia.putIfAbsent(dia, () => []).add(fila);
  }
  final copas = <String, int>{
    for (final filas in porDia.values) ...allocateCups(filas, tope),
  };
  return {
    for (final MapEntry(key: id, value: dia) in dias.entries)
      id: (cupDate: dia, pointsAwarded: copas[id]!),
  };
}

void main() {
  group('casos compartidos de copas.json', () {
    final casos = _casos();

    test('la batería tiene casos', () => expect(casos, isNotEmpty));

    for (final caso in casos) {
      test('${caso['categoria']}: ${caso['nombre']}', () {
        final completados = (caso['completados']! as List)
            .cast<Map<String, Object?>>();
        final esperado = (caso['esperado']! as Map<String, Object?>).map(
          (id, v) {
            final m = v! as Map<String, Object?>;
            return MapEntry(id, (
              cupDate: m['cupDate']! as String,
              pointsAwarded: m['pointsAwarded']! as int,
            ));
          },
        );

        final obtenido = _repartir(
          completados,
          caso['zona']! as String,
          caso['tope']! as int,
        );
        expect(obtenido, esperado);

        // El orden de entrada no cambia nada.
        expect(
          _repartir(
            completados.reversed.toList(),
            caso['zona']! as String,
            caso['tope']! as int,
          ),
          esperado,
        );
      });
    }
  });

  group('allocateCups', () {
    test('una lista vacía no reparte nada', () {
      expect(allocateCups(const [], 20), isEmpty);
    });

    test('solo borrados: todos valen 0', () {
      expect(
        allocateCups([
          _fila('b', '2026-12-15T08:00:00.000Z', deleted: true),
          _fila('a', '2026-12-15T09:00:00.000Z', deleted: true),
        ], 20),
        {'a': 0, 'b': 0},
      );
    });

    test('tope 1: solo la primera por hora y los borrados no cuentan', () {
      expect(
        allocateCups([
          _fila('c', '2026-12-15T10:00:00.000Z'),
          _fila('b', '2026-12-15T07:00:00.000Z', deleted: true),
          _fila('a', '2026-12-15T09:00:00.000Z'),
        ], 1),
        {'a': 1, 'b': 0, 'c': 0},
      );
    });

    test('el desempate por id no distingue mayúsculas (orden de uuid)', () {
      expect(
        allocateCups([
          _fila('0000000B', '2026-12-15T10:00:00.000Z'),
          _fila('0000000a', '2026-12-15T10:00:00.000Z'),
        ], 1),
        {'0000000a': 1, '0000000B': 0},
      );
    });

    test('un tope negativo es un error', () {
      expect(() => allocateCups(const [], -1), throwsArgumentError);
    });
  });

  group('localCupDate', () {
    test('23:59 y 00:01 de Madrid son días distintos', () {
      expect(
        localCupDate(DateTime.utc(2026, 12, 15, 22, 59), 'Europe/Madrid'),
        LocalDate(2026, 12, 15),
      );
      expect(
        localCupDate(DateTime.utc(2026, 12, 15, 23, 1), 'Europe/Madrid'),
        LocalDate(2026, 12, 16),
      );
    });

    test('acepta un instante en hora local y lo trata como instante', () {
      final instante = DateTime.utc(2026, 12, 15, 23, 1);
      expect(
        localCupDate(instante.toLocal(), 'Europe/Madrid'),
        LocalDate(2026, 12, 16),
      );
    });

    test('una zona desconocida es un error', () {
      expect(
        () => localCupDate(DateTime.utc(2026), 'Marte/Olympus'),
        throwsA(anything),
      );
    });
  });
}
