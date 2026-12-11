// T022: Plantillas (FR-015, research R12; lámina 6).
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/schedule/calendar_screen.dart';
import 'package:taskillo/features/tasks/edit_scope_dialog.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';
import 'package:taskillo/features/templates/templates_screen.dart';

import '../../goldens/laminas.dart';
import '../../support/fake_tasks_repo.dart';

/// 10:15 del miércoles 9 de diciembre de 2026 en Madrid.
DateTime _reloj() => DateTime.utc(2026, 12, 9, 9, 15);

Future<(FakeTasksRepo, AperturasDeFormulario)> _montar(
  WidgetTester tester, {
  void Function(FakeTasksRepo)? preparar,
  Size tamano = const Size(400, 1200),
}) => montarVista(
  tester,
  pantalla: const TemplatesScreen(),
  tamano: tamano,
  reloj: _reloj,
  grupos: gruposLamina,
  preparar: preparar ?? laminaPlantillas,
);

void main() {
  group('textos puros', () {
    test('horario: con duración, sin duración y sin hora', () {
      expect(
        horarioDePlantilla(
          const LocalTaskFake(startTime: 540, durationMinutes: 120).tarea,
        ),
        '09:00 – 11:00',
      );
      expect(
        horarioDePlantilla(const LocalTaskFake(startTime: 600).tarea),
        '10:00',
      );
      expect(horarioDePlantilla(const LocalTaskFake().tarea), 'sin hora');
      expect(
        horarioDePlantilla(
          const LocalTaskFake(startTime: 1380, durationMinutes: 120).tarea,
        ),
        '23:00 – 01:00',
      );
    });

    test('recuento del atajo', () {
      expect(textoDePlantillas(0), 'Ninguna tarea se repite');
      expect(textoDePlantillas(1), '1 tarea que se repite');
      expect(textoDePlantillas(4), '4 tareas que se repiten');
    });
  });

  pruebaDeVista('las cuatro plantillas de la lámina con regla, horario y '
      'Próxima, en el orden de los grupos', (tester) async {
    await _montar(tester);
    expect(
      find.text('Tareas que se repiten. Toca una para cambiar su regla.'),
      findsOneWidget,
    );
    expect(find.text('De lunes a viernes · 09:00 – 11:00'), findsOneWidget);
    expect(
      find.text('Lunes, miércoles y viernes · 14:00 – 15:30'),
      findsOneWidget,
    );
    expect(find.text('Cada sábado · 10:00'), findsOneWidget);
    expect(find.text('Cada mes, el día 31 · sin hora'), findsOneWidget);
    expect(find.text('Próxima: hoy'), findsNWidgets(2));
    expect(find.text('Próxima: sábado 12'), findsOneWidget);
    expect(find.text('Próxima: jueves 31'), findsOneWidget);
    // Grupo de cada una (lámina 6).
    for (final g in ['Trabajo', 'Gimnasio', 'Casa', 'Estudios']) {
      expect(find.text(g), findsOneWidget);
    }
    // Orden de los grupos: Trabajo, Gimnasio, Casa, Estudios.
    double y(String t) => tester.getTopLeft(find.text(t)).dy;
    expect(y('Revisar API del backend'), lessThan(y('Rutina de fuerza')));
    expect(y('Rutina de fuerza'), lessThan(y('Limpieza semanal')));
    expect(y('Limpieza semanal'), lessThan(y('Repaso del mes')));
    expect(tester.takeException(), isNull);
  });

  pruebaDeVista('el día 31 avisa de los meses cortos', (tester) async {
    await _montar(tester);
    expect(find.text('En meses más cortos, el último día'), findsOneWidget);
  });

  pruebaDeVista('"Próxima" se salta la de hoy si ya está hecha', (
    tester,
  ) async {
    await _montar(
      tester,
      preparar: (r) {
        laminaPlantillas(r);
        r.completados.add(
          EngineCompletion(taskId: 'p1', occurrenceDate: hoyLamina),
        );
      },
    );
    expect(find.text('Próxima: mañana, jueves 10'), findsOneWidget);
    expect(find.text('Próxima: hoy'), findsOneWidget); // solo Rutina de fuerza
  });

  pruebaDeVista('terminada: "Terminada", sin Próxima y sin toque', (
    tester,
  ) async {
    final (_, aperturas) = await _montar(
      tester,
      preparar: (r) => r.anadirRecurrente(
        'fin',
        'Curso de inglés',
        tipo: RecurrenceType.weekly,
        dias: const [2],
        desde: LocalDate(2026, 9, 1),
        hasta: LocalDate(2026, 11, 30),
        hora: 1080,
        duracion: 60,
        grupo: 'estudios',
      ),
    );
    expect(find.text('Terminada'), findsOneWidget);
    expect(find.textContaining('Próxima'), findsNothing);
    expect(find.text('Cada martes · 18:00 – 19:00'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('plantilla-fin')),
        matching: find.byType(InkWell),
      ),
      findsNothing,
    );
    await tester.tap(find.text('Curso de inglés'));
    await tester.pumpAndSettle();
    expect(aperturas.editar, isEmpty);
  });

  // QA del bloque 5, leve 4: "Terminada" solo cuando la regla ha acabado de
  // verdad, no cuando la próxima cae fuera del horizonte de 400 días.
  pruebaDeVista('empieza dentro de más de 400 días: no es "Terminada", dice '
      'su Próxima y se puede tocar', (tester) async {
    final (_, aperturas) = await _montar(
      tester,
      preparar: (r) => r.anadirRecurrente(
        'lejos',
        'Curso de alemán',
        tipo: RecurrenceType.daily,
        desde: LocalDate(2028, 3, 1),
        hora: 1080,
        duracion: 60,
        grupo: 'estudios',
      ),
    );
    expect(find.text('Terminada'), findsNothing);
    expect(find.textContaining('Próxima: '), findsOneWidget);
    expect(find.textContaining('2028'), findsOneWidget);
    await tester.tap(find.text('Curso de alemán'));
    await tester.pumpAndSettle();
    expect(aperturas.editar, hasLength(1));
  });

  pruebaDeVista('sin fin y con todo saltado en el próximo año: no es '
      '"Terminada"', (tester) async {
    await _montar(
      tester,
      preparar: (r) {
        r.anadirRecurrente(
          'saltos',
          'Regar las plantas',
          tipo: RecurrenceType.daily,
          desde: LocalDate(2026, 12, 1),
          grupo: 'casa',
        );
        for (var i = 0; i <= 400; i++) {
          r.skip('saltos', LocalDate(2026, 12, 9).addDays(i));
        }
      },
    );
    expect(find.text('Terminada'), findsNothing);
    expect(find.textContaining('Próxima'), findsNothing);
    expect(find.text('Ninguna pendiente en el próximo año'), findsOneWidget);
  });

  pruebaDeVista('vacía: explica qué sale aquí', (tester) async {
    await _montar(tester, preparar: (r) => r.anadir('x', 'Puntual'));
    expect(find.byKey(const Key('plantillas-vacio')), findsOneWidget);
    expect(find.text('Nada se repite todavía'), findsOneWidget);
    expect(find.text('Puntual'), findsNothing);
  });

  pruebaDeVista('tocar abre la edición "esta y las siguientes" anclada en la '
      'próxima ocurrencia pendiente', (tester) async {
    final (_, aperturas) = await _montar(
      tester,
      preparar: (r) {
        laminaPlantillas(r);
        r.completados.add(
          EngineCompletion(taskId: 'p1', occurrenceDate: hoyLamina),
        );
      },
    );
    await tester.tap(find.text('Revisar API del backend'));
    await tester.pumpAndSettle();
    final pedido = aperturas.editar.single! as TaskEditRequest;
    expect(pedido.alcance, EditScope.estaYSiguientes);
    expect(pedido.tarea.id, 'p1');
    // La de hoy está hecha: se ancla en mañana, nunca en una pasada.
    expect(pedido.ocurrencia.occurrenceDate, LocalDate(2026, 12, 10));
  });

  pruebaDeVista('una ocurrencia movida ancla en su fecha original', (
    tester,
  ) async {
    final (_, aperturas) = await _montar(
      tester,
      preparar: (r) {
        laminaPlantillas(r);
        // El sábado 12 movido al domingo 13.
        r.excepciones.add(
          EngineException(
            taskId: 'p3',
            occurrenceDate: LocalDate(2026, 12, 12),
            kind: ExceptionKind.move,
            newDate: LocalDate(2026, 12, 13),
          ),
        );
      },
    );
    expect(find.text('Próxima: domingo 13'), findsOneWidget);
    await tester.tap(find.text('Limpieza semanal'));
    await tester.pumpAndSettle();
    final pedido = aperturas.editar.single! as TaskEditRequest;
    expect(pedido.ocurrencia.occurrenceDate, LocalDate(2026, 12, 12));
    expect(pedido.ocurrencia.date, LocalDate(2026, 12, 13));
  });

  // Hallazgo 1 del QA del bloque 5: una pasada movida al futuro sale como "Próxima",
  // pero "esta y las siguientes" no puede empezar en una fecha original pasada
  // (`splitFrom` la rechaza). La edición se ancla en la primera pendiente con fecha
  // original de hoy o posterior.
  pruebaDeVista(
    'una pasada movida al futuro sale como Próxima pero la edición se '
    'ancla en una ocurrencia de hoy o posterior',
    (tester) async {
      final (_, aperturas) = await _montar(
        tester,
        preparar: (r) {
          r.anadirRecurrente(
            'lunes',
            'Informe semanal',
            tipo: RecurrenceType.weekly,
            dias: const [1],
            desde: LocalDate(2026, 11, 2),
            hora: 600,
          );
          // El lunes 7 movido al jueves 10 (hoy es miércoles 9).
          r.excepciones.add(
            EngineException(
              taskId: 'lunes',
              occurrenceDate: LocalDate(2026, 12, 7),
              kind: ExceptionKind.move,
              newDate: LocalDate(2026, 12, 10),
            ),
          );
        },
      );
      expect(find.text('Próxima: mañana, jueves 10'), findsOneWidget);
      await tester.tap(find.text('Informe semanal'));
      await tester.pumpAndSettle();
      final pedido = aperturas.editar.single! as TaskEditRequest;
      expect(pedido.alcance, EditScope.estaYSiguientes);
      expect(pedido.ocurrencia.occurrenceDate, LocalDate(2026, 12, 14));
      expect(
        pedido.ocurrencia.occurrenceDate.compareTo(hoyLamina),
        greaterThanOrEqualTo(0),
      );
    },
  );

  pruebaDeVista('si solo queda una pasada movida, se ve la Próxima pero la '
      'tarjeta no se toca', (tester) async {
    final (_, aperturas) = await _montar(
      tester,
      preparar: (r) {
        r.anadirRecurrente(
          'ultima',
          'Informe final',
          tipo: RecurrenceType.weekly,
          dias: const [1],
          desde: LocalDate(2026, 11, 2),
          hasta: LocalDate(2026, 12, 7),
          hora: 600,
        );
        r.excepciones.add(
          EngineException(
            taskId: 'ultima',
            occurrenceDate: LocalDate(2026, 12, 7),
            kind: ExceptionKind.move,
            newDate: LocalDate(2026, 12, 10),
          ),
        );
      },
    );
    expect(find.text('Próxima: mañana, jueves 10'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('plantilla-ultima')),
        matching: find.byType(InkWell),
      ),
      findsNothing,
    );
    await tester.tap(find.text('Informe final'));
    await tester.pumpAndSettle();
    expect(aperturas.editar, isEmpty);
    // Decisión de Manuel en T033: la tarjeta explica por qué no reacciona.
    final ayuda = find.text('Edítala desde el Calendario');
    expect(ayuda, findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('plantilla-ultima')),
        matching: ayuda,
      ),
      findsOneWidget,
    );
    // El lector de pantalla la lee dentro de la tarjeta.
    expect(
      tester.getSemantics(ayuda).label,
      contains('Edítala desde el Calendario'),
    );
  });

  pruebaDeVista('las tarjetas editables y las terminadas no llevan la ayuda '
      '«Edítala desde el Calendario»', (tester) async {
    await _montar(tester);
    expect(find.text('Edítala desde el Calendario'), findsNothing);
  });

  pruebaDeVista('la ayuda «Edítala desde el Calendario» cabe a 360 dp con la '
      'letra al 130 %', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _montar(
      tester,
      tamano: const Size(360, 1400),
      preparar: (r) {
        r.anadirRecurrente(
          'ultima',
          'Informe final',
          tipo: RecurrenceType.weekly,
          dias: const [1],
          desde: LocalDate(2026, 11, 2),
          hasta: LocalDate(2026, 12, 7),
          hora: 600,
        );
        r.excepciones.add(
          EngineException(
            taskId: 'ultima',
            occurrenceDate: LocalDate(2026, 12, 7),
            kind: ExceptionKind.move,
            newDate: LocalDate(2026, 12, 10),
          ),
        );
      },
    );
    expect(tester.takeException(), isNull);
    final ayuda = find.text('Edítala desde el Calendario');
    expect(ayuda, findsOneWidget);
    final caja = tester.getRect(ayuda);
    final proxima = tester.getRect(find.textContaining('Próxima'));
    expect(caja.top, greaterThanOrEqualTo(proxima.bottom));
    expect(caja.right, lessThanOrEqualTo(360));
  });

  pruebaDeVista('el + abre una tarea nueva que se repite', (tester) async {
    final (_, aperturas) = await _montar(tester);
    await tester.tap(find.byKey(const Key('plantillas-nueva-tarea')));
    await tester.pumpAndSettle();
    final v = aperturas.nueva.single! as TaskValues;
    expect(v.recurrenceType, RecurrenceType.daily);
    expect(v.recurrenceStartDate, hoyLamina);
  });

  pruebaDeVista('con la letra al 130 % a 360 dp no desborda', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _montar(tester, tamano: const Size(360, 1400));
    expect(tester.takeException(), isNull);
  });

  pruebaDeVista('el atajo del Calendario en amplio dice cuántas hay (US7-4)', (
    tester,
  ) async {
    await montarVista(
      tester,
      pantalla: const CalendarScreen(),
      tamano: const Size(1280, 900),
      reloj: _reloj,
      grupos: gruposLamina,
      preparar: laminaPlantillas,
    );
    expect(find.text('4 tareas que se repiten'), findsOneWidget);
  });
}

/// Tarea mínima para los textos puros.
class LocalTaskFake {
  const LocalTaskFake({this.startTime, this.durationMinutes});
  final int? startTime;
  final int? durationMinutes;
  LocalTask get tarea => LocalTask(
    id: 't',
    title: 't',
    startTime: startTime,
    durationMinutes: durationMinutes,
  );
}
