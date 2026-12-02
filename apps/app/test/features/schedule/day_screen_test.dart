// T008: cuadrante diario (US2-1 a US2-4, SC-004, research R4 a R6 y R12).
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/theme.dart' show contrasteWcag, colorSobre;
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/engine.dart' show EngineCompletion;
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/schedule/day_screen.dart';
import 'package:taskillo/features/schedule/schedule_providers.dart';
import 'package:taskillo/features/tasks/edit_scope_dialog.dart';
import 'package:taskillo/features/tasks/pending_deletions.dart';

import '../../support/fake_tasks_repo.dart';

final hoy = hoyDePrueba;

/// 10:30 hora local del 10-3-2027 (Madrid va en UTC+1 hasta el 28 de marzo).
DateTime _reloj() => DateTime.utc(2027, 3, 10, 9, 30);

const _alturaHora = 56.0;

Future<(FakeTasksRepo, AperturasDeFormulario)> _montar(
  WidgetTester tester, {
  void Function(FakeTasksRepo)? preparar,
  List<LocalTaskGroup> grupos = const [],
  Size tamano = const Size(1000, 1600),
}) => montarVista(
  tester,
  pantalla: const DayScreen(),
  preparar: preparar,
  grupos: grupos,
  reloj: _reloj,
  tamano: tamano,
);

ProviderContainer _contenedor(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(DayScreen)));

/// Rectángulo de [clave] relativo al origen del eje.
Rect _rect(WidgetTester tester, String clave) {
  final eje = tester.getTopLeft(find.byKey(const Key('cuadrante-eje')));
  final r = tester.getRect(find.byKey(Key(clave)));
  return r.shift(-eje);
}

double _scroll(WidgetTester tester) => tester
    .state<ScrollableState>(
      find.descendant(
        of: find.byKey(const Key('cuadrante-scroll')),
        matching: find.byType(Scrollable),
      ),
    )
    .position
    .pixels;

void main() {
  group('cuadrante (US2)', () {
    pruebaDeVista('10:00-11:30 ocupa 560 a 644 dp con el color del grupo '
        '(US2-1)', (tester) async {
      await _montar(
        tester,
        grupos: [grupoDePrueba('g', 'Trabajo')],
        preparar: (r) => r.anadir(
          'a',
          'Reunión',
          fecha: hoy,
          hora: 10 * 60,
          duracion: 90,
          grupo: 'g',
        ),
      );
      final r = _rect(tester, 'bloque-a');
      expect(r.top, closeTo(10 * _alturaHora, 1));
      expect(r.height, closeTo(1.5 * _alturaHora, 2));
      final material = tester.widget<Material>(
        find.byKey(const Key('bloque-a')),
      );
      expect(material.color, const Color(0xFF2F6FEB));
      expect(find.text('Reunión'), findsOneWidget);
      expect(find.text('10:00–11:30'), findsOneWidget);
      expect(find.text('Trabajo'), findsOneWidget);
    });

    pruebaDeVista('semántica: título, hora y grupo', (tester) async {
      await _montar(
        tester,
        grupos: [grupoDePrueba('g', 'Trabajo')],
        preparar: (r) => r.anadir(
          'a',
          'Reunión',
          fecha: hoy,
          hora: 10 * 60,
          duracion: 90,
          grupo: 'g',
        ),
      );
      final handle = tester.ensureSemantics();
      expect(
        find.bySemanticsLabel(RegExp('Reunión, 10:00 a 11:30, grupo Trabajo')),
        findsOneWidget,
      );
      handle.dispose();
    });

    pruebaDeVista('23:00 con 120 min sale en los dos días y no en el tercero '
        '(US2-2, SC-004)', (tester) async {
      await _montar(
        tester,
        preparar: (r) =>
            r.anadir('a', 'Noche', fecha: hoy, hora: 23 * 60, duracion: 120),
      );
      var r = _rect(tester, 'bloque-a');
      expect(r.top, closeTo(23 * _alturaHora, 1));
      expect(r.height, closeTo(_alturaHora, 2)); // hasta las 24:00

      await tester.tap(find.byKey(const Key('cuadrante-siguiente')));
      await tester.pumpAndSettle();
      r = _rect(tester, 'bloque-a');
      expect(r.top, closeTo(0, 1));
      expect(r.height, closeTo(_alturaHora, 2)); // 00:00-01:00
      expect(find.text('23:00–01:00'), findsOneWidget);

      await tester.tap(find.byKey(const Key('cuadrante-siguiente')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('bloque-a')), findsNothing);
    });

    pruebaDeVista('dos solapadas van en columnas (US2-3)', (tester) async {
      await _montar(
        tester,
        preparar: (r) {
          r.anadir('a', 'Una', fecha: hoy, hora: 10 * 60, duracion: 60);
          r.anadir('b', 'Otra', fecha: hoy, hora: 10 * 60 + 30, duracion: 60);
        },
      );
      final a = _rect(tester, 'bloque-a');
      final b = _rect(tester, 'bloque-b');
      expect(a.width, closeTo(b.width, 1));
      expect(a.right, lessThanOrEqualTo(b.left + 1));
      expect(a.top, lessThan(b.top));
    });

    pruebaDeVista('una marca sin duración no crea columna (US2-4)', (
      tester,
    ) async {
      await _montar(
        tester,
        preparar: (r) {
          r.anadir('a', 'Bloque', fecha: hoy, hora: 10 * 60, duracion: 60);
          r.anadir('m', 'Llamar', fecha: hoy, hora: 10 * 60 + 15);
        },
      );
      expect(find.byKey(const Key('marca-m')), findsOneWidget);
      expect(find.text('Llamar'), findsOneWidget);
      final solo = _rect(tester, 'bloque-a');
      // Ancho completo del área del eje: el bloque no se estrecha por la marca.
      expect(solo.width, greaterThan(800));
    });

    pruebaDeVista('más de 4 solapadas: chip +N con su hoja', (tester) async {
      await _montar(
        tester,
        tamano: const Size(500, 1600),
        preparar: (r) {
          for (var i = 1; i <= 5; i++) {
            r.anadir('t$i', 'Tarea $i', fecha: hoy, hora: 9 * 60, duracion: 60);
          }
        },
      );
      expect(find.byKey(const Key('mas-540')), findsOneWidget);
      expect(find.text('+1'), findsOneWidget);
      // 4 bloques visibles y el quinto, solo en la hoja.
      expect(find.textContaining('Tarea '), findsNWidgets(4));
      await tester.tap(find.byKey(const Key('mas-540')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('hoja-mas')), findsOneWidget);
      expect(find.text('Tarea 5'), findsOneWidget);
    });

    pruebaDeVista('el eje no cambia el 28-3-2027 (cambio de hora)', (
      tester,
    ) async {
      await _montar(
        tester,
        preparar: (r) => r.anadir(
          'a',
          'Madrugada',
          fecha: LocalDate(2027, 3, 28),
          hora: 3 * 60,
          duracion: 60,
        ),
      );
      _contenedor(tester)
          .read(selectedDayProvider.notifier)
          .select(LocalDate(2027, 3, 28));
      await tester.pumpAndSettle();
      for (var h = 0; h < 24; h++) {
        expect(find.byKey(Key('hora-$h')), findsOneWidget);
      }
      expect(_rect(tester, 'bloque-a').top, closeTo(3 * _alturaHora, 1));
      expect(
        tester.getSize(find.byKey(const Key('cuadrante-eje'))).height,
        24 * _alturaHora,
      );
    });
  });

  group('diseño (T014)', () {
    pruebaDeVista('la marca de las 16:00 no tapa el título del bloque de las '
        '16:15 (V2)', (tester) async {
      await _montar(
        tester,
        preparar: (r) {
          r.anadir('m', 'Llamar', fecha: hoy, hora: 16 * 60);
          r.anadir('b', 'Informe', fecha: hoy, hora: 16 * 60 + 15, duracion: 60);
        },
      );
      final marca = tester.getRect(find.byKey(const Key('marca-m')));
      final titulo = tester.getRect(find.text('Informe'));
      expect(
        marca.overlaps(titulo),
        isFalse,
        reason: 'marca $marca sobre título $titulo',
      );
    });

    pruebaDeVista('con un bloque justo antes de la marca, la etiqueta queda '
        'debajo (V2)', (tester) async {
      await _montar(
        tester,
        preparar: (r) {
          r.anadir('m', 'Llamar', fecha: hoy, hora: 16 * 60);
          r.anadir('b', 'Informe', fecha: hoy, hora: 15 * 60 + 45, duracion: 15);
        },
      );
      final marca = tester.getRect(find.byKey(const Key('marca-m')));
      final titulo = tester.getRect(find.text('Informe'));
      expect(marca.overlaps(titulo), isFalse);
    });

    pruebaDeVista('una marca y un "+N" tienen zona táctil de 48 dp', (
      tester,
    ) async {
      await _montar(
        tester,
        tamano: const Size(500, 1600),
        preparar: (r) {
          r.anadir('m', 'Llamar', fecha: hoy, hora: 15 * 60);
          for (var i = 1; i <= 5; i++) {
            r.anadir('t$i', 'Tarea $i', fecha: hoy, hora: 9 * 60, duracion: 60);
          }
        },
      );
      for (final clave in ['marca-m', 'mas-540']) {
        final zona = find.ancestor(
          of: find.byKey(Key(clave)),
          matching: find.byType(GestureDetector),
        );
        final tam = tester.getSize(zona.first);
        expect(tam.height, greaterThanOrEqualTo(48), reason: clave);
        expect(tam.width, greaterThanOrEqualTo(48), reason: clave);
      }
    });

    pruebaDeVista('un bloque hecho conserva el contraste del texto', (
      tester,
    ) async {
      await _montar(
        tester,
        grupos: [grupoDePrueba('g', 'Trabajo')],
        preparar: (r) {
          r.anadir(
            'a',
            'Reunión',
            fecha: hoy,
            hora: 10 * 60,
            duracion: 60,
            grupo: 'g',
          );
          r.completados.add(EngineCompletion(taskId: 'a', occurrenceDate: hoy));
        },
      );
      final fondo = tester
          .widget<Material>(find.byKey(const Key('bloque-a')))
          .color!;
      final texto = tester.widget<Text>(find.text('Reunión')).style!.color!;
      expect(texto, colorSobre(fondo));
      expect(contrasteWcag(texto, fondo), greaterThanOrEqualTo(4.5));
    });

    pruebaDeVista(
      'con la letra al 130 % los bloques y la bandeja no desbordan',
      (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await _montar(
          tester,
          tamano: const Size(400, 1600),
          grupos: [grupoDePrueba('g', 'Trabajo')],
          preparar: (r) {
            r.anadir(
              'a',
              'Reunión de seguimiento',
              fecha: hoy,
              hora: 10 * 60,
              duracion: 45,
              grupo: 'g',
            );
            r.anadir('b', 'Sin hora', fecha: hoy);
            r.anadir('m', 'Llamar', fecha: hoy, hora: 15 * 60);
          },
        );
        expect(tester.takeException(), isNull);
        final chip = tester.getSize(find.byKey(const Key('sinhora-b')));
        expect(chip.height, greaterThanOrEqualTo(48));
      },
    );

    pruebaDeVista('un bloque de 15 min mide al menos 32 dp sin tapar al '
        'siguiente (PU-25)', (tester) async {
      await _montar(
        tester,
        preparar: (r) {
          r.anadir('a', 'Corto', fecha: hoy, hora: 9 * 60, duracion: 15);
          r.anadir('c', 'Solo', fecha: hoy, hora: 12 * 60, duracion: 15);
          r.anadir('d', 'Pegado', fecha: hoy, hora: 12 * 60 + 15, duracion: 60);
        },
      );
      expect(_rect(tester, 'bloque-a').height, greaterThanOrEqualTo(32));
      // Con otro bloque pegado detrás se queda en su hora (14 dp) y no invade al siguiente.
      expect(_rect(tester, 'bloque-c').height, lessThanOrEqualTo(15));
    });

    pruebaDeVista('tras pulsar un hueco, las flechas siguen cambiando de día '
        '(PU-25)', (tester) async {
      await _montar(tester);
      final c = _contenedor(tester);
      // El foco se ha perdido (p. ej. desapareció el control que lo tenía).
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      await tester.tapAt(
        tester.getTopLeft(find.byKey(const Key('eje-fondo'))) +
            const Offset(300, 100),
      );
      await tester.pumpAndSettle();
      expect(find.text('Formulario nuevo'), findsOneWidget);
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(c.read(viewedDayProvider), hoy.addDays(1));
    });

    pruebaDeVista('las flechas del teclado cambian de día', (tester) async {
      await _montar(tester);
      final c = _contenedor(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(c.read(viewedDayProvider), hoy.addDays(1));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(c.read(viewedDayProvider), hoy.addDays(-1));
    });
  });

  group('cabecera y desplazamiento', () {
    pruebaDeVista('flechas, Hoy y selector cambian el día', (tester) async {
      await _montar(tester);
      final c = _contenedor(tester);
      expect(c.read(viewedDayProvider), hoy);
      await tester.tap(find.byKey(const Key('cuadrante-siguiente')));
      await tester.pumpAndSettle();
      expect(c.read(viewedDayProvider), hoy.addDays(1));
      await tester.tap(find.byKey(const Key('cuadrante-anterior')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cuadrante-anterior')));
      await tester.pumpAndSettle();
      expect(c.read(viewedDayProvider), hoy.addDays(-1));
      await tester.tap(find.byKey(const Key('cuadrante-hoy')));
      await tester.pumpAndSettle();
      expect(c.read(selectedDayProvider), isNull);
      expect(c.read(viewedDayProvider), hoy);
    });

    pruebaDeVista('hoy: línea de ahora y desplazamiento una hora antes', (
      tester,
    ) async {
      await _montar(tester, tamano: const Size(500, 800));
      // Ahora son las 10:30: la línea está a 630/60*56 dp.
      expect(_rect(tester, 'linea-ahora').top, closeTo(10.5 * _alturaHora, 2));
      expect(_scroll(tester), closeTo(9.5 * _alturaHora, 1));
    });

    pruebaDeVista('otro día sin tareas: sin línea y empieza a las 07:00', (
      tester,
    ) async {
      await _montar(tester, tamano: const Size(500, 800));
      _contenedor(tester)
          .read(selectedDayProvider.notifier)
          .select(hoy.addDays(2));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('linea-ahora')), findsNothing);
      expect(_scroll(tester), closeTo(7 * _alturaHora, 1));
    });

    pruebaDeVista('otro día con tareas: empieza en la primera', (tester) async {
      await _montar(
        tester,
        tamano: const Size(500, 800),
        preparar: (r) => r.anadir(
          'a',
          'Tarde',
          fecha: hoy.addDays(1),
          hora: 11 * 60,
          duracion: 60,
        ),
      );
      await tester.tap(find.byKey(const Key('cuadrante-siguiente')));
      await tester.pumpAndSettle();
      expect(_scroll(tester), closeTo(11 * _alturaHora, 1));
    });
  });

  group('acciones desde un bloque (TaskActions)', () {
    pruebaDeVista('tocar un bloque y Editar abre el formulario con la tarea', (
      tester,
    ) async {
      final (repo, aperturas) = await _montar(
        tester,
        preparar: (r) =>
            r.anadir('a', 'Reunión', fecha: hoy, hora: 10 * 60, duracion: 60),
      );
      await tester.tap(find.byKey(const Key('bloque-a')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('hoja-acciones')), findsOneWidget);
      expect(find.byKey(const Key('accion-saltar')), findsNothing); // puntual
      await tester.tap(find.byKey(const Key('accion-editar')));
      await tester.pumpAndSettle();
      expect(aperturas.editar, hasLength(1));
      expect(
        (aperturas.editar.single as LocalTask).id,
        repo.tareas.single.$1.id,
      );
    });

    pruebaDeVista('en una recurrente Editar pregunta el alcance', (
      tester,
    ) async {
      final (_, aperturas) = await _montar(
        tester,
        preparar: (r) =>
            r.anadir('d', 'Diaria', hora: 8 * 60, duracion: 30, diaria: true),
      );
      await tester.tap(find.byKey(const Key('bloque-d')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('accion-editar')));
      await tester.pumpAndSettle();
      await elegirAlcance(tester, EditScope.soloEsta);
      final peticion = aperturas.editar.single as TaskEditRequest;
      expect(peticion.alcance, EditScope.soloEsta);
      expect(peticion.ocurrencia.occurrenceDate, hoy);
    });

    pruebaDeVista('cancelar el alcance de una recurrente no abre el formulario',
        (tester) async {
      final (_, aperturas) = await _montar(
        tester,
        preparar: (r) =>
            r.anadir('d', 'Diaria', hora: 8 * 60, duracion: 30, diaria: true),
      );
      await tester.tap(find.byKey(const Key('bloque-d')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('accion-editar')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(aperturas.editar, isEmpty);
      expect(find.byKey(const Key('pantalla-cuadrante')), findsOneWidget);
    });

    pruebaDeVista('Editar "esta y las siguientes" desde el cuadrante lleva el '
        'alcance al formulario', (tester) async {
      final (_, aperturas) = await _montar(
        tester,
        preparar: (r) =>
            r.anadir('d', 'Diaria', hora: 8 * 60, duracion: 30, diaria: true),
      );
      await tester.tap(find.byKey(const Key('bloque-d')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('accion-editar')));
      await tester.pumpAndSettle();
      await elegirAlcance(tester, EditScope.estaYSiguientes);
      expect((aperturas.editar.single as TaskEditRequest).alcance,
          EditScope.estaYSiguientes);
    });

    pruebaDeVista('Saltar esta vez en una recurrente quita la ocurrencia', (
      tester,
    ) async {
      final (repo, _) = await _montar(
        tester,
        preparar: (r) =>
            r.anadir('d', 'Diaria', hora: 8 * 60, duracion: 30, diaria: true),
      );
      await tester.tap(find.byKey(const Key('bloque-d')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('accion-saltar')));
      await tester.pumpAndSettle();
      expect(repo.excepciones, hasLength(1));
      expect(find.byKey(const Key('bloque-d')), findsNothing);
    });

    pruebaDeVista('Borrar oculta el bloque y Deshacer lo devuelve', (
      tester,
    ) async {
      await _montar(
        tester,
        preparar: (r) =>
            r.anadir('a', 'Reunión', fecha: hoy, hora: 10 * 60, duracion: 60),
      );
      await tester.tap(find.byKey(const Key('bloque-a')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('accion-borrar')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('bloque-a')), findsNothing);
      expect(find.text('Deshacer'), findsOneWidget);
      await tester.tap(find.text('Deshacer'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('bloque-a')), findsOneWidget);
      expect(
        _contenedor(tester).read(pendingDeletionsProvider).tareas,
        isEmpty,
      );
    });
  });
}
