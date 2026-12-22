import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

/// Forma y coherencia de `packages/contrato/casos/asistente.json`.
/// No ejecuta el parser: comprueba que los casos están bien escritos.
const categorias = {
  'fecha', 'hora', 'tramo', 'duracion', 'repeticion', 'no-admitida', //
  'grupo', 'alarma', 'titulo', 'nada', 'trampa',
};
const camposEsperado = {
  'titulo', 'notas', 'fecha', 'hora', 'duracion', 'horaAlternativa', //
  'repeticion', 'grupo', 'aviso', 'avisos',
};
const codigosAviso = {
  'ambiguous_hour', 'nonexistent_date', 'weekday_mismatch', //
  'unsupported_recurrence', 'alarm_needs_time',
};

Map<String, dynamic> cargar() {
  final f = File('../contrato/casos/asistente.json');
  return jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
}

/// Fecha real `YYYY-MM-DD` (rechaza 2026-02-31).
DateTime? fechaReal(Object? v) {
  if (v is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(v)) return null;
  final d = DateTime.parse('${v}T00:00:00Z');
  final vuelta =
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  return vuelta == v ? d : null;
}

bool horaValida(Object? v) =>
    v is String && RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(v);

int ultimoDiaDelMes(DateTime d) => DateTime.utc(d.year, d.month + 1, 0).day;

void main() {
  final datos = cargar();
  final base = datos['contexto'] as Map<String, dynamic>;
  final casos = (datos['casos'] as List).cast<Map<String, dynamic>>();

  test(
    'hay al menos 150 casos y 8 por categoría, sin categorías desconocidas',
    () {
      expect(casos.length, greaterThanOrEqualTo(150));
      final cuenta = <String, int>{};
      for (final c in casos) {
        cuenta[c['categoria'] as String] =
            (cuenta[c['categoria'] as String] ?? 0) + 1;
      }
      expect(cuenta.keys.toSet(), categorias);
      for (final e in cuenta.entries) {
        expect(e.value, greaterThanOrEqualTo(8), reason: e.key);
      }
    },
  );

  test('el contexto base es válido', () {
    expect(fechaReal(base['hoy']), isNotNull);
    expect(horaValida(base['ahora']), isTrue);
    expect((base['grupos'] as List), isNotEmpty);
  });

  for (var i = 0; i < casos.length; i++) {
    final c = casos[i];
    final frase = c['frase'] as String;
    test('caso $i (${c['categoria']}): "$frase"', () {
      expect(
        c.keys.toSet().difference({
          'categoria',
          'frase',
          'contexto',
          'esperado',
        }),
        isEmpty,
      );
      expect(categorias, contains(c['categoria']));
      final ctx = {
        ...base,
        ...((c['contexto'] as Map<String, dynamic>?) ?? {}),
      };
      final hoy = fechaReal(ctx['hoy']);
      expect(hoy, isNotNull, reason: 'hoy real');
      expect(horaValida(ctx['ahora']), isTrue);
      final ids = (ctx['grupos'] as List)
          .map((g) => (g as Map)['id'] as String)
          .toList();
      expect(ids.toSet().length, ids.length);

      final e = c['esperado'] as Map<String, dynamic>;
      expect(e.keys.toSet().difference(camposEsperado), isEmpty);
      expect(e['titulo'], isA<String>());
      expect((e['titulo'] as String).length, lessThanOrEqualTo(200));
      if (e.containsKey('notas')) {
        // La frase entera: o no cabía en el título o no se reconoció nada y se
        // le ha quitado la orden del principio (G7).
        expect(e['notas'], frase);
        if (frase.length <= 200) {
          expect(
            frase.toLowerCase(),
            endsWith((e['titulo'] as String).toLowerCase()),
          );
          expect(e.keys.toSet(), {
            'titulo',
            'notas',
            if (e.containsKey('avisos')) 'avisos',
          });
        }
      }

      if (e.containsKey('fecha')) expect(fechaReal(e['fecha']), isNotNull);
      if (e.containsKey('hora')) expect(horaValida(e['hora']), isTrue);
      // Una hora necesita fecha o repetición; la duración y el aviso, hora.
      if (e.containsKey('hora')) {
        expect(e.containsKey('fecha') || e.containsKey('repeticion'), isTrue);
      }
      if (e.containsKey('duracion')) {
        expect(e.containsKey('hora'), isTrue);
        expect(e['duracion'], inInclusiveRange(1, 1440));
      }
      if (e.containsKey('aviso')) {
        expect(e.containsKey('hora'), isTrue);
        expect(e['aviso'], inInclusiveRange(0, 1440));
      }
      if (e.containsKey('horaAlternativa')) {
        expect(horaValida(e['horaAlternativa']), isTrue);
        expect(e['horaAlternativa'], isNot(e['hora']));
      }
      if (e.containsKey('grupo')) expect(ids, contains(e['grupo']));
      final avisos = ((e['avisos'] as List?) ?? const []).cast<String>();
      expect(codigosAviso.containsAll(avisos), isTrue);
      expect(avisos.toSet().length, avisos.length);
      expect(
        e.containsKey('horaAlternativa'),
        avisos.contains('ambiguous_hour'),
      );
      if (avisos.contains('unsupported_recurrence')) {
        expect(e.containsKey('repeticion'), isFalse);
      }

      final rep = e['repeticion'] as Map<String, dynamic>?;
      if (rep != null) {
        expect(e.containsKey('fecha'), isFalse, reason: 'repetición sin fecha');
        expect(
          rep.keys.toSet().difference({'tipo', 'dias', 'inicio', 'fin'}),
          isEmpty,
        );
        final inicio = fechaReal(rep['inicio']);
        expect(inicio, isNotNull);
        expect(
          inicio!.isBefore(hoy!),
          isFalse,
          reason: 'inicio no anterior a hoy',
        );
        if (rep.containsKey('fin')) {
          final fin = fechaReal(rep['fin']);
          expect(fin, isNotNull);
          expect(fin!.isBefore(inicio), isFalse);
        }
        final dias = (rep['dias'] as List).cast<int>();
        switch (rep['tipo']) {
          case 'daily':
            expect(dias, isEmpty);
          case 'weekly':
            expect(dias, isNotEmpty);
            expect(dias.toSet().length, dias.length);
            expect(dias, everyElement(inInclusiveRange(1, 7)));
            // El día de la semana del inicio (1 = lunes) es uno de los dichos.
            expect(dias, contains(inicio.weekday));
          case 'monthly':
            expect(dias.length, 1);
            expect(dias.single, inInclusiveRange(1, 31));
            // Mensual 29-31: último día en los meses cortos.
            final esperadoDia = dias.single < ultimoDiaDelMes(inicio)
                ? dias.single
                : ultimoDiaDelMes(inicio);
            expect(inicio.day, esperadoDia);
          default:
            fail('tipo desconocido ${rep['tipo']}');
        }
      }
    });
  }
}
