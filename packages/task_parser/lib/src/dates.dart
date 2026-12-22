import 'calendar.dart';
import 'countables.dart';
import 'models.dart';
import 'numbers.dart';
import 'text.dart';

/// Días de la semana en singular, ya normalizados.
const weekdayNumbers = <String, int>{
  'lunes': 1, 'martes': 2, 'miercoles': 3, 'jueves': 4, 'viernes': 5, //
  'sabado': 6, 'domingo': 7,
};

/// Meses, ya normalizados.
const monthNumbers = <String, int>{
  'enero': 1, 'febrero': 2, 'marzo': 3, 'abril': 4, 'mayo': 5, 'junio': 6, //
  'julio': 7, 'agosto': 8, 'septiembre': 9, 'setiembre': 9, 'octubre': 10,
  'noviembre': 11, 'diciembre': 12,
};

/// Abreviaturas de los meses, con o sin punto («3 de sept.», «5 de dic»).
const monthAbbreviations = <String, int>{
  'ene': 1, 'feb': 2, 'mar': 3, 'abr': 4, 'may': 5, 'jun': 6, 'jul': 7, //
  'ago': 8, 'sept': 9, 'sep': 9, 'set': 9, 'oct': 10, 'nov': 11, 'dic': 12,
};

/// Mes por su nombre o abreviatura (con o sin punto), ya normalizado.
int? monthOf(String s) {
  final t = s.endsWith('.') ? s.substring(0, s.length - 1) : s;
  return monthNumbers[t] ?? monthAbbreviations[t];
}

/// Alternación de regex con los meses: nombres completos y abreviaturas (estas
/// con un punto opcional).
final String monthPattern =
    '(?:${monthNumbers.keys.join('|')}|(?:${monthAbbreviations.keys.join('|')})\\.?)';

/// ¿Es el límite de una repetición («hasta el 30 de junio»)?
enum DateBound { none, from, until }

class DateMatch {
  const DateMatch({
    required this.date,
    required this.span,
    this.issues = const {},
    this.bound = DateBound.none,
    this.monthly = false,
    this.weekday,
    this.withMonth = false,
    this.keepText = false,
  });

  /// `YYYY-MM-DD`; `null` si la fecha dicha no existe (31 de febrero).
  final String? date;

  /// Tramo del texto que ocupa, con su artículo y su «hasta/desde».
  final Span span;
  final Set<ParseIssue> issues;
  final DateBound bound;

  /// «el 15 de cada mes»: es el día de una repetición mensual, no una fecha.
  final bool monthly;

  /// Día de la semana dicho (1 a 7) en las formas «el lunes».
  final int? weekday;

  /// Lleva mes («5 de marzo», 5/3): no puede ser también una hora.
  final bool withMonth;

  /// «del 3 al 5 de marzo»: la fecha es el 3, pero la expresión entera se queda
  /// en el título porque el final no cabe en ningún campo.
  final bool keepText;

  /// ¿Vale como fecha de la tarea?
  bool get plain => bound == DateBound.none && !monthly;
}

/// Un día de la semana escrito en el texto.
class WeekdayMention {
  const WeekdayMention(this.weekday, this.span, {required this.recurring});

  final int weekday;
  final Span span;

  /// En plural, tras «cada», en una lista o en un rango: es una repetición.
  final bool recurring;
}

// ---- Patrones -------------------------------------------------------------

final String _wd = '(?:${weekdayNumbers.keys.join('|')})';
final String _mes = monthPattern;
final String _num = '(?:\\d{1,4}|$wordNumberPattern)';
const _lb = r'(?<![a-z0-9./:-])';
const _bound = r'(hasta|desde|a\s+partir\s+del?)\s+(?:el\s+)?';
const _fin = r'(?![a-z0-9])';

final RegExp _wdRe = RegExp('(?<![a-z0-9])($_wd)(s?)(?![a-z0-9])');
final RegExp _articulo = RegExp(r'(?<![a-z0-9])el\s+$');
final RegExp _pluralAntes = RegExp(r'(?:los|cada|todos\s+los)\s+$');
// Los días de una lista van separados por coma, «y» o solo por espacio
// («lunes miércoles y viernes»).
const _sepLista = r'(?:\s*(?:,|y|e)\s*|\s+)';
final RegExp _listaSigue = RegExp(
  '$_sepLista(?:el\\s+|los\\s+)?$_wd(?![a-z0-9])',
);
final RegExp _listaAntes = RegExp('$_wd$_sepLista(?:el\\s+|los\\s+)?\$');
final RegExp _rangoAntes = RegExp(r'(?<![a-z0-9])(?:de|desde|entre)\s+$');
final RegExp _rangoSigue = RegExp('\\s+(?:a|hasta|y)\\s+$_wd(?![a-z0-9])');
final RegExp _finDeRango = RegExp(
  '(?<![a-z0-9])(?:de|desde|entre)\\s+$_wd\\s+(?:a|hasta|y)\\s+\$',
);

final RegExp _hoy = RegExp(
  '(?<![a-z0-9])(pasado\\s+manana|hoy|ayer|manana)$_fin',
);
final RegExp _noEsFecha = RegExp(
  r'(?<![a-z0-9])(?:(?:de|por|en|a|durante)\s+la|esta|la|cada)\s+$',
);
final RegExp _relativa = RegExp(
  '(?<![a-z0-9])(?:en|dentro\\s+de)\\s+($_num)\\s+(dias?|semanas?|mes(?:es)?)$_fin',
);
final RegExp _diaMesTexto = RegExp(
  '$_lb(?:(?:el\\s+)?($_wd)\\s+(?!hasta|desde|a\\s))?(?:$_bound|el\\s+)?($_num)\\s+de\\s+($_mes)$_fin',
);
// «el 3 marzo», «el día 3 sept»: sin «de», pero con «el» o «día» delante, para
// no tomar «un mar de dudas» por una fecha.
final RegExp _diaMesSinDe = RegExp(
  '$_lb(?:(?:el\\s+)?($_wd)\\s+(?!hasta|desde|a\\s))?(?:$_bound|el\\s+(?:dia\\s+)?|dia\\s+)(\\d{1,2})\\s+($_mes)$_fin',
);
final RegExp _anio = RegExp(r'\s+(?:de|del)\s+(\d{4})(?![\d])');
final RegExp _barra = RegExp(
  '$_lb(?:$_bound|el\\s+)?(\\d{1,2})/(\\d{1,2})(?:/(\\d{4}|\\d{2}))?(?![\\d/:.-]|[a-z0-9])',
);
final RegExp _guion = RegExp(
  '$_lb(?:$_bound|el\\s+)?(\\d{1,2})-(\\d{1,2})-(\\d{4}|\\d{2})(?![\\d/:.-]|[a-z0-9])',
);
final RegExp _iso = RegExp(
  '$_lb(?:$_bound|el\\s+)?(\\d{4})-(\\d{2})-(\\d{2})(?![\\d/:.-]|[a-z0-9])',
);
final RegExp _soloDia = RegExp(
  '$_lb(?:$_bound|el\\s+dia\\s+|el\\s+|dia\\s+)(\\d{1,2})(?![\\d/:.-]|[a-z0-9])',
);
final RegExp _diaEnLetras = RegExp(
  '$_lb(?:el\\s+)?(dia)\\s+($wordNumberPattern)$_fin',
);
final RegExp _rangoMes = RegExp(
  '${_lb}del?\\s+(\\d{1,2})\\s+al?\\s+\\d{1,2}\\s+de\\s+($_mes)(?:\\s+(?:de|del)\\s+(20\\d{2}|2100))?$_fin',
);
final RegExp _rangoSemana = RegExp(
  '$_lb(?:del|desde\\s+el)\\s+($_wd)\\s+(?:al|hasta\\s+el)\\s+$_wd$_fin',
);

/// Ordinales que cambian qué día es («el primer lunes de marzo»).
const ordinalPattern =
    '(?:primer(?:os?|a)?|segund[oa]s?|tercer(?:os?|a)?|cuart[oa]s?|ultim[oa]s?|penultim[oa]s?)';
final RegExp _ordinalAntes = RegExp('(?<![a-z0-9])$ordinalPattern\\s+\$');
final RegExp _limiteAntes = RegExp(
  r'(?<![a-z0-9])(hasta|desde|a\s+partir\s+del?)\s+$',
);
final RegExp _diaSemanaNum = RegExp(
  '$_lb(?:el\\s+)?($_wd)\\s+(?:dia\\s+)?(\\d{1,2})(?![\\d/:.-]|[a-z0-9])',
);
final RegExp _proximo = RegExp(
  '(?<![a-z0-9])(?:(?:el\\s+)?(?:proximo\\s+)($_wd)|(?:el\\s+)?($_wd)\\s+(?:que\\s+viene|proximo)|este\\s+($_wd))$_fin',
);
final RegExp _dentroSemana = RegExp(
  '(?<![a-z0-9])(?:el\\s+)?($_wd)\\s+de\\s+la\\s+semana\\s+(?:que\\s+viene|proxima|siguiente)$_fin',
);
final RegExp _semanaQueViene = RegExp(
  '(?<![a-z0-9])(?:la\\s+)?(?:semana\\s+que\\s+viene|proxima\\s+semana|semana\\s+proxima)$_fin',
);
final RegExp _finDeSemana = RegExp(
  '(?<![a-z0-9])(?:el\\s+|este\\s+)?(?:fin\\s+de\\s+semana|finde)$_fin',
);
final RegExp _cadaAntes = RegExp(r'cada\s+$');
final RegExp _mensualDespues = RegExp(r'\s+de\s+cada\s+mes(?![a-z0-9])');
final RegExp _mensualAntes = RegExp(
  r'(?:cada\s+mes|todos\s+los\s+meses)\s+(?:el\s+)?(?:dia\s+)?$',
);
final RegExp _unidadTiempo = RegExp(
  r'\s*(horas?|minutos?|mins?|dias?|semanas?|meses|mes|anos?|h)(?![a-z0-9])',
);

/// Los días de la semana del texto y si cada uno es una repetición.
List<WeekdayMention> weekdayMentions(String norm) {
  final out = <WeekdayMention>[];
  for (final m in _wdRe.allMatches(norm)) {
    final antes = norm.substring(m.start < 60 ? 0 : m.start - 60, m.start);
    final finDespues = m.end + 60 > norm.length ? norm.length : m.end + 60;
    final despues = norm.substring(m.end, finDespues);
    final recurring =
        m.group(2) == 's' ||
        _pluralAntes.hasMatch(antes) ||
        _listaSigue.matchAsPrefix(despues) != null ||
        _listaAntes.hasMatch(antes) ||
        (_rangoAntes.hasMatch(antes) &&
            _rangoSigue.matchAsPrefix(despues) != null) ||
        _finDeRango.hasMatch(antes);
    out.add(
      WeekdayMention(
        weekdayNumbers[m.group(1)!]!,
        Span(m.start, m.end),
        recurring: recurring,
      ),
    );
  }
  return out;
}

DateBound _boundOf(String? g) => g == null
    ? DateBound.none
    : (g == 'hasta' ? DateBound.until : DateBound.from);

Set<ParseIssue> _mismatch(DateTime? r, int? wd) =>
    r != null && wd != null && weekdayOf(r) != wd
    ? {ParseIssue.weekdayMismatch}
    : const {};

DateMatch _make(
  int start,
  int end,
  DateTime? d, {
  Set<ParseIssue> extra = const {},
  DateBound bound = DateBound.none,
  int? weekday,
  bool monthly = false,
  bool withMonth = false,
  bool keepText = false,
}) {
  return DateMatch(
    date: d == null ? null : formatYmd(d),
    span: Span(start, end),
    issues: {...extra, if (d == null) ParseIssue.nonexistentDate},
    bound: bound,
    monthly: monthly,
    weekday: weekday,
    withMonth: withMonth,
    keepText: keepText,
  );
}

/// Todas las fechas del texto, sin solaparse y por orden de aparición.
List<DateMatch> findDates(String norm, String today) {
  final hoy = parseYmd(today);
  if (hoy == null) return const [];
  final cands = <DateMatch>[];

  // hoy, mañana, pasado mañana, ayer
  for (final m in _hoy.allMatches(norm)) {
    final w = m.group(1)!;
    if (w == 'manana') {
      final antes = norm.substring(m.start < 16 ? 0 : m.start - 16, m.start);
      if (_noEsFecha.hasMatch(antes)) continue;
    }
    final n = switch (w) {
      'hoy' => 0,
      'ayer' => -1,
      'manana' => 1,
      _ => 2,
    };
    cands.add(_make(m.start, m.end, addDays(hoy, n)));
  }
  // en 3 días, dentro de 2 semanas
  for (final m in _relativa.allMatches(norm)) {
    final n = numberValue(m.group(1)!);
    if (n == null || n < 1 || n > 3650) continue;
    if (m.group(2)!.startsWith('mes')) {
      if (n <= 120) cands.add(_make(m.start, m.end, addMonths(hoy, n)));
      continue;
    }
    final k = m.group(2)!.startsWith('semana') ? 7 * n : n;
    cands.add(_make(m.start, m.end, addDays(hoy, k)));
  }
  // el 3 de marzo [de 2025]; «lunes 3 de marzo»
  for (final m in [
    ..._diaMesTexto.allMatches(norm),
    ..._diaMesSinDe.allMatches(norm),
  ]) {
    final d = numberValue(m.group(3)!);
    final mes = monthOf(m.group(4)!)!;
    if (d == null || d < 1 || d > 31) continue;
    var fin = m.end;
    int? anio;
    final a = _anio.matchAsPrefix(norm, m.end);
    if (a != null) {
      final y = int.parse(a.group(1)!);
      if (y >= 2000 && y <= 2100) {
        anio = y;
        fin = a.end;
      }
    }
    final wd = m.group(1) == null ? null : weekdayNumbers[m.group(1)!];
    final r = anio != null
        ? (isValidDate(anio, mes, d) ? DateTime.utc(anio, mes, d) : null)
        : nextDayMonth(hoy, d, mes);
    cands.add(
      _make(
        m.start,
        fin,
        r,
        bound: _boundOf(m.group(2)),
        weekday: wd,
        extra: _mismatch(r, wd),
        withMonth: true,
      ),
    );
  }
  // 3/3, 3/3/2025, 3-3-25, 2025-03-03
  void numerica(RegExpMatch m, int d, int mes, int? anio, String? bound) {
    if (followedByCountable(norm, m.end)) return;
    if (d < 1 || d > 31 || mes < 1 || mes > 12) return;
    DateTime? r;
    if (anio != null) {
      if (anio < 100) anio += 2000;
      if (anio < 2000 || anio > 2100) return;
      r = isValidDate(anio, mes, d) ? DateTime.utc(anio, mes, d) : null;
    } else {
      r = nextDayMonth(hoy, d, mes);
    }
    cands.add(
      _make(m.start, m.end, r, bound: _boundOf(bound), withMonth: true),
    );
  }

  for (final m in _barra.allMatches(norm)) {
    numerica(
      m,
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
      m.group(4) == null ? null : int.parse(m.group(4)!),
      m.group(1),
    );
  }
  for (final m in _guion.allMatches(norm)) {
    numerica(
      m,
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
      int.parse(m.group(4)!),
      m.group(1),
    );
  }
  for (final m in _iso.allMatches(norm)) {
    numerica(
      m,
      int.parse(m.group(4)!),
      int.parse(m.group(3)!),
      int.parse(m.group(2)!),
      m.group(1),
    );
  }
  // el 27, el día 27
  for (final m in [
    ..._soloDia.allMatches(norm),
    ..._diaEnLetras.allMatches(norm),
  ]) {
    final d = numberValue(m.group(2)!);
    if (d == null || d < 1 || d > 31) continue;
    if (followedByCountable(norm, m.end)) continue;
    if (_unidadTiempo.matchAsPrefix(norm, m.end) != null) continue;
    final monthly =
        _mensualDespues.matchAsPrefix(norm, m.end) != null ||
        _mensualAntes.hasMatch(
          norm.substring(m.start < 40 ? 0 : m.start - 40, m.start),
        );
    cands.add(
      _make(
        m.start,
        m.end,
        nextDayOfMonth(hoy, d),
        bound: _boundOf(m.group(1) == 'dia' ? null : m.group(1)),
        monthly: monthly,
      ),
    );
  }
  // del 3 al 5 de marzo, del lunes al viernes: el primer día
  for (final m in _rangoMes.allMatches(norm)) {
    final d = int.parse(m.group(1)!);
    final mes = monthOf(m.group(2)!)!;
    if (d < 1 || d > 31) continue;
    final y = m.group(3) == null ? null : int.parse(m.group(3)!);
    final r = y == null
        ? nextDayMonth(hoy, d, mes)
        : (isValidDate(y, mes, d) ? DateTime.utc(y, mes, d) : null);
    cands.add(_make(m.start, m.end, r, withMonth: true, keepText: true));
  }
  for (final m in _rangoSemana.allMatches(norm)) {
    final wd = weekdayNumbers[m.group(1)!]!;
    final n = (wd - weekdayOf(hoy) + 6) % 7 + 1;
    cands.add(
      _make(m.start, m.end, addDays(hoy, n), weekday: wd, keepText: true),
    );
  }
  // lunes 27
  for (final m in _diaSemanaNum.allMatches(norm)) {
    final d = int.parse(m.group(2)!);
    if (d < 1 || d > 31) continue;
    if (followedByCountable(norm, m.end)) continue;
    if (_unidadTiempo.matchAsPrefix(norm, m.end) != null) continue;
    final wd = weekdayNumbers[m.group(1)!]!;
    final r = nextDayOfMonth(hoy, d);
    cands.add(_make(m.start, m.end, r, weekday: wd, extra: _mismatch(r, wd)));
  }
  // el próximo lunes, el lunes que viene, este martes
  for (final m in _proximo.allMatches(norm)) {
    final este = m.group(3) != null;
    final wd = weekdayNumbers[m.group(1) ?? m.group(2) ?? m.group(3)!]!;
    final n = este
        ? (wd - weekdayOf(hoy)) % 7
        : (wd - weekdayOf(hoy) + 6) % 7 + 1;
    cands.add(_make(m.start, m.end, addDays(hoy, n), weekday: wd));
  }
  // el lunes de la semana que viene
  for (final m in _dentroSemana.allMatches(norm)) {
    final wd = weekdayNumbers[m.group(1)!]!;
    cands.add(
      _make(
        m.start,
        m.end,
        addDays(hoy, 8 - weekdayOf(hoy) + wd - 1),
        weekday: wd,
      ),
    );
  }
  // la semana que viene: su lunes
  for (final m in _semanaQueViene.allMatches(norm)) {
    cands.add(_make(m.start, m.end, addDays(hoy, 8 - weekdayOf(hoy))));
  }
  // el fin de semana, este finde: el sábado
  for (final m in _finDeSemana.allMatches(norm)) {
    final antes = norm.substring(m.start < 12 ? 0 : m.start - 12, m.start);
    if (_cadaAntes.hasMatch(antes)) continue;
    final w = weekdayOf(hoy);
    cands.add(_make(m.start, m.end, w >= 6 ? hoy : addDays(hoy, 6 - w)));
  }
  // el lunes, lunes (solo si no es una repetición)
  for (final w in weekdayMentions(norm)) {
    if (w.recurring) continue;
    var start = w.span.start;
    final antes = norm.substring(start < 24 ? 0 : start - 24, start);
    if (_ordinalAntes.hasMatch(antes)) continue;
    final art = _articulo.firstMatch(antes);
    if (art != null) start -= antes.length - art.start;
    final n = (w.weekday - weekdayOf(hoy) + 6) % 7 + 1;
    cands.add(_make(start, w.span.end, addDays(hoy, n), weekday: w.weekday));
  }

  // «hasta el viernes», «desde mañana»: el límite de una repetición
  for (var i = 0; i < cands.length; i++) {
    final c = cands[i];
    if (c.bound != DateBound.none || c.monthly || c.keepText) continue;
    final desde = c.span.start < 24 ? 0 : c.span.start - 24;
    final m = _limiteAntes.firstMatch(norm.substring(desde, c.span.start));
    if (m == null) continue;
    cands[i] = DateMatch(
      date: c.date,
      span: Span(desde + m.start, c.span.end),
      issues: c.issues,
      bound: _boundOf(m.group(1)),
      weekday: c.weekday,
      withMonth: c.withMonth,
    );
  }

  // Sin solapes: gana el que empieza antes y, a igual inicio, el más largo.
  cands.sort((a, b) {
    final c = a.span.start.compareTo(b.span.start);
    return c != 0 ? c : b.span.length.compareTo(a.span.length);
  });
  final out = <DateMatch>[];
  var hasta = -1;
  for (final c in cands) {
    if (c.span.start < hasta) continue;
    out.add(c);
    hasta = c.span.end;
  }
  return out;
}

/// La fecha de la tarea: la primera que no sea el límite de una repetición ni
/// el día de una repetición mensual.
DateMatch? pickDate(List<DateMatch> all) {
  for (final d in all) {
    if (d.plain) return d;
  }
  return null;
}
