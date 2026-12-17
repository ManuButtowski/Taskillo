// Copa en la fila, la ficha y el total del día (spec 007, T009; research R12 y data-model.md,
// "Estado de una copa").
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/schedule/calendar_screen.dart';
import 'package:taskillo/features/tasks/cup_marks.dart';
import 'package:taskillo/features/tasks/task_tile.dart';
import 'package:taskillo/sync/outbox.dart';

import '../../support/fake_tasks_repo.dart';

final hoy = hoyDePrueba; // miércoles 10-3-2027

int _utc(int hora, [LocalDate? dia]) {
  final d = dia ?? hoy;
  return DateTime.utc(d.year, d.month, d.day, hora).millisecondsSinceEpoch;
}

LocalTaskCompletion _completado(
  String id,
  String taskId, {
  required int completedAt,
  int? points,
  String? cupDate = '2027-03-10',
  String occurrenceDate = '2027-03-10',
}) => LocalTaskCompletion(
  id: id,
  taskId: taskId,
  occurrenceDate: occurrenceDate,
  completedAt: completedAt,
  pointsAwarded: points,
  cupDate: cupDate,
  hasPhoto: false,
  publishPending: false,
);

Occurrence _occ(String taskId, {LocalDate? fecha, bool done = true}) =>
    Occurrence(
      taskId: taskId,
      occurrenceDate: fecha ?? hoy,
      date: fecha ?? hoy,
      startTime: null,
      durationMinutes: null,
      endDate: null,
      endTime: null,
      moved: false,
      done: done,
      groupId: null,
    );

/// Hoy con tope 2: "a" confirmada (8:00), "b" provisional (9:00) y "c" sin
/// copa por el tope (10:00). La estimación del día da 2 copas: a y b.
final _hoyConTope = [
  _completado('ca', 'a', completedAt: _utc(8), points: 1),
  _completado('cb', 'b', completedAt: _utc(9)),
  _completado('cc', 'c', completedAt: _utc(10), points: 0),
];

void main() {
  group('CupMarks', () {
    test('confirmada, provisional estimada y sin copa por el tope', () {
      final m = CupMarks.from(_hoyConTope, cap: 2, timeZone: 'Europe/Madrid');
      expect(m.forOccurrence(const LocalTask(id: 'a', title: 'A'), null), (
        cup: true,
        provisional: false,
      ));
      expect(m.forOccurrence(const LocalTask(id: 'b', title: 'B'), null), (
        cup: true,
        provisional: true,
      ));
      expect(m.forOccurrence(const LocalTask(id: 'c', title: 'C'), null), (
        cup: false,
        provisional: false,
      ));
      expect(m.dayTotal(hoy), (cups: 2, provisional: true));
    });

    test('una provisional por encima del tope estimado no vale copa', () {
      final m = CupMarks.from([
        _completado('c1', 'a', completedAt: _utc(8), points: 1),
        _completado('c2', 'b', completedAt: _utc(9)),
      ], cap: 1, timeZone: 'Europe/Madrid');
      expect(m.forOccurrence(const LocalTask(id: 'b', title: 'B'), null), (
        cup: false,
        provisional: true,
      ));
      expect(m.dayTotal(hoy), (cups: 1, provisional: true));
    });

    test('desmarcar con copa en el tope: el día queda pendiente y estimado', () {
      // Tope 3: tras desmarcar dos con copa quedan una con copa y dos sin ella.
      final m = CupMarks.from([
        _completado('c3', 'c', completedAt: _utc(10), points: 1),
        _completado('c4', 'd', completedAt: _utc(11), points: 0),
        _completado('c5', 'e', completedAt: _utc(12), points: 0),
      ], cap: 3, timeZone: 'Europe/Madrid');
      // La regla da min(3, 3) = 3 copas; lo confirmado solo suma 1.
      expect(m.dayTotal(hoy), (cups: 3, provisional: true));
      expect(m.forOccurrence(const LocalTask(id: 'd', title: 'D'), null), (
        cup: true,
        provisional: true,
      ));
      expect(m.forOccurrence(const LocalTask(id: 'c', title: 'C'), null), (
        cup: true,
        provisional: false,
      ));
    });

    test('un día sin provisionales suma lo que dijo el servidor', () {
      final m = CupMarks.from([
        _completado('c1', 'a', completedAt: _utc(8), points: 1),
        _completado('c2', 'b', completedAt: _utc(9), points: 0),
      ], cap: 1, timeZone: 'Europe/Madrid');
      expect(m.dayTotal(hoy), (cups: 1, provisional: false));
      expect(m.dayTotal(hoy.addDays(1)), (cups: 0, provisional: false));
    });

    test('el total es del día de copas, no del de la ocurrencia', () {
      final m = CupMarks.from([
        _completado(
          'c1',
          'a',
          completedAt: _utc(8),
          points: 1,
          occurrenceDate: '2027-03-01',
        ),
      ], cap: 20, timeZone: 'Europe/Madrid');
      expect(m.dayTotal(hoy).cups, 1);
      expect(m.dayTotal(LocalDate(2027, 3, 1)).cups, 0);
    });

    test('en una recurrente, la copa es la de su fecha original', () {
      const diaria = LocalTask(id: 'r', title: 'R', recurrenceType: 'DAILY');
      final m = CupMarks.from([
        _completado(
          'c1',
          'r',
          completedAt: _utc(8),
          points: 1,
          occurrenceDate: '2027-03-09',
        ),
      ], cap: 20, timeZone: 'Europe/Madrid');
      expect(m.forOccurrence(diaria, _occ('r', fecha: LocalDate(2027, 3, 9))), (
        cup: true,
        provisional: false,
      ));
      expect(m.forOccurrence(diaria, _occ('r')), isNull);
      expect(m.forOccurrence(diaria, null), isNull);
    });

    test('sin día de copas (base recién migrada) usa el de su hora en la zona '
        'del perfil', () {
      final m = CupMarks.from([
        // 23:30 UTC del 9 = 00:30 del 10 en Madrid.
        _completado(
          'c1',
          'a',
          completedAt: DateTime.utc(2027, 3, 9, 23, 30).millisecondsSinceEpoch,
          cupDate: null,
        ),
      ], cap: 20, timeZone: 'Europe/Madrid');
      expect(m.dayTotal(hoy), (cups: 1, provisional: true));
    });
  });

  group('fila', () {
    Future<void> fila(
      WidgetTester tester, {
      required bool done,
      CupMark? copa,
    }) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            pendingTaskIdsProvider.overrideWith((_) => Stream.value({})),
          ],
          child: MaterialApp(
            theme: temaClaro(),
            home: Scaffold(
              body: TaskTile(
                task: const LocalTask(id: 'a', title: 'Reunión'),
                occurrence: _occ('a', done: done),
                done: done,
                copa: copa,
                onToggle: () {},
                acciones: AccionesDeTarea(onBorrar: () {}),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    final conseguida = find.byKey(const Key('copa-conseguida'));
    final pendiente = find.byKey(const Key('copa-pendiente'));

    testWidgets('confirmada: trofeo relleno con su etiqueta', (tester) async {
      final semantica = tester.ensureSemantics();
      await fila(tester, done: true, copa: (cup: true, provisional: false));
      expect(conseguida, findsOneWidget);
      expect(tester.widget<Icon>(conseguida).fill, 1);
      expect(find.bySemanticsLabel(RegExp('Copa conseguida')), findsOneWidget);
      expect(pendiente, findsNothing);
      semantica.dispose();
    });

    testWidgets('provisional: contorno y "pendiente"', (tester) async {
      final semantica = tester.ensureSemantics();
      await fila(tester, done: true, copa: (cup: true, provisional: true));
      expect(pendiente, findsOneWidget);
      expect(find.text('pendiente'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('Copa pendiente de confirmar')),
        findsOneWidget,
      );
      expect(conseguida, findsNothing);
      semantica.dispose();
    });

    testWidgets('sin copa por el tope, o sin completar: nada', (tester) async {
      await fila(tester, done: true, copa: (cup: false, provisional: false));
      expect(conseguida, findsNothing);
      expect(pendiente, findsNothing);

      await fila(tester, done: false, copa: (cup: true, provisional: false));
      expect(conseguida, findsNothing);
      expect(pendiente, findsNothing);
    });
  });

  group('lista del día y ficha', () {
    void preparar(FakeTasksRepo r) {
      for (final (id, titulo) in [
        ('a', 'Reunión'),
        ('b', 'Llamar'),
        ('c', 'Comprar'),
      ]) {
        r.anadir(id, titulo, fecha: hoy);
        r.completados.add(EngineCompletion(taskId: id, occurrenceDate: hoy));
      }
    }

    Future<void> montar(
      WidgetTester tester, {
      double ancho = 400,
      List<LocalTaskCompletion>? filas,
    }) => montarVista(
      tester,
      pantalla: const CalendarScreen(),
      tamano: Size(ancho, 1200),
      preparar: preparar,
      overrides: [
        cupMarksProvider.overrideWith(
          (_) => Stream.value(
            CupMarks.from(
              filas ?? _hoyConTope,
              cap: 2,
              timeZone: 'Europe/Madrid',
            ),
          ),
        ),
      ],
    );

    Finder enFila(String titulo, Key clave) => find.descendant(
      of: find.widgetWithText(TaskTile, titulo),
      matching: find.byKey(clave),
    );

    pruebaDeVista('cada fila muestra su estado y la cabecera "N copas"', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      await montar(tester);
      expect(enFila('Reunión', const Key('copa-conseguida')), findsOneWidget);
      expect(enFila('Llamar', const Key('copa-pendiente')), findsOneWidget);
      expect(enFila('Comprar', const Key('copa-conseguida')), findsNothing);
      expect(enFila('Comprar', const Key('copa-pendiente')), findsNothing);

      final total = find.byKey(const Key('copas-del-dia'));
      expect(total, findsOneWidget);
      expect(
        find.descendant(of: total, matching: find.text('2 copas · pendiente')),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(
          RegExp('2 copas ganadas este día, pendiente de confirmar'),
        ),
        findsOneWidget,
      );
      semantica.dispose();
    });

    pruebaDeVista('sin provisionales: "1 copa" con el trofeo relleno', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      await montar(
        tester,
        filas: [_completado('ca', 'a', completedAt: _utc(8), points: 1)],
      );
      final total = find.byKey(const Key('copas-del-dia'));
      expect(
        find.descendant(of: total, matching: find.text('1 copa')),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel(RegExp('1 copa ganada este día')), findsOneWidget);
      final icono = tester.widget<Icon>(
        find.descendant(of: total, matching: find.byType(Icon)),
      );
      expect(icono.fill, 1);
      semantica.dispose();
    });

    pruebaDeVista('un día sin copas no muestra el total', (tester) async {
      await montar(tester, filas: const []);
      expect(find.byKey(const Key('copas-del-dia')), findsNothing);
    });

    pruebaDeVista('en amplio el total va junto al recuento', (tester) async {
      await montar(tester, ancho: 1280);
      expect(find.byKey(const Key('calendario-recuento')), findsOneWidget);
      expect(find.text('2 copas · pendiente'), findsOneWidget);
    });

    for (final (titulo, texto, sub) in [
      ('Reunión', 'Copa conseguida', null),
      ('Llamar', 'Copa pendiente de confirmar', null),
      ('Comprar', 'Sin copa: tope diario alcanzado', null),
    ]) {
      pruebaDeVista('la ficha de «$titulo» dice "$texto"', (tester) async {
        await montar(tester);
        await tester.tap(find.text(titulo));
        await tester.pumpAndSettle();
        final copa = find.byKey(const Key('detalle-copa'));
        expect(
          find.descendant(of: copa, matching: find.text(texto)),
          findsOneWidget,
        );
        if (sub != null) {
          expect(
            find.descendant(of: copa, matching: find.text(sub)),
            findsOneWidget,
          );
        }
      });
    }

    pruebaDeVista('sin copa y aún sin confirmar: la ficha lo dice', (
      tester,
    ) async {
      await montar(
        tester,
        filas: [
          _completado('ca', 'a', completedAt: _utc(8), points: 1),
          _completado('cb', 'b', completedAt: _utc(9), points: 1),
          _completado('cc', 'c', completedAt: _utc(10)),
        ],
      );
      expect(find.text('2 copas · pendiente'), findsOneWidget);
      await tester.tap(find.text('Comprar'));
      await tester.pumpAndSettle();
      final copa = find.byKey(const Key('detalle-copa'));
      expect(
        find.descendant(
          of: copa,
          matching: find.text('Sin copa: tope diario alcanzado'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: copa, matching: find.text('Pendiente de confirmar')),
        findsOneWidget,
      );
    });

    pruebaDeVista('una tarea sin completar no tiene línea de copa en la ficha', (
      tester,
    ) async {
      await montarVista(
        tester,
        pantalla: const CalendarScreen(),
        tamano: const Size(400, 1200),
        preparar: (r) => r.anadir('p', 'Pendiente', fecha: hoy),
      );
      await tester.tap(find.text('Pendiente'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('detalle-copa')), findsNothing);
    });
  });
}
