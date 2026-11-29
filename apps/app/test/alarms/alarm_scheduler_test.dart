import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/alarms/alarm_scheduler.dart';
import 'package:taskillo/data/local/database.dart';

final _ahora = DateTime.utc(2027, 1, 10, 9);

Future<int> _alarma(AppDatabase db, String taskId, DateTime fireAt) => db
    .into(db.scheduledAlarms)
    .insert(
      ScheduledAlarmsCompanion.insert(
        taskId: taskId,
        occurrenceDate: '2027-01-10',
        fireAt: fireAt.millisecondsSinceEpoch,
        title: 'Título de $taskId',
        body: 'Cuerpo',
      ),
    );

void main() {
  late AppDatabase db;
  late List<String> mostradas;
  late DateTime reloj;
  late DesktopAlarmScheduler scheduler;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    mostradas = [];
    reloj = _ahora;
    scheduler = DesktopAlarmScheduler(
      db: db,
      now: () => reloj,
      show: (id, title, body) async => mostradas.add(title),
    );
  });

  tearDown(() async {
    await scheduler.stop();
    await db.close();
  });

  test('muestra la vencida, no la repite y no muestra la futura', () async {
    await _alarma(db, 'vencida', _ahora.subtract(const Duration(minutes: 1)));
    await _alarma(db, 'futura', _ahora.add(const Duration(minutes: 5)));

    await scheduler.tick();
    await scheduler.tick();

    expect(mostradas, ['Título de vencida']);

    reloj = _ahora.add(const Duration(minutes: 6));
    await scheduler.tick();
    expect(mostradas, ['Título de vencida', 'Título de futura']);
  });

  test('descarta sin sonar la vencida hace 20 min', () async {
    final id = await _alarma(
      db,
      'dormida',
      _ahora.subtract(const Duration(minutes: 20)),
    );

    await scheduler.tick();

    expect(mostradas, isEmpty);
    final fila = await (db.select(
      db.scheduledAlarms,
    )..where((a) => a.notificationId.equals(id))).getSingle();
    expect(fila.firedAt, isNotNull);

    await scheduler.tick();
    expect(mostradas, isEmpty);
  });

  test('una alarma vencida hace justo 15 min todavía suena', () async {
    await _alarma(db, 'justa', _ahora.subtract(const Duration(minutes: 15)));
    await scheduler.tick();
    expect(mostradas, hasLength(1));
  });

  test('vaciada la tabla (cierre de sesión), la alarma de la cuenta anterior no suena', () async {
    await _alarma(db, 'de-A', _ahora.subtract(const Duration(minutes: 1)));
    // Cierre de sesión: se vacía la tabla y se para el temporizador.
    await db.delete(db.scheduledAlarms).go();
    await scheduler.start();
    await scheduler.cancelAll();
    await scheduler.tick();

    expect(scheduler.running, isFalse);
    expect(mostradas, isEmpty);
  });

  test(
    'tras stop (sesión caducada) una revisión en curso no muestra nada',
    () async {
      await _alarma(db, 'de-A', _ahora.subtract(const Duration(minutes: 1)));
      await scheduler.start();
      await scheduler.stop();
      await Future<void>.delayed(const Duration(milliseconds: 80));
      await scheduler.tick();
      expect(mostradas, isEmpty);

      // Al volver a entrar alguien, el temporizador se rearma y suena.
      await scheduler.start();
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(mostradas, ['Título de de-A']);
      await scheduler.stop();
    },
  );

  test('cancelAll para el temporizador', () async {
    await scheduler.start();
    expect(scheduler.running, isTrue);

    await scheduler.cancelAll();

    expect(scheduler.running, isFalse);
  });

  test('con el temporizador en marcha muestra la alarma y no la repite', () async {
    final rapido = DesktopAlarmScheduler(
      db: db,
      period: const Duration(milliseconds: 20),
      now: () => reloj,
      show: (id, title, body) async => mostradas.add(title),
    );
    addTearDown(rapido.stop);
    await _alarma(db, 'a', _ahora.subtract(const Duration(minutes: 1)));

    await rapido.start();
    await Future<void>.delayed(const Duration(milliseconds: 150));

    expect(mostradas, ['Título de a']);
  });

  test('un fallo al mostrar no detiene la revisión ni se repite', () async {
    final roto = DesktopAlarmScheduler(
      db: db,
      now: () => reloj,
      show: (id, title, body) async => throw StateError('sin sistema'),
    );
    await _alarma(db, 'a', _ahora.subtract(const Duration(minutes: 1)));
    await roto.tick();
    await roto.tick();
    final f = await db.select(db.scheduledAlarms).getSingle();
    expect(f.firedAt, isNotNull);
  });
}
