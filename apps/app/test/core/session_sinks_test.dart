// Guardia de los "sumideros" de sesión (principio IX; spec 009, T031; QA del bloque 4 de la 009, hallazgo
// 2, repetido del hallazgo 6 de la 008 y del hallazgo 1 de su cierre): un vigilante, una pasada de fondo o
// una respuesta en vuelo publicaba en un provider de sesión cuando la sesión ya era de otra cuenta.
//
// Regla: todo `Notifier`/`AsyncNotifier` de `lib/` que tiene un método público que asigna `state` y
//  - cuyo `build` (o un método privado que llama, de forma transitiva) depende de un provider de sesión,
//    o
//  - cuyo `.notifier` usa `SessionController` (lo vacía o recarga a mano al entrar o salir),
// debe, en cada uno de esos métodos:
//  - recibir como primer parámetro posicional `String owner` y usarlo en el cuerpo (para descartar si no
//    es el usuario de la sesión actual), o
//  - llevar en la línea anterior al método el marcador `// sesión: no añade datos de cuenta (<motivo>)`.
//
// Providers de sesión (QA de la 2.ª revisión del bloque 4, leve 1): se calculan leyendo `lib/`:
// `sessionProvider` y todo provider cuyo inicializador, o el `build` de su clase con los privados que
// llama, depende de uno de ellos. Leer solo `X.notifier` no hace depender del estado.
//
// Límites (un caso así no sale y se vigila a mano): `state` asignado en un método privado llamado desde
// uno público; funciones de nivel superior que `build` llama; fuentes con el usuario en la clave
// (`…SourceProvider(owner)`) cuyo `build` no depende de la sesión (comprueban el dueño con
// `_checkOwner` y son de una sola cuenta por construcción); el análisis es de texto, no del AST.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Provider raíz del estado de sesión: el resto se calcula a partir de él.
const raizDeSesion = 'sessionProvider';

const marcador = '// sesión: no añade datos de cuenta (';

final _clase = RegExp(
  r'^class\s+(\w+)\s+extends\s+(?:Async)?Notifier<',
  multiLine: true,
);
final _metodo = RegExp(
  r'^  (?:[\w<>?,\[\]][\w<>?,\[\] ]*\s+)?([a-zA-Z_]\w*)\s*\(',
  multiLine: true,
);
final _declaracion = RegExp(r'^final\s+(\w+Provider)\s*=', multiLine: true);
const _noMetodos = {'if', 'for', 'while', 'switch', 'return'};

String sinComentariosDeBloque(String s) =>
    s.replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '');

String _sinComentariosDeLinea(String s) =>
    s.replaceAll(RegExp(r'//[^\n]*'), '');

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

/// Desde [desde], la posición del primer `;` fuera de paréntesis, llaves y
/// corchetes (fin de una declaración de nivel superior).
int _finDeDeclaracion(String s, int desde) {
  var nivel = 0;
  for (var i = desde; i < s.length; i++) {
    final c = s[i];
    if (c == '(' || c == '{' || c == '[') nivel++;
    if (c == ')' || c == '}' || c == ']') nivel--;
    if (c == ';' && nivel == 0) return i;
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

/// Un `Notifier`/`AsyncNotifier` de `lib/`.
class _Notifier {
  _Notifier(this.nombre, this.metodos, this.codigoBuild);
  final String nombre;
  final List<_Metodo> metodos;

  /// `build` y los métodos privados que llama (de forma transitiva), sin
  /// comentarios de línea: nombrar la sesión en un comentario no cuenta.
  final String codigoBuild;
}

List<_Notifier> _notifiers(String s) {
  final resultado = <_Notifier>[];
  for (final c in _clase.allMatches(s)) {
    final cuerpo = _cuerpoDeClase(s, c.start);
    final metodos = _metodos(cuerpo);
    final porNombre = {for (final m in metodos) m.nombre: m};
    final build = porNombre['build'];
    final textos = <String>[if (build != null) build.cuerpo];
    final vistos = <String>{'build'};
    for (var i = 0; i < textos.length; i++) {
      for (final llamada in RegExp(r'\b(_\w+)\s*\(').allMatches(textos[i])) {
        final privado = porNombre[llamada[1]!];
        if (privado != null && vistos.add(privado.nombre)) {
          textos.add(privado.cuerpo);
        }
      }
    }
    resultado.add(
      _Notifier(c[1]!, metodos, _sinComentariosDeLinea(textos.join('\n'))),
    );
  }
  return resultado;
}

/// `true` si [codigo] depende del estado de [provider]: lo nombra sin
/// `.notifier` (leer solo el controlador, p. ej. para avisar de una sesión
/// caducada, no hace depender del estado).
bool _depende(String codigo, String provider) =>
    RegExp('\\b$provider\\b(?!\\s*\\.\\s*notifier)').hasMatch(codigo);

/// Providers de sesión en [fuentes]: [raizDeSesion] y, de forma transitiva,
/// todo provider cuyo inicializador (o el `build` de su clase, con los privados
/// que llama) depende de uno de ellos.
Set<String> providersDeSesion(Iterable<String> fuentes) {
  final textos = [for (final f in fuentes) sinComentariosDeBloque(f)];
  final builds = {
    for (final t in textos)
      for (final n in _notifiers(t)) n.nombre: n.codigoBuild,
  };
  final dependencias = <String, String>{};
  for (final t in textos) {
    for (final d in _declaracion.allMatches(t)) {
      var codigo = _sinComentariosDeLinea(
        t.substring(d.end, _finDeDeclaracion(t, d.end)),
      );
      for (final clase in RegExp(r'\b(\w+)\.new\b').allMatches(codigo)) {
        codigo += '\n${builds[clase[1]!] ?? ''}';
      }
      dependencias[d[1]!] = codigo;
    }
  }
  final sesion = {raizDeSesion};
  var cambia = true;
  while (cambia) {
    cambia = false;
    dependencias.forEach((nombre, codigo) {
      if (sesion.contains(nombre)) return;
      if (sesion.any((p) => _depende(codigo, p))) {
        sesion.add(nombre);
        cambia = true;
      }
    });
  }
  return sesion;
}

/// Clases de los `Notifier` cuyo `.notifier` usa `SessionController` (los que
/// vacía o recarga a mano al entrar o salir), salvo el suyo propio.
Set<String> notifiersDeSessionController(Iterable<String> fuentes) {
  final textos = [for (final f in fuentes) sinComentariosDeBloque(f)];
  final claseDe = <String, String>{};
  for (final t in textos) {
    for (final d in _declaracion.allMatches(t)) {
      final codigo = t.substring(d.end, _finDeDeclaracion(t, d.end));
      final clase = RegExp(r'\b(\w+)\.new\b').firstMatch(codigo);
      if (clase != null) claseDe[d[1]!] = clase[1]!;
    }
  }
  final resultado = <String>{};
  for (final t in textos) {
    final c = RegExp(
      r'^class\s+SessionController\b',
      multiLine: true,
    ).firstMatch(t);
    if (c == null) continue;
    final cuerpo = _sinComentariosDeLinea(_cuerpoDeClase(t, c.start));
    for (final r in RegExp(
      r'\b(\w+Provider)\s*\.\s*notifier\b',
    ).allMatches(cuerpo)) {
      final clase = claseDe[r[1]!];
      if (clase != null && clase != 'SessionController') resultado.add(clase);
    }
  }
  return resultado;
}

/// Infracciones en [fuentes]: `Clase.metodo` sin `owner` ni marcador. Los
/// providers de sesión y los Notifier de `SessionController` se buscan en
/// [fuentes] y en [contexto] (pueden estar en otro fichero).
List<String> infraccionesEnFuentes(
  List<String> fuentes, {
  List<String> contexto = const [],
}) {
  final sesion = providersDeSesion([...fuentes, ...contexto]);
  final manuales = notifiersDeSessionController([...fuentes, ...contexto]);
  final resultado = <String>[];
  for (final f in fuentes) {
    for (final n in _notifiers(sinComentariosDeBloque(f))) {
      if (n.nombre == 'SessionController') continue;
      final miraSesion = sesion.any((p) => _depende(n.codigoBuild, p));
      if (!miraSesion && !manuales.contains(n.nombre)) continue;
      for (final m in n.metodos) {
        if (m.nombre.startsWith('_') || m.nombre == 'build') continue;
        if (!RegExp(r'\bstate\s*=[^=]').hasMatch(m.cuerpo)) continue;
        if (m.lineaAnterior.startsWith(marcador)) continue;
        final primero = m.parametros.split(',').first.trim();
        final conOwner =
            RegExp(r'^(?:required\s+)?String\s+owner$').hasMatch(primero) &&
            !m.parametros.trimLeft().startsWith('{') &&
            RegExp(r'\bowner\b').hasMatch(m.cuerpo);
        if (!conOwner) resultado.add('${n.nombre}.${m.nombre}');
      }
    }
  }
  return resultado;
}

/// Infracciones de un solo fichero [fuente].
List<String> infraccionesEn(String fuente) => infraccionesEnFuentes([fuente]);

List<File> _ficherosDeLib() => Directory('lib')
    .listSync(recursive: true)
    .whereType<File>()
    .where(
      (f) =>
          f.path.endsWith('.dart') &&
          !f.path.endsWith('.g.dart') &&
          !f.path.replaceAll(r'\', '/').contains('/data/generated/'),
    )
    .toList();

void main() {
  test('ningún Notifier de sesión publica sin decir de quién es', () {
    final ficheros = _ficherosDeLib();
    final fuentes = [for (final f in ficheros) f.readAsStringSync()];
    final sesion = providersDeSesion(fuentes);
    final manuales = notifiersDeSessionController(fuentes);
    final malas = <String>[];
    for (var i = 0; i < ficheros.length; i++) {
      // Cada fichero con los providers de sesión de todo `lib/`.
      for (final x in infraccionesEnFuentes([fuentes[i]], contexto: fuentes)) {
        malas.add('${ficheros[i].path}: $x');
      }
    }
    // Sin esto, un cambio de forma del código dejaría la guardia ciega.
    expect(
      sesion,
      containsAll([
        'sessionProvider',
        'timelineOwnerProvider',
        'socialSessionProvider',
        'userTimeZoneProvider',
      ]),
    );
    expect(
      manuales,
      containsAll(['SyncRejectionsNotifier', 'GamificationSettingsController']),
    );
    expect(
      malas.toSet(),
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
final timelineOwnerProvider = Provider<String?>(
  (ref) => ref.watch(sessionProvider.select(_u)),
);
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
    test(
      'G3: vigilar un provider que deriva de la sesión (transitivo) cuenta',
      () {
        expect(
          infraccionesEn('''
final userTimeZoneProvider = Provider<String>((ref) {
  final sesion = ref.watch(sessionProvider);
  return sesion.toString();
});
final zonaVisibleProvider = Provider<String>(
  (ref) => ref.watch(userTimeZoneProvider),
);
class QaAvisos extends Notifier<List<String>> {
  @override
  List<String> build() {
    ref.watch(zonaVisibleProvider);
    return const [];
  }
  Future<void> cargar() async {
    await Future<void>.delayed(Duration.zero);
    state = [...state, 'x'];
  }
}
'''),
          ['QaAvisos.cargar'],
        );
      },
    );

    test(
      'G4: un build que delega en un privado que vigila la sesión cuenta',
      () {
        expect(
          infraccionesEn('''
class QaAvisos extends Notifier<List<String>> {
  @override
  List<String> build() => _inicio();
  List<String> _inicio() {
    ref.watch(sessionProvider);
    return const [];
  }
  Future<void> cargar() async {
    state = [...state, 'x'];
  }
}
'''),
          ['QaAvisos.cargar'],
        );
      },
    );

    test('los Notifier cuyo .notifier usa SessionController cuentan aunque build no mire la sesión', () {
      expect(
        infraccionesEn('''
final rechazosProvider = NotifierProvider<Rechazos, List<String>>(
  Rechazos.new,
);
final sessionProvider = NotifierProvider<SessionController, Object>(
  SessionController.new,
);
class Rechazos extends Notifier<List<String>> {
  @override
  List<String> build() => const [];
  void add(String r) => state = [...state, r];
  // sesión: no añade datos de cuenta (vacía la lista)
  void clear() => state = const [];
}
class SessionController extends Notifier<Object> {
  @override
  Object build() => 0;
  void salir() {
    ref.read(rechazosProvider.notifier).clear();
    state = 1;
  }
}
'''),
        ['Rechazos.add'],
      );
    });

    test(
      'leer solo el .notifier de la sesión no la convierte en dependencia',
      () {
        expect(
          infraccionesEn('''
final clienteProvider = Provider<Object>(
  (ref) => Cliente(() => ref.read(sessionProvider.notifier).caducar()),
);
class Lista extends Notifier<List<String>> {
  @override
  List<String> build() {
    ref.watch(clienteProvider);
    return const [];
  }
  void poner(String x) => state = [x];
}
'''),
          isEmpty,
        );
      },
    );
  });
}
