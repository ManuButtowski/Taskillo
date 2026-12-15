// Datos de las láminas compartidos por los golden tests (calendario y cuadrante).
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/tasks/cup_marks.dart';
import 'package:taskillo/sync/sync_status.dart';

import '../support/fake_tasks_repo.dart';

final hoyLamina = LocalDate(2026, 12, 9);

/// Las láminas 6, 8 y 12 muestran el estado sincronizado: el arnés no tiene
/// red y, sin fijarlo, saldría "Sin conexión" (QA del bloque 3, hallazgo 3).
class _Sincronizado extends SyncStatusNotifier {
  @override
  SyncStatus build() => const SyncStatus(SyncKind.synced, pending: 0);
}

final sincronizado = [syncStatusProvider.overrideWith(_Sincronizado.new)];

const gruposLamina = [
  LocalTaskGroup(
    id: 'casa',
    name: 'Casa',
    colorHex: '#168F3F',
    icon: 'home',
    sortOrder: 2,
    isVisibleInWidget: true,
  ),
  LocalTaskGroup(
    id: 'estudios',
    name: 'Estudios',
    colorHex: '#8B5CF6',
    icon: 'school',
    sortOrder: 3,
    isVisibleInWidget: true,
  ),
  LocalTaskGroup(
    id: 'trabajo',
    name: 'Trabajo',
    colorHex: '#2F6FEB',
    icon: 'work',
    sortOrder: 0,
    isVisibleInWidget: true,
  ),
  LocalTaskGroup(
    id: 'gimnasio',
    name: 'Gimnasio',
    colorHex: '#EA580C',
    icon: 'fitness_center',
    sortOrder: 1,
    isVisibleInWidget: true,
  ),
];

/// Las tareas de la lámina 6 (miércoles 9 de diciembre de 2026).
void laminaSeis(FakeTasksRepo r) {
  r.anadir(
    'a',
    'Reunión de equipo',
    fecha: hoyLamina,
    hora: 510,
    duracion: 30,
    grupo: 'trabajo',
  );
  r.completados.add(EngineCompletion(taskId: 'a', occurrenceDate: hoyLamina));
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
    fecha: hoyLamina,
    hora: 600,
    duracion: 30,
    grupo: 'trabajo',
  );
  r.anadir(
    'd',
    'Revisión rápida de código',
    fecha: hoyLamina,
    hora: 675,
    grupo: 'trabajo',
  );
  r.anadir(
    'e',
    'Rutina de fuerza',
    fecha: hoyLamina,
    hora: 840,
    duracion: 90,
    grupo: 'gimnasio',
  );
}

/// Las tareas de la lámina 13 (semana del 7 al 13 de diciembre de 2026): las de la
/// lámina 6 y el resto de la semana, más dos sin hora el miércoles.
void laminaTrece(FakeTasksRepo r) {
  laminaSeis(r);
  final lunes = LocalDate(2026, 12, 7);
  for (final (id, dia) in [('e1', 0), ('e5', 4)]) {
    r.anadir(
      id,
      'Rutina de fuerza',
      fecha: lunes.addDays(dia),
      hora: 840,
      duracion: 90,
      grupo: 'gimnasio',
    );
  }
  r.anadir(
    'f',
    'Estudiar Flutter',
    fecha: lunes.addDays(1),
    hora: 1080,
    duracion: 90,
    grupo: 'estudios',
  );
  r.anadir(
    'g',
    'Hacer la compra',
    fecha: hoyLamina,
    hora: 1080,
    duracion: 60,
    grupo: 'casa',
  );
  r.anadir(
    'h',
    'Dentista',
    fecha: lunes.addDays(3),
    hora: 960,
    duracion: 60,
    grupo: 'casa',
  );
  r.anadir(
    'i',
    'Limpieza semanal',
    fecha: lunes.addDays(5),
    hora: 600,
    duracion: 60,
    grupo: 'casa',
  );
  r.anadir('s1', 'Repasar TypeScript', fecha: hoyLamina, grupo: 'estudios');
  r.anadir('s2', 'Llamar al banco', fecha: hoyLamina, grupo: 'casa');
}

/// Las cuatro plantillas de la lámina 6 (miércoles 9 de diciembre de 2026).
void laminaPlantillas(FakeTasksRepo r) {
  final desde = LocalDate(2026, 11, 2);
  r
    ..anadirRecurrente(
      'p1',
      'Revisar API del backend',
      tipo: RecurrenceType.weekly,
      dias: const [1, 2, 3, 4, 5],
      desde: desde,
      hora: 540,
      duracion: 120,
      grupo: 'trabajo',
    )
    ..anadirRecurrente(
      'p2',
      'Rutina de fuerza',
      tipo: RecurrenceType.weekly,
      dias: const [1, 3, 5],
      desde: desde,
      hora: 840,
      duracion: 90,
      grupo: 'gimnasio',
    )
    ..anadirRecurrente(
      'p3',
      'Limpieza semanal',
      tipo: RecurrenceType.weekly,
      dias: const [6],
      desde: desde,
      hora: 600,
      grupo: 'casa',
    )
    ..anadirRecurrente(
      'p4',
      'Repaso del mes',
      tipo: RecurrenceType.monthly,
      dias: const [31],
      desde: desde,
      grupo: 'estudios',
    );
}

/// Copa confirmada de "Reunión de equipo", la tarea hecha de la lámina 6
/// (spec 007): la fila lleva el trofeo y la cabecera del día, "1 copa".
final copasLamina = [
  cupMarksProvider.overrideWith(
    (_) => Stream.value(
      CupMarks.from(
        [
          LocalTaskCompletion(
            id: 'c-a',
            taskId: 'a',
            occurrenceDate: '2026-12-09',
            completedAt: DateTime.utc(2026, 12, 9, 8).millisecondsSinceEpoch,
            pointsAwarded: 1,
            cupDate: '2026-12-09',
          ),
        ],
        cap: kDefaultDailyCupCap,
        timeZone: 'Europe/Madrid',
      ),
    ),
  ),
];
