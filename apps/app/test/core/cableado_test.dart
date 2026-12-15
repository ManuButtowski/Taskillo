// Guardia del cableado de providers (principio IX; QA de los bloques 2 y 3 de la 007): dos bloques
// seguidos salió un provider que pasaba a una función un parámetro crítico (tope de copas, zona,
// reloj, día, ajustes o sesión) sin ningún test que notara que dejaba de pasarlo.
//
// Regla: todo provider de `lib/` que lee uno de esos parámetros con `ref.watch`, `ref.read` o
// `ref.listen` (en su declaración o en la clase de su `Notifier`) lleva un test con el provider
// real que falla si se cambia el valor por uno fijo. Ese test se marca con un comentario
// `cableado: <nombreDelProvider>` (varios separados por espacios) en un fichero de `test/` que
// además use el provider. Este test lista los providers que lo necesitan y exige la marca.
//
// No comprueba que el test marcado sea bueno (eso lo hace quien lo escribe, viéndolo fallar con el
// valor fijo, y QA con mutaciones), pero impide olvidarlo: un provider nuevo que cablee un
// parámetro crítico rompe este test hasta que tenga su test de cableado.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Parámetros cuyo cableado se vigila.
const _criticos = [
  'dailyCupCapProvider',
  'gamificationSettingsProvider',
  'userTimeZoneProvider',
  'clockProvider',
  'currentDayProvider',
  'todayProvider',
  'statsTodayProvider',
];

final _usoCritico = RegExp(
  r'ref\.(watch|read|listen)\s*\(\s*(' + _criticos.join('|') + r')\b',
);
final _inicioDeBloque = RegExp(r'^[A-Za-z@]');
final _declaracion = RegExp(r'^final\s+(\w+Provider)\b');
final _notifier = RegExp(r'^class\s+(\w+)\s+extends\s+\w*Notifier\b');

/// Providers de [dir] que leen un parámetro crítico, con el fichero.
Map<String, String> providersConCableado(Directory dir) {
  final resultado = <String, String>{};
  final ficheros = dir
      .listSync(recursive: true)
      .whereType<File>()
      .where(
        (f) =>
            f.path.endsWith('.dart') &&
            !f.path.endsWith('.g.dart') &&
            !f.path.replaceAll(r'\', '/').contains('/data/generated/'),
      );
  for (final f in ficheros) {
    final lineas = f.readAsLinesSync();
    // Bloques de primer nivel: de una línea sin sangría a la siguiente.
    final bloques = <String>[];
    final actual = StringBuffer();
    for (final l in lineas) {
      if (_inicioDeBloque.hasMatch(l) && actual.isNotEmpty) {
        bloques.add(actual.toString());
        actual.clear();
      }
      actual.writeln(l);
    }
    bloques.add(actual.toString());

    final declaraciones = <String, String>{}; // provider -> bloque
    final clases = <String>[];
    for (final b in bloques) {
      final d = _declaracion.firstMatch(b);
      if (d != null) declaraciones[d[1]!] = b;
      final c = _notifier.firstMatch(b);
      if (c != null && _usoCritico.hasMatch(b)) clases.add(c[1]!);
    }
    for (final MapEntry(key: nombre, value: bloque) in declaraciones.entries) {
      final usa =
          _usoCritico.hasMatch(bloque) ||
          clases.any((c) => RegExp('\\b$c\\.new\\b').hasMatch(bloque));
      // Un parámetro no vigila su propio cableado.
      if (usa && !_criticos.contains(nombre) ||
          usa && _criticosQueCablean.contains(nombre)) {
        resultado[nombre] = f.path;
      }
    }
  }
  return resultado;
}

/// Parámetros críticos que a su vez se construyen con otros (su cableado
/// también se vigila).
const _criticosQueCablean = {
  'dailyCupCapProvider',
  'userTimeZoneProvider',
  'currentDayProvider',
  'todayProvider',
  'statsTodayProvider',
};

void main() {
  test('cada provider que cablea un parámetro crítico tiene su test de '
      'cableado (marca "cableado: <provider>")', () {
    final lib = Directory('lib');
    final tests = Directory('test')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .map((f) => f.readAsStringSync())
        .toList();
    final marca = RegExp(r'cableado:([ \w]+)');

    final providers = providersConCableado(lib);
    expect(providers, isNotEmpty, reason: 'el análisis no encuentra nada');

    final sinTest = <String>[];
    for (final MapEntry(key: nombre, value: fichero) in providers.entries) {
      final cubierto = tests.any(
        (t) =>
            marca.allMatches(t).any((m) => m[1]!.split(' ').contains(nombre)) &&
            RegExp('\\b$nombre\\b').allMatches(t).length >= 2,
      );
      if (!cubierto) sinTest.add('$nombre ($fichero)');
    }
    expect(
      sinTest,
      isEmpty,
      reason:
          'Providers que pasan un parámetro crítico sin test de cableado. '
          'Escribe un test con el provider real que falle al cambiar el '
          'valor por uno fijo y márcalo con "cableado: <provider>".',
    );
  });

  test('el análisis detecta los providers que cablean parámetros', () {
    final providers = providersConCableado(Directory('lib'));
    // Casos conocidos: si dejan de detectarse, el análisis se ha roto.
    expect(
      providers.keys,
      containsAll([
        'statsQueriesProvider', // tope y zona en la declaración
        'cupMarksProvider',
        'tasksRepositoryProvider',
        'currentDayProvider', // en la clase de su Notifier
        'statsMonthAnchorProvider',
      ]),
    );
  });
}
