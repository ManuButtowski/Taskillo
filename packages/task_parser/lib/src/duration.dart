import 'numbers.dart';
import 'text.dart';

/// Duración encontrada (G3), en minutos, con el tramo de texto que ocupa.
class DurationResult {
  const DurationResult(this.minutes, this.span);

  final int minutes;
  final Span span;
}

const _b = r'(?<![a-z0-9.:/])';
final String _num = '(?:\\d{1,4}|$wordNumberPattern)';
const _min = r'(?:minutos?|mins?)(?![a-z0-9])';

final RegExp _minutos = RegExp('$_b(?:durante\\s+)?($_num)\\s*$_min');
final RegExp _horas = RegExp(
  '$_b(?:durante\\s+)?($_num)\\s+horas?(?:\\s+y\\s+(media|cuarto)(?![a-z0-9])|\\s+y\\s+($_num)\\s*$_min)?(?![a-z0-9])',
);
final RegExp _horasH = RegExp(
  '$_b(?:durante\\s+)?(\\d{1,2})h(\\d{2})?(?![a-z0-9]|[.:]\\d)',
);
final RegExp _fijas = RegExp(
  '$_b(?:durante\\s+)?(media\\s+hora|hora\\s+y\\s+media|tres\\s+cuartos\\s+de\\s+hora|un\\s+cuarto\\s+de\\s+hora|cuarto\\s+de\\s+hora)(?![a-z0-9])',
);
final RegExp _antesRelativa = RegExp(r'(?:en|dentro\s+de)\s+$');
final RegExp _despuesAntes = RegExp(r'\s+antes(?![a-z0-9])');

/// Primera duración de [norm] que no se solape con [ocupados] (G3). Una
/// duración precedida de «en» o «dentro de» es una hora relativa, no una
/// duración.
DurationResult? findDuration(String norm, List<Span> ocupados) {
  final ocupado = Coverage(norm.length, ocupados);
  final cands = <DurationResult>[];

  void add(RegExpMatch m, int? minutes) {
    if (minutes == null || minutes < 1 || minutes > 1440) return;
    final span = Span(m.start, m.end);
    if (ocupado.overlaps(span)) return;
    final desde = m.start < 16 ? 0 : m.start - 16;
    if (_despuesAntes.matchAsPrefix(norm, m.end) != null) return;
    if (_antesRelativa.hasMatch(norm.substring(desde, m.start))) return;
    cands.add(DurationResult(minutes, span));
  }

  for (final m in _minutos.allMatches(norm)) {
    final n = numberValue(m.group(1)!);
    add(m, n);
  }
  for (final m in _horas.allMatches(norm)) {
    final n = numberValue(m.group(1)!);
    if (n == null) continue;
    var total = n * 60;
    final y = m.group(2);
    if (y == 'media') total += 30;
    if (y == 'cuarto') total += 15;
    if (m.group(3) != null) {
      final extra = numberValue(m.group(3)!);
      if (extra == null) continue;
      total += extra;
    }
    add(m, total);
  }
  for (final m in _horasH.allMatches(norm)) {
    final mm = m.group(2) == null ? 0 : int.parse(m.group(2)!);
    if (mm > 59) continue;
    add(m, int.parse(m.group(1)!) * 60 + mm);
  }
  for (final m in _fijas.allMatches(norm)) {
    final t = m.group(1)!.replaceAll(RegExp(r'\s+'), ' ');
    add(m, switch (t) {
      'media hora' => 30,
      'hora y media' => 90,
      'tres cuartos de hora' => 45,
      _ => 15,
    });
  }
  if (cands.isEmpty) return null;
  cands.sort((a, b) {
    final c = a.span.start.compareTo(b.span.start);
    return c != 0 ? c : b.span.length.compareTo(a.span.length);
  });
  return cands.first;
}
