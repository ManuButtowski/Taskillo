import 'numbers.dart';
import 'text.dart';

/// Alarma pedida en el texto (G6).
class AlarmMatch {
  const AlarmMatch(this.minutes, this.span, {required this.withOffset});

  /// Minutos antes (0 a 1440); `null` si lo pedido se sale de ahí.
  final int? minutes;
  final Span span;

  /// Dice cuánto antes («10 minutos antes»).
  final bool withOffset;
}

final String _num = '(?:\\d{1,4}|$wordNumberPattern)';
final RegExp _alarma = RegExp(
  '(?<![a-z0-9])(?:avisame|recuerdame|con\\s+(?:una?\\s+)?(?:alarma|aviso))(?![a-z0-9])'
  '(?:\\s+(?:con\\s+)?(?:(media\\s+hora)|(un\\s+cuarto\\s+de\\s+hora)|($_num)\\s*(m|h|d)(?:in|ins|inutos?|oras?|ias?)?(\\s+y\\s+media)?)'
  '\\s+(?:antes|de\\s+antelacion)(?![a-z0-9]))?',
);

/// La alarma de [norm]: la primera que dice cuánto antes y, si no hay, la
/// primera («recuérdame … avísame 10 minutos antes» son 10 minutos).
AlarmMatch? findAlarm(String norm) {
  AlarmMatch? simple;
  for (final m in _alarma.allMatches(norm)) {
    final span = Span(m.start, m.end);
    int? minutos;
    if (m.group(1) != null) {
      minutos = 30;
    } else if (m.group(2) != null) {
      minutos = 15;
    } else if (m.group(3) != null) {
      final n = numberValue(m.group(3)!)!;
      minutos = switch (m.group(4)) {
        'm' => n,
        'h' => n * 60 + (m.group(5) == null ? 0 : 30),
        _ => n * 1440,
      };
    } else {
      simple ??= AlarmMatch(0, span, withOffset: false);
      continue;
    }
    return AlarmMatch(minutos <= 1440 ? minutos : null, span, withOffset: true);
  }
  return simple;
}
