// Guardia del cableado de providers (principio IX; QA de los bloques 2 y 3 de la 007): dos bloques
// seguidos salió un provider que pasaba a una función un parámetro crítico (tope de copas, zona,
// reloj, día, ajustes o sesión) sin ningún test que notara que dejaba de pasarlo.
//
// Regla: todo provider de `lib/` que lee uno de esos parámetros con `ref.watch`, `ref.read` o
// `ref.listen` (en su declaración o en la clase de su `Notifier`) lleva un test con el provider
// real que falla si se cambia el valor por uno fijo. Ese test se marca con un comentario
// `cableado: <nombreDelProvider>` (varios separados por espacios) en un fichero de `test/` que
// además usa el provider en código (no en comentarios ni en cadenas): como argumento de una
// llamada (`ref.read(p)`, `c.listen(p, ...)`, `c.exists(p)`, `valor(c, p)`) o con
// `p.overrideWith`, `p.overrideWithValue`, `p.notifier`, `p.future` o `p.select`. Los comentarios
// `//` y `/* */` se quitan antes de buscar, así que ni la marca ni un comentario que nombre el
// provider bastan por sí solos.
//
// Qué NO comprueba: que el test marcado sea bueno (eso lo hace quien lo escribe, viéndolo fallar
// con el valor fijo, y QA con mutaciones); solo impide olvidarlo.
//
// Límites de detección (un provider así no sale en la lista y hay que vigilarlo a mano):
//  - lecturas hechas en una función auxiliar que recibe `Ref` (el provider llama a `_ayuda(ref)`);
//  - providers cuyo nombre no termina en `Provider` o declarados con tipo explícito
//    (`final Provider<X> foo`);
//  - `ConsumerWidget` / `ConsumerStatefulWidget` que leen estos parámetros directamente;
//  - `sessionProvider` queda fuera por diseño: casi todos los providers lo leen por su ciclo de
//    vida y lo cubren los tests de la app completa (`wiring_test.dart`).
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
  // Spec 008: la sesión vista desde lo social (dueño de la copia social y si
  // lo social está encendido).
  'socialSessionProvider',
];

final _usoCritico = RegExp(
  r'ref\.(watch|read|listen)\s*\(\s*(' + _criticos.join('|') + r')\b',
);
final _inicioDeBloque = RegExp(r'^[A-Za-z@]');
final _declaracion = RegExp(r'^final\s+(\w+Provider)\b');
final _notifier = RegExp(r'^class\s+(\w+)\s+extends\s+\w*Notifier\b');

/// [fuente] sin comentarios `//` ni `/* */`.
String sinComentarios(String fuente) => fuente
    .replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '')
    .split('\n')
    .map((l) => l.replaceFirst(RegExp(r'//.*$'), ''))
    .join('\n');

/// Parámetros críticos que a su vez se construyen con otros (su cableado
/// también se vigila).
const _criticosQueCablean = {
  'dailyCupCapProvider',
  'userTimeZoneProvider',
  'currentDayProvider',
  'todayProvider',
  'statsTodayProvider',
};

/// Providers de [fuente] (código Dart) que leen un parámetro crítico.
Set<String> providersConCableadoEn(String fuente) {
  final lineas = sinComentarios(fuente).split('\n');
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
  final resultado = <String>{};
  for (final MapEntry(key: nombre, value: bloque) in declaraciones.entries) {
    final usa =
        _usoCritico.hasMatch(bloque) ||
        clases.any((c) => RegExp('\\b$c\\.new\\b').hasMatch(bloque));
    // Un parámetro no vigila su propio cableado.
    if (usa && !_criticos.contains(nombre) ||
        usa && _criticosQueCablean.contains(nombre)) {
      resultado.add(nombre);
    }
  }
  return resultado;
}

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
    for (final nombre in providersConCableadoEn(f.readAsStringSync())) {
      resultado[nombre] = f.path;
    }
  }
  return resultado;
}

final _marca = RegExp(r'cableado:([ \w]+)');

/// ¿Cubre [test] (fuente de un fichero de `test/`) el cableado de [nombre]?
/// Exige la marca en un comentario y un uso del provider en código.
bool cubreCableado(String test, String nombre) {
  final marcado = _marca
      .allMatches(test)
      .any((m) => m[1]!.trim().split(RegExp(r'\s+')).contains(nombre));
  if (!marcado) return false;
  final codigo = sinComentarios(test);
  return RegExp(
    '[(,]\\s*$nombre\\b|'
    '\\b$nombre\\s*\\.\\s*(overrideWith|overrideWithValue|notifier|future|select)\\b',
  ).hasMatch(codigo);
}

void main() {
  guardiaTests();

  test('cada provider que cablea un parámetro crítico tiene su test de '
      'cableado (marca "cableado: <provider>")', () {
    final lib = Directory('lib');
    final tests = Directory('test')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .map((f) => f.readAsStringSync())
        .toList();

    final providers = providersConCableado(lib);
    expect(providers, isNotEmpty, reason: 'el análisis no encuentra nada');

    final sinTest = <String>[];
    for (final MapEntry(key: nombre, value: fichero) in providers.entries) {
      final cubierto = tests.any((t) => cubreCableado(t, nombre));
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
        'rankingAnchorProvider', // spec 008: hoy en la zona del perfil
        'friendRankingSourceProvider', // spec 008: hoy y la sesión del ranking
      ]),
    );
  });
}

// Los tests de la propia guardia: usan un provider inventado (`fooProvider`) y fuentes de
// ejemplo en cadenas, no ficheros de `lib/`.
void guardiaTests() {
  group('la guardia detecta y no se burla', () {
    test('detecta un provider de función y uno con Notifier', () {
      const fuente = '''
final fooProvider = Provider<int>((ref) {
  return ref.watch(clockProvider).year;
});

class BarNotifier extends Notifier<int> {
  @override
  int build() => ref.read(
    todayProvider,
  ).year;
}

final barProvider = NotifierProvider<BarNotifier, int>(BarNotifier.new);

final libreProvider = Provider<int>((ref) => 1);
''';
      expect(providersConCableadoEn(fuente), {'fooProvider', 'barProvider'});
    });

    test('un comentario que nombra la lectura no cuenta como lectura', () {
      const fuente = '''
final fooProvider = Provider<int>((ref) {
  // antes: ref.watch(clockProvider)
  /* ref.read(todayProvider) */
  return 1;
});
''';
      expect(providersConCableadoEn(fuente), isEmpty);
    });

    test('la marca y la mención en código bastan', () {
      const t = '''
// cableado: fooProvider
void main() {
  final c = ProviderContainer(overrides: [clockProvider.overrideWith((r) => x)]);
  expect(c.read(fooProvider), 1);
}
''';
      expect(cubreCableado(t, 'fooProvider'), isTrue);
      expect(cubreCableado(t, 'otroProvider'), isFalse);
    });

    test('acepta varias marcas y las demás formas de uso', () {
      for (final uso in [
        'ref.watch(fooProvider)',
        'c.listen(\n fooProvider,',
        'fooProvider.overrideWith((r) => 1)',
        'fooProvider.overrideWithValue(1)',
        'c.read(fooProvider.notifier)',
        'valor(c, fooProvider)',
        'c.exists(fooProvider)',
      ]) {
        expect(
          cubreCableado('// cableado: barProvider fooProvider\n$uso;', 'fooProvider'),
          isTrue,
          reason: uso,
        );
      }
    });

    test('la marca sola no basta, ni con más comentarios que nombran el '
        'provider', () {
      const t = '''
// cableado: fooProvider
// fooProvider se prueba aquí, de verdad: fooProvider
/* fooProvider */
void main() {}
''';
      expect(cubreCableado(t, 'fooProvider'), isFalse);
    });

    test('una cadena o una asignación suelta no son un uso', () {
      for (final uso in ["'fooProvider'", 'final _ = fooProvider;']) {
        expect(
          cubreCableado('// cableado: fooProvider\n$uso', 'fooProvider'),
          isFalse,
          reason: uso,
        );
      }
    });

    test('mencionar el provider sin la marca tampoco basta', () {
      expect(
        cubreCableado('void main() { c.read(fooProvider); }', 'fooProvider'),
        isFalse,
      );
    });

    test('la marca de otro provider no vale para este', () {
      expect(
        cubreCableado(
          '// cableado: barProvider\nvoid main() { c.read(fooProvider); }',
          'fooProvider',
        ),
        isFalse,
      );
    });

    test('un nombre que solo contiene el provider no lo cubre', () {
      expect(
        cubreCableado(
          '// cableado: fooProvider\nvoid main() { c.read(fooProviderX); }',
          'fooProvider',
        ),
        isFalse,
      );
    });
  });
}
