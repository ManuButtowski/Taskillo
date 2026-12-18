// Guardia de los "sumideros" de sesión (principio IX; spec 009, T031; QA del bloque 4 de la 009, hallazgo
// 2, repetido del hallazgo 6 de la 008 y del hallazgo 1 de su cierre): un vigilante, una pasada de fondo o
// una respuesta en vuelo publicaba en un provider de sesión cuando la sesión ya era de otra cuenta.
//
// Regla: todo `Notifier`/`AsyncNotifier` de `lib/` cuyo `build` mira el estado de sesión (uno de
// [sessionProviders]) y tiene un método público que asigna `state` debe:
//  - recibir como primer parámetro posicional `String owner` y usarlo en el cuerpo (para descartar si no
//    es el usuario de la sesión actual), o
//  - llevar en la línea anterior al método el marcador `// sesión: no añade datos de cuenta (<motivo>)`.
//
// Límites (un caso así no sale y se vigila a mano): `state` asignado en un método privado llamado desde
// uno público; fuentes con el usuario en la clave (`…SourceProvider(owner)`), cuyo `build` no nombra la
// sesión (comprueban el dueño con `_checkOwner` y son de una sola cuenta por construcción).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Providers que son, o derivan directamente de, el estado de sesión.
const sessionProviders = [
  'sessionProvider',
  'timelineOwnerProvider',
  'socialSessionProvider',
];

const marcador = '// sesión: no añade datos de cuenta (';

final _clase = RegExp(
  r'^class\s+(\w+)\s+extends\s+(?:Async)?Notifier<',
  multiLine: true,
);
final _metodo = RegExp(
  r'^  (?:[\w<>?,\[\] ]+\s+)?([a-zA-Z]\w*)\s*\(',
  multiLine: true,
);
const _noMetodos = {'build', 'if', 'for', 'while', 'switch', 'return'};

String sinComentariosDeBloque(String s) =>
    s.replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '');

/// Desde [desde] (posición de una llave de apertura), la posición tras su
/// llave de cierre.
int _cierre(String s, int desde) {
  var nivel = 0;
  for (var i = desde; i < s.length; i++) {
    final c = s[i];
    if (c == '{') nivel++;
    if (c == '}') {
      nivel--;
      if (nivel == 0) return i + 1;
    }
  }
  return s.length;
}

/// Cuerpo de la clase que empieza en [inicio] (texto desde `class`).
String _cuerpoDeClase(String s, int inicio) {
  final llave = s.indexOf('{', inicio);
  return s.substring(llave, _cierre(s, llave));
}

class _Metodo {
  _Metodo(this.nombre, this.parametros, this.cuerpo, this.lineaAnterior);
  final String nombre;
  final String parametros;
  final String cuerpo;
  final String lineaAnterior;
}

List<_Metodo> _metodos(String clase) {
  final resultado = <_Metodo>[];
  for (final m in _metodo.allMatches(clase)) {
    final nombre = m[1]!;
    if (_noMetodos.contains(nombre)) continue;
    final abre = m.end - 1;
    // Paréntesis de los parámetros (pueden ocupar varias líneas).
    var nivel = 0;
    var cierraParams = abre;
    for (var i = abre; i < clase.length; i++) {
      if (clase[i] == '(') nivel++;
      if (clase[i] == ')') {
        nivel--;
        if (nivel == 0) {
          cierraParams = i;
          break;
        }
      }
    }
    final parametros = clase.substring(abre + 1, cierraParams);
    final resto = clase.substring(cierraParams + 1);
    final llave = resto.indexOf('{');
    final flecha = resto.indexOf('=>');
    final puntoYComa = resto.indexOf(';');
    String cuerpo;
    if (flecha != -1 &&
        (llave == -1 || flecha < llave) &&
        (puntoYComa == -1 || flecha < puntoYComa)) {
      final fin = resto.indexOf(';', flecha);
      cuerpo = resto.substring(flecha, fin == -1 ? resto.length : fin);
    } else if (llave != -1 && (puntoYComa == -1 || llave < puntoYComa)) {
      cuerpo = resto.substring(llave, _cierre(resto, llave));
    } else {
      continue; // declaración abstracta o campo
    }
    final antes = clase.substring(0, m.start).trimRight().split('\n');
    resultado.add(
      _Metodo(
        nombre,
        parametros,
        cuerpo,
        antes.isEmpty ? '' : antes.last.trim(),
      ),
    );
  }
  return resultado;
}

/// Infracciones de [fuente]: `Clase.metodo` sin `owner` ni marcador.
List<String> infraccionesEn(String fuente) {
  final s = sinComentariosDeBloque(fuente);
  final resultado = <String>[];
  for (final c in _clase.allMatches(s)) {
    final cuerpo = _cuerpoDeClase(s, c.start);
    final metodos = _metodos(cuerpo);
    final build = metodos.where((m) => m.nombre == 'build');
    final buildTexto = RegExp(r'\bbuild\s*\([^)]*\)\s*(\{|=>)')
        .firstMatch(cuerpo);
    if (build.isEmpty && buildTexto == null) continue;
    final inicioBuild = buildTexto!.start;
    final llave = cuerpo.indexOf('{', inicioBuild);
    final flecha = cuerpo.indexOf('=>', inicioBuild);
    final textoBuild = flecha != -1 && (llave == -1 || flecha < llave)
        ? cuerpo.substring(flecha, cuerpo.indexOf(';', flecha))
        : cuerpo.substring(llave, _cierre(cuerpo, llave));
    // Sin comentarios de línea: nombrar la sesión en un comentario no cuenta.
    final codigoBuild = textoBuild.replaceAll(RegExp(r'//[^\n]*'), '');
    final miraSesion = sessionProviders.any(
      (p) => RegExp('\\b$p\\b').hasMatch(codigoBuild),
    );
    if (!miraSesion) continue;
    for (final m in metodos) {
      if (m.nombre.startsWith('_') || m.nombre == 'build') continue;
      if (!RegExp(r'\bstate\s*=[^=]').hasMatch(m.cuerpo)) continue;
      if (m.lineaAnterior.startsWith(marcador)) continue;
      final primero = m.parametros.split(',').first.trim();
      final conOwner =
          RegExp(r'^(?:required\s+)?String\s+owner$').hasMatch(primero) &&
          !m.parametros.trimLeft().startsWith('{') &&
          RegExp(r'\bowner\b').hasMatch(m.cuerpo);
      if (!conOwner) resultado.add('${c[1]}.${m.nombre}');
    }
  }
  return resultado;
}

void main() {
  test('ningún Notifier de sesión publica sin decir de quién es', () {
    final malas = <String>[];
    final ficheros = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where(
          (f) =>
              f.path.endsWith('.dart') &&
              !f.path.endsWith('.g.dart') &&
              !f.path.replaceAll(r'\', '/').contains('/data/generated/'),
        );
    for (final f in ficheros) {
      for (final i in infraccionesEn(f.readAsStringSync())) {
        malas.add('${f.path}: $i');
      }
    }
    expect(
      malas,
      isEmpty,
      reason:
          'Cada método público que asigna `state` en un Notifier de sesión '
          'recibe `String owner` (primer parámetro posicional) y lo comprueba, '
          'o lleva `$marcador<motivo>)` en la línea anterior.',
    );
  });

  group('la propia guardia', () {
    const base = '''
class Avisos extends Notifier<List<String>> {
  @override
  List<String> build() {
    ref.watch(sessionProvider.select(_u));
    return const [];
  }
''';

    test('un método sin owner ni marcador es una infracción', () {
      expect(
        infraccionesEn('''$base
  void addAll(Iterable<String> n) {
    state = [...state, ...n];
  }
}
'''),
        ['Avisos.addAll'],
      );
    });

    test('con owner usado en el cuerpo, no', () {
      expect(
        infraccionesEn('''$base
  void addAll(String owner, Iterable<String> n) {
    if (owner != _actual()) return;
    state = [...state, ...n];
  }
}
'''),
        isEmpty,
      );
    });

    test('con owner pero sin usarlo, sí', () {
      expect(
        infraccionesEn('''$base
  void addAll(String owner, Iterable<String> n) {
    state = [...state, ...n];
  }
}
'''),
        ['Avisos.addAll'],
      );
    });

    test('owner con nombre (no posicional) no vale', () {
      expect(
        infraccionesEn('''$base
  void addAll({required String owner, Iterable<String> n = const []}) {
    if (owner != _actual()) return;
    state = [...state, ...n];
  }
}
'''),
        ['Avisos.addAll'],
      );
    });

    test('con el marcador en la línea anterior, no', () {
      expect(
        infraccionesEn('''$base
  // sesión: no añade datos de cuenta (quita el primero)
  void dismissFirst() => state = state.sublist(1);
}
'''),
        isEmpty,
      );
    });

    test('los métodos que no asignan state y los privados no cuentan', () {
      expect(
        infraccionesEn('''$base
  int cuantos() => state.length;
  void _poner(List<String> n) {
    state = n;
  }
}
'''),
        isEmpty,
      );
    });

    test('un Notifier que no mira la sesión no cuenta', () {
      expect(
        infraccionesEn('''
class Contador extends Notifier<int> {
  @override
  int build() => 0;
  void subir() => state = state + 1;
}
'''),
        isEmpty,
      );
    });

    test('mirar un provider derivado de la sesión también cuenta', () {
      expect(
        infraccionesEn('''
class Borradores extends Notifier<Map<String, String>> {
  @override
  Map<String, String> build() {
    ref.watch(timelineOwnerProvider);
    return const {};
  }
  void poner(String k, String v) => state = {...state, k: v};
}
'''),
        ['Borradores.poner'],
      );
    });
  });
}
