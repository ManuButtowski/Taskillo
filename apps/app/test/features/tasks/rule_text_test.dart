// Textos de la regla y próxima ocurrencia (research R12, data-model.md). Tests primero
// (principio VII): se escribieron antes que `rule_text.dart`.
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/tasks/engine_rows.dart';
import 'package:taskillo/features/tasks/rule_text.dart';

// "Hoy" fijo: miércoles 9 de diciembre de 2026 (lámina 6).
final hoy = LocalDate(2026, 12, 9);

LocalTask _semanal(String dias, {String desde = '2026-01-05', String? hasta}) =>
    LocalTask(
      id: 't',
      title: 't',
      recurrenceType: 'WEEKLY',
      recurrenceDays: dias,
      recurrenceStartDate: desde,
      recurrenceEndDate: hasta,
    );

LocalTask _mensual(int dia, {String desde = '2026-01-01'}) => LocalTask(
  id: 't',
  title: 't',
  recurrenceType: 'MONTHLY',
  recurrenceDays: '[$dia]',
  recurrenceStartDate: desde,
);

const _diaria = LocalTask(
  id: 't',
  title: 't',
  recurrenceType: 'DAILY',
  recurrenceStartDate: '2026-01-01',
);

LocalTaskException _excepcion(String fecha, String kind, {String? nueva}) =>
    LocalTaskException(
      id: 'e-$fecha',
      taskId: 't',
      occurrenceDate: fecha,
      kind: kind,
      newDate: nueva,
    );

LocalTaskCompletion _completada(String fecha) => LocalTaskCompletion(
  id: 'c-$fecha',
  taskId: 't',
  occurrenceDate: fecha,
  completedAt: 0,
  hasPhoto: false,
  publishPending: false,
);

void main() {
  group('describeRule', () {
    test('diaria', () {
      expect(describeRule(_diaria), 'Cada día');
    });

    test('lunes a viernes', () {
      expect(describeRule(_semanal('[1,2,3,4,5]')), 'De lunes a viernes');
    });

    test('lunes, miércoles y viernes', () {
      expect(describeRule(_semanal('[1,3,5]')), 'Lunes, miércoles y viernes');
    });

    test('solo sábado', () {
      expect(describeRule(_semanal('[6]')), 'Cada sábado');
    });

    test('fin de semana', () {
      expect(describeRule(_semanal('[6,7]')), 'Fines de semana');
    });

    test('dos días cualesquiera, en orden aunque vengan desordenados', () {
      expect(describeRule(_semanal('[4,2]')), 'Martes y jueves');
    });

    test('los siete días de la semana', () {
      expect(describeRule(_semanal('[1,2,3,4,5,6,7]')), 'Cada día');
    });

    test('mensual día 31', () {
      expect(describeRule(_mensual(31)), 'Cada mes, el día 31');
    });

    test('mensual día 15', () {
      expect(describeRule(_mensual(15)), 'Cada mes, el día 15');
    });

    test('puntual: cadena vacía', () {
      expect(describeRule(const LocalTask(id: 't', title: 't')), isEmpty);
    });
  });

  group('shortMonthNote', () {
    test('día 31 lleva nota', () {
      expect(
        shortMonthNote(_mensual(31)),
        'En meses más cortos, el último día',
      );
    });

    test('días 29 y 30 también', () {
      expect(shortMonthNote(_mensual(29)), isNotNull);
      expect(shortMonthNote(_mensual(30)), isNotNull);
    });

    test('día 15 sin nota', () {
      expect(shortMonthNote(_mensual(15)), isNull);
    });

    test('semanal sin nota', () {
      expect(shortMonthNote(_semanal('[1]')), isNull);
    });
  });

  group('nextOccurrence', () {
    test('hoy si toca hoy', () {
      // Miércoles 9.
      expect(nextOccurrence(_semanal('[1,3,5]'), hoy), hoy);
    });

    test('mañana', () {
      expect(nextOccurrence(_semanal('[4]'), hoy), LocalDate(2026, 12, 10));
    });

    test('con SKIP hoy, la siguiente', () {
      expect(
        nextOccurrence(
          _semanal('[1,3,5]'),
          hoy,
          exceptions: [_excepcion('2026-12-09', 'SKIP')],
        ),
        LocalDate(2026, 12, 11),
      );
    });

    test('con MOVE, la fecha movida', () {
      expect(
        nextOccurrence(
          _semanal('[3]'),
          hoy,
          exceptions: [_excepcion('2026-12-09', 'MOVE', nueva: '2026-12-12')],
        ),
        LocalDate(2026, 12, 12),
      );
    });

    test('"Hasta" pasado: null', () {
      expect(nextOccurrence(_semanal('[1]', hasta: '2026-11-30'), hoy), isNull);
    });

    test('regla que empieza en el futuro', () {
      expect(
        nextOccurrence(_semanal('[1]', desde: '2027-01-04'), hoy),
        LocalDate(2027, 1, 4),
      );
    });

    test('día 31 en febrero: el 28, o el 29 en bisiesto', () {
      expect(
        nextOccurrence(_mensual(31), LocalDate(2027, 2, 1)),
        LocalDate(2027, 2, 28),
      );
      expect(
        nextOccurrence(_mensual(31), LocalDate(2028, 2, 1)),
        LocalDate(2028, 2, 29),
      );
    });

    test('puntual con fecha futura, pasada y sin fecha', () {
      expect(
        nextOccurrence(
          const LocalTask(id: 't', title: 't', scheduledDate: '2026-12-20'),
          hoy,
        ),
        LocalDate(2026, 12, 20),
      );
      expect(
        nextOccurrence(
          const LocalTask(id: 't', title: 't', scheduledDate: '2026-12-01'),
          hoy,
        ),
        isNull,
      );
      expect(nextOccurrence(const LocalTask(id: 't', title: 't'), hoy), isNull);
    });

    // QA del bloque 3, hallazgo 4: casos límite que faltaban.
    test('día 31 en un mes de 30 días: el 30', () {
      expect(
        nextOccurrence(_mensual(31), LocalDate(2027, 4, 1)),
        LocalDate(2027, 4, 30),
      );
    });

    test('una ocurrencia pasada movida al futuro es la próxima', () {
      // Lunes 7 movido al jueves 10; el lunes siguiente es el 14.
      expect(
        nextOccurrence(
          _semanal('[1]'),
          hoy,
          exceptions: [_excepcion('2026-12-07', 'MOVE', nueva: '2026-12-10')],
        ),
        LocalDate(2026, 12, 10),
      );
    });

    test('la de hoy movida al pasado: la siguiente', () {
      expect(
        nextOccurrence(
          _semanal('[3]'),
          hoy,
          exceptions: [_excepcion('2026-12-09', 'MOVE', nueva: '2026-12-08')],
        ),
        LocalDate(2026, 12, 16),
      );
    });

    // Decisión del Director (2026-12-10): "Próxima" se salta las completadas.
    test('con la de hoy completada, la siguiente', () {
      expect(
        nextOccurrence(
          _semanal('[1,3,5]'),
          hoy,
          completions: [_completada('2026-12-09')],
        ),
        LocalDate(2026, 12, 11),
      );
    });

    test('completar otra fecha no cambia la próxima', () {
      expect(
        nextOccurrence(
          _semanal('[1,3,5]'),
          hoy,
          completions: [_completada('2026-12-07')],
        ),
        hoy,
      );
    });

    test('puntual futura ya completada: null', () {
      expect(
        nextOccurrence(
          const LocalTask(id: 't', title: 't', scheduledDate: '2026-12-20'),
          hoy,
          completions: [_completada('2026-12-20')],
        ),
        isNull,
      );
    });
  });

  group('describeNext', () {
    test('hoy', () {
      expect(describeNext(hoy, hoy), 'hoy');
    });

    test('mañana, con día de la semana y número', () {
      expect(describeNext(LocalDate(2026, 12, 10), hoy), 'mañana, jueves 10');
    });

    test('dentro del mes', () {
      expect(describeNext(LocalDate(2026, 12, 12), hoy), 'sábado 12');
    });

    test('en otro mes', () {
      expect(describeNext(LocalDate(2027, 1, 4), hoy), 'lunes 4 de enero');
    });

    test('mañana en otro mes', () {
      expect(
        describeNext(LocalDate(2027, 1, 1), LocalDate(2026, 12, 31)),
        'mañana, viernes 1 de enero',
      );
    });

    test('mismo mes del año siguiente: con año', () {
      expect(
        describeNext(LocalDate(2027, 12, 8), hoy),
        'miércoles 8 de diciembre de 2027',
      );
    });

    test('a 12 meses o más, con año aunque el mes sea anterior', () {
      expect(
        describeNext(LocalDate(2028, 1, 3), hoy),
        'lunes 3 de enero de 2028',
      );
      expect(
        describeNext(LocalDate(2027, 11, 15), hoy),
        'lunes 15 de noviembre',
      );
    });
  });

  // T022: Plantillas lee las excepciones y los completados del motor (sin filas de
  // drift) y necesita la ocurrencia entera para editar "esta y las siguientes"
  // anclada en su fecha original.
  group('nextPendingOccurrence', () {
    EngineTask motor(LocalTask t) => engineTaskOf(t);

    test('con la de hoy completada, la siguiente', () {
      final o = nextPendingOccurrence(
        motor(_semanal('[1,3,5]')),
        hoy,
        completions: [EngineCompletion(taskId: 't', occurrenceDate: hoy)],
      );
      expect(o!.date, LocalDate(2026, 12, 11));
      expect(o.occurrenceDate, LocalDate(2026, 12, 11));
    });

    test('una movida conserva su fecha original para anclar la edición', () {
      final o = nextPendingOccurrence(
        motor(_semanal('[1]')),
        hoy,
        exceptions: [
          EngineException(
            taskId: 't',
            occurrenceDate: LocalDate(2026, 12, 7),
            kind: ExceptionKind.move,
            newDate: LocalDate(2026, 12, 10),
          ),
        ],
      );
      expect(o!.date, LocalDate(2026, 12, 10));
      expect(o.occurrenceDate, LocalDate(2026, 12, 7));
    });

    test('terminada: null', () {
      expect(
        nextPendingOccurrence(motor(_semanal('[1]', hasta: '2026-11-30')), hoy),
        isNull,
      );
    });

    test('lo de otras tareas no cuenta', () {
      final o = nextPendingOccurrence(
        motor(_semanal('[3]')),
        hoy,
        completions: [EngineCompletion(taskId: 'otra', occurrenceDate: hoy)],
      );
      expect(o!.date, hoy);
    });
  });
}
