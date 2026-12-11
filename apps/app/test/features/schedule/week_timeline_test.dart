// T018: Cuadrante semanal (FR-013, FR-014, research R11; láminas 8 y 13).
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/theme.dart' show contrasteWcag;
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/schedule/day_screen.dart';
import 'package:taskillo/features/schedule/day_timeline.dart';
import 'package:taskillo/features/schedule/schedule_providers.dart';
import 'package:taskillo/features/schedule/week_timeline.dart';
import 'package:taskillo/features/tasks/edit_scope_dialog.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';

import '../../goldens/laminas.dart';
import '../../support/fake_tasks_repo.dart';

final _hoy = hoyLamina; // miércoles 9 de diciembre de 2026
final _lunes = LocalDate(2026, 12, 7);
LocalDate _d(int i) => _lunes.addDays(i);

/// 10:15 en Madrid.
DateTime _reloj() => DateTime.utc(2026, 12, 9, 9, 15);

/// Registra los rangos que se piden al motor.
class _RepoQueMideRangos extends FakeTasksRepo {
  final rangos = <DateRange>[];

  @override
  Stream<List<TaskOccurrence>> watchOccurrences(
    DateRange range, {
    RangeMode mode = RangeMode.belongs,
  }) {
    rangos.add(range);
    return super.watchOccurrences(range, mode: mode);
  }
}

Future<(FakeTasksRepo, AperturasDeFormulario)> _montar(
  WidgetTester tester, {
  void Function(FakeTasksRepo)? preparar,
  Size tamano = const Size(1280, 1000),
  FakeTasksRepo? repositorio,
}) async {
  final r = await montarVista(
    tester,
    pantalla: const DayScreen(),
    preparar: preparar ?? laminaTrece,
    grupos: gruposLamina,
    reloj: _reloj,
    tamano: tamano,
    repositorio: repositorio,
  );
  _contenedor(tester).read(scheduleModeProvider.notifier).set(ScheduleMode.week);
  await tester.pumpAndSettle();
  return r;
}

ProviderContainer _contenedor(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(DayScreen)));

Rect _rect(WidgetTester tester, String clave) =>
    tester.getRect(find.byKey(Key(clave)));

/// Posición global del día [dia] (0-6, centro de su columna) a las [hora] horas.
Offset _en(WidgetTester tester, int dia, double hora) {
  final eje = tester.getRect(find.byKey(const Key('semana-eje')));
  final columna = (eje.width - anchoDeHoras) / 7;
  return Offset(
    eje.left + anchoDeHoras + (dia + 0.5) * columna,
    eje.top + hora * alturaDeHora,
  );
}

/// Arrastra la tarjeta sin hora [id] (pulsación larga, como en Android) hasta [destino].
Future<void> _arrastrar(
  WidgetTester tester,
  String id,
  Offset Function() destino,
) async {
  final gesto = await tester.startGesture(
    tester.getCenter(find.byKey(Key('sinhora-$id'))),
  );
  await tester.pump(const Duration(milliseconds: 600));
  // El puntero queda en el ancla del feedback: se compensa para soltar en [destino].
  await gesto.moveTo(destino() - const Offset(10, 0));
  await gesto.moveTo(destino());
  await tester.pump();
  await gesto.up();
  await tester.pumpAndSettle();
}

void main() {
  group('periodo', () {
    test('"7 – 13 de diciembre", cruces de mes y de año y año ajeno', () {
      List<LocalDate> semana(LocalDate l) => [
        for (var i = 0; i < 7; i++) l.addDays(i),
      ];
      expect(textoDePeriodoSemana(semana(_lunes), _hoy), '7 – 13 de diciembre');
      expect(
        textoDePeriodoSemana(semana(_lunes), _hoy, conAnio: true),
        '7 – 13 de diciembre de 2026',
      );
      expect(
        textoDePeriodoSemana(semana(LocalDate(2026, 11, 30)), _hoy),
        '30 de noviembre – 6 de diciembre',
      );
      expect(
        textoDePeriodoSemana(semana(LocalDate(2026, 12, 28)), _hoy),
        '28 de diciembre de 2026 – 3 de enero de 2027',
      );
      expect(
        textoDePeriodoSemana(semana(LocalDate(2027, 3, 22)), _hoy),
        '22 – 28 de marzo de 2027',
      );
    });
  });

  group('semana (lámina 13)', () {
    pruebaDeVista('siete días con los bloques de la lámina y hoy resaltado', (
      tester,
    ) async {
      await _montar(tester);
      for (var i = 0; i < 7; i++) {
        expect(find.byKey(Key('semana-dia-${_d(i)}')), findsOneWidget);
      }
      expect(find.text('Miércoles 9'), findsOneWidget);
      expect(find.byKey(const Key('semana-columna-hoy')), findsOneWidget);
      // "Revisar API del backend" de lunes a viernes, no el fin de semana.
      for (var i = 0; i < 5; i++) {
        expect(find.byKey(Key('bloque-b-${_d(i)}')), findsOneWidget);
      }
      expect(find.byKey(Key('bloque-b-${_d(5)}')), findsNothing);
      expect(find.byKey(Key('bloque-b-${_d(6)}')), findsNothing);
      for (final (id, dia) in [
        ('e1', 0),
        ('f', 1),
        ('e', 2),
        ('g', 2),
        ('h', 3),
        ('e5', 4),
        ('i', 5),
      ]) {
        expect(find.byKey(Key('bloque-$id-${_d(dia)}')), findsOneWidget);
      }
      // Mismo alto que en el día: 16:00-17:00 son 56 dp.
      final dentista = _rect(tester, 'bloque-h-${_d(3)}');
      expect(dentista.height, closeTo(alturaDeHora - 2, 1));
      // El jueves está a la derecha del miércoles.
      expect(
        dentista.left,
        greaterThan(_rect(tester, 'bloque-g-${_d(2)}').right - 1),
      );
      expect(find.text('7 – 13 de diciembre de 2026'), findsOneWidget);
      expect(find.byKey(const Key('linea-ahora')), findsOneWidget);
    });

    pruebaDeVista('una sola consulta al motor, del lunes al domingo', (
      tester,
    ) async {
      final repo = _RepoQueMideRangos();
      await _montar(tester, repositorio: repo);
      repo.rangos.clear();
      await tester.tap(find.byKey(const Key('cuadrante-siguiente')));
      await tester.pumpAndSettle();
      final semanales = repo.rangos.where((r) => r.from != r.to).toList();
      expect(semanales, hasLength(1));
      expect(semanales.single.from, _d(7));
      expect(semanales.single.to, _d(13));
      // Lo único fuera de la semana es el día elegido (bandeja "Sin hora").
      for (final r in repo.rangos) {
        expect(
          r.from.compareTo(_d(7)) >= 0 && r.to.compareTo(_d(13)) <= 0 ||
              r.from == r.to,
          isTrue,
        );
      }
    });

    pruebaDeVista('solapes lado a lado en su día', (tester) async {
      await _montar(tester);
      final api = _rect(tester, 'bloque-b-${_d(2)}');
      final llamada = _rect(tester, 'bloque-c-${_d(2)}');
      expect(api.width, closeTo(llamada.width, 1));
      expect(api.right, lessThanOrEqualTo(llamada.left + 1));
      // El lunes, sin solape, el mismo bloque ocupa la columna entera.
      expect(_rect(tester, 'bloque-b-${_d(0)}').width, greaterThan(api.width));
    });

    pruebaDeVista('23:00-01:00 sale el jueves y el viernes', (tester) async {
      await _montar(
        tester,
        preparar: (r) =>
            r.anadir('n', 'Noche', fecha: _d(3), hora: 23 * 60, duracion: 120),
      );
      final jueves = _rect(tester, 'bloque-n-${_d(3)}');
      final viernes = _rect(tester, 'bloque-n-${_d(4)}');
      expect(viernes.left, greaterThan(jueves.left));
      final eje = tester.getRect(find.byKey(const Key('semana-eje')));
      expect(jueves.top - eje.top, closeTo(23 * alturaDeHora, 1));
      expect(viernes.top - eje.top, closeTo(0, 1));
      expect(find.byKey(Key('bloque-n-${_d(5)}')), findsNothing);
    });

    pruebaDeVista('en amplio los títulos largos se cortan con "…"', (
      tester,
    ) async {
      const largo =
          'Preparar la presentación trimestral para el comité de dirección';
      await _montar(
        tester,
        preparar: (r) =>
            r.anadir('l', largo, fecha: _hoy, hora: 600, duracion: 60),
      );
      final texto = find.descendant(
        of: find.byKey(Key('bloque-l-$_hoy')),
        matching: find.text(largo),
      );
      expect(tester.widget<Text>(texto).overflow, TextOverflow.ellipsis);
      final parrafo = tester.renderObject<RenderParagraph>(texto);
      expect(parrafo.didExceedMaxLines, isTrue);
      expect(tester.takeException(), isNull);
    });

    pruebaDeVista('en compacto solo el icono del grupo, sin título', (
      tester,
    ) async {
      await _montar(tester, tamano: const Size(400, 900));
      expect(find.byKey(Key('bloque-b-${_d(0)}')), findsOneWidget);
      expect(find.byKey(Key('icono-b-${_d(0)}')), findsOneWidget);
      // Hallazgo 2 del QA del bloque 4: el icono usa el color de
      // `coloresDeBloque`, que llega a 3:1 sobre el fondo del bloque.
      final material = tester.widget<Material>(
        find.byKey(Key('bloque-b-${_d(0)}')),
      );
      final icono = tester.widget<Icon>(find.byKey(Key('icono-b-${_d(0)}')));
      expect(
        contrasteWcag(icono.color!, material.color!),
        greaterThanOrEqualTo(3.0),
      );
      expect(find.text('Revisar API del backend'), findsNothing);
      expect(find.text('7 – 13 de diciembre'), findsOneWidget);
      // FR-014: en compacto la bandeja solo sale en modo Día.
      expect(find.byKey(const Key('bandeja-sin-hora')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    pruebaDeVista('tocar un bloque abre su detalle', (tester) async {
      await _montar(tester);
      await tester.tap(find.byKey(Key('bloque-h-${_d(3)}')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('detalle-tarea')), findsOneWidget);
      expect(find.text('Jueves, 10 de diciembre de 2026'), findsOneWidget);
    });

    // QA del bloque 4, leve 5 (T030): la marca sin duración se alcanza con el
    // teclado y se abre con Intro.
    pruebaDeVista('una marca se enfoca y se abre con Intro', (tester) async {
      await _montar(
        tester,
        preparar: (r) => r.anadir('m', 'Llamar', fecha: _d(2), hora: 15 * 60),
      );
      Focus.of(
        tester.element(find.byKey(Key('marca-m-${_d(2)}'))),
      ).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('detalle-tarea')), findsOneWidget);
    });

    pruebaDeVista('el fondo de la semana no es un control sin etiqueta', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      await _montar(tester);
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      semantica.dispose();
    });

    pruebaDeVista('flechas de una semana; Hoy vuelve', (tester) async {
      await _montar(tester);
      final c = _contenedor(tester);
      await tester.tap(find.byKey(const Key('cuadrante-siguiente')));
      await tester.pumpAndSettle();
      expect(c.read(viewedDayProvider), _hoy.addDays(7));
      expect(find.text('14 – 20 de diciembre de 2026'), findsOneWidget);
      expect(find.byKey(const Key('semana-columna-hoy')), findsNothing);
      await tester.tap(find.byKey(const Key('cuadrante-hoy')));
      await tester.pumpAndSettle();
      expect(c.read(viewedDayProvider), _hoy);
    });

    pruebaDeVista('tocar un día de la cabecera lo abre en modo Día', (
      tester,
    ) async {
      await _montar(tester);
      final c = _contenedor(tester);
      await tester.tap(find.byKey(Key('semana-dia-${_d(4)}')));
      await tester.pumpAndSettle();
      expect(c.read(scheduleModeProvider), ScheduleMode.day);
      expect(c.read(viewedDayProvider), _d(4));
    });

    pruebaDeVista('cambiar de modo conserva la hora que se miraba', (
      tester,
    ) async {
      await _montar(tester);
      final scroll = tester.state<ScrollableState>(
        find.descendant(
          of: find.byKey(const Key('cuadrante-scroll')),
          matching: find.byType(Scrollable),
        ),
      );
      scroll.position.jumpTo(10 * alturaDeHora);
      await tester.pump();
      await tester.tap(find.text('Día'));
      await tester.pumpAndSettle();
      final dia = tester.state<ScrollableState>(
        find.descendant(
          of: find.byKey(const Key('cuadrante-scroll')),
          matching: find.byType(Scrollable),
        ),
      );
      expect(dia.position.pixels, closeTo(10 * alturaDeHora, 1));
    });

    pruebaDeVista('pulsar una franja libre crea en ese día y hora', (
      tester,
    ) async {
      final (_, aperturas) = await _montar(tester);
      await tester.tapAt(_en(tester, 6, 12 + 20 / 60));
      await tester.pumpAndSettle();
      final v = aperturas.nueva.single as TaskValues;
      expect(v.scheduledDate, _d(6));
      expect(v.startTime, 12 * 60 + 15);
    });
  });

  group('arrastre desde la bandeja (amplio, FR-014)', () {
    pruebaDeVista('la bandeja está a la izquierda con su ayuda', (
      tester,
    ) async {
      await _montar(tester);
      final bandeja = _rect(tester, 'bandeja-sin-hora');
      expect(bandeja.right, lessThan(tester.getRect(find.byKey(const Key('semana-eje'))).left));
      expect(
        find.text('Arrastra una tarea a una franja para darle hora.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('sinhora-s1')), findsOneWidget);
      expect(find.byKey(const Key('sinhora-s2')), findsOneWidget);
    });

    pruebaDeVista('soltar el jueves a las 16:00 cambia el día y la hora', (
      tester,
    ) async {
      final (repo, _) = await _montar(tester);
      final gesto = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('sinhora-s1'))),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await gesto.moveTo(_en(tester, 3, 16) - const Offset(10, 0));
      await gesto.moveTo(_en(tester, 3, 16));
      await tester.pump();
      // Guía en la columna del jueves con la hora.
      expect(find.byKey(const Key('guia-dia-3')), findsOneWidget);
      expect(find.text('16:00'), findsWidgets);
      await gesto.up();
      await tester.pumpAndSettle();
      final v = repo.actualizados['s1']!;
      expect(v.scheduledDate, _d(3));
      expect(v.startTime, 16 * 60);
      expect(find.byKey(Key('marca-s1-${_d(3)}')), findsOneWidget);
      expect(find.byKey(const Key('sinhora-s1')), findsNothing);
      expect(find.byKey(const Key('guia-hora')), findsNothing);
    });

    pruebaDeVista('una recurrente llevada a otro día pregunta y solo mueve esa',
        (tester) async {
      final (repo, _) = await _montar(
        tester,
        preparar: (r) =>
            r.anadir('d', 'Regar', diaria: true, desde: _d(0)),
      );
      await _arrastrar(tester, 'd', () => _en(tester, 3, 16));
      expect(find.text('¿A cuáles asignar la hora?'), findsOneWidget);
      expect(find.byKey(const Key('alcance-siguientes')), findsNothing);
      expect(
        find.textContaining('Al cambiarla de día solo se mueve esta'),
        findsOneWidget,
      );
      await elegirAlcance(tester, EditScope.soloEsta);
      final m = repo.movidos.single;
      expect((m.fecha, m.destino, m.hora), (_hoy, _d(3), 16 * 60));
      expect(repo.divididos, isEmpty);
    });

    pruebaDeVista('una recurrente en su mismo día ofrece las dos opciones', (
      tester,
    ) async {
      final (repo, _) = await _montar(
        tester,
        preparar: (r) =>
            r.anadir('d', 'Regar', diaria: true, desde: _d(0)),
      );
      await _arrastrar(tester, 'd', () => _en(tester, 2, 16));
      expect(find.byKey(const Key('alcance-siguientes')), findsOneWidget);
      await elegirAlcance(tester, EditScope.estaYSiguientes);
      expect(repo.divididos.single.desde, _hoy);
      expect(repo.divididos.single.valores.startTime, 16 * 60);
    });

    pruebaDeVista('sin arrastrar: tocar la tarea y elegir día y hora', (
      tester,
    ) async {
      final (repo, _) = await _montar(tester);
      await tester.tap(find.byKey(const Key('sinhora-s2')));
      await tester.pumpAndSettle();
      expect(find.text('Elige el día'), findsOneWidget);
      await tester.tap(find.text('11'));
      await tester.pump();
      await tester.tap(find.text('ACEPTAR'));
      await tester.pumpAndSettle();
      expect(find.byType(TimePickerDialog), findsOneWidget);
      await tester.tap(find.text('ACEPTAR'));
      await tester.pumpAndSettle();
      final v = repo.actualizados['s2']!;
      expect(v.scheduledDate, _d(4));
      expect(v.startTime, 9 * 60);
    });

    pruebaDeVista('las hechas siguen sin moverse', (tester) async {
      final (repo, _) = await _montar(
        tester,
        preparar: (r) {
          r.anadir('x', 'Hecha', fecha: _hoy);
          r.completados.add(EngineCompletion(taskId: 'x', occurrenceDate: _hoy));
        },
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('sinhora-x')),
          matching: find.byType(LongPressDraggable<TaskOccurrence>),
        ),
        findsNothing,
      );
      expect(repo.actualizados, isEmpty);
    });
  });
}
