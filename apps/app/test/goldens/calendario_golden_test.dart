@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/schedule/calendar_screen.dart';
import 'package:taskillo/features/schedule/undated_screen.dart';
import 'package:taskillo/sync/sync_status.dart';

import '../support/fake_tasks_repo.dart';

final _hoy = LocalDate(2026, 12, 9);

/// Las láminas 6, 8 y 12 muestran el estado sincronizado: el arnés no tiene
/// red y, sin fijarlo, saldría "Sin conexión" (QA del bloque 3, hallazgo 3).
class _Sincronizado extends SyncStatusNotifier {
  @override
  SyncStatus build() => const SyncStatus(SyncKind.synced, pending: 0);
}

final _sincronizado = [syncStatusProvider.overrideWith(_Sincronizado.new)];

const _grupos = [
  LocalTaskGroup(
    id: 'casa',
    name: 'Casa',
    colorHex: '#168F3F',
    icon: 'home',
    sortOrder: 2,
  ),
  LocalTaskGroup(
    id: 'estudios',
    name: 'Estudios',
    colorHex: '#8B5CF6',
    icon: 'school',
    sortOrder: 3,
  ),
  LocalTaskGroup(
    id: 'trabajo',
    name: 'Trabajo',
    colorHex: '#2F6FEB',
    icon: 'work',
    sortOrder: 0,
  ),
  LocalTaskGroup(
    id: 'gimnasio',
    name: 'Gimnasio',
    colorHex: '#EA580C',
    icon: 'fitness_center',
    sortOrder: 1,
  ),
];

/// Las tareas de la lámina 6 (miércoles 9 de diciembre de 2026).
void _laminaSeis(FakeTasksRepo r) {
  r.anadir(
    'a',
    'Reunión de equipo',
    fecha: _hoy,
    hora: 510,
    duracion: 30,
    grupo: 'trabajo',
  );
  r.completados.add(EngineCompletion(taskId: 'a', occurrenceDate: _hoy));
  r.tareas.add((
    const LocalTask(
      id: 'b',
      title: 'Revisar API del backend',
      notes: 'Revisar los endpoints de sesiones y los errores 401.',
      groupId: 'trabajo',
      startTime: 540,
      durationMinutes: 120,
      alarmOffsetMinutes: 15,
      recurrenceType: 'WEEKLY',
      recurrenceDays: '[1,2,3,4,5]',
      recurrenceStartDate: '2026-12-01',
    ),
    EngineTask(
      id: 'b',
      groupId: 'trabajo',
      startTime: 540,
      durationMinutes: 120,
      recurrenceType: RecurrenceType.weekly,
      recurrenceDays: const [1, 2, 3, 4, 5],
      recurrenceStartDate: LocalDate(2026, 12, 1),
    ),
  ));
  r.anadir(
    'c',
    'Llamada con cliente',
    fecha: _hoy,
    hora: 600,
    duracion: 30,
    grupo: 'trabajo',
  );
  r.anadir(
    'd',
    'Revisión rápida de código',
    fecha: _hoy,
    hora: 675,
    grupo: 'trabajo',
  );
  r.anadir(
    'e',
    'Rutina de fuerza',
    fecha: _hoy,
    hora: 840,
    duracion: 90,
    grupo: 'gimnasio',
  );
}

/// Calendario en compacto (lámina 6): semana con la lista de hoy y mes con un
/// domingo sin tareas ("Día libre"), en claro y oscuro. Referencias generadas en
/// Linux con `scripts/goldens.sh`.
void main() {
  for (final (nombre, tema) in [
    ('claro', temaClaro()),
    ('oscuro', temaOscuro()),
  ]) {
    testWidgets('semana con la lista de hoy, $nombre', (tester) async {
      // Sombras de verdad (en los tests se dibujan como un borde negro).
      debugDisableShadows = false;
      await montarVista(
        tester,
        pantalla: const CalendarScreen(),
        tamano: const Size(400, 860),
        tema: tema,
        // 10:15 en Madrid.
        reloj: () => DateTime.utc(2026, 12, 9, 9, 15),
        grupos: _grupos,
        preparar: _laminaSeis,
        overrides: _sincronizado,
      );
      await expectLater(
        find.byType(CalendarScreen),
        matchesGoldenFile('referencias/calendario_semana_$nombre.png'),
      );
      debugDisableShadows = true;
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('mes con "Día libre", $nombre', (tester) async {
      // Sombras de verdad (en los tests se dibujan como un borde negro).
      debugDisableShadows = false;
      await montarVista(
        tester,
        pantalla: const CalendarScreen(),
        tamano: const Size(400, 860),
        tema: tema,
        reloj: () => DateTime.utc(2026, 12, 9, 9, 15),
        grupos: _grupos,
        preparar: _laminaSeis,
        overrides: _sincronizado,
      );
      await tester.tap(find.text('Mes'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dia-2026-12-13')));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(CalendarScreen),
        matchesGoldenFile('referencias/calendario_mes_$nombre.png'),
      );
      debugDisableShadows = true;
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('hoja de detalle, $nombre', (tester) async {
      // Sombras de verdad (en los tests se dibujan como un borde negro).
      debugDisableShadows = false;
      await montarVista(
        tester,
        pantalla: const CalendarScreen(),
        tamano: const Size(400, 860),
        tema: tema,
        reloj: () => DateTime.utc(2026, 12, 9, 9, 15),
        grupos: _grupos,
        preparar: _laminaSeis,
        overrides: _sincronizado,
      );
      await tester.tap(find.text('Revisar API del backend'));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(CalendarScreen),
        matchesGoldenFile('referencias/detalle_hoja_$nombre.png'),
      );
      debugDisableShadows = true;
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }

  testWidgets('amplio con el detalle al lado (lámina 12), claro', (
    tester,
  ) async {
    await montarVista(
      tester,
      ramas: const {
        '/': CalendarScreen(),
        '/cuadrante': SizedBox(),
        '/grupos': SizedBox(),
        '/social': SizedBox(),
        '/perfil': SizedBox(),
      },
      tamano: const Size(1280, 800),
      tema: temaClaro(),
      reloj: () => DateTime.utc(2026, 12, 9, 9, 15),
      grupos: _grupos,
      preparar: _laminaSeis,
      overrides: _sincronizado,
    );
    await tester.tap(find.text('Mes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Revisar API del backend'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('referencias/calendario_amplio_claro.png'),
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('Sin fecha en compacto (lámina 6), claro', (tester) async {
    debugDisableShadows = false;
    await montarVista(
      tester,
      pantalla: const CalendarScreen(),
      sinFecha: const UndatedScreen(),
      tamano: const Size(400, 860),
      tema: temaClaro(),
      reloj: () => DateTime.utc(2026, 12, 9, 9, 15),
      grupos: _grupos,
      overrides: _sincronizado,
      preparar: (r) {
        r.anadir('a', 'Actualizar la documentación', grupo: 'trabajo');
        r.anadir('b', 'Cambiar el filtro del agua', grupo: 'casa');
        r.anadir('c', 'Comprar regalo de cumpleaños');
        r.anadir('d', 'Leer apuntes de arquitectura', grupo: 'estudios');
      },
    );
    await tester.tap(find.byKey(const Key('atajo-sin-fecha')));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(UndatedScreen),
      matchesGoldenFile('referencias/sin_fecha_compacto.png'),
    );
    debugDisableShadows = true;
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
