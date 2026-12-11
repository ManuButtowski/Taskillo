import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/schedule/schedule_providers.dart';
import 'package:taskillo/features/tasks/task_actions.dart';
import 'package:taskillo/features/tasks/task_tile.dart';
import 'package:taskillo/shared/ui/app_icons.dart';
import 'package:taskillo/shared/ui/group_chip.dart';
import 'package:taskillo/sync/outbox.dart';

import '../../support/fake_tasks_repo.dart';

final hoy = hoyDePrueba;

Occurrence _occ({
  String id = 't1',
  int? hora,
  int? duracion,
  LocalDate? fecha,
  bool movida = false,
}) {
  final d = fecha ?? hoy;
  LocalDate? fin;
  int? horaFin;
  if (hora != null && duracion != null) {
    final total = hora + duracion;
    fin = d.addDays(total ~/ 1440);
    horaFin = total % 1440;
  }
  return Occurrence(
    taskId: id,
    occurrenceDate: d,
    date: d,
    startTime: hora,
    durationMinutes: duracion,
    endDate: fin,
    endTime: horaFin,
    moved: movida,
    done: false,
    groupId: null,
  );
}

final _trabajo = grupoDePrueba('g1', 'Trabajo');

/// Monta una sola fila, sin repositorio, con los ids "Sin subir" dados.
Future<void> _fila(
  WidgetTester tester,
  TaskTile fila, {
  Set<String> sinSubir = const {},
  ThemeData? tema,
  double ancho = 400,
  double escala = 1,
}) async {
  tester.view.physicalSize = Size(ancho, 300);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        pendingTaskIdsProvider.overrideWith((_) => Stream.value(sinSubir)),
      ],
      child: MaterialApp(
        theme: tema ?? temaClaro(),
        home: MediaQuery(
          data: MediaQueryData(
            size: Size(ancho, 300),
            textScaler: TextScaler.linear(escala),
          ),
          child: Scaffold(body: ListView(children: [fila])),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

TaskTile _tile(
  LocalTask t, {
  Occurrence? occ,
  LocalTaskGroup? grupo,
  bool done = false,
  bool showNoGroup = false,
}) => TaskTile(
  task: t,
  occurrence: occ,
  done: done,
  grupo: grupo,
  hoy: hoy,
  showNoGroup: showNoGroup,
  onToggle: () {},
  acciones: AccionesDeTarea(onEditar: () {}, onBorrar: () {}),
);

/// Lista del día de prueba con las acciones reales (`TaskActions`).
class _Lista extends ConsumerWidget {
  const _Lista();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(dayOccurrencesProvider(hoy)).value ?? const [];
    final acc = TaskActions.of(context, ref.read);
    return Scaffold(
      body: ListView(
        children: [
          for (final o in l)
            TaskTile(
              key: ValueKey(o.task.id),
              task: o.task,
              occurrence: o.occurrence,
              done: o.occurrence.done,
              hoy: hoy,
              onToggle: () => acc.alternarHecha(
                o.task,
                hecha: o.occurrence.done,
                ocurrencia: o.task.recurrenceType == null
                    ? null
                    : o.occurrence.occurrenceDate,
              ),
              acciones: acc.acciones(
                o.task,
                ocurrencia: o.task.recurrenceType == null
                    ? null
                    : o.occurrence.occurrenceDate,
                occ: o.occurrence,
                editar: acc.editar,
              ),
            ),
        ],
      ),
    );
  }
}

void main() {
  const tarea = LocalTask(id: 't1', title: 'Revisar API del backend');

  group('horario', () {
    testWidgets('con duración: "09:00 – 11:00"', (tester) async {
      await _fila(tester, _tile(tarea, occ: _occ(hora: 540, duracion: 120)));
      expect(find.text('09:00 – 11:00'), findsOneWidget);
    });

    testWidgets('sin duración: "11:15"', (tester) async {
      await _fila(tester, _tile(tarea, occ: _occ(hora: 675)));
      expect(find.text('11:15'), findsOneWidget);
    });

    testWidgets('sin hora: "Sin hora"', (tester) async {
      await _fila(tester, _tile(tarea, occ: _occ()));
      expect(find.text('Sin hora'), findsOneWidget);
    });

    testWidgets('cruza la medianoche: "23:00 – 01:00" y su nota', (
      tester,
    ) async {
      await _fila(tester, _tile(tarea, occ: _occ(hora: 1380, duracion: 120)));
      expect(find.text('23:00 – 01:00'), findsOneWidget);
      expect(find.text('termina al día siguiente'), findsOneWidget);
    });

    testWidgets('en "Sin fecha" (sin ocurrencia) no hay horario', (
      tester,
    ) async {
      await _fila(tester, _tile(tarea));
      expect(find.text('Sin hora'), findsNothing);
    });
  });

  group('grupo e iconos', () {
    testWidgets('con grupo: su etiqueta', (tester) async {
      await _fila(tester, _tile(tarea, occ: _occ(hora: 540), grupo: _trabajo));
      expect(find.byType(GroupChip), findsOneWidget);
      expect(find.text('Trabajo'), findsOneWidget);
    });

    testWidgets('sin grupo: sin etiqueta; con showNoGroup, "Sin grupo"', (
      tester,
    ) async {
      await _fila(tester, _tile(tarea, occ: _occ(hora: 540)));
      expect(find.byType(GroupChip), findsNothing);
      expect(find.text('Sin grupo'), findsNothing);

      await _fila(tester, _tile(tarea, showNoGroup: true));
      expect(find.text('Sin grupo'), findsOneWidget);
    });

    testWidgets('recurrente con alarma: iconos de repetición y alarma', (
      tester,
    ) async {
      await _fila(
        tester,
        _tile(
          const LocalTask(
            id: 't1',
            title: 'Rutina',
            recurrenceType: 'DAILY',
            recurrenceStartDate: '2027-03-01',
            alarmOffsetMinutes: 15,
          ),
          occ: _occ(hora: 540),
        ),
      );
      expect(find.byIcon(AppIcons.repeats), findsOneWidget);
      expect(find.byIcon(AppIcons.alarm), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Se repite')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Con alarma')), findsOneWidget);
    });

    testWidgets('puntual sin alarma: ningún icono', (tester) async {
      await _fila(tester, _tile(tarea, occ: _occ(hora: 540)));
      expect(find.byIcon(AppIcons.repeats), findsNothing);
      expect(find.byIcon(AppIcons.alarm), findsNothing);
    });

    testWidgets('hecha: título tachado y atenuado', (tester) async {
      await _fila(tester, _tile(tarea, occ: _occ(hora: 540), done: true));
      final texto = tester.widget<Text>(find.text(tarea.title));
      expect(texto.style!.decoration, TextDecoration.lineThrough);
      expect(texto.style!.color, temaClaro().colorScheme.onSurfaceVariant);
    });
  });

  group('"Sin subir" (FR-021)', () {
    testWidgets('sale si la tarea tiene cambios en la cola', (tester) async {
      await _fila(
        tester,
        _tile(tarea, occ: _occ(hora: 540), grupo: _trabajo),
        sinSubir: {'t1'},
      );
      expect(find.text('Sin subir'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Sin subir')), findsOneWidget);
    });

    testWidgets('no sale si los cambios son de otra tarea', (tester) async {
      await _fila(tester, _tile(tarea, occ: _occ()), sinSubir: {'otra'});
      expect(find.text('Sin subir'), findsNothing);
    });

    for (final (nombre, tema) in [
      ('claro', temaClaro()),
      ('oscuro', temaOscuro()),
    ]) {
      testWidgets('en warningText y con contraste AA en $nombre', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await _fila(
          tester,
          _tile(tarea, occ: _occ(hora: 540), grupo: _trabajo),
          sinSubir: {'t1'},
          tema: tema,
        );
        final texto = tester.widget<Text>(find.text('Sin subir'));
        expect(texto.style!.color, tema.extension<AppTokens>()!.warningText);
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        handle.dispose();
      });
    }
  });

  group('menú y acciones', () {
    pruebaDeVista('puntual: Editar y Borrar, sin "Saltar esta vez"', (
      tester,
    ) async {
      await montarVista(
        tester,
        pantalla: const _Lista(),
        preparar: (r) => r.anadir('p', 'Puntual', fecha: hoy, hora: 600),
      );
      await tester.tap(find.byTooltip('Acciones de «Puntual»'));
      await tester.pumpAndSettle();
      expect(find.text('Editar'), findsOneWidget);
      expect(find.text('Borrar'), findsOneWidget);
      expect(find.text('Saltar esta vez'), findsNothing);
    });

    pruebaDeVista('recurrente: "Saltar esta vez" con "Ocurrencia saltada."', (
      tester,
    ) async {
      final (repo, _) = await montarVista(
        tester,
        pantalla: const _Lista(),
        preparar: (r) => r.anadir('d', 'Vitaminas', diaria: true),
      );
      await tester.tap(find.byTooltip('Acciones de «Vitaminas»'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Saltar esta vez'));
      await tester.pumpAndSettle();
      expect(repo.excepciones.single.occurrenceDate, hoy);
      expect(find.text('Ocurrencia saltada.'), findsOneWidget);
    });

    pruebaDeVista('mantener pulsada la fila abre el mismo menú', (
      tester,
    ) async {
      await montarVista(
        tester,
        pantalla: const _Lista(),
        preparar: (r) => r.anadir('p', 'Puntual', fecha: hoy, hora: 600),
      );
      await tester.longPress(find.text('Puntual'));
      await tester.pumpAndSettle();
      expect(find.text('Borrar'), findsOneWidget);
    });

    pruebaDeVista('Borrar en rojo', (tester) async {
      await montarVista(
        tester,
        pantalla: const _Lista(),
        tema: temaClaro(),
        preparar: (r) => r.anadir('p', 'Puntual', fecha: hoy, hora: 600),
      );
      await tester.tap(find.byTooltip('Acciones de «Puntual»'));
      await tester.pumpAndSettle();
      final texto = tester.widget<Text>(find.text('Borrar'));
      expect(texto.style!.color, temaClaro().colorScheme.error);
    });

    pruebaDeVista('borrar y deshacer dentro de 6 s: no se borra', (
      tester,
    ) async {
      final (repo, _) = await montarVista(
        tester,
        pantalla: const _Lista(),
        preparar: (r) => r.anadir('p', 'Puntual', fecha: hoy, hora: 600),
      );
      await tester.tap(find.byTooltip('Acciones de «Puntual»'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Borrar'));
      await tester.pumpAndSettle();
      expect(find.text('Tarea borrada.'), findsOneWidget);
      expect(find.text('Puntual'), findsNothing);

      await tester.pump(const Duration(seconds: 5));
      await tester.tap(find.text('Deshacer'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 7));
      expect(repo.borrados, isEmpty);
      expect(find.text('Puntual'), findsOneWidget);
    });

    pruebaDeVista('borrar sin deshacer: se escribe a los 6 s', (tester) async {
      final (repo, _) = await montarVista(
        tester,
        pantalla: const _Lista(),
        preparar: (r) => r.anadir('p', 'Puntual', fecha: hoy, hora: 600),
      );
      await tester.tap(find.byTooltip('Acciones de «Puntual»'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Borrar'));
      await tester.pumpAndSettle();
      expect(repo.borrados, isEmpty);
      await tester.pump(const Duration(seconds: 7));
      await tester.pumpAndSettle();
      expect(repo.borrados, ['p']);
    });

    // Guardia (QA del bloque 3, hallazgo 1): con `material_ui` un SnackBar con
    // acción persiste salvo `persist: false`; los avisos con "Deshacer" deben
    // cerrarse solos a los 6 s (FR-011).
    pruebaDeVista('"Ocurrencia saltada." se cierra sola a los 6 s', (
      tester,
    ) async {
      await montarVista(
        tester,
        pantalla: const _Lista(),
        preparar: (r) => r.anadir('d', 'Vitaminas', diaria: true),
      );
      await tester.tap(find.byTooltip('Acciones de «Vitaminas»'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Saltar esta vez'));
      await tester.pumpAndSettle();
      expect(find.text('Ocurrencia saltada.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 7));
      await tester.pumpAndSettle();
      expect(find.text('Ocurrencia saltada.'), findsNothing);
      expect(find.text('Deshacer'), findsNothing);
    });

    pruebaDeVista('"Tarea borrada." se cierra sola y ya no ofrece "Deshacer"', (
      tester,
    ) async {
      final (repo, _) = await montarVista(
        tester,
        pantalla: const _Lista(),
        preparar: (r) => r.anadir('p', 'Puntual', fecha: hoy, hora: 600),
      );
      await tester.tap(find.byTooltip('Acciones de «Puntual»'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Borrar'));
      await tester.pumpAndSettle();
      expect(find.text('Tarea borrada.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 7));
      await tester.pumpAndSettle();
      expect(repo.borrados, ['p']);
      expect(find.text('Tarea borrada.'), findsNothing);
      expect(find.text('Deshacer'), findsNothing);
    });

    pruebaDeVista('la casilla completa con un toque', (tester) async {
      final (repo, _) = await montarVista(
        tester,
        pantalla: const _Lista(),
        preparar: (r) => r.anadir('p', 'Puntual', fecha: hoy, hora: 600),
      );
      await tester.tap(find.bySemanticsLabel('Completar «Puntual»'));
      await tester.pumpAndSettle();
      expect(repo.completados.single.taskId, 'p');
    });
  });

  testWidgets('letra al 130 % a 360 dp: ni horario ni etiqueta se cortan', (
    tester,
  ) async {
    await _fila(
      tester,
      _tile(
        LocalTask(
          id: 't1',
          title: 'Una tarea con un título bastante largo ' * 2,
          alarmOffsetMinutes: 15,
          recurrenceType: 'DAILY',
          recurrenceStartDate: '2027-03-01',
        ),
        occ: _occ(hora: 540, duracion: 120),
        grupo: grupoDePrueba('g', 'Proyecto de la comunidad'),
      ),
      sinSubir: {'t1'},
      ancho: 360,
      escala: 1.3,
    );
    expect(tester.takeException(), isNull);
    for (final t in [
      '09:00 – 11:00',
      'Proyecto de la comunidad',
      'Sin subir',
    ]) {
      final r = tester.getRect(find.text(t));
      expect(r.right, lessThanOrEqualTo(360), reason: t);
      // Una sola línea a su ancho natural: no hay corte ni puntos suspensivos.
      final p = tester.renderObject<RenderParagraph>(find.text(t));
      expect(p.didExceedMaxLines, isFalse, reason: t);
    }
  });
}
