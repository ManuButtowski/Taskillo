import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/features/today_widget/today_snapshot.dart';

/// Lunes 14-12-2026 a las 09:00 UTC (10:00 en Madrid).
final _ahora = DateTime.utc(2026, 12, 14, 9);

const _hoy = '2026-12-14';

LocalTask _tarea(
  String id, {
  String? titulo,
  String? fecha = _hoy,
  int? hora,
  String? grupo,
  String? repeticion,
  String? dias,
  String? desde,
}) => LocalTask(
  id: id,
  groupId: grupo,
  title: titulo ?? 'Tarea $id',
  scheduledDate: repeticion == null ? fecha : null,
  startTime: hora,
  recurrenceType: repeticion,
  recurrenceDays: dias,
  recurrenceStartDate: repeticion == null ? null : (desde ?? '2026-12-01'),
);

LocalTaskGroup _grupo(
  String id, {
  String color = '#22C55E',
  bool visible = true,
}) => LocalTaskGroup(isVisibleToFriends: false, privateScheduleMode: 'BUSY', 
  id: id,
  name: 'Grupo $id',
  colorHex: color,
  sortOrder: 0,
  isVisibleInWidget: visible,
);

LocalTaskCompletion _hecha(String taskId, String fecha) => LocalTaskCompletion(
  id: 'c-$taskId-$fecha',
  taskId: taskId,
  occurrenceDate: fecha,
  completedAt: 0,
  hasPhoto: false,
  publishPending: false,
);

LocalTaskException _saltada(String taskId, String fecha) => LocalTaskException(
  id: 'e-$taskId-$fecha',
  taskId: taskId,
  occurrenceDate: fecha,
  kind: 'SKIP',
);

LocalTaskException _movida(
  String taskId,
  String original, {
  String? nueva,
  int? hora,
}) => LocalTaskException(
  id: 'e-$taskId-$original',
  taskId: taskId,
  occurrenceDate: original,
  kind: 'MOVE',
  newDate: nueva,
  newStartTime: hora,
);

Map<String, Object?> _instantanea({
  List<LocalTask> tareas = const [],
  List<LocalTaskException> excepciones = const [],
  List<LocalTaskCompletion> completados = const [],
  List<LocalTaskGroup> grupos = const [],
  Set<String> ocultas = const {},
  String zona = 'Europe/Madrid',
  DateTime? ahora,
}) =>
    jsonDecode(
          buildTodaySnapshot(
            tasks: tareas,
            exceptions: excepciones,
            completions: completados,
            groups: grupos,
            hiddenTaskIds: ocultas,
            timezone: zona,
            generation: 'gen-1',
            now: ahora ?? _ahora,
          ).encode(),
        )
        as Map<String, Object?>;

/// Elementos del día [fecha].
List<Map<String, Object?>> _dia(
  Map<String, Object?> json, [
  String fecha = _hoy,
]) => [
  for (final e in (json['days']! as Map<String, Object?>)[fecha]! as List)
    e as Map<String, Object?>,
];

List<Object?> _ids(Map<String, Object?> json, [String fecha = _hoy]) => [
  for (final e in _dia(json, fecha)) e['taskId'],
];

void main() {
  test('JSON exacto del contrato (v 1)', () {
    final json = _instantanea(
      tareas: [_tarea('a', titulo: 'Gimnasio', hora: 450, grupo: 'g')],
      grupos: [_grupo('g')],
    );

    expect(json, {
      'v': 1,
      'state': 'signedIn',
      'generation': 'gen-1',
      'timezone': 'Europe/Madrid',
      'generatedAt': _ahora.millisecondsSinceEpoch,
      'days': {
        '2026-12-14': [
          {
            'taskId': 'a',
            'occurrenceDate': '2026-12-14',
            'title': 'Gimnasio',
            'startTime': '07:30',
            'colorHex': '#22C55E',
          },
        ],
        '2026-12-15': <Object?>[],
        '2026-12-16': <Object?>[],
        '2026-12-17': <Object?>[],
        '2026-12-18': <Object?>[],
        '2026-12-19': <Object?>[],
        '2026-12-20': <Object?>[],
      },
    });
  });

  test('los 7 días están presentes aunque no haya nada', () {
    final dias = _instantanea()['days']! as Map<String, Object?>;

    expect(dias.keys, [
      for (var d = 14; d <= 20; d++) '2026-12-$d',
    ]);
    expect(dias.values, everyElement(isEmpty));
  });

  test('hoy es el de la zona del usuario, no el de UTC', () {
    final json = _instantanea(
      zona: 'Pacific/Auckland',
      ahora: DateTime.utc(2026, 12, 14, 20),
    );

    expect((json['days']! as Map).keys.first, '2026-12-15');
  });

  test('con hora por hora y después las sin hora', () {
    final json = _instantanea(
      tareas: [
        _tarea('sin'),
        _tarea('tarde', hora: 1080),
        _tarea('pronto', hora: 450),
      ],
    );

    expect(_ids(json), ['pronto', 'tarde', 'sin']);
    expect(_dia(json).last['startTime'], isNull);
  });

  test('cada tarea en su día; las de otros días y las sin fecha no entran', () {
    final json = _instantanea(
      tareas: [
        _tarea('hoy'),
        _tarea('manana', fecha: '2026-12-15'),
        _tarea('ayer', fecha: '2026-12-13'),
        _tarea('lejos', fecha: '2026-12-21'),
        _tarea('sinfecha', fecha: null),
      ],
    );

    expect(_ids(json), ['hoy']);
    expect(_ids(json, '2026-12-15'), ['manana']);
    final todas = [
      for (final d in (json['days']! as Map<String, Object?>).keys)
        ..._ids(json, d),
    ];
    expect(todas, ['hoy', 'manana']);
  });

  test('excluye las completadas y las saltadas', () {
    final json = _instantanea(
      tareas: [
        _tarea('hecha'),
        _tarea('saltada', repeticion: 'DAILY'),
        _tarea('queda'),
      ],
      completados: [_hecha('hecha', _hoy)],
      excepciones: [_saltada('saltada', _hoy)],
    );

    expect(_ids(json), ['queda']);
    expect(_ids(json, '2026-12-15'), ['saltada']);
  });

  test('una recurrente con el completado de hoy vuelve mañana', () {
    final json = _instantanea(
      tareas: [_tarea('diaria', repeticion: 'DAILY')],
      completados: [_hecha('diaria', _hoy)],
    );

    expect(_ids(json), isEmpty);
    expect(_dia(json, '2026-12-15').single['occurrenceDate'], '2026-12-15');
  });

  test('las de tareas con borrado pendiente no entran', () {
    final json = _instantanea(
      tareas: [_tarea('borrando'), _tarea('queda')],
      ocultas: {'borrando'},
    );

    expect(_ids(json), ['queda']);
  });

  test('los grupos ocultos no entran; las tareas sin grupo siempre', () {
    final json = _instantanea(
      tareas: [
        _tarea('oculta', grupo: 'no', hora: 60),
        _tarea('visible', grupo: 'si', hora: 120),
        _tarea('suelta', hora: 180),
      ],
      grupos: [
        _grupo('no', visible: false),
        _grupo('si', color: '#3B82F6'),
      ],
    );

    expect(_ids(json), ['visible', 'suelta']);
    expect(_dia(json).first['colorHex'], '#3B82F6');
    expect(_dia(json).last['colorHex'], isNull);
  });

  test('una movida a hoy entra con su fecha original y la hora nueva', () {
    final json = _instantanea(
      tareas: [
        _tarea(
          'semanal',
          repeticion: 'WEEKLY',
          dias: '[6]', // sábado: el 12-12-2026
          hora: 540,
        ),
      ],
      excepciones: [
        _movida('semanal', '2026-12-12', nueva: _hoy, hora: 1080),
      ],
    );

    expect(_dia(json).single, {
      'taskId': 'semanal',
      'occurrenceDate': '2026-12-12',
      'title': 'Tarea semanal',
      'startTime': '18:00',
      'colorHex': null,
    });
  });

  test('una movida fuera de hoy no entra hoy, sí en su día nuevo', () {
    final json = _instantanea(
      tareas: [_tarea('semanal', repeticion: 'WEEKLY', dias: '[1]')],
      excepciones: [_movida('semanal', _hoy, nueva: '2026-12-16')],
    );

    expect(_ids(json), isEmpty);
    expect(_dia(json, '2026-12-16').single['occurrenceDate'], _hoy);
  });

  test('la de ayer que cruza la medianoche no entra', () {
    final ayer = LocalTask(
      id: 'nocturna',
      title: 'Turno',
      scheduledDate: '2026-12-13',
      startTime: 23 * 60,
      durationMinutes: 180,
    );

    expect(_ids(_instantanea(tareas: [ayer])), isEmpty);
  });

  test('signedOut: sin días, sin generation y sin zona', () {
    final json =
        jsonDecode(TodaySnapshot.signedOut(now: _ahora).encode())
            as Map<String, Object?>;

    expect(json, {
      'v': 1,
      'state': 'signedOut',
      'generatedAt': _ahora.millisecondsSinceEpoch,
      'days': <String, Object?>{},
    });
  });
}
