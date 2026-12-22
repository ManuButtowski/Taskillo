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
