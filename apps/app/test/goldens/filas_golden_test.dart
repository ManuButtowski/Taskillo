@Tags(['golden'])
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/completions/completion_marks.dart';
import 'package:taskillo/features/tasks/cup_marks.dart';
import 'package:taskillo/features/tasks/task_tile.dart';
import 'package:taskillo/sync/outbox.dart';

final _hoy = LocalDate(2026, 12, 9);

Occurrence _occ(String id, {int? hora, int? duracion}) => Occurrence(
  taskId: id,
  occurrenceDate: _hoy,
  date: _hoy,
  startTime: hora,
  durationMinutes: duracion,
  endDate: hora != null && duracion != null ? _hoy : null,
  endTime: hora != null && duracion != null ? hora + duracion : null,
  moved: false,
  done: false,
  groupId: null,
);

const _trabajo = LocalTaskGroup(
  isVisibleToFriends: false,
  privateScheduleMode: 'BUSY',
  id: 'g1',
  name: 'Trabajo',
  colorHex: '#2F6FEB',
  icon: 'work',
  sortOrder: 0,
  isVisibleInWidget: true,
);

const _estudios = LocalTaskGroup(
  isVisibleToFriends: false,
  privateScheduleMode: 'BUSY',
  id: 'g2',
  name: 'Estudios',
  colorHex: '#8B5CF6',
  icon: 'school',
  sortOrder: 1,
  isVisibleInWidget: true,
);

TaskTile _fila(
  LocalTask t,
  Occurrence o, {
  LocalTaskGroup? grupo,
  bool done = false,
  CupMark? copa,
}) => TaskTile(
  task: t,
  occurrence: o,
  done: done,
  copa: copa,
  grupo: grupo,
  hoy: _hoy,
  onToggle: () {},
  acciones: AccionesDeTarea(onEditar: () {}, onBorrar: () {}),
);

/// Filas de tarea de la lámina 6 y 10: hecha, pendiente con repetición y
/// alarma, sin subir y sin hora. La hecha lleva su copa pendiente (spec 007). Referencias generadas en Linux con
/// `scripts/goldens.sh`.
void main() {
  for (final (nombre, tema) in [
    ('claro', temaClaro()),
    ('oscuro', temaOscuro()),
  ]) {
    testWidgets('filas de tarea en el tema $nombre', (tester) async {
      tester.view.physicalSize = const Size(400, 340);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            pendingTaskIdsProvider.overrideWith((_) => Stream.value({'c'})),
            // La reunión, publicada en el timeline (spec 009, FR-004).
            completionIndexProvider.overrideWith(
              (_) => Stream.value(
                CompletionIndex([
                  LocalTaskCompletion(
                    id: 'ca',
                    taskId: 'a',
                    occurrenceDate: '2026-12-09',
                    completedAt: 0,
                    publishedAt: 1,
                    postId: 'p',
                    hasPhoto: false,
                    publishPending: false,
                  ),
                ]),
              ),
            ),
          ],
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: tema,
            home: Scaffold(
              body: ListView(
                children: [
                  _fila(
                    const LocalTask(id: 'a', title: 'Reunión de equipo'),
                    _occ('a', hora: 510, duracion: 30),
                    grupo: _trabajo,
                    done: true,
                    // Copa pendiente de confirmar (spec 007).
                    copa: (cup: true, provisional: true),
                  ),
                  _fila(
                    const LocalTask(
                      id: 'b',
                      title: 'Revisar API del backend',
                      recurrenceType: 'WEEKLY',
                      recurrenceDays: '[1,2,3,4,5]',
                      recurrenceStartDate: '2026-12-01',
                      alarmOffsetMinutes: 15,
                    ),
                    _occ('b', hora: 540, duracion: 120),
                    grupo: _trabajo,
                  ),
                  _fila(
                    const LocalTask(id: 'c', title: 'Llamada con cliente'),
                    _occ('c', hora: 600, duracion: 30),
                    grupo: _trabajo,
                  ),
                  _fila(
                    const LocalTask(
                      id: 'd',
                      title: 'Revisión rápida de código',
                    ),
                    _occ('d', hora: 675),
                    grupo: _trabajo,
                  ),
                  _fila(
                    const LocalTask(id: 'e', title: 'Repasar TypeScript'),
                    _occ('e'),
                    grupo: _estudios,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('referencias/filas_$nombre.png'),
      );
    });
  }
}
