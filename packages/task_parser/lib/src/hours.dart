import 'countables.dart';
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
  });

  final int abs;
  final List<Span> spans;

  /// La otra lectura de una hora ambigua (17:00 → 05:00), en minutos del día.
  final int? alternativeMinute;

  /// Duración que da un tramo («de 9 a 9:30» = 30).
  final int? durationMinutes;

  /// «en 2 horas»: el resultado ya cuenta desde ahora.
  final bool relative;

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

const _digitsTime = r'\d{1,2}(?:[:.]\d{2}|h(?:\d{2})?)?';
const _modifier =
    r'(?:\s+(?:y\s+(?:cuarto|media|cinco|diez|veinte|veinticinco)|menos\s+(?:cuarto|cinco|diez|veinte|veinticinco)))?(?:\s+en\s+punto)?';
final String _atom =
    '(?:(?:$_digitsTime)|$hourWordPattern)$_modifier(?![a-z0-9]|[.:]\\d)';
const _franja =
    r'(?:\s*(?:de|por|en)\s+la\s+(?:manana|tarde|noche|madrugada)|\s*(?:am|pm|a\.m\.|p\.m\.)(?![a-z0-9]))';
const _lookbehind = r'(?<![a-z0-9.:/])';

final RegExp _atomParts = RegExp(
  '^(?:(\\d{1,2})(?:([:.])(\\d{2})|h(\\d{2})?)?|($hourWordPattern))'
  r'(?:\s+(y|menos)\s+([a-z]+))?(?:\s+en\s+punto)?$',
);
final RegExp _franjaParts = RegExp(
  r'(manana|tarde|noche|madrugada)|(am|pm|a\.m\.|p\.m\.)',
);

final RegExp _tramoDe = RegExp(
  '$_lookbehind(?:de|desde)\\s+(?:las?\\s+)?($_atom)($_franja)?\\s+(?:a|hasta)\\s+(?:las?\\s+)?($_atom)($_franja)?',
);
final RegExp _tramoEntre = RegExp(
  '${_lookbehind}entre\\s+(?:las?\\s+)?($_atom)($_franja)?\\s+y\\s+(?:las?\\s+)?($_atom)($_franja)?',
);
final RegExp _tramoGuion = RegExp(
  r'(?<![a-z0-9.:/])(\d{1,2}:\d{2})\s*[-–]\s*(\d{1,2}:\d{2})(?![a-z0-9]|[.:]\d)((?:\s*(?:de|por|en)\s+la\s+(?:manana|tarde|noche|madrugada)|\s*(?:am|pm)(?![a-z0-9])))?',
);
final RegExp _prefijada = RegExp(
  '$_lookbehind(?:a|sobre|hacia|desde)\\s+(?:las|la)\\s+($_atom)($_franja)?',
);
final RegExp _colonSuelta = RegExp(
  '$_lookbehind(\\d{1,2}:\\d{2})(?![a-z0-9]|[.:]\\d)($_franja)?',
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
  r'(?<![a-z0-9])esta\s+(manana|tarde|noche|madrugada)(?![a-z0-9])',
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
  }
  if (h > 23 || min > 59) return null;
  var mod = 0;
  final quien = m.group(6);
  if (quien != null) {
    const valores = {
      'cuarto': 15, 'media': 30, 'cinco': 5, 'diez': 10, 'veinte': 20, //
      'veinticinco': 25,
    };
    final v = valores[m.group(7)];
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
  _Cand(this.span, this.build, {this.weak = false});

  final Span span;
  final HourResult? Function(_Franja? antes, Span? antesSpan) build;
  final bool weak;
}

HourResult? _unica(
  String norm,
  RegExpMatch m,
  String atomText,
  String? fr,
  _Franja? antes,
  Span? antesSpan, {
  bool contable = true,
}) {
  final a = _parseAtom(atomText);
  if (a == null) return null;
  if (contable && followedByCountable(norm, m.end)) return null;
  final propia = _parseFranja(fr);
  final f = propia ?? antes;
  final r = _resolver(a, f);
  return HourResult(
    abs: r.abs,
    alternativeMinute: r.alt == null ? null : r.alt! % 1440,
    spans: [
      Span(m.start, m.end),
      if (propia == null && antes != null && antesSpan != null) antesSpan,
    ],
  );
}

/// Busca la hora del texto (G2): el primer candidato válido; las formas con
/// «a las», los dos puntos, el tramo, «mediodía» y la hora relativa mandan
/// sobre un «9h» suelto, que puede ser una duración.
HourResult? findHour(String norm, int nowMinutes) {
  final estaM = _estaFranja.firstMatch(norm);
  final antes = _parseFranja(estaM?.group(1));
  final antesSpan = estaM == null ? null : Span(estaM.start, estaM.end);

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
        if (followedByCountable(norm, m.end)) return null;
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
            _unica(norm, m, m.group(1)!, m.group(2), antes, antesSpan),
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
      }, weak: true),
    );
  }

  for (final grupo in [strong, weak]) {
    grupo.sort((a, b) {
      final c = a.span.start.compareTo(b.span.start);
      return c != 0 ? c : b.span.length.compareTo(a.span.length);
    });
    for (final c in grupo) {
      final r = c.build(antes, antesSpan);
      if (r != null) return r;
    }
  }
  return null;
}
