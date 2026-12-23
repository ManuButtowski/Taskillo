import 'calendar.dart';
import 'countables.dart';
import 'dates.dart';
import 'models.dart';
import 'numbers.dart';
import 'text.dart';

/// Repetición admitida (G4). Con [days] nulo («cada semana», «cada mes») el
/// día lo pone la fecha dicha o hoy.
class RecurrenceMatch {
  const RecurrenceMatch(this.type, this.days, this.spans);

  final ParsedRecurrenceType type;
  final List<int>? days;
  final List<Span> spans;

  int get start => spans.first.start;
}

/// Repetición que Taskillo no tiene. Su texto se queda en el título.
class UnsupportedMatch {
  const UnsupportedMatch(this.span, {this.date});

  final Span span;

  /// Primera fecha que se deduce de la propia expresión, si se puede.
  final DateTime? date;
}

class RecurrenceScan {
  const RecurrenceScan({this.match, this.unsupported = const []});

  final RecurrenceMatch? match;
  final List<UnsupportedMatch> unsupported;
}

// ---- Patrones -------------------------------------------------------------

const _ini = r'(?<![a-z0-9])';
const _fin = r'(?![a-z0-9])';

/// Una coma opcional entre espacios. No es `\s*,?\s*`: sin coma, los dos
/// `\s*` se reparten los espacios de todas las formas posibles.
const _coma = r'(?:\s*,\s*|\s+)';
const _cadaMes = r'(?:cada\s+(?:1\s+|un\s+)?mes|todos\s+los\s+meses)';
final String _wd = '(?:${weekdayNumbers.keys.join('|')})';
final String _mes = monthPattern;
final String _num = '(?:\\d{1,4}|$wordNumberPattern)';

final RegExp _diaria = RegExp(
  '$_ini(?:todos\\s+los\\s+dias|cada\\s+(?:1\\s+|un\\s+)?dia|a\\s+diario|diariamente|una\\s+vez\\s+(?:al|por|cada)\\s+dia)$_fin',
);
final RegExp _diariaFranja = RegExp(
  '$_ini(?:cada\\s+(?:manana|tarde|noche|madrugada)|todas\\s+las\\s+(?:mananas|tardes|noches|madrugadas))$_fin',
);
final RegExp _laborables = RegExp(
  '$_ini(?:entre\\s+semana|(?:(?:todos\\s+)?los\\s+|en\\s+|cada\\s+)?dias?\\s+laborables?)$_fin',
);
final RegExp _findes = RegExp(
  '$_ini(?:(?:todos\\s+)?los\\s+(?:fines\\s+de\\s+semana|findes)|cada\\s+(?:fin\\s+de\\s+semana|finde))$_fin',
);
final RegExp _semanal = RegExp(
  '$_ini(?:cada\\s+(?:1\\s+|una\\s+)?semana|todas\\s+las\\s+semanas|semanal(?:mente)?|una\\s+vez\\s+(?:a\\s+la|por|cada|en\\s+la)\\s+semana)$_fin',
);
final RegExp _mensual = RegExp(
  '$_ini(?:$_cadaMes|mensual(?:mente)?|una\\s+vez\\s+(?:al|por|cada|en\\s+el)\\s+mes)$_fin',
);
final RegExp _mensualDia = RegExp(
  '$_ini(?:(?:todos\\s+)?los\\s+dias\\s+|cada\\s+dia\\s+|el\\s+(?:dia\\s+)?|dia\\s+)($_num)\\s+(?:de\\s+)?$_cadaMes$_fin',
);
final RegExp _mensualAntes = RegExp(
  '$_ini$_cadaMes$_coma(?:el\\s+(?:dia\\s+)?|dia\\s+)($_num)(?![a-z0-9]|[./:-]\\d|\\s+de\\s+$_mes)',
);
final RegExp _mensualExtremo = RegExp(
  '$_ini(?:(?:el\\s+)?(ultimo|primer)\\s+dia\\s+(?:de\\s+)?$_cadaMes|$_cadaMes\\s+el\\s+(ultimo|primer)\\s+dia)$_fin',
);
final RegExp _unidad = RegExp(
  r'\s*(?:horas?|minutos?|mins?|dias?|semanas?|h)(?![a-z0-9])',
);

/// Lo que nunca puede ser otra repetición (gana siempre).
final RegExp _cadaN = RegExp(
  '${_ini}cada\\s+($_num|otr[oa]s?)\\s+(dias?|semanas?|mes(?:es)?|anos?|horas?|minutos?|mins?|quincenas?|${_wd}s?|fin(?:es)?\\s+de\\s+semana|findes?)$_fin',
);
final RegExp _noAdmitidas = RegExp(
  '$_ini(?:cada\\s+(?:media\\s+hora|hora|minuto|ano|quincena|bimestre|trimestre|cuatrimestre|semestre)'
  '|cada\\s+(?:semana|mes|dia)\\s+y\\s+medi[oa]'
  '|todos\\s+los\\s+anos|quincenal(?:mente)?'
  '|(?:semanas?|dias?|meses|mes)\\s+altern[oa]s?'
  '|un[ao]?\\s+(?:dia|semana|mes)\\s+si\\s+y\\s+(?:el\\s+|la\\s+)?otr[oa]\\s+no'
  '|(?:cada|todos\\s+los)\\s+$_num\\s+de\\s+$_mes'
  // «dos veces al día», «tres veces por semana», «una vez al año»
  '|$_num\\s+veces\\s+(?:al|a\\s+la|por|cada|en\\s+(?:el|la))\\s+(?:dia|semana|mes|ano)'
  '|una\\s+vez\\s+(?:al|por|cada)\\s+ano)$_fin',
);

/// Adjetivos que también son títulos («los lunes informe anual»): solo cuentan
/// si no hay otra repetición.
final RegExp _adjetivos = RegExp(
  '$_ini(?:anual|bimensual|bimestral|trimestral|cuatrimestral|semestral)(?:mente)?$_fin',
);
final String _ordinales =
    '$ordinalPattern(?:\\s+(?:y|o)\\s+(?:el\\s+)?$ordinalPattern)?';
final RegExp _ordinalMes = RegExp(
  '$_ini(?:(?:el|los)\\s+)?$_ordinales\\s+($_wd)s?\\s+(?:de\\s+)?$_cadaMes$_fin'
  '|$_ini(?:(?:todos\\s+)?los|cada)\\s+$_ordinales\\s+($_wd)s?\\s+del?\\s+mes$_fin'
  '|$_ini$_cadaMes$_coma(?:el\\s+)?$_ordinales\\s+($_wd)$_fin'
  '|${_ini}el\\s+($_wd)\\s+de\\s+$_cadaMes$_fin',
);
const _masDias = r'(?:\s*(?:,\s*y|,|y)\s*(?:el\s+)?(?:dia\s+)?\d{1,2}){1,8}';
final RegExp _variosDias = RegExp(
  '$_ini(?:los\\s+(?:dias\\s+)?|el\\s+(?:dia\\s+)?|dias?\\s+)?(\\d{1,2}$_masDias)\\s+(?:de\\s+)?$_cadaMes$_fin'
  '|$_ini$_cadaMes$_coma(?:los\\s+(?:dias\\s+)?|el\\s+(?:dia\\s+)?|dias?\\s+)(\\d{1,2}$_masDias)(?![a-z0-9]|[./:-]\\d)',
);

/// «a finales de cada mes», «la primera semana de cada mes»: hay repetición,
/// pero no se sabe qué día.
/// Lo que se dice «de cada mes» y no es la repetición misma: «finales de
/// cada mes», «la primera semana de cada mes». («La cuota de cada mes» sí es
/// «cada mes».)
final String _parteDelMes =
    '(?:finales|final|fin|principios|principio|comienzos|comienzo|mediados|mitad|inicios|inicio|semana|semanas|quincena|dias?|$_wd)';
final RegExp _deCadaMes = RegExp(
  '$_ini$_parteDelMes\\s+de\\s+$_cadaMes$_fin|$_ini$_cadaMes$_coma(?:la\\s+|el\\s+|los\\s+|las\\s+)?$ordinalPattern$_fin',
);
final RegExp _numeros = RegExp(r'\d{1,2}');

// Listas y tramos de días de la semana.
final RegExp _separadorLista = RegExp(
  r'^\s*(?:(?:,\s*y|,|y|e)\s*)?(?:(?:el|los|cada|todos\s+los)\s+)?$',
);
final RegExp _separadorTramo = RegExp(r'^\s+(?:a|hasta)\s+$');
final RegExp _separadorEntre = RegExp(r'^\s+y\s+$');
final RegExp _entreAntes = RegExp('${_ini}entre\\s+\$');
final RegExp _articuloAntes = RegExp('$_ini(?:el|del|al)\\s+\$');
final RegExp _concretoAntes = RegExp('$_ini(?:este|proximo|ultimo)\\s+\$');
final RegExp _prefijoDias = RegExp(
  '$_ini(?:(?:de\\s+)?(?:todos\\s+)?los|cada|de|desde|entre|el)\\s+\$',
);

String _ventanaAntes(String norm, int pos) =>
    norm.substring(pos < 40 ? 0 : pos - 40, pos);

/// Grupos de días de la semana que forman una repetición, por orden.
List<RecurrenceMatch> _gruposDeDias(String norm, List<WeekdayMention> dias) {
  final out = <RecurrenceMatch>[];
  var i = 0;
  while (i < dias.length) {
    final primero = dias[i];
    final antes = _ventanaAntes(norm, primero.span.start);
    final entre = _entreAntes.hasMatch(antes);
    final conArticulo = _articuloAntes.hasMatch(antes);
    final concreto = _concretoAntes.hasMatch(antes);
    final numeros = <int>{primero.weekday};
    var j = i;
    while (!concreto && j + 1 < dias.length) {
      final a = dias[j], b = dias[j + 1];
      if (b.span.start - a.span.end > 40) break;
      final hueco = norm.substring(a.span.end, b.span.start);
      final esTramo =
          j == i &&
          !conArticulo &&
          (_separadorTramo.hasMatch(hueco) ||
              (entre && _separadorEntre.hasMatch(hueco)));
      if (esTramo) {
        // «de viernes a lunes» da la vuelta; «de lunes a lunes», todos.
        var d = a.weekday;
        do {
          numeros.add(d);
          d = d % 7 + 1;
        } while (d != b.weekday);
      } else if (!_separadorLista.hasMatch(hueco)) {
        break;
      }
      numeros.add(b.weekday);
      j++;
    }
    if (j > i || (primero.recurring && !concreto)) {
      final m = _prefijoDias.firstMatch(antes);
      final inicio = m == null
          ? primero.span.start
          : primero.span.start - antes.length + m.start;
      out.add(
        RecurrenceMatch(ParsedRecurrenceType.weekly, numeros.toList()..sort(), [
          Span(inicio, dias[j].span.end),
        ]),
      );
    }
    i = j + 1;
  }
  return out;
}

/// Primer día de la semana [wd] después de [hoy].
DateTime _proximo(DateTime hoy, int wd) =>
    addDays(hoy, (wd - weekdayOf(hoy) + 6) % 7 + 1);

DateTime? _menor(Iterable<DateTime?> fechas) {
  DateTime? menor;
  for (final f in fechas) {
    if (f != null && (menor == null || f.isBefore(menor))) menor = f;
  }
  return menor;
}

/// Repeticiones de [norm] (G4).
RecurrenceScan findRecurrence(String norm, DateTime hoy) {
  final admitidas = _gruposDeDias(norm, weekdayMentions(norm));
  final semanales = [...admitidas];
  final noAdmitidas = <UnsupportedMatch>[];

  void fija(RegExp re, ParsedRecurrenceType tipo, List<int>? dias) {
    for (final m in re.allMatches(norm)) {
      admitidas.add(RecurrenceMatch(tipo, dias, [Span(m.start, m.end)]));
    }
  }

  fija(_diaria, ParsedRecurrenceType.daily, const []);
  fija(_diariaFranja, ParsedRecurrenceType.daily, const []);
  fija(_laborables, ParsedRecurrenceType.weekly, const [1, 2, 3, 4, 5]);
  fija(_findes, ParsedRecurrenceType.weekly, const [6, 7]);
  fija(_semanal, ParsedRecurrenceType.weekly, null);
  fija(_mensual, ParsedRecurrenceType.monthly, null);
  for (final re in [_mensualDia, _mensualAntes]) {
    for (final m in re.allMatches(norm)) {
      final d = numberValue(m.group(1)!);
      if (d == null || d < 1 || d > 31) continue;
      if (re == _mensualAntes &&
          (followedByCountable(norm, m.end) ||
              _unidad.matchAsPrefix(norm, m.end) != null)) {
        continue;
      }
      admitidas.add(
        RecurrenceMatch(
          ParsedRecurrenceType.monthly,
          [d],
          [Span(m.start, m.end)],
        ),
      );
    }
  }
  for (final m in _mensualExtremo.allMatches(norm)) {
    // El 31 del motor es el último día en los meses cortos.
    final d = (m.group(1) ?? m.group(2)) == 'ultimo' ? 31 : 1;
    admitidas.add(
      RecurrenceMatch(
        ParsedRecurrenceType.monthly,
        [d],
        [Span(m.start, m.end)],
      ),
    );
  }

  for (final m in _cadaN.allMatches(norm)) {
    final n = numberValue(m.group(1)!);
    final unidad = m.group(2)!;
    // «cada 1 semana» es «cada semana».
    if (n == 1 && RegExp(r'^(?:dia|semana|mes)').hasMatch(unidad)) continue;
    noAdmitidas.add(UnsupportedMatch(Span(m.start, m.end)));
  }
  for (final m in _noAdmitidas.allMatches(norm)) {
    noAdmitidas.add(UnsupportedMatch(Span(m.start, m.end)));
  }
  for (final m in _ordinalMes.allMatches(norm)) {
    final wd = m.group(1) ?? m.group(2) ?? m.group(3) ?? m.group(4)!;
    noAdmitidas.add(
      UnsupportedMatch(
        Span(m.start, m.end),
        date: _proximo(hoy, weekdayNumbers[wd]!),
      ),
    );
  }
  for (final m in _variosDias.allMatches(norm)) {
    final dias = _numeros
        .allMatches(m.group(1) ?? m.group(2)!)
        .map((x) => int.parse(x.group(0)!));
    noAdmitidas.add(
      UnsupportedMatch(
        Span(m.start, m.end),
        date: _menor(dias.map((d) => nextDayOfMonth(hoy, d))),
      ),
    );
  }

  // Por orden de aparición y, a igual inicio, la expresión más larga.
  admitidas.sort((a, b) {
    final c = a.start.compareTo(b.start);
    return c != 0 ? c : b.spans.first.length.compareTo(a.spans.first.length);
  });
  final conDia = Coverage(norm.length, [
    for (final a in admitidas)
      if (a.type == ParsedRecurrenceType.monthly && a.days != null)
        a.spans.first,
  ]);
  for (final m in _deCadaMes.allMatches(norm)) {
    final span = Span(m.start, m.end);
    if (!conDia.overlaps(span)) noAdmitidas.add(UnsupportedMatch(span));
  }
  if (noAdmitidas.isEmpty && admitidas.isEmpty) {
    for (final m in _adjetivos.allMatches(norm)) {
      noAdmitidas.add(UnsupportedMatch(Span(m.start, m.end)));
    }
  }
  if (noAdmitidas.isNotEmpty) {
    if (semanales.isNotEmpty && noAdmitidas.every((u) => u.date == null)) {
      // «los lunes cada 2 semanas»: el primero de esos días.
      final g = semanales.first;
      noAdmitidas.add(
        UnsupportedMatch(
          g.spans.first,
          date: _menor(g.days!.map((d) => _proximo(hoy, d))),
        ),
      );
    }
    return RecurrenceScan(unsupported: noAdmitidas);
  }
  if (admitidas.isEmpty) return const RecurrenceScan();

  final primera = admitidas.first;
  // «todos los días de lunes a viernes», «cada semana los lunes»: mandan los
  // días dichos.
  if (primera.type == ParsedRecurrenceType.daily ||
      (primera.type == ParsedRecurrenceType.weekly && primera.days == null)) {
    for (final a in admitidas) {
      if (a.type == ParsedRecurrenceType.weekly &&
          a.days != null &&
          !a.spans.first.overlaps(primera.spans.first)) {
        return RecurrenceScan(
          match: RecurrenceMatch(a.type, a.days, [
            primera.spans.first,
            a.spans.first,
          ]),
        );
      }
    }
  }
  return RecurrenceScan(match: primera);
}
