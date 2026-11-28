import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/alarms/alarm_planner.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';

const _madrid = 'Europe/Madrid';

LocalDate _d(String s) => LocalDate.parse(s);

DateTime _utc(int y, int mo, int d, int h, [int mi = 0]) =>
    DateTime.utc(y, mo, d, h, mi);

AlarmTask _semanal({
  String id = 't1',
  List<int> days = const [1, 4],
  int start = 10 * 60,
  int? offset = 10,
  String from = '2027-01-01',
}) => AlarmTask(
  task: EngineTask(
    id: id,
    startTime: start,
    recurrenceType: RecurrenceType.weekly,
    recurrenceDays: days,
    recurrenceStartDate: _d(from),
  ),
  title: 'Tarea $id',
  alarmOffsetMinutes: offset,
);

AlarmTask _puntual({
  String id = 'p1',
  required String date,
  int? start,
  int? offset,
  int? alarmTime,
}) => AlarmTask(
  task: EngineTask(id: id, scheduledDate: _d(date), startTime: start),
  title: 'Puntual $id',
  alarmOffsetMinutes: offset,
  alarmTime: alarmTime,
);

List<PlannedAlarm> _plan(
  List<AlarmTask> tasks, {
  required DateTime now,
  String zone = _madrid,
  List<EngineException> exceptions = const [],
  List<EngineCompletion> completions = const [],
}) => planAlarms(
  tasks: tasks,
  exceptions: exceptions,
  completions: completions,
  now: now,
  userZone: zone,
);

void main() {
  setUpAll(initTimeZones);

  // Lunes 2027-02-01 08:00 en Madrid (UTC+1).
  final lunes = _utc(2027, 2, 1, 7);

  test(
    'lunes y jueves con 10 min antes: una alarma por ocurrencia en 14 días',
    () {
      final r = _plan([_semanal()], now: lunes);
      // El lunes 15 a las 09:50 (08:50 UTC) queda fuera de los 14 días.
      expect(r.map((a) => a.occurrenceDate.toString()), [
        '2027-02-01',
        '2027-02-04',
        '2027-02-08',
        '2027-02-11',
      ]);
      expect(r.first.fireAt, _utc(2027, 2, 1, 8, 50));
    },
  );

  test('una ocurrencia hecha no tiene alarma', () {
    final r = _plan(
      [_semanal()],
      now: lunes,
      completions: [
        EngineCompletion(taskId: 't1', occurrenceDate: _d('2027-02-04')),
      ],
    );
    expect(r.map((a) => a.occurrenceDate), isNot(contains(_d('2027-02-04'))));
    expect(r, hasLength(3));
  });

  test('0 minutos antes suena a la hora de inicio', () {
    final r = _plan([
      _puntual(date: '2027-02-02', start: 9 * 60, offset: 0),
    ], now: lunes);
    expect(r.single.fireAt, _utc(2027, 2, 2, 8));
  });

  test('alarma de las 00:05 con 30 min antes cae el día anterior', () {
    final r = _plan([
      _puntual(date: '2027-02-03', start: 5, offset: 30),
    ], now: lunes);
    // 00:05 - 30 min = 23:35 del 2-2 en Madrid = 22:35 UTC.
    expect(r.single.fireAt, _utc(2027, 2, 2, 22, 35));
    expect(r.single.occurrenceDate, _d('2027-02-03'));
  });

  test('la ventana empieza el día anterior a hoy (alarma de ayer, ocurrencia '
      'de hoy)', () {
    // 22:00 UTC del 1-2 = 23:00 en Madrid; ocurrencia del 2-2 a las 00:05 con
    // 30 min antes suena a las 23:35 del 1-2.
    final now = _utc(2027, 2, 1, 22);
    final r = _plan([
      _puntual(date: '2027-02-02', start: 5, offset: 30),
    ], now: now);
    expect(r.single.fireAt, _utc(2027, 2, 1, 22, 35));
  });

  test('si la alarma del día anterior ya pasó, no sale', () {
    final r = _plan([
      _puntual(date: '2027-02-01', start: 5, offset: 30),
    ], now: lunes);
    expect(r, isEmpty);
  });

  test('hora fija en una tarea sin hora', () {
    final r = _plan([
      _puntual(date: '2027-02-02', alarmTime: 8 * 60 + 30),
    ], now: lunes);
    expect(r.single.fireAt, _utc(2027, 2, 2, 7, 30));
  });

  test('una tarea sin alarma no genera nada', () {
    final r = _plan([_puntual(date: '2027-02-02', start: 9 * 60)], now: lunes);
    expect(r, isEmpty);
  });

  test('MOVE usa la fecha y la hora nuevas', () {
    final r = _plan(
      [_semanal()],
      now: lunes,
      exceptions: [
        EngineException(
          taskId: 't1',
          occurrenceDate: _d('2027-02-04'),
          kind: ExceptionKind.move,
          newDate: _d('2027-02-05'),
          newStartTime: 18 * 60,
        ),
      ],
    );
    final movida = r.firstWhere((a) => a.occurrenceDate == _d('2027-02-04'));
    // 18:00 - 10 min = 17:50 Madrid = 16:50 UTC del 5-2.
    expect(movida.fireAt, _utc(2027, 2, 5, 16, 50));
  });

  test('SKIP no tiene alarma', () {
    final r = _plan(
      [_semanal()],
      now: lunes,
      exceptions: [
        EngineException(
          taskId: 't1',
          occurrenceDate: _d('2027-02-04'),
          kind: ExceptionKind.skip,
        ),
      ],
    );
    expect(r.map((a) => a.occurrenceDate), isNot(contains(_d('2027-02-04'))));
    expect(r, hasLength(3));
  });

  test('las alarmas pasadas quedan fuera', () {
    // 09:55 Madrid del lunes: la de las 09:50 ya pasó.
    final r = _plan([_semanal()], now: _utc(2027, 2, 1, 8, 55));
    expect(r.first.occurrenceDate, _d('2027-02-04'));
  });

  test('límite de 14 días: justo en el límite entra, un minuto después no', () {
    final limite = lunes.add(const Duration(days: 14));
    // 08:00 Madrid del 15-2 = 07:00 UTC = justo el límite.
    expect(toInstant(_d('2027-02-15'), 8 * 60, _madrid), limite);
    final r = _plan([
      _puntual(id: 'a', date: '2027-02-15', start: 8 * 60, offset: 0),
      _puntual(id: 'b', date: '2027-02-15', start: 8 * 60 + 1, offset: 0),
    ], now: lunes);
    expect(r.map((a) => a.taskId), ['a']);
  });

  test('con 500 posibles salen las 400 más próximas, en orden', () {
    final tareas = [
      for (var i = 0; i < 500; i++)
        _puntual(
          id: 'p${i.toString().padLeft(3, '0')}',
          date: '2027-02-02',
          start: 600 + (i % 100),
          offset: 0,
        ),
    ];
    final r = _plan(tareas, now: lunes);
    expect(r, hasLength(kMaxAlarms));
    for (var i = 1; i < r.length; i++) {
      expect(r[i].fireAt.isBefore(r[i - 1].fireAt), isFalse);
    }
    // Cinco por minuto (600..699): el corte deja fuera de 680 en adelante.
    // 679 min = 11:19 Madrid = 10:19 UTC.
    expect(r.last.fireAt, _utc(2027, 2, 2, 10, 19));
  });

  test('cambio de hora en Europe/Madrid: 09:00 antes y después del 28-3', () {
    final r = _plan([
      _semanal(
        days: [1, 2, 3, 4, 5, 6, 7],
        start: 9 * 60,
        offset: 0,
        from: '2027-03-01',
      ),
    ], now: _utc(2027, 3, 26, 0));
    final antes = r.firstWhere((a) => a.occurrenceDate == _d('2027-03-27'));
    final despues = r.firstWhere((a) => a.occurrenceDate == _d('2027-03-29'));
    expect(antes.fireAt, _utc(2027, 3, 27, 8));
    expect(despues.fireAt, _utc(2027, 3, 29, 7));
  });

  test('cambiar la zona mantiene la hora de reloj y cambia el instante', () {
    final tarea = _puntual(date: '2027-02-02', start: 9 * 60, offset: 0);
    final madrid = _plan([tarea], now: lunes);
    final bogota = _plan([tarea], now: lunes, zone: 'America/Bogota');
    expect(madrid.single.fireAt, _utc(2027, 2, 2, 8));
    expect(bogota.single.fireAt, _utc(2027, 2, 2, 14)); // UTC-5
  });

  test('"hoy" se calcula en la zona del usuario', () {
    // 23:30 UTC del 1-2 ya es 2-2 en Madrid: la de las 00:10 del 2-2 (23:10
    // UTC) pasó; la de las 09:00 no.
    final now = _utc(2027, 2, 1, 23, 30);
    final r = _plan([
      _puntual(id: 'a', date: '2027-02-02', start: 10, offset: 0),
      _puntual(id: 'b', date: '2027-02-02', start: 9 * 60, offset: 0),
    ], now: now);
    expect(r.map((a) => a.taskId), ['b']);
  });

  test('título y texto de la notificación', () {
    final r = _plan([
      _puntual(date: '2027-02-02', start: 9 * 60, offset: 10),
    ], now: lunes);
    expect(r.single.title, 'Puntual p1');
    expect(r.single.body, 'A las 09:00');
  });
}
