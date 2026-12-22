import 'dart:convert';
import 'dart:io';

import 'package:task_parser/task_parser.dart';
import 'package:test/test.dart';

/// Campos de `esperado` que ya se comparan. Las tareas T003 a T006 los van
/// ampliando; al acabar T006 se compara todo y esta lista desaparece.
const camposActivos = <String>{
  'fecha', 'hora', 'horaAlternativa', 'duracion', 'repeticion', 'avisos', //
};

Map<String, Object?> comoEsperado(ParsedTask p) {
  String hhmm(int m) =>
      '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
  final r = p.recurrence;
  return {
    'titulo': p.title,
    if (p.notes != null) 'notas': p.notes,
    if (p.date != null) 'fecha': p.date,
    if (p.startMinute != null) 'hora': hhmm(p.startMinute!),
    if (p.durationMinutes != null) 'duracion': p.durationMinutes,
    if (p.alternativeStartMinute != null)
      'horaAlternativa': hhmm(p.alternativeStartMinute!),
    if (r != null)
      'repeticion': {
        'tipo': r.type.name,
        'dias': r.days,
        'inicio': r.start,
        if (r.end != null) 'fin': r.end,
      },
    if (p.groupId != null) 'grupo': p.groupId,
    if (p.alarmOffsetMinutes != null) 'aviso': p.alarmOffsetMinutes,
    if (p.issues.isNotEmpty)
      'avisos': (p.issues.map((i) => i.code).toList()..sort()),
  };
}

int minutos(String hhmm) {
  final p = hhmm.split(':');
  return int.parse(p[0]) * 60 + int.parse(p[1]);
}

void main() {
  final datos = jsonDecode(
    File('../contrato/casos/asistente.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final base = datos['contexto'] as Map<String, dynamic>;
  final casos = (datos['casos'] as List).cast<Map<String, dynamic>>();

  for (var i = 0; i < casos.length; i++) {
    final c = casos[i];
    test('caso $i (${c['categoria']}): "${c['frase']}"', () {
      final ctx = {
        ...base,
        ...((c['contexto'] as Map<String, dynamic>?) ?? {}),
      };
      final grupos = (ctx['grupos'] as List)
          .map(
            (g) => ParserGroup(
              id: (g as Map)['id'] as String,
              name: g['nombre'] as String,
            ),
          )
          .toList();
      final real = comoEsperado(
        parseTask(
          c['frase'] as String,
          today: ctx['hoy'] as String,
          nowMinutes: minutos(ctx['ahora'] as String),
          groups: grupos,
        ),
      );
      final esperado = {...c['esperado'] as Map<String, dynamic>};
      // La alarma es de la T006.
      final avisos = ((esperado['avisos'] as List?) ?? const [])
          .where((a) => a != 'alarm_needs_time')
          .toList();
      if (avisos.isEmpty) esperado.remove('avisos');
      if (avisos.isNotEmpty) esperado['avisos'] = avisos;
      for (final campo in camposActivos) {
        expect(
          real[campo],
          esperado[campo],
          reason: '$campo en "${c['frase']}"',
        );
      }
    });
  }
}
