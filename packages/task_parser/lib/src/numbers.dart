/// Números en letras de uno a cincuenta y nueve (G0, regla 4).
const _base = <String, int>{
  'uno': 1, 'un': 1, 'una': 1, 'dos': 2, 'tres': 3, 'cuatro': 4, 'cinco': 5, //
  'seis': 6, 'siete': 7, 'ocho': 8, 'nueve': 9, 'diez': 10, 'once': 11,
  'doce': 12, 'trece': 13, 'catorce': 14, 'quince': 15, 'dieciseis': 16,
  'diecisiete': 17, 'dieciocho': 18, 'diecinueve': 19, 'veinte': 20,
  'veintiuno': 21, 'veintiun': 21, 'veintiuna': 21, 'veintidos': 22,
  'veintitres': 23, 'veinticuatro': 24, 'veinticinco': 25, 'veintiseis': 26,
  'veintisiete': 27, 'veintiocho': 28, 'veintinueve': 29,
};
const _decenas = <String, int>{'treinta': 30, 'cuarenta': 40, 'cincuenta': 50};

Map<String, int> _construir() {
  final m = <String, int>{..._base, ..._decenas};
  _decenas.forEach((d, v) {
    for (final e in _base.entries) {
      if (e.value <= 9 && e.key != 'un') m['$d y ${e.key}'] = v + e.value;
    }
  });
  return m;
}

/// Palabra (o compuesto «treinta y cinco») a número, ya normalizada.
final Map<String, int> wordNumbers = _construir();

String _alternativas(Iterable<String> palabras) {
  final l = palabras.toList()..sort((a, b) => b.length.compareTo(a.length));
  return l.map((p) => p.replaceAll(' ', r'\s+')).join('|');
}

/// Alternación de regex con todos los números en letras (el más largo primero).
final String wordNumberPattern = '(?:${_alternativas(wordNumbers.keys)})';

/// Solo los que valen como hora (1 a 23, sin «un»).
final String hourWordPattern =
    '(?:${_alternativas(wordNumbers.entries.where((e) => e.value <= 23 && e.key != 'un').map((e) => e.key))})';

/// Número escrito en cifras o en letras. `null` si no lo es.
int? numberValue(String s) {
  final t = s.trim().replaceAll(RegExp(r'\s+'), ' ');
  return int.tryParse(t) ?? wordNumbers[t];
}

Iterable<String> _palabrasEntre(bool Function(int) vale) =>
    wordNumbers.entries.where((e) => vale(e.value)).map((e) => e.key);

/// Minutos en letras que se dicen detrás de «y» («a las 9 y treinta»): 10 a 59.
final String minuteWordPattern =
    '(?:${_alternativas(_palabrasEntre((v) => v >= 10 && v <= 59))})';

/// Minutos en letras que se dicen pegados a la hora en letras («a las
/// veintiuna treinta»): los múltiplos de cinco de 15 a 55.
final String directMinuteWordPattern =
    '(?:${_alternativas(_palabrasEntre((v) => v >= 15 && v <= 55 && v % 5 == 0))})';
