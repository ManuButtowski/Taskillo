/// Tramo `[start, end)` del texto original.
class Span {
  const Span(this.start, this.end);

  final int start;
  final int end;

  int get length => end - start;

  bool overlaps(Span other) => start < other.end && other.start < end;

  @override
  String toString() => 'Span($start, $end)';
}

const _quitaTildes = <String, String>{
  'á': 'a', 'à': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', //
  'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
  'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i',
  'ó': 'o', 'ò': 'o', 'ô': 'o', 'ö': 'o', 'õ': 'o',
  'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u',
  'ñ': 'n', 'ç': 'c',
};

const _marcas = <String, String>{
  '\u0300': 'àèìòù', '\u0301': 'áéíóú', '\u0302': 'âêîôû', //
  '\u0303': 'ãõñ', '\u0308': 'äëïöü', '\u0327': 'ç',
};

/// Letra sin tilde y marca → letra compuesta, en minúscula y mayúscula.
final Map<String, String> _compuestas = {
  for (final e in _marcas.entries)
    for (final c in e.value.split('')) ...{
      '${_quitaTildes[c]!}${e.key}': c,
      '${_quitaTildes[c]!.toUpperCase()}${e.key}': c.toUpperCase(),
    },
};
final RegExp _letraConMarca = RegExp(
  '[a-zA-Z][\u0300\u0301\u0302\u0303\u0308\u0327]',
);

/// Compone las tildes escritas como letra más marca (NFD, habitual al pegar
/// desde macOS o iOS). Solo las letras de [normalizeText]: Dart no trae NFC y
/// el paquete no lleva dependencias. Cualquier otra marca se deja como está.
/// Se aplica una vez al entrar: todas las posiciones son del texto resultante.
String composeAccents(String s) => s.replaceAllMapped(_letraConMarca, (m) {
  final par = m.group(0)!;
  return _compuestas[par] ?? par;
});

/// ¿Qué posiciones de un texto están ocupadas? Responde en tiempo constante,
/// para no comparar cada candidato con cada tramo.
class Coverage {
  Coverage(int length, Iterable<Span> spans)
    : _hasta = List.filled(length + 1, 0) {
    for (final s in spans) {
      _hasta[s.start]++;
      _hasta[s.end]--;
    }
    // Primero, cuántos tramos cubren cada posición; después, cuántas
    // posiciones cubiertas hay antes de cada una.
    var abiertos = 0, cubiertas = 0;
    for (var i = 0; i <= length; i++) {
      abiertos += _hasta[i];
      _hasta[i] = cubiertas;
      if (abiertos > 0) cubiertas++;
    }
  }

  final List<int> _hasta;

  bool overlaps(Span s) => _hasta[s.end] > _hasta[s.start];
}

/// Minúsculas y sin tildes, **unidad por unidad**: el resultado mide lo mismo
/// que [s], así que una posición del texto normalizado vale en el original
/// (G0, regla 1). Lo que no tiene equivalente de un solo carácter se deja.
String normalizeText(String s) {
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    final lower = c.toLowerCase();
    final sinTilde = _quitaTildes[lower] ?? lower;
    b.write(sinTilde.length == 1 ? sinTilde : c);
  }
  return b.toString();
}
