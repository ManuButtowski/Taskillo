import 'countables.dart';
import 'dates.dart' show monthPattern;
import 'numbers.dart';
import 'text.dart';

/// Hora encontrada (G2). `abs` son minutos desde las 00:00 del día dicho y
/// puede pasar de 1439: la noche de las 12 a las 5 y la medianoche caen en el
/// día siguiente, y la hora relativa puede cruzar la medianoche.
class HourResult {
  const HourResult({
    required this.abs,
    required this.spans,
    this.alternativeMinute,
    this.durationMinutes,
    this.relative = false,
    this.saysToday = false,
  });

  final int abs;
  final List<Span> spans;

  /// La otra lectura de una hora ambigua (17:00 → 05:00), en minutos del día.
  final int? alternativeMinute;

  /// Duración que da un tramo («de 9 a 9:30» = 30).
  final int? durationMinutes;

  /// «en 2 horas»: el resultado ya cuenta desde ahora.
  final bool relative;

  /// «esta tarde», «esta noche»: la fecha dicha es hoy.
  final bool saysToday;

  HourResult comoHoy() => HourResult(
    abs: abs,
    spans: spans,
    alternativeMinute: alternativeMinute,
    durationMinutes: durationMinutes,
    relative: relative,
    saysToday: true,
  );

  int get minute => abs % 1440;
  int get dayShift => abs ~/ 1440;
  bool get ambiguous => alternativeMinute != null;
}

enum _Franja { manana, tarde, noche, madrugada }

_Franja? _franjaDe(String? s) {
  switch (s) {
    case 'manana':
    case 'am':
    case 'a.m.':
      return _Franja.manana;
    case 'tarde':
    case 'pm':
    case 'p.m.':
      return _Franja.tarde;
    case 'noche':
      return _Franja.noche;
    case 'madrugada':
      return _Franja.madrugada;
  }
  return null;
}

// ---- Patrones -------------------------------------------------------------

// «9h30», «9h 30» (pero no «9h 30 minutos», que es una hora y una duración).
const _digitsTime =
    r'\d{1,2}(?:[:.]\d{2}(?:h(?:rs)?)?|h(?:\s?\d{2}(?!\d)(?!\s*(?:minutos?|mins?|horas?|h)(?![a-z0-9])))?)?';

/// «a las 21 horas», «a las 21:00 h».
const _sufijo = r'(?:\s+h(?:ora|r)?s?(?![a-z0-9]))?';
// «y 30», «y treinta»: los minutos, salvo que sean otra cosa («y 10 de enero»,
// «y 30 minutos», «y 10/3»).
final String _notMinutes =
    '(?!\\d|[/.-]\\d|\\s+(?:de|del)\\s+$monthPattern|\\s*(?:minutos?|mins?|horas?|dias?|semanas?|meses|mes|anos?|h)(?![a-z0-9]))';
final String _modifier =
    '(?:\\s+(?:y\\s+(?:cuarto|media|cinco|diez|veinte|veinticinco|\\d{2}$_notMinutes|$minuteWordPattern$_notMinutes)|menos\\s+(?:cuarto|cinco|diez|veinte|veinticinco)))?(?:\\s+en\\s+punto)?';
const _ampm = r'(?:am|pm|a\.m\.|p\.m\.)';
// Detrás de la hora no puede haber letras ni más cifras; «5pm» sí vale.
final String _finAtom = '(?:(?=\\s*$_ampm(?![a-z0-9]))|(?![a-z0-9]|[.:]\\d))';
final String _atom =
    '(?:(?:$_digitsTime)|$hourWordPattern(?:\\s+$directMinuteWordPattern)?)$_modifier$_finAtom';
const _franja =
    r'(?:\s*(?:de|por|en)\s+la\s+(?:manana|tarde|noche|madrugada)|\s*(?:am|pm|a\.m\.|p\.m\.)(?![a-z0-9]))';
const _lookbehind = r'(?<![a-z0-9.:/])';

final RegExp _atomParts = RegExp(
  '^(?:(\\d{1,2})(?:([:.])(\\d{2})(?:h(?:rs)?)?|h(?:\\s?(\\d{2}))?)?'
  '|($hourWordPattern)(?:\\s+($directMinuteWordPattern))?)'
  r'(?:\s+(y|menos)\s+([a-z0-9]+(?:\s+y\s+[a-z]+)?))?(?:\s+en\s+punto)?$',
);
final RegExp _franjaParts = RegExp(
  r'(manana|tarde|noche|madrugada)|(am|pm|a\.m\.|p\.m\.)',
);

final RegExp _tramoDe = RegExp(
  '$_lookbehind(?:de|desde)\\s+(?:las?\\s+)?($_atom)($_franja)?\\s+(?:a|hasta)\\s+(?:las?\\s+)?($_atom)$_sufijo($_franja)?',
);
final RegExp _tramoEntre = RegExp(
  '${_lookbehind}entre\\s+(?:las?\\s+)?($_atom)($_franja)?\\s+y\\s+(?:las?\\s+)?($_atom)$_sufijo($_franja)?',
);
final RegExp _tramoGuion = RegExp(
  r'(?<![a-z0-9.:/])(\d{1,2}:\d{2})\s*[-–]\s*(\d{1,2}:\d{2})(?![a-z0-9]|[.:]\d)((?:\s*(?:de|por|en)\s+la\s+(?:manana|tarde|noche|madrugada)|\s*(?:am|pm)(?![a-z0-9])))?',
);
// «a las 9 horas 30 minutos»: la hora y los minutos (grupo 2), no una duración.
final RegExp _prefijada = RegExp(
  '$_lookbehind(?:a|sobre|hacia|desde)\\s+(?:las|la)\\s+($_atom)'
  '(?:\\s+h(?:ora|r)?s?(?![a-z0-9])(?:\\s+(?:y\\s+)?(\\d{1,2}|$wordNumberPattern)\\s+(?:minutos?|mins?)(?![a-z0-9]))?)?'
  '($_franja)?',
);
// «5pm», «5:30 pm»: la franja deja claro que es una hora aunque no lleve «a las».
final RegExp _ampmSuelta = RegExp(
  '$_lookbehind(\\d{1,2}(?:[:.]\\d{2})?)\\s*($_ampm)(?![a-z0-9])',
);
final RegExp _colonSuelta = RegExp(
  '$_lookbehind(\\d{1,2}:\\d{2})(?:h(?:rs)?)?(?![a-z0-9]|[.:]\\d)$_sufijo($_franja)?',
);
final RegExp _mediodia = RegExp(
  r'(?<![a-z0-9])(?:(?:a|al|sobre|hacia)\s+(?:la\s+|el\s+)?)?(mediodia|medianoche)(?![a-z0-9])',
);
final RegExp _relativa = RegExp(
  '(?<![a-z0-9])(?:en|dentro\\s+de)\\s+(?:(media\\s+hora)|(\\d{1,2}|$wordNumberPattern)\\s+horas?(\\s+y\\s+media)?)(?![a-z0-9])',
);
final RegExp _horaDebil = RegExp(
  r'(?<![a-z0-9.:/])(\d{1,2})h(\d{2})?(?![a-z0-9]|[.:]\d)',
);
final RegExp _estaFranja = RegExp(
  r'(?<![a-z0-9])(esta|cada|todas\s+las|por\s+la)\s+(manana|tarde|noche|madrugada)s?(?![a-z0-9])',
);
final RegExp _unidadDetras = RegExp(
  r'\s*(?:minutos?|mins?|dias?|semanas?|meses|mes|anos?)(?![a-z0-9])',
);

/// «de 2 a 3 horas» (sin «las»): cuánto dura, no de qué hora a qué hora.
final RegExp _cuantasHoras = RegExp(
  r'(?:a|hasta|y)\s+(?!las?\s)[a-z0-9:.]+\s+horas?$',
);
final RegExp _durante = RegExp(r'durante\s+$');

// ---- Resolución -----------------------------------------------------------

class _Atom {
  _Atom(this.h, this.m, this.mod, this.leadingZero);

  final int h;
  final int m;
  final int mod;
  final bool leadingZero;

  bool get is24 => h >= 13 || h == 0 || leadingZero;
  int get raw => h * 60 + m + mod;
}

_Atom? _parseAtom(String s) {
  final m = _atomParts.firstMatch(s.trim());
  if (m == null) return null;
  int h;
  var leading = false;
  var min = 0;
  if (m.group(1) != null) {
    h = int.parse(m.group(1)!);
    leading = m.group(1)!.length == 2 && m.group(1)!.startsWith('0');
    final mm = m.group(3) ?? m.group(4);
    if (mm != null) min = int.parse(mm);
  } else {
    final v = wordNumbers[m.group(5)!.replaceAll(RegExp(r'\s+'), ' ')];
    if (v == null) return null;
    h = v;
    final directo = m.group(6);
    if (directo != null) {
      min = wordNumbers[directo.replaceAll(RegExp(r'\s+'), ' ')] ?? 0;
    }
  }
  if (h > 23 || min > 59) return null;
  var mod = 0;
  final quien = m.group(7);
  if (quien != null) {
    const valores = {
      'cuarto': 15, 'media': 30, 'cinco': 5, 'diez': 10, 'veinte': 20, //
      'veinticinco': 25,
    };
    final operando = m.group(8)!.replaceAll(RegExp(r'\s+'), ' ');
    var v = valores[operando];
    // «y 30», «y treinta»: solo con «y».
    if (v == null && quien == 'y') {
      final n = numberValue(operando);
      if (n != null && n >= 10 && n <= 59) v = n;
    }
    if (v == null || min != 0) return null;
    mod = quien == 'y' ? v : -v;
  }
  return _Atom(h, min, mod, leading);
}

_Franja? _parseFranja(String? s) {
  if (s == null) return null;
  final m = _franjaParts.firstMatch(s);
  if (m == null) return null;
  return _franjaDe(m.group(1) ?? m.group(2));
}

class _Res {
  const _Res(this.abs, [this.alt]);
  final int abs;
  final int? alt;
}

/// Una hora suelta con su franja (G2).
_Res _resolver(_Atom a, _Franja? f) {
  final mins = a.m + a.mod;
  if (f != null && !a.is24) {
    final h = a.h;
    switch (f) {
      case _Franja.manana:
        return _Res(h * 60 + mins);
      case _Franja.tarde:
        return _Res((h == 12 ? 12 : h + 12) * 60 + mins);
      case _Franja.noche:
        if (h >= 6 && h <= 11) return _Res((h + 12) * 60 + mins);
        return _Res(1440 + (h == 12 ? 0 : h) * 60 + mins);
      case _Franja.madrugada:
        return _Res((h == 12 ? 0 : h) * 60 + mins);
    }
  }
  if (a.is24 || a.h >= 7) return _Res(a.h * 60 + mins);
  final tarde = (a.h + 12) * 60 + mins;
  return _Res(tarde, tarde - 720);
}

/// Un tramo «de H1 a H2» con sus franjas (G2).
({int start, int? alt, int duration})? _resolverTramo(
  _Atom a,
  _Franja? f1,
  _Atom b,
  _Franja? f2,
) {
  final int finAbs;
  _Res inicio;
  if (f2 != null) {
    finAbs = _resolver(b, f2).abs;
    if (f1 != null) {
      inicio = _resolver(a, f1);
    } else {
      final compartida = _resolver(a, f2);
      inicio = compartida.abs < finAbs ? compartida : _resolver(a, null);
    }
  } else {
    inicio = _resolver(a, f1);
    // Fin sin franja: la menor de {fin, fin + 12 h} posterior al inicio.
    final e = b.raw;
    final candidatos = [e, if (!b.is24 && b.h <= 11) e + 720];
    int? elegido;
    for (final c in candidatos) {
      if (c > inicio.abs && (elegido == null || c < elegido)) elegido = c;
    }
    finAbs = elegido ?? e + 1440;
  }
  if (a.raw == b.raw && f1 == null && f2 == null) return null;
  var dur = finAbs - inicio.abs;
  if (dur < 0 && f2 != null) dur += 1440;
  if (dur <= 0 || dur > 1440) return null;
  return (start: inicio.abs, alt: inicio.alt, duration: dur);
}

// ---- Búsqueda -------------------------------------------------------------

class _Cand {
  _Cand(this.span, this.build);

  final Span span;
  final HourResult? Function(_Franja? antes, Span? antesSpan) build;
}

/// Los minutos dichos con «y» al final de una hora («9 y 30»).
final RegExp _minutosY = RegExp(r'\s+y\s+(?:\d{2}|[a-z]+(?:\s+y\s+[a-z]+)?)$');

/// «a las 3 tiendas», «de 9 a 10 minutos».
bool _noEsHora(String norm, int fin) =>
    followedByCountable(norm, fin) ||
    _unidadDetras.matchAsPrefix(norm, fin) != null;

HourResult? _unica(
  String norm,
  RegExpMatch m,
  String atomText,
  String? fr,
  _Franja? antes,
  Span? antesSpan, {
  bool contable = true,
  String? extraMinutes,
}) {
  var a = _parseAtom(atomText);
  if (a == null) return null;
  var fin = m.end;
  if (extraMinutes != null) {
    // «a las 9 horas 30 minutos»
    final n = numberValue(extraMinutes);
    if (n == null || n < 1 || n > 59 || a.m != 0 || a.mod != 0) return null;
    a = _Atom(a.h, n, 0, a.leadingZero);
  }
  if (contable && _noEsHora(norm, fin)) {
    // «a las 10 y 20 personas»: sin los minutos, la hora sigue siendo válida.
    final y = _minutosY.firstMatch(atomText);
    if (y == null || fr != null || !m.group(0)!.endsWith(atomText)) return null;
    final corto = _parseAtom(atomText.substring(0, y.start));
    if (corto == null) return null;
    fin -= atomText.length - y.start;
    if (_noEsHora(norm, fin)) return null;
    a = corto;
  }
  final propia = _parseFranja(fr);
  final f = propia ?? antes;
  final r = _resolver(a, f);
  return HourResult(
    abs: r.abs,
    alternativeMinute: r.alt == null ? null : r.alt! % 1440,
    spans: [
      Span(m.start, fin),
      if (propia == null && antes != null && antesSpan != null) antesSpan,
    ],
  );
}

/// Busca la hora del texto (G2): el primer candidato válido; las formas con
/// «a las», los dos puntos, el tramo, «mediodía» y la hora relativa mandan
/// sobre un «9h» suelto, que puede ser una duración.
///
/// [ocupados] son tramos que ya son otra cosa («de 3 a 5 de marzo»): ninguna
/// hora puede pisarlos.
HourResult? findHour(
  String norm,
  int nowMinutes, {
  List<Span> ocupados = const [],
}) {
  // «esta/cada noche» vale para la hora esté donde esté; «por la noche», solo
  // si va delante («a las 9 reunión y por la noche descansar» no son las 21).
  final franjas = _estaFranja.allMatches(norm).toList();
  RegExpMatch? franjaPara(Span hora) {
    for (final m in franjas) {
      if (!m.group(1)!.startsWith('por') || m.end <= hora.start) return m;
    }
    return null;
  }

  final ocupado = Coverage(norm.length, ocupados);
  final strong = <_Cand>[];
  final weak = <_Cand>[];

  void tramo(RegExpMatch m, String a, String? f1, String b, String? f2) {
    strong.add(
      _Cand(Span(m.start, m.end), (antes, antesSpan) {
        final x = _parseAtom(a);
        final y = _parseAtom(b);
        if (x == null || y == null) return null;
        final fin2 = _parseFranja(f2) ?? (f1 == null ? antes : null);
        final r = _resolverTramo(x, _parseFranja(f1), y, fin2);
        if (r == null) return null;
        if (_noEsHora(norm, m.end)) return null;
        if (x.h < 7 && f1 == null && _cuantasHoras.hasMatch(m.group(0)!)) {
          return null;
        }
        return HourResult(
          abs: r.start,
          alternativeMinute: r.alt == null ? null : r.alt! % 1440,
          durationMinutes: r.duration,
          spans: [
            Span(m.start, m.end),
            if (_parseFranja(f2) == null &&
                f1 == null &&
                antes != null &&
                antesSpan != null)
              antesSpan,
          ],
        );
      }),
    );
  }

  for (final m in _tramoDe.allMatches(norm)) {
    tramo(m, m.group(1)!, m.group(2), m.group(3)!, m.group(4));
  }
  for (final m in _tramoEntre.allMatches(norm)) {
    tramo(m, m.group(1)!, m.group(2), m.group(3)!, m.group(4));
  }
  for (final m in _tramoGuion.allMatches(norm)) {
    tramo(m, m.group(1)!, null, m.group(2)!, m.group(3));
  }
  for (final m in _prefijada.allMatches(norm)) {
    strong.add(
      _Cand(
        Span(m.start, m.end),
        (antes, antesSpan) =>
            _unica(
              norm,
              m,
              m.group(1)!,
              m.group(3),
              antes,
              antesSpan,
              extraMinutes: m.group(2),
            ),
      ),
    );
  }
  for (final m in _ampmSuelta.allMatches(norm)) {
    strong.add(
      _Cand(
        Span(m.start, m.end),
        (antes, antesSpan) => _unica(
          norm,
          m,
          m.group(1)!,
          m.group(2),
          antes,
          antesSpan,
          contable: false,
        ),
      ),
    );
  }
  for (final m in _colonSuelta.allMatches(norm)) {
    strong.add(
      _Cand(
        Span(m.start, m.end),
        (antes, antesSpan) => _unica(
          norm,
          m,
          m.group(1)!,
          m.group(2),
          antes,
          antesSpan,
          contable: false,
        ),
      ),
    );
  }
  for (final m in _mediodia.allMatches(norm)) {
    strong.add(
      _Cand(Span(m.start, m.end), (_, _) {
        return HourResult(
          abs: m.group(1) == 'mediodia' ? 720 : 1440,
          spans: [Span(m.start, m.end)],
        );
      }),
    );
  }
  for (final m in _relativa.allMatches(norm)) {
    strong.add(
      _Cand(Span(m.start, m.end), (_, _) {
        int delta;
        if (m.group(1) != null) {
          delta = 30;
        } else {
          final n = numberValue(m.group(2)!);
          if (n == null || n < 1 || n > 47) return null;
          delta = n * 60 + (m.group(3) != null ? 30 : 0);
        }
        return HourResult(
          abs: nowMinutes + delta,
          relative: true,
          spans: [Span(m.start, m.end)],
        );
      }),
    );
  }
  for (final m in _horaDebil.allMatches(norm)) {
    if (_durante.hasMatch(
      norm.substring(m.start < 12 ? 0 : m.start - 12, m.start),
    )) {
      continue;
    }
    weak.add(
      _Cand(Span(m.start, m.end), (antes, antesSpan) {
        final h = int.parse(m.group(1)!);
        final mm = m.group(2) == null ? 0 : int.parse(m.group(2)!);
        if (h > 23 || mm > 59) return null;
        final a = _Atom(
          h,
          mm,
          0,
          m.group(1)!.length == 2 && m.group(1)!.startsWith('0'),
        );
        final r = _resolver(a, antes);
        return HourResult(
          abs: r.abs,
          alternativeMinute: r.alt == null ? null : r.alt! % 1440,
          spans: [
            Span(m.start, m.end),
            if (antes != null && antesSpan != null) antesSpan,
          ],
        );
      }),
    );
  }

  for (final grupo in [strong, weak]) {
    grupo.sort((a, b) {
      final c = a.span.start.compareTo(b.span.start);
      return c != 0 ? c : b.span.length.compareTo(a.span.length);
    });
    for (final c in grupo) {
      if (ocupado.overlaps(c.span)) continue;
      final m = franjaPara(c.span);
      final r = c.build(
        _parseFranja(m?.group(2)),
        m == null ? null : Span(m.start, m.end),
      );
      if (r == null) continue;
      final esta =
          m?.group(1) == 'esta' && r.spans.any((x) => x.start == m!.start);
      return esta ? r.comoHoy() : r;
    }
  }
  return null;
}
