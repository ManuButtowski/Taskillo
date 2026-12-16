// T004: proveedores de las vistas (research R2, R3 y R11).
import 'dart:async';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/schedule/schedule_providers.dart';
import 'package:taskillo/features/tasks/pending_deletions.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';
import 'package:taskillo/sync/outbox.dart';

// "Hoy" fijo: miércoles 10 de marzo de 2027.
final hoy = LocalDate(2027, 3, 10);

/// Espera al primer dato del proveedor con la base real.
Future<List<TaskOccurrence>> _datos(
  ProviderContainer c,
  ProviderListenable<AsyncValue<List<TaskOccurrence>>> p,
) async {
  final listo = Completer<List<TaskOccurrence>>();
  final sub = c.listen<AsyncValue<List<TaskOccurrence>>>(p, (_, v) {
    if (v.hasValue && !listo.isCompleted) listo.complete(v.value);
  }, fireImmediately: true);
  addTearDown(sub.close);
  return listo.future.timeout(const Duration(seconds: 5));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUpAll(initTimeZones);

  group('día seleccionado (R2)', () {
    testWidgets('null sigue a "hoy" al pasar la medianoche', (tester) async {
      // 23:59 del 10-3-2027 en Madrid (UTC+1) = 22:59 UTC.
      var ahora = DateTime.utc(2027, 3, 10, 22, 59);
      final c = ProviderContainer(
        overrides: [
          clockProvider.overrideWithValue(() => ahora),
          userTimeZoneProvider.overrideWithValue('Europe/Madrid'),
        ],
      );
      addTearDown(c.dispose);
      final vistos = <LocalDate>[];
      c.listen(
        viewedDayProvider,
        (_, d) => vistos.add(d),
        fireImmediately: true,
      );

      expect(c.read(selectedDayProvider), isNull);
      expect(c.read(viewedDayProvider), hoy);

      ahora = DateTime.utc(2027, 3, 10, 23, 1); // ya es el 11 en Madrid
      await tester.pump(intervaloCambioDeDia + const Duration(seconds: 1));
      expect(c.read(viewedDayProvider), hoy.addDays(1));
      expect(vistos, [hoy, hoy.addDays(1)]);
    });

    // cableado: viewedDayProvider (falla si el día sin elegir no sigue a hoy)
    test('un día fijado no se mueve y null vuelve a hoy', () {
      final c = ProviderContainer(
        overrides: [todayProvider.overrideWithValue(() => hoy)],
      );
      addTearDown(c.dispose);
      c.read(selectedDayProvider.notifier).select(LocalDate(2027, 3, 17));
      expect(c.read(viewedDayProvider), LocalDate(2027, 3, 17));
      c.read(selectedDayProvider.notifier).select(null);
      expect(c.read(viewedDayProvider), hoy);
    });
  });

  group('calendario (R11)', () {
    // cableado: calendarAnchorDayProvider (falla si el ancla nula no sigue a hoy)
    test('modo y fecha ancla se conservan; el ancla null sigue a hoy', () {
      // Semana por defecto (research R2 de la 005).
      final c = ProviderContainer(
        overrides: [todayProvider.overrideWithValue(() => hoy)],
      );
      addTearDown(c.dispose);
      expect(c.read(calendarModeProvider), CalendarMode.week);
      expect(c.read(calendarAnchorDayProvider), hoy);
      c.read(calendarModeProvider.notifier).set(CalendarMode.month);
      c.read(calendarAnchorProvider.notifier).set(LocalDate(2027, 4, 2));
      expect(c.read(calendarModeProvider), CalendarMode.month);
      expect(c.read(calendarAnchorDayProvider), LocalDate(2027, 4, 2));
      c.read(calendarAnchorProvider.notifier).set(null);
      expect(c.read(calendarAnchorDayProvider), hoy);
    });
  });

  group('ocurrencias por día y rango (R3)', () {
    late AppDatabase db;
    late TasksRepository repo;
    late ProviderContainer c;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      repo = TasksRepository(
        db,
        Outbox(db),
        onLocalChange: () {},
        today: () => hoy,
        timeZone: () => 'Europe/Madrid',
        now: () => DateTime.utc(2027, 3, 10, 9, 30),
      );
      c = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          tasksRepositoryProvider.overrideWithValue(repo),
          todayProvider.overrideWithValue(() => hoy),
          ventanaDeshacerProvider.overrideWithValue(
            const Duration(milliseconds: 50),
          ),
        ],
      );
    });
    tearDown(() async {
      c.dispose();
      await db.close();
    });

    test('23:00 + 120 min sale en el día 1 y en el 2, y no en el 3', () async {
      await repo.create(
        TaskValues(
          title: 'Guardia',
          scheduledDate: hoy,
          startTime: 23 * 60,
          durationMinutes: 120,
        ),
      );
      expect(await _datos(c, dayOccurrencesProvider(hoy)), hasLength(1));
      final d2 = await _datos(c, dayOccurrencesProvider(hoy.addDays(1)));
      expect(d2.single.task.title, 'Guardia');
      expect(await _datos(c, dayOccurrencesProvider(hoy.addDays(2))), isEmpty);
    });

    test('el rango pide todos sus días', () async {
      await repo.create(TaskValues(title: 'A', scheduledDate: hoy));
      await repo.create(TaskValues(title: 'B', scheduledDate: hoy.addDays(5)));
      await repo.create(TaskValues(title: 'C', scheduledDate: hoy.addDays(9)));
      final r = await _datos(
        c,
        rangeOccurrencesProvider((hoy, hoy.addDays(6))),
      );
      expect(r.map((o) => o.task.title), ['A', 'B']);
    });

    test('lo pendiente de borrar no sale', () async {
      final t = await repo.create(TaskValues(title: 'A', scheduledDate: hoy));
      await repo.create(TaskValues(title: 'B', scheduledDate: hoy));
      expect(await _datos(c, dayOccurrencesProvider(hoy)), hasLength(2));

      await c
          .read(pendingDeletionsProvider.notifier)
          .programar(tareas: {t.id}, escribir: () => repo.delete(t.id));
      expect(
        (await _datos(c, dayOccurrencesProvider(hoy))).map((o) => o.task.title),
        ['B'],
      );
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
  });
}
