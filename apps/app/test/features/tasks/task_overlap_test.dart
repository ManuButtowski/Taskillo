import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/tasks/task_overlap.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';

// "Hoy" fijo: miércoles 10 de marzo de 2027.
final hoy = LocalDate(2027, 3, 10);

/// Solo responde a `watchOccurrences`, que es lo único que mira el módulo.
class _Repo implements TasksRepository {
  _Repo(this.ocurrencias);

  final List<TaskOccurrence> ocurrencias;
  bool falla = false;

  @override
  Stream<List<TaskOccurrence>> watchOccurrences(
    DateRange range, {
    RangeMode mode = RangeMode.belongs,
  }) {
    if (falla) return Stream.error(Exception('base cerrada'));
    return Stream.value([
      for (final o in ocurrencias)
        if (o.occurrence.date.compareTo(range.from) >= 0 &&
            o.occurrence.date.compareTo(range.to) <= 0)
          o,
    ]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

TaskOccurrence otra(
  String id,
  String titulo,
  int hora, {
  int? duracion,
  LocalDate? dia,
}) {
  final d = dia ?? hoy;
  final fin = duracion == null ? null : hora + duracion;
  return TaskOccurrence(
    LocalTask(id: id, title: titulo),
    Occurrence(
      taskId: id,
      occurrenceDate: d,
      date: d,
      startTime: hora,
      durationMinutes: duracion,
      endDate: fin == null ? null : d,
      endTime: fin,
      moved: false,
      done: false,
      groupId: null,
    ),
  );
}

void main() {
  Future<List<String>> solapes(
    _Repo repo, {
    LocalDate? dia,
    int? hora = 9 * 60 + 30,
    int? duracion = 60,
    Set<String> ocultas = const {},
    String? excluida,
  }) => overlappingTitles(
    repo,
    day: dia ?? hoy,
    start: hora,
    duration: duracion,
    hiddenTaskIds: ocultas,
    excludeTaskId: excluida,
  );

  test('una tarea que se cruza con otra la nombra', () async {
    final repo = _Repo([otra('a', 'Reunión', 9 * 60, duracion: 60)]);
    expect(await solapes(repo), ['Reunión']);
  });

  test('bloques consecutivos no se solapan', () async {
    final repo = _Repo([otra('a', 'Reunión', 8 * 60, duracion: 90)]);
    expect(await solapes(repo), isEmpty);
  });

  test('sin fecha, sin hora o sin duración no hay nada que comparar', () async {
    final repo = _Repo([otra('a', 'Reunión', 9 * 60, duracion: 120)]);
    expect(
      await overlappingTitles(repo, day: null, start: 570, duration: 60),
      isEmpty,
    );
    expect(await solapes(repo, hora: null), isEmpty);
    expect(await solapes(repo, duracion: null), isEmpty);
  });

  test('las marcas (sin duración) no cuentan', () async {
    final repo = _Repo([otra('a', 'Pastilla', 9 * 60 + 45)]);
    expect(await solapes(repo), isEmpty);
  });

  test('la tarea que se edita y las de borrado pendiente no cuentan', () async {
    final repo = _Repo([
      otra('a', 'Reunión', 9 * 60, duracion: 60),
      otra('b', 'Llamada', 10 * 60, duracion: 30),
    ]);
    expect(await solapes(repo, excluida: 'a'), ['Llamada']);
    expect(await solapes(repo, ocultas: {'b'}), ['Reunión']);
    expect(await solapes(repo, excluida: 'a', ocultas: {'b'}), isEmpty);
  });

  test('si cruza la medianoche, se compara también su cola', () async {
    final repo = _Repo([
      otra('a', 'Madrugador', 30, duracion: 60, dia: hoy.addDays(1)),
    ]);
    // 23:30 a 01:00 del día siguiente.
    expect(await solapes(repo, hora: 23 * 60 + 30, duracion: 90), [
      'Madrugador',
    ]);
    // 22:00 a 23:00: no llega al día siguiente.
    expect(await solapes(repo, hora: 22 * 60), isEmpty);
  });

  test('una repetición se compara por la fecha que se le pasa', () async {
    final repo = _Repo([
      otra('a', 'Clase', 9 * 60, duracion: 60, dia: hoy.addDays(3)),
    ]);
    expect(await solapes(repo, dia: hoy), isEmpty);
    expect(await solapes(repo, dia: hoy.addDays(3)), ['Clase']);
  });

  test('un fallo al consultar nunca impide guardar: lista vacía', () async {
    final repo = _Repo([otra('a', 'Reunión', 9 * 60, duracion: 60)])
      ..falla = true;
    expect(await solapes(repo), isEmpty);
  });

  test('el texto del aviso', () {
    expect(overlapText(['A']), 'Se solapa con «A»');
    expect(overlapText(['A', 'B']), 'Se solapa con «A» y «B»');
    expect(overlapText(['A', 'B', 'C']), 'Se solapa con «A», «B» y «C»');
  });
}
