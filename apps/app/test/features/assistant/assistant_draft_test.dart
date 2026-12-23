import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:task_parser/task_parser.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/engine.dart' as motor;
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/assistant/assistant_draft.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';
import 'package:taskillo/sync/outbox.dart';

// Martes 22 de diciembre de 2026, 10:00.
final hoy = LocalDate(2026, 12, 22);
const ahora = 600;
const grupos = [
  ParserGroup(id: 'g1', name: 'Gimnasio'),
  ParserGroup(id: 'g2', name: 'Casa'),
];

AssistantDraft borrador(
  String texto, {
  AssistantOverrides cambios = const AssistantOverrides(),
  LocalDate? porDefecto,
  Set<String> conocidos = const {'g1', 'g2'},
  int minutos = ahora,
}) => AssistantDraft(
  text: texto,
  parsed: parseTask(
    texto,
    today: hoy.toString(),
    nowMinutes: minutos,
    groups: grupos,
  ),
  today: hoy,
  nowMinutes: minutos,
  defaultDate: porDefecto,
  overrides: cambios,
  knownGroupIds: conocidos,
);

void main() {
  group('lo que interpreta el parser', () {
    test('mañana de 9 a 9:30 dentista', () {
      final d = borrador('mañana de 9 a 9:30 dentista');
      expect(d.title, 'Dentista');
      expect(d.date, LocalDate(2026, 12, 23));
      expect(d.startTime, 9 * 60);
      expect(d.durationMinutes, 30);
      expect(d.recurrence, isNull);
      expect(d.canCreate, isTrue);
      final v = d.toTaskValues();
      expect(v.scheduledDate, LocalDate(2026, 12, 23));
      expect(v.startTime, 540);
      expect(v.durationMinutes, 30);
    });

    test('una repetición no lleva fecha y la diaria no lleva días', () {
      final semanal = borrador(
        'los lunes y jueves a las 18:00 pesas en gimnasio',
      );
      expect(semanal.date, isNull);
      expect(semanal.recurrence!.type, motor.RecurrenceType.weekly);
      expect(semanal.recurrence!.days, [1, 4]);
      expect(semanal.recurrence!.start, LocalDate(2026, 12, 24));
      expect(semanal.groupId, 'g1');
      final v = semanal.toTaskValues();
      expect(v.scheduledDate, isNull);
      expect(v.recurrenceDays, [1, 4]);
      expect(v.recurrenceStartDate, LocalDate(2026, 12, 24));

      final diaria = borrador('vitaminas todos los días').toTaskValues();
      expect(diaria.recurrenceType, motor.RecurrenceType.daily);
      expect(diaria.recurrenceDays, isNull);
    });

    test('sin nada reconocible: la frase entera y ningún otro dato', () {
      final d = borrador('regar las plantas del salón');
      expect(d.title, 'Regar las plantas del salón');
      expect(d.hasWhen, isFalse);
      expect(d.groupId, isNull);
      expect(d.canCreate, isTrue);
    });

    test('solo una fecha: título vacío y no se puede crear', () {
      final d = borrador('mañana a las 9');
      expect(d.title, '');
      expect(d.canCreate, isFalse);
    });
  });

  group('día por defecto del widget', () {
    final manana = LocalDate(2026, 12, 23);

    test('se aplica si no hay fecha, hora ni repetición', () {
      final d = borrador('comprar pan', porDefecto: manana);
      expect(d.date, manana);
      expect(d.startTime, isNull);
    });

    test('no pisa una fecha, una hora ni una repetición dichas', () {
      expect(
        borrador('comprar pan el viernes', porDefecto: manana).date,
        LocalDate(2026, 12, 25),
      );
      expect(
        borrador('comprar pan a las 9', porDefecto: manana).date,
        LocalDate(2026, 12, 23),
      );
      final rep = borrador('pan todos los días', porDefecto: manana);
      expect(rep.date, isNull);
      expect(rep.recurrence, isNotNull);
    });

    test('quitarlo a mano lo quita y no vuelve', () {
      final d = borrador(
        'comprar pan',
        porDefecto: manana,
        cambios: const AssistantOverrides(date: Edit.removed()),
      );
      expect(d.date, isNull);
    });
  });

  group('coherencia al cambiar a mano (como el formulario)', () {
    test('quitar la hora quita la duración y la alarma', () {
      final base = borrador(
        'mañana de 9 a 9:30 dentista avísame 10 minutos antes',
      );
      expect(base.alarmOffsetMinutes, 10);
      expect(base.durationMinutes, 30);
      final d = borrador(
        'mañana de 9 a 9:30 dentista avísame 10 minutos antes',
        cambios: const AssistantOverrides(startTime: Edit.removed()),
      );
      expect(d.startTime, isNull);
      expect(d.durationMinutes, isNull);
      expect(d.alarmOffsetMinutes, isNull);
      expect(d.date, LocalDate(2026, 12, 23));
    });

    test('quitar la fecha quita la repetición y la hora', () {
      final d = borrador(
        'pesas los lunes a las 18:00',
        cambios: const AssistantOverrides(date: Edit.removed()),
      );
      expect(d.recurrence, isNull);
      expect(d.date, isNull);
      expect(d.startTime, isNull);
    });

    test(
      'poner una fecha quita la repetición, y poner repetición, la fecha',
      () {
        final conFecha = borrador(
          'pesas los lunes',
          cambios: AssistantOverrides(date: Edit.set(LocalDate(2027, 1, 5))),
        );
        expect(conFecha.recurrence, isNull);
        expect(conFecha.date, LocalDate(2027, 1, 5));

        final conRepeticion = borrador(
          'pesas mañana',
          cambios: AssistantOverrides(
            recurrence: Edit.set(
              RecurrenceChoice(
                type: motor.RecurrenceType.weekly,
                days: const [2],
                start: LocalDate(2026, 12, 29),
              ),
            ),
          ),
        );
        expect(conRepeticion.date, isNull);
        expect(conRepeticion.recurrence!.days, [2]);
      },
    );

    test('la duración y la alarma sin hora no existen', () {
      final d = borrador(
        'comprar pan mañana',
        cambios: const AssistantOverrides(
          duration: Edit.set(30),
          alarm: Edit.set(10),
        ),
      );
      expect(d.startTime, isNull);
      expect(d.durationMinutes, isNull);
      expect(d.alarmOffsetMinutes, isNull);
    });

    test('una hora sin fecha ni repetición no existe', () {
      final d = borrador(
        'comprar pan',
        cambios: const AssistantOverrides(startTime: Edit.set(600)),
      );
      expect(d.startTime, isNull);
      expect(d.toTaskValues().startTime, isNull);
    });
  });

  group('un cambio a mano manda sobre el texto', () {
    test('sobrevive a seguir escribiendo', () {
      const cambios = AssistantOverrides(startTime: Edit.set(15 * 60));
      final antes = borrador('mañana de 9 a 9:30 dentista', cambios: cambios);
      final despues = borrador(
        'mañana de 9 a 9:30 dentista con Ana',
        cambios: cambios,
      );
      expect(antes.startTime, 15 * 60);
      expect(despues.startTime, 15 * 60);
      expect(despues.title, 'Dentista con Ana');
    });

    test('el título cambiado a mano, también', () {
      final d = borrador(
        'mañana dentista con Ana',
        cambios: const AssistantOverrides(title: Edit.set('Cita')),
      );
      expect(d.title, 'Cita');
    });

    test('la alternativa de una hora ambigua deja de avisar', () {
      final d = borrador('a las 5 merienda');
      expect(d.startTime, 17 * 60);
      expect(d.alternativeStartTime, 5 * 60);
      expect(d.issues, contains(ParseIssue.ambiguousHour));
      final c = borrador(
        'a las 5 merienda',
        cambios: const AssistantOverrides(startTime: Edit.set(5 * 60)),
      );
      expect(c.startTime, 5 * 60);
      expect(c.issues, isNot(contains(ParseIssue.ambiguousHour)));
    });
  });

  group('grupo borrado con el borrador abierto', () {
    test('queda sin grupo, sea del texto o de un cambio a mano', () {
      expect(borrador('pesas en gimnasio').groupId, 'g1');
      expect(borrador('pesas en gimnasio', conocidos: {'g2'}).groupId, isNull);
      final a = borrador(
        'pesas',
        cambios: const AssistantOverrides(group: Edit.set('g1')),
        conocidos: {'g2'},
      );
      expect(a.groupId, isNull);
      expect(a.toTaskValues().groupId, isNull);
    });
  });

  group('ya ha pasado', () {
    test('hoy a una hora anterior a ahora', () {
      expect(borrador('hoy a las 9 llamar').isPast, isTrue);
      expect(borrador('hoy a las 11 llamar').isPast, isFalse);
    });

    test('en su minuto exacto aún no ha pasado', () {
      expect(borrador('hoy a las 10 llamar').isPast, isFalse);
    });

    test('sin hora, solo una fecha anterior a hoy', () {
      expect(borrador('ayer llamar').isPast, isTrue);
      expect(borrador('hoy llamar').isPast, isFalse);
      expect(borrador('mañana llamar').isPast, isFalse);
    });

    test('una repetición se mira por su primera fecha', () {
      expect(borrador('pan todos los días').isPast, isFalse);
      expect(borrador('pan el 3 de marzo de 2025').isPast, isTrue);
    });

    test('sin cuándo, nunca', () {
      expect(borrador('comprar pan').isPast, isFalse);
    });

    test('al pasar de día se recalcula con el día nuevo', () {
      // La frase dicha a las 23:59 y revisada a las 00:01 del día siguiente.
      final dicha = borrador('hoy a las 23:59 llamar', minutos: 23 * 60 + 58);
      expect(dicha.isPast, isFalse);
      final siguiente = AssistantDraft(
        text: dicha.text,
        parsed: parseTask(
          dicha.text,
          today: '2026-12-23',
          nowMinutes: 1,
          groups: grupos,
        ),
        today: LocalDate(2026, 12, 23),
        nowMinutes: 1,
        knownGroupIds: const {'g1', 'g2'},
      );
      // «Hoy» es ahora el 23; el 22 a las 23:59 ya no se puede decir con «hoy».
      expect(siguiente.date, LocalDate(2026, 12, 23));
    });
  });

  test('propiedad: todo caso compartido con título pasa la validación del '
      'repositorio (vía create)', () async {
    final datos = jsonDecode(
      File('../../packages/contrato/casos/asistente.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final base = datos['contexto'] as Map<String, dynamic>;
    final casos = (datos['casos'] as List).cast<Map<String, dynamic>>();
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    var n = 0;
    final repo = TasksRepository(
      db,
      Outbox(db),
      onLocalChange: () {},
      today: () => hoy,
      timeZone: () => 'Europe/Madrid',
      now: () => DateTime.utc(2026, 12, 22, 9),
      newId: () => 'caso-${n++}',
    );
    var creados = 0;
    for (final c in casos) {
      final ctx = {
        ...base,
        ...((c['contexto'] as Map<String, dynamic>?) ?? {}),
      };
      final hhmm = (ctx['ahora'] as String).split(':');
      final minutos = int.parse(hhmm[0]) * 60 + int.parse(hhmm[1]);
      final lista = [
        for (final g in ctx['grupos'] as List)
          ParserGroup(
            id: (g as Map)['id'] as String,
            name: g['nombre'] as String,
          ),
      ];
      final d = AssistantDraft(
        text: c['frase'] as String,
        parsed: parseTask(
          c['frase'] as String,
          today: ctx['hoy'] as String,
          nowMinutes: minutos,
          groups: lista,
        ),
        today: LocalDate.parse(ctx['hoy'] as String),
        nowMinutes: minutos,
        knownGroupIds: {for (final g in lista) g.id},
      );
      if (!d.canCreate) continue;
      try {
        await repo.create(d.toTaskValues());
        creados++;
      } on TaskValidationException catch (e) {
        fail('"${c['frase']}" no pasa la validación: ${e.message}');
      }
    }
    expect(creados, greaterThan(300));
  });
}
