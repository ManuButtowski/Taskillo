// Guardia del principio IX (QA del bloque 2 de la 007, hallazgo 2): toda zona que el servidor
// puede guardar en el perfil la conoce la base de zonas de la app. La lista sale de `Intl` en
// Node 24 (`packages/contrato/casos/zonas.json`, `pnpm zonas`). Con la base reducida
// (`latest.dart`) faltaban unas 100 (`Europe/Amsterdam`, `UTC`…) y completar o abrir el
// Calendario lanzaba `LocationNotFoundException`.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/domain/cups/cups.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:timezone/timezone.dart' as tz;

final File _fichero = File(
  '${Directory.current.path}/../../packages/contrato/casos/zonas.json',
);

List<String> _zonasDelServidor() {
  final json = jsonDecode(_fichero.readAsStringSync()) as Map<String, Object?>;
  return (json['zonas']! as List).cast<String>();
}

void main() {
  setUpAll(initTimeZones);

  test('la lista del servidor está y no es trivial', () {
    final zonas = _zonasDelServidor();
    expect(zonas.length, greaterThan(400));
    expect(zonas, containsAll(['Europe/Madrid', 'Europe/Amsterdam', 'UTC']));
  });

  test('la base de zonas de la app conoce todas las del servidor', () {
    final desconocidas = <String>[];
    for (final zona in _zonasDelServidor()) {
      try {
        tz.getLocation(zona);
        localCupDate(DateTime.utc(2026, 12, 15), zona);
      } on tz.LocationNotFoundException {
        desconocidas.add(zona);
      }
    }
    expect(desconocidas, isEmpty);
  });

  test('localCupDate carga la base completa aunque nadie la haya iniciado', () {
    // `initTimeZones` ya corrió; la base completa trae los enlaces.
    expect(
      localCupDate(DateTime.utc(2026, 12, 15, 23, 30), 'Europe/Amsterdam'),
      LocalDate(2026, 12, 16),
    );
    expect(localCupDate(DateTime.utc(2026, 12, 15, 23, 30), 'UTC'),
        LocalDate(2026, 12, 15));
  });

  group('red de seguridad: una zona desconocida usa la de por defecto', () {
    late List<String> avisos;
    late DebugPrintCallback anterior;

    setUp(() {
      avisos = [];
      anterior = debugPrint;
      debugPrint = (m, {wrapWidth}) => avisos.add(m ?? '');
      addTearDown(() => debugPrint = anterior);
    });

    test('knownTimeZone devuelve la zona si existe y, si no, la de por '
        'defecto con un aviso que no repite la zona', () {
      expect(knownTimeZone('Asia/Tokyo'), 'Asia/Tokyo');
      expect(avisos, isEmpty);
      expect(knownTimeZone('Marte/Olympus'), kZonaPorDefecto);
      expect(avisos, hasLength(1));
      expect(avisos.single, isNot(contains('Marte')));
    });

    test('localDateIn, localMinuteIn y toInstant no lanzan', () {
      final instante = DateTime.utc(2026, 12, 15, 23, 30);
      expect(localDateIn('Marte/Olympus', instante), LocalDate(2026, 12, 16));
      expect(localMinuteIn('Marte/Olympus', instante), 30);
      expect(
        toInstant(LocalDate(2026, 12, 16), 30, 'Marte/Olympus'),
        instante,
      );
    });
  });
}
