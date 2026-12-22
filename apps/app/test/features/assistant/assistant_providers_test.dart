import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/assistant/assistant_providers.dart';
import 'package:taskillo/features/groups/groups_providers.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';

LocalTaskGroup grupo(String id, String nombre) => LocalTaskGroup(
  isVisibleToFriends: false,
  privateScheduleMode: 'BUSY',
  id: id,
  name: nombre,
  colorHex: '#16A34A',
  icon: null,
  sortOrder: 0,
  isVisibleInWidget: true,
);

class _Repo implements TasksRepository {
  _Repo();

  /// Qué devuelve `watchOccurrences`; por defecto, nada.
  Stream<List<TaskOccurrence>> Function(DateRange)? respuesta;

  @override
  Stream<List<TaskOccurrence>> watchOccurrences(
    DateRange range, {
    RangeMode mode = RangeMode.belongs,
  }) => respuesta?.call(range) ?? Stream.value(const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

TaskOccurrence otra(String id, String titulo, LocalDate d, int hora, int dur) =>
    TaskOccurrence(
      LocalTask(id: id, title: titulo),
      Occurrence(
        taskId: id,
        occurrenceDate: d,
        date: d,
        startTime: hora,
        durationMinutes: dur,
        endDate: d,
        endTime: hora + dur,
        moved: false,
        done: false,
        groupId: null,
      ),
    );

/// Cableado (T008): la zona, el reloj y los grupos son los de los providers
/// reales, no los del dispositivo.
void main() {
  late DateTime reloj;
  late String zona;
  late StreamController<List<LocalTaskGroup>> grupos;
  late _Repo repo;

  ProviderContainer montar() {
    final c = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(() => reloj),
        userTimeZoneProvider.overrideWith((_) => zona),
        groupsProvider.overrideWith((_) => grupos.stream),
        tasksRepositoryProvider.overrideWithValue(repo),
      ],
    );
    addTearDown(c.dispose);
    // Como la pantalla: lo mantiene vivo.
    c.listen(assistantDraftProvider, (_, _) {});
    return c;
  }

  setUp(() {
    // 22-12-2026 22:30 UTC = 23:30 en Madrid; en Nueva York, 17:30.
    reloj = DateTime.utc(2026, 12, 22, 22, 30);
    zona = 'Europe/Madrid';
    grupos = StreamController<List<LocalTaskGroup>>.broadcast();
    addTearDown(grupos.close);
    repo = _Repo();
  });

  // cableado: assistantDraftProvider (falla si «hoy» y «ahora» no son los de la zona del perfil)
  test('«hoy» y «ahora» son los de la zona del perfil', () async {
    final c = montar();
    c.read(assistantInputProvider.notifier).setText('hoy a las 23:00 llamar');
    var d = c.read(assistantDraftProvider);
    expect(d.today, LocalDate(2026, 12, 22));
    expect(d.nowMinutes, 23 * 60 + 30);
    expect(d.isPast, isTrue);

    zona = 'America/New_York';
    c.invalidate(userTimeZoneProvider);
    d = c.read(assistantDraftProvider);
    expect(d.nowMinutes, 17 * 60 + 30);
    expect(d.isPast, isFalse);
  });

  test('con otra zona, «mañana» es otro día', () {
    reloj = DateTime.utc(2026, 12, 22, 23, 30); // en Madrid ya es el 23
    final c = montar();
    c.read(assistantInputProvider.notifier).setText('mañana llamar');
    expect(c.read(assistantDraftProvider).date, LocalDate(2026, 12, 24));
    zona = 'America/New_York'; // allí es el 22 a las 18:30
    c.invalidate(userTimeZoneProvider);
    expect(c.read(assistantDraftProvider).date, LocalDate(2026, 12, 23));
  });

  test('los grupos son los de la base: un grupo nuevo se reconoce y uno '
      'borrado se quita', () async {
    final c = montar();
    c.read(assistantInputProvider.notifier).setText('pesas en gimnasio');
    grupos.add([grupo('g1', 'Gimnasio')]);
    await pumpEventQueue();
    expect(c.read(assistantDraftProvider).groupId, 'g1');
    expect(c.read(assistantDraftProvider).title, 'Pesas');

    grupos.add(const []);
    await pumpEventQueue();
    final d = c.read(assistantDraftProvider);
    expect(d.groupId, isNull);
    expect(d.title, 'Pesas en gimnasio');
  });

  test('un cambio a mano sobrevive al texto; vaciar el texto los borra', () {
    final c = montar();
    final n = c.read(assistantInputProvider.notifier);
    n.setText('mañana a las 9 dentista');
    n.setStartTime(15 * 60);
    n.setText('mañana a las 9 dentista con Ana');
    expect(c.read(assistantDraftProvider).startTime, 15 * 60);
    n.setText('');
    expect(c.read(assistantInputProvider).overrides.isEmpty, isTrue);
    n.setText('mañana a las 9 dentista');
    expect(c.read(assistantDraftProvider).startTime, 9 * 60);
  });

  test('el texto se corta en 500 caracteres', () {
    final c = montar();
    c.read(assistantInputProvider.notifier).setText('a' * 800);
    expect(c.read(assistantInputProvider).text.length, maxAssistantText);
  });

  test('quitar la repetición deja su primera fecha', () {
    final c = montar();
    final n = c.read(assistantInputProvider.notifier);
    n.setText('pesas los lunes y jueves a las 18:00');
    final primera = c.read(assistantDraftProvider).recurrence!.start;
    n.removeRecurrence(primera);
    final d = c.read(assistantDraftProvider);
    expect(d.recurrence, isNull);
    expect(d.date, primera);
    expect(d.startTime, 18 * 60);
  });

  test('quitar la hora quita la duración y la alarma', () {
    final c = montar();
    final n = c.read(assistantInputProvider.notifier);
    n.setText('mañana de 9 a 9:30 dentista avísame 10 minutos antes');
    n.removeStartTime();
    final d = c.read(assistantDraftProvider);
    expect(d.durationMinutes, isNull);
    expect(d.alarmOffsetMinutes, isNull);
    expect(d.date, LocalDate(2026, 12, 23)); // mañana, en Madrid
  });

  test('al cambiar de día se vuelve a interpretar con el día nuevo', () {
    // Dicha a las 23:59 del 22 en Madrid (22:59 UTC).
    reloj = DateTime.utc(2026, 12, 22, 22, 59);
    final c = montar();
    c.read(assistantInputProvider.notifier).setText('mañana llamar');
    expect(c.read(assistantDraftProvider).date, LocalDate(2026, 12, 23));
    // Pasa la medianoche: ya es el 23 y «mañana» es el 24.
    reloj = DateTime.utc(2026, 12, 22, 23, 1);
    c.invalidate(currentDayProvider);
    expect(c.read(assistantDraftProvider).date, LocalDate(2026, 12, 24));
  });

  group('solape', () {
    final dia = LocalDate(2026, 12, 23);

    test('avisa de la tarea con la que se cruza', () async {
      repo.respuesta = (r) =>
          Stream.value([otra('a', 'Reunión', dia, 9 * 60, 60)]);
      final c = montar();
      c.listen(assistantOverlapsProvider, (_, _) {});
      c
          .read(assistantInputProvider.notifier)
          .setText('mañana de 9:30 a 10 dentista');
      expect(await c.read(assistantOverlapsProvider.future), ['Reunión']);
    });

    test('sin duración no hay solape', () async {
      repo.respuesta = (r) =>
          Stream.value([otra('a', 'Reunión', dia, 9 * 60, 60)]);
      final c = montar();
      c.listen(assistantOverlapsProvider, (_, _) {});
      c
          .read(assistantInputProvider.notifier)
          .setText('mañana a las 9:30 dentista');
      expect(await c.read(assistantOverlapsProvider.future), isEmpty);
    });

    test('una repetición se compara por su primera fecha', () async {
      final primera = LocalDate(2026, 12, 24);
      repo.respuesta = (r) => Stream.value([
        if (r.from == primera) otra('a', 'Reunión', primera, 18 * 60, 60),
      ]);
      final c = montar();
      c.listen(assistantOverlapsProvider, (_, _) {});
      c
          .read(assistantInputProvider.notifier)
          .setText('pesas los lunes y jueves de 18:00 a 18:30');
      expect(await c.read(assistantOverlapsProvider.future), ['Reunión']);
    });

    test('se descarta un resultado viejo', () async {
      final lenta = Completer<List<TaskOccurrence>>();
      repo.respuesta = (r) => r.from == dia
          ? Stream.fromFuture(lenta.future)
          : Stream.value([otra('b', 'Otra', r.from, 9 * 60, 60)]);
      final c = montar();
      final vistos = <List<String>>[];
      c.listen(assistantOverlapsProvider, (_, v) {
        if (v.hasValue) vistos.add(v.requireValue);
      });
      final n = c.read(assistantInputProvider.notifier);
      n.setText('mañana de 9:30 a 10 dentista'); // consulta lenta (el 23)
      await pumpEventQueue();
      n.setText('pasado mañana de 9:30 a 10 dentista'); // consulta rápida
      await pumpEventQueue();
      expect(vistos.last, ['Otra']);
      // La vieja llega tarde: no cambia lo que se ve.
      lenta.complete([otra('a', 'Vieja', dia, 9 * 60, 60)]);
      await pumpEventQueue();
      expect(c.read(assistantOverlapsProvider).requireValue, ['Otra']);
      expect(vistos.expand((e) => e), isNot(contains('Vieja')));
    });
  });
}
