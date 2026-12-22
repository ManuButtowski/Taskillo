import 'text.dart';

/// Límite del título de una tarea en Taskillo.
const maxTitleLength = 200;

class TitleResult {
  const TitleResult(this.title, this.notes, {required this.orderRemoved});

  final String title;
  final String? notes;

  /// Se ha quitado «recuérdame», «apunta»… del principio.
  final bool orderRemoved;
}

const _ini = r'(?<![a-z0-9])';

/// Preposición o artículo justo antes de un fragmento usado.
final RegExp _preposicion = RegExp(
  '$_ini(?:para|de|del|en|el|la|los|las|por|a|al|desde|durante|hacia)\\s+\$',
);
final RegExp _orden = RegExp(
  r'(?:(recuerdame|avisame)(?:\s+(?:de\s+que|que|de))?'
  r'|(?:(?:crea|apunta|anade)(?:me)?\s+(?:una\s+)?(?:nueva\s+)?|nueva\s+)tarea(?:\s+(?:de|para))?'
  r'|((?:apunta|anade)(?:me)?))(?![a-z0-9])\s*:?',
);

/// «recuérdame mañana **que** llame», «avísame 10 minutos antes **del** dentista».
final RegExp _nexo = RegExp(r'(?:de\s+que|que|del?)\s+');
final RegExp _soloNexos = RegExp(
  r'^[\s,;:.]*(?:(?:y|e)(?![a-z0-9])[\s,;:.]*)?$',
);
final RegExp _nexosDelante = RegExp(r'[\s,;:.]*(?:(?:y|e)\s+)?');
final RegExp _espacio = RegExp(r'\s');
final RegExp _comaAntesDeY = RegExp(r'^[,;]\s*(?=[yYeE]\s)');
final RegExp _pegado = RegExp(r'[,;:.)!?\]]');
final RegExp _mayusculable = RegExp(r'^[¿¡("«\u201c\u2018]*');

bool _es(String s, int i, String chars) => chars.contains(s[i]);

/// El título (G7): [text] sin los tramos [used], con sus preposiciones, y sin
/// la orden del principio. [alarmStart] es donde empieza la alarma usada;
/// [keepOrder], una orden que no se puede quitar («avísame 10 minutos antes»
/// sin hora).
TitleResult buildTitle(
  String text,
  String norm,
  List<Span> used, {
  int? alarmStart,
  bool keepOrder = false,
}) {
  // Lo que queda: los huecos entre los tramos usados.
  final quitar = [
    for (final u in used) Span(_conPreposicion(norm, u.start), u.end),
  ]..sort((a, b) => a.start.compareTo(b.start));
  final trozos = <Span>[];
  var pos = 0;
  void trozo(int fin) {
    if (fin <= pos) return;
    final suelto = norm.substring(pos, fin);
    // Junto a un fragmento quitado, una coma o una «y» solas no dicen nada.
    if (suelto.trim().isEmpty ||
        (quitar.isNotEmpty && _soloNexos.hasMatch(suelto))) {
      return;
    }
    trozos.add(Span(pos, fin));
  }

  for (final q in quitar) {
    trozo(q.start);
    if (q.end > pos) pos = q.end;
  }
  trozo(norm.length);

  // Conectores huérfanos y la orden, al principio.
  var conOrden = false;
  if (trozos.isNotEmpty) {
    var inicio = trozos.first.start;
    final fin = trozos.first.end;
    // Solo el primer trozo: lo quitado después no cuenta.
    final cabeza = norm.substring(0, fin);
    if (inicio > 0) inicio = _nexosDelante.matchAsPrefix(cabeza, inicio)!.end;
    while (inicio < fin && _espacio.hasMatch(norm[inicio])) {
      inicio++;
    }
    var despues = inicio;
    var verbo = alarmStart != null && alarmStart < inicio;
    if (!keepOrder) {
      final o = _orden.matchAsPrefix(cabeza, inicio);
      if (o != null) {
        despues = o.end;
        verbo = o.group(1) != null || o.group(2) != null;
      }
    }
    final quedaTexto =
        trozos.length > 1 || !_soloNexos.hasMatch(norm.substring(despues, fin));
    if (despues > inicio && quedaTexto) {
      conOrden = true;
      inicio = despues;
      if (inicio == fin || _soloNexos.hasMatch(norm.substring(inicio, fin))) {
        trozos.removeAt(0);
        inicio = trozos.first.start;
      }
    }
    if (verbo && (conOrden || despues == inicio)) {
      while (inicio < trozos.first.end && _espacio.hasMatch(norm[inicio])) {
        inicio++;
      }
      final n = _nexo.matchAsPrefix(norm, inicio);
      if (n != null) {
        if (n.end < trozos.first.end) {
          inicio = n.end;
        } else if (trozos.length > 1) {
          // «recuérdame que mañana tengo…»: tras la orden solo queda «que».
          trozos.removeAt(0);
          inicio = trozos.first.start;
        }
      }
    }
    trozos[0] = Span(inicio, trozos.first.end);
  }

  final b = StringBuffer();
  var ultimo = '';
  for (var i = 0; i < trozos.length; i++) {
    var t = text.substring(trozos[i].start, trozos[i].end).trimLeft();
    // «pan, mañana, y leche»: la coma que quedó delante de «y» sobra.
    if (b.isNotEmpty) t = t.replaceFirst(_comaAntesDeY, '');
    final alFinal = i == trozos.length - 1;
    // Detrás de este trozo se ha quitado algo.
    if (!alFinal || trozos[i].end < text.length) {
      final siguiente = alFinal
          ? ''
          : text.substring(trozos[i + 1].start, trozos[i + 1].end).trimLeft();
      t = _sinColgantes(t, siguiente);
    }
    if (t.isEmpty) continue;
    if (ultimo.endsWith('(') && t.startsWith(')')) {
      // «cena (mañana) con Ana»: paréntesis vacío.
      final previo = b.toString();
      b
        ..clear()
        ..write(previo.substring(0, previo.length - 1).trimRight());
      t = t.substring(1).trimLeft();
      ultimo = '';
      if (t.isEmpty) continue;
    }
    if (b.isNotEmpty && !_pegado.hasMatch(t[0]) && !ultimo.endsWith('(')) {
      b.write(' ');
    }
    b.write(t);
    ultimo = t;
  }
  final completo = _mayuscula(b.toString().trim());

  // Nada reconocido y sin la orden: la frase original va en las notas.
  final sinReconocer = conOrden && used.isEmpty;
  if (completo.length <= maxTitleLength) {
    return TitleResult(
      completo,
      sinReconocer ? text : null,
      orderRemoved: conOrden,
    );
  }
  return TitleResult(_corta(completo), text, orderRemoved: conOrden);
}

int _conPreposicion(String norm, int start) {
  var pos = start;
  for (var i = 0; i < 2; i++) {
    final desde = pos < 24 ? 0 : pos - 24;
    final m = _preposicion.firstMatch(norm.substring(desde, pos));
    if (m == null) break;
    pos = desde + m.start;
  }
  return pos;
}

/// Quita del final de [t] espacios, comas y una «y» que se quedan sin nada
/// detrás, o que se repiten con lo que empieza [siguiente].
String _sinColgantes(String t, String siguiente) {
  var fin = t.length;
  void espacios() {
    while (fin > 0 && _espacio.hasMatch(t[fin - 1])) {
      fin--;
    }
  }

  void comas() {
    espacios();
    while (fin > 0 && _es(t, fin - 1, ',;:')) {
      fin--;
      espacios();
    }
  }

  espacios();
  final repite =
      siguiente.isEmpty ||
      _es(siguiente, 0, ',;:.') ||
      RegExp(r'^[yYeE]\s').hasMatch(siguiente);
  if (repite) {
    comas();
    if (fin > 1 && _es(t, fin - 1, 'yYeE') && _espacio.hasMatch(t[fin - 2])) {
      fin--;
      comas();
    }
  }
  return t.substring(0, fin);
}

String _mayuscula(String s) {
  final i = _mayusculable.matchAsPrefix(s)!.end;
  if (i >= s.length) return s;
  final c = s[i].toUpperCase();
  // «ß» crece al pasar a mayúscula: se deja.
  return c.length == 1 ? s.replaceRange(i, i + 1, c) : s;
}

/// Los primeros [maxTitleLength] caracteres, cortados en una palabra; si no
/// hay dónde, sin partir un emoji.
String _corta(String s) {
  var fin = maxTitleLength;
  while (fin > 0 && !_espacio.hasMatch(s[fin])) {
    fin--;
  }
  if (fin == 0) {
    fin = maxTitleLength;
    final u = s.codeUnitAt(fin);
    if (u >= 0xDC00 && u <= 0xDFFF) fin--;
  }
  return _sinColgantes(s.substring(0, fin), '');
}
