import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:task_parser/src/parser.dart';
import 'package:task_parser/src/text.dart';
import 'package:task_parser/task_parser.dart';
import 'package:test/test.dart';

const grupos = [
  ParserGroup(id: 'g1', name: 'Gimnasio'),
  ParserGroup(id: 'g2', name: 'Casa'),
  ParserGroup(id: 'g3', name: 'Casa de campo'),
  ParserGroup(id: 'g4', name: '  '),
  ParserGroup(id: 'g5', name: r'.*(a+)+$'),
];

ParsedTask p(String s, {String hoy = '2026-12-22', int ahora = 600}) =>
    parseTask(s, today: hoy, nowMinutes: ahora, groups: grupos);

String huella(ParsedTask t) => [
  t.title, t.notes, t.date, t.startMinute, t.durationMinutes, //
  t.alternativeStartMinute, t.recurrence?.type, t.recurrence?.days,
  t.recurrence?.start, t.recurrence?.end, t.groupId, t.alarmOffsetMinutes,
  t.issues.map((i) => i.code).toList(),
].join('|');

/// Las reglas de `data-model.md`, para cualquier entrada.
void coherente(ParsedTask t, String s) {
  final conFecha = t.date != null || t.recurrence != null;
  expect(t.title.length, lessThanOrEqualTo(200), reason: s);
  expect(t.title, t.title.trim(), reason: s);
  expect(t.date != null && t.recurrence != null, isFalse, reason: s);
  if (t.startMinute != null) {
    expect(t.startMinute, inInclusiveRange(0, 1439), reason: s);
    expect(conFecha, isTrue, reason: s);
  } else {
    expect(t.durationMinutes, isNull, reason: s);
    expect(t.alarmOffsetMinutes, isNull, reason: s);
  }
  if (t.durationMinutes != null) {
    expect(t.durationMinutes, inInclusiveRange(1, 1440), reason: s);
  }
  if (t.alarmOffsetMinutes != null) {
    expect(t.alarmOffsetMinutes, inInclusiveRange(0, 1440), reason: s);
  }
  expect(
    t.alternativeStartMinute != null,
    t.issues.contains(ParseIssue.ambiguousHour),
    reason: s,
  );
  if (s.trim().isNotEmpty && t.title.isEmpty) {
    // Un título vacío solo si todo acabó en campos.
    expect(conFecha || t.groupId != null, isTrue, reason: s);
  }
}

final _palabra = RegExp(r'[\p{L}\p{N}]+', unicode: true);

/// Lo único que puede desaparecer sin acabar en un campo: preposiciones,
/// artículos y conectores, y las órdenes del principio. Y solo si están pegados
/// a un fragmento usado (o, las órdenes, al principio del texto): una «y» que se
/// pierde en medio del título sería perder algo dicho.
const _prescindibles = {
  'para', 'de', 'del', 'en', 'el', 'la', 'los', 'las', 'por', 'a', 'al', //
  'desde', 'durante', 'hacia', 'y', 'e', 'que', 'recuerdame', 'avisame',
  'apunta', 'apuntame', 'anade', 'anademe', 'crea', 'creame', 'una', 'nueva',
  'tarea',
};

enum _Estado { usada, titulo, perdida }

/// Reparte las palabras de [norm] entre usadas, del título y perdidas, casando
/// las del título por la izquierda o, si [porLaDerecha], por la derecha (con
/// palabras repetidas, «apunta apunta pan», cualquiera de los dos reparos es
/// válido).
List<_Estado> _reparto(
  List<RegExpMatch> palabras,
  List<Span> usados,
  List<String> titulo,
  bool porLaDerecha,
) {
  final estados = List.filled(palabras.length, _Estado.perdida);
  var i = porLaDerecha ? titulo.length - 1 : 0;
  final orden = porLaDerecha
      ? [for (var k = palabras.length - 1; k >= 0; k--) k]
      : [for (var k = 0; k < palabras.length; k++) k];
  for (final k in orden) {
    final m = palabras[k];
    if (usados.any((u) => u.start <= m.start && m.end <= u.end)) {
      estados[k] = _Estado.usada;
    } else if (i >= 0 && i < titulo.length && titulo[i] == m.group(0)) {
      i += porLaDerecha ? -1 : 1;
      estados[k] = _Estado.titulo;
    }
  }
  if (i != (porLaDerecha ? -1 : titulo.length)) {
    throw StateError('sobra texto en el título');
  }
  return estados;
}

/// `null` si lo perdido es solo lo que se puede perder; si no, por qué no.
String? _perdidoIndebido(List<RegExpMatch> palabras, List<_Estado> estados) {
  for (var k = 0; k < palabras.length; k++) {
    if (estados[k] != _Estado.perdida) continue;
    final w = palabras[k].group(0)!;
    if (!_prescindibles.contains(w)) return 'se pierde "$w"';
    // Pegada a un fragmento usado: la cadena de palabras perdidas que la rodea
    // acaba en uno (o, por la izquierda, en el principio del texto).
    var pegada = false;
    for (var j = k + 1; j < palabras.length && !pegada; j++) {
      if (estados[j] == _Estado.usada) pegada = true;
      if (estados[j] != _Estado.perdida) break;
    }
    for (var j = k - 1; j >= -1 && !pegada; j--) {
      if (j < 0 || estados[j] == _Estado.usada) {
        pegada = true;
        break;
      }
      if (estados[j] != _Estado.perdida) break;
    }
    if (!pegada) return 'se pierde "$w", que no está junto a nada usado';
  }
  return null;
}

void nadaPerdido(String frase) {
  final r = analyzeTask(
    frase,
    today: '2026-12-22',
    nowMinutes: 600,
    groups: grupos,
  );
  if (r.task.notes != null) {
    expect(r.task.notes, r.text);
    return;
  }
  final norm = normalizeText(r.text);
  final titulo = _palabra
      .allMatches(normalizeText(r.task.title))
      .map((m) => m.group(0)!)
      .toList();
  final palabras = _palabra.allMatches(norm).toList();
  final fallos = <String>[];
  for (final derecha in [false, true]) {
    try {
      final f = _perdidoIndebido(
        palabras,
        _reparto(palabras, r.used, titulo, derecha),
      );
      if (f == null) return;
      fallos.add(f);
    } on StateError catch (e) {
      fallos.add(e.message);
    }
  }
  fail('$frase → "${r.task.title}": ${fallos.join(' / ')}');
}

const trozos = [
  'mañana', 'el lunes', 'los lunes y jueves', 'cada 2 semanas', 'a las 9', //
  'a las 5 de la tarde', 'de 9 a 10', 'en casa', '#gimnasio', 'en Madrid',
  'grupo casa', 'con alarma', 'avísame 10 minutos antes', 'recuérdame', 'que',
  'apunta', 'crea tarea de', 'comprar pan', 'y', ',', '.', '(', ')', 'para',
  'del', '31 de febrero', 'el 27', '3/3/2025', 'hasta el viernes', 'desde',
  'el 15 de cada mes', 'cada mes', 'todos los días', 'media hora', '30 minutos',
  'durante 2 horas', 'por la noche', 'esta tarde', 'cada noche', 'en 2 horas',
  '9:30', 'medianoche', 'el primer lunes de cada mes', '3 tiendas', '🎉',
  'Ñandú', 'antes del', 'del 3 al 5 de marzo', 'anual', '\n', '\t', '  ', '日本',
  'e\u0301xito', '\u0301', '\u200b', '\ud83c', '#', '-', '27', 'lunes', 'no',
];

void main() {
  final casos =
      ((jsonDecode(File('../contrato/casos/asistente.json').readAsStringSync())
                  as Map<String, dynamic>)['casos']
              as List)
          .map((c) => (c as Map)['frase'] as String)
          .toList();

  test('propiedad: nada se pierde, en los casos y en mezclas al azar', () {
    casos.forEach(nadaPerdido);
    final azar = Random(1010);
    for (var i = 0; i < 20000; i++) {
      final n = 1 + azar.nextInt(8);
      final frase = [
        for (var k = 0; k < n; k++) trozos[azar.nextInt(trozos.length)],
      ].join(' ');
      nadaPerdido(frase);
      final r = p(frase, ahora: azar.nextInt(1440));
      coherente(r, frase);
    }
  });

  test('propiedad: mismo resultado dos veces', () {
    for (final s in casos) {
      expect(huella(p(s)), huella(p(s)));
    }
  });

  test('propiedad: caracteres al azar nunca lanzan ni dan incoherencias', () {
    final azar = Random(7);
    const alfabeto =
        'aeyzñÁ0123456789:/.-#,;()h \t\n\u00a0\u0301\u200d\ufeff\u202eİßﬁ';
    for (var i = 0; i < 20000; i++) {
      final b = StringBuffer();
      final n = azar.nextInt(60);
      for (var k = 0; k < n; k++) {
        b.writeCharCode(
          azar.nextInt(10) == 0
              ? azar.nextInt(0x10000)
              : alfabeto.codeUnitAt(azar.nextInt(alfabeto.length)),
        );
      }
      coherente(p(b.toString()), b.toString());
    }
  });

  test('entradas extremas', () {
    for (final s in [
      '', ' ', '\n\n', '\u0301', '\ud83d', '9' * 5000, '🎉' * 3000, //
      '${'9' * 400}:30', 'el ${'9' * 30}', 'en ${'9' * 30} días',
      'cada ${'9' * 30} semanas', 'a las ${'9' * 30}', '31/31/9999',
      '0/0', '00:00', '24:00', 'el 0', 'el 32', 'cada 0 días',
    ]) {
      coherente(p(s), s.length > 40 ? s.substring(0, 40) : s);
    }
    expect(p('').title, '');
    expect(p('   ').title, '');
    // El corte no parte un emoji.
    final largo = p('a${'🎉' * 300}').title;
    expect(largo.length, lessThanOrEqualTo(200));
    expect(largo.runes.every((r) => r < 0xD800 || r > 0xDFFF), isTrue);
  });

  group('tildes escritas como letra más marca (NFD)', () {
    test('se entienden igual y el título sale compuesto', () {
      final r = p('man\u0303ana a las 9 reunio\u0301n con Begon\u0303a');
      expect(r.title, 'Reunión con Begoña');
      expect(r.date, '2026-12-23');
      expect(r.startMinute, 540);
      expect(p('ensayo en MU\u0301SICA').title, 'Ensayo en MÚSICA');
    });
    test('limitación: una marca sin letra compuesta en español se deja', () {
      expect(p('mañana w\u0301x').title, 'W\u0301x');
    });
  });

  // Research R8: el coste crece en línea con el texto. Al cuadruplicarlo, una
  // expresión regular cuadrática tarda 16 veces más y una exponencial no acaba.
  group('rendimiento lineal con entradas adversas', () {
    final semillas = <String>[
      ' ', 'a', '9', '9 ', '9:', '9.', '9/', '9-', ', ', 'y ', 'e ', '#', //
      '# ', '(', 'ñ', '🎉', 'e\u0301', '\u0301', '\n', '\u00a0',
      'el ', 'los ', 'de ', 'del ', 'a ', 'a las ', 'en ', 'en el ',
      'en casa', 'grupo ', 'cada ', 'cada mes ', 'cada 2 ', 'todos los ',
      'lunes ', 'lunes, ', 'lunes y ', 'lunes a ', 'los lunes ', '1, ', '1 y ',
      'el 1 y ', 'dia 1, ', 'x de cada mes ', 'el 15 de cada mes ',
      'primer ', 'primer y ', 'treinta y ', 'una hora y ', 'de 9 a ',
      '9:30 ',
      '9:30-',
      '9h ',
      '3/3 ',
      '3/3 a las 25 ',
      '3 de ',
      'el 3 de marzo ',
      '31 de febrero ', 'hasta ', 'desde ', 'a partir de ', 'mañana ',
      'por la noche ', 'esta ', 'esta noche ', 'medianoche ', 'en 99 horas ',
      '10 minutos ', '10 minutos antes ', 'avisame ', 'avisame 10 minutos ',
      'con alarma ', 'recuerdame que ', 'apunta ', 'nueva tarea ', 'quincenal ',
      'un dia si y otro ', 'antes del ',
    ];
    String repite(String s, int n) => (s * (n ~/ s.length + 1)).substring(0, n);
    final entradas = <String, String Function(int)>{
      for (final s in semillas) jsonEncode(s): (n) => repite(s, n),
      // Cada expresión con un hueco enorme detrás: los espacios opcionales
      // seguidos son el fallo típico.
      for (final s in semillas)
        '${jsonEncode(s)} + espacios': (n) => '$s${' ' * n}x',
      for (final s in semillas)
        '${jsonEncode(s)} + 60 espacios, repetido': (n) =>
            repite(s + ' ' * 60, n),
      for (final s in semillas)
        'espacios + ${jsonEncode(s)}': (n) => 'x${' ' * n}$s',
    };

    int mide(String s) {
      var mejor = 1 << 62;
      for (var i = 0; i < 3; i++) {
        final t = Stopwatch()..start();
        p(s);
        mejor = min(mejor, t.elapsedMicroseconds);
        if (mejor < 1000) break;
      }
      return mejor;
    }

    test('de 2000 a 8000 caracteres', () {
      for (var i = 0; i < 5; i++) {
        p(repite('lunes a las 9 en casa ', 2000)); // calentar
      }
      final lentas = <String>[];
      entradas.forEach((nombre, crea) {
        final corta = mide(crea(2000));
        final larga = mide(crea(8000));
        // Por debajo de 15 ms no hay cuadrática que ver, solo ruido.
        if (larga > 15000 && larga > corta * 9) {
          lentas.add('$nombre: $corta µs → $larga µs');
        }
      });
      expect(lentas, isEmpty);
    }, timeout: const Timeout(Duration(minutes: 3)));

    test('500 caracteres (el máximo del campo): margen amplio', () {
      for (final e in entradas.entries) {
        expect(mide(e.value(500)), lessThan(50000), reason: e.key);
      }
    });
  });
}
