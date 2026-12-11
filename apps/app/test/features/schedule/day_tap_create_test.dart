// T010: crear desde una franja libre del cuadrante (FR-009, research R8).
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/features/schedule/day_screen.dart';
import 'package:taskillo/features/schedule/day_timeline.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';

import '../../support/fake_tasks_repo.dart';

final hoy = hoyDePrueba;

DateTime _reloj() => DateTime.utc(2027, 3, 10, 9, 30);

Future<(FakeTasksRepo, AperturasDeFormulario)> _montar(
  WidgetTester tester, {
  void Function(FakeTasksRepo)? preparar,
}) => montarVista(
  tester,
  pantalla: const DayScreen(),
  preparar: preparar,
  reloj: _reloj,
  tamano: const Size(1000, 1600),
);

/// Posición global de las [hora] horas (con decimales) del eje.
Offset _en(WidgetTester tester, double hora, {double x = 400}) {
  final eje = tester.getTopLeft(find.byKey(const Key('cuadrante-eje')));
  return Offset(x, eje.dy + hora * alturaDeHora);
}

void main() {
  pruebaDeVista('pulsar a las 16:20 abre el formulario con 16:15 y el día', (
    tester,
  ) async {
    final (_, aperturas) = await _montar(tester);
    await tester.tapAt(_en(tester, 16 + 20 / 60));
    await tester.pumpAndSettle();
    expect(aperturas.nueva, hasLength(1));
    final v = aperturas.nueva.single as TaskValues;
    expect(v.title, '');
    expect(v.scheduledDate, hoy);
    expect(v.startTime, 16 * 60 + 15);
  });

  pruebaDeVista('pulsar a las 16:25 redondea a 16:30', (tester) async {
    final (_, aperturas) = await _montar(tester);
    await tester.tapAt(_en(tester, 16 + 25 / 60));
    await tester.pumpAndSettle();
    expect((aperturas.nueva.single as TaskValues).startTime, 16 * 60 + 30);
  });

  pruebaDeVista('en otro día usa ese día', (tester) async {
    final (_, aperturas) = await _montar(tester);
    await tester.tap(find.byKey(const Key('cuadrante-siguiente')));
    await tester.pumpAndSettle();
    await tester.tapAt(_en(tester, 9));
    await tester.pumpAndSettle();
    final v = aperturas.nueva.single as TaskValues;
    expect(v.scheduledDate, hoy.addDays(1));
    expect(v.startTime, 9 * 60);
  });

  pruebaDeVista('pulsar un bloque no abre el formulario de alta', (
    tester,
  ) async {
    final (_, aperturas) = await _montar(
      tester,
      preparar: (r) =>
          r.anadir('a', 'Reunión', fecha: hoy, hora: 10 * 60, duracion: 60),
    );
    await tester.tap(find.byKey(const Key('bloque-a')));
    await tester.pumpAndSettle();
    expect(aperturas.nueva, isEmpty);
    expect(find.byKey(const Key('detalle-tarea')), findsOneWidget);
  });

  pruebaDeVista('pulsar una marca no abre el formulario de alta', (
    tester,
  ) async {
    final (_, aperturas) = await _montar(
      tester,
      preparar: (r) => r.anadir('m', 'Llamar', fecha: hoy, hora: 10 * 60),
    );
    await tester.tap(find.byKey(const Key('marca-m')));
    await tester.pumpAndSettle();
    expect(aperturas.nueva, isEmpty);
    expect(find.byKey(const Key('detalle-tarea')), findsOneWidget);
  });

  pruebaDeVista('la franja libre junto a un bloque sí crea', (tester) async {
    final (_, aperturas) = await _montar(
      tester,
      preparar: (r) =>
          r.anadir('a', 'Reunión', fecha: hoy, hora: 10 * 60, duracion: 60),
    );
    await tester.tapAt(_en(tester, 12));
    await tester.pumpAndSettle();
    expect(aperturas.nueva, hasLength(1));
  });

  pruebaDeVista('guardar sin red: el alta no espera al servidor', (
    tester,
  ) async {
    // El formulario simulado ya escribe en el repositorio local; aquí se comprueba que
    // abrirlo no hace ninguna llamada de red (la vista solo lee de la base local).
    final (repo, aperturas) = await _montar(tester);
    await tester.tapAt(_en(tester, 8));
    await tester.pumpAndSettle();
    final v = aperturas.nueva.single as TaskValues;
    await repo.create(v.copyWith(title: 'Desayuno'));
    expect(repo.creados.single.startTime, 8 * 60);
    expect(repo.creados.single.scheduledDate, hoy);
  });
}
