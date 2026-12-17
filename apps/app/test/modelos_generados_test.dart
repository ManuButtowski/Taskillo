import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/data/generated/exports.dart';

Map<String, Object?> _fila({
  String id = '019310',
  String name = 'Gimnasio',
  String colorHex = '#22C55E',
  String? icon = 'fitness_center',
  int sortOrder = 0,
  String? deletedAt,
  int version = 1,
  int serverSeq = 120,
}) => {
  'id': id,
  'name': name,
  'colorHex': colorHex,
  'icon': icon,
  'sortOrder': sortOrder,
  'isVisibleInWidget': true,
  'isVisibleToFriends': false,
  'privateScheduleMode': 'BUSY',
  'createdAt': '2026-12-01T10:00:00.000Z',
  'updatedAt': '2026-12-01T10:00:00.000Z',
  'deletedAt': deletedAt,
  'version': version,
  'serverSeq': serverSeq,
};

void main() {
  test('un TaskGroupInput sin isVisibleInWidget no envía el campo (ni como null): '
      'un cambio encolado antes de la spec 006 sube igual', () {
    const antiguo = {
      'name': 'Casa',
      'colorHex': '#3B82F6',
      'icon': null,
      'sortOrder': 0,
    };
    expect(TaskGroupInput.fromJson(antiguo).toJson(), antiguo);
  });

  test('los modelos generados leen la respuesta de login del contrato', () {
    final r = AuthResponse.fromJson({
      'user': {
        'id': 'u1',
        'email': 'a@b.com',
        'username': 'ana',
        'displayName': 'Ana',
        'timezone': 'Europe/Madrid',
        'socialEnabled': false,
        'shareSchedule': true,
        'photosEnabled': true,
      },
      'tokens': {'accessToken': 'a', 'refreshToken': 'r', 'expiresIn': 900},
    });
    expect(r.user.username, 'ana');
    expect(r.user.socialEnabled, isFalse);
    expect(r.user.shareSchedule, isTrue);
    expect(r.user.photosEnabled, isTrue);
    expect(r.tokens.expiresIn, 900);
  });

  test('el formato de error del contrato se lee con código y mensaje', () {
    final e = Error2.fromJson({
      'error': {'code': 'device_id_conflict', 'message': 'x'},
    });
    expect(e.error.code, 'device_id_conflict');
  });

  group('sincronización (ejemplos de contracts/api.md)', () {
    test('PushRequest lee y reescribe un upsert y un delete', () {
      final r = PushRequest.fromJson({
        'changes': [
          {
            'changeId': '0193a1',
            'entity': 'taskGroup',
            'op': 'upsert',
            'id': '019310',
            'baseVersion': null,
            'taskGroup': {
              'name': 'Gimnasio',
              'colorHex': '#22c55e',
              'icon': 'fitness_center',
              'sortOrder': 0,
            },
          },
          {
            'changeId': '0193a2',
            'entity': 'taskGroup',
            'op': 'delete',
            'id': '019307',
            'baseVersion': 3,
          },
        ],
      });
      expect(r.changes, hasLength(2));
      expect(r.changes[0].op, SyncOp.upsert);
      expect(r.changes[0].baseVersion, isNull);
      expect(r.changes[0].taskGroup!.name, 'Gimnasio');
      expect(r.changes[1].op, SyncOp.delete);
      expect(r.changes[1].baseVersion, 3);
      expect(r.changes[1].taskGroup, isNull);
      final cambios = r.toJson()['changes'] as List;
      expect((cambios[0] as Map)['baseVersion'], isNull);
      expect((cambios[1] as Map).containsKey('taskGroup'), isFalse);
    });

    test('PushResponse lee resultados con la fila del servidor', () {
      final r = PushResponse.fromJson({
        'results': [
          {'changeId': '0193a1', 'status': 'applied', 'taskGroup': _fila()},
          {
            'changeId': '0193a2',
            'status': 'applied',
            'taskGroup': _fila(
              id: '019307',
              name: 'Casa',
              icon: null,
              deletedAt: '2026-12-01T10:00:00.000Z',
              version: 4,
              serverSeq: 121,
            ),
          },
        ],
      });
      expect(r.results[0].status, PushStatus.applied);
      final fila = r.results[0].taskGroup!;
      expect(fila.colorHex, '#22C55E');
      expect(fila.serverSeq, 120);
      expect(fila.deletedAt, isNull);
      expect(fila.createdAt, DateTime.utc(2026, 12, 1, 10));
      final borrada = r.results[1].taskGroup!;
      expect(borrada.deletedAt, DateTime.utc(2026, 12, 1, 10));
      expect(borrada.version, 4);
      expect(borrada.icon, isNull);
    });

    test('PullResponse lee cursor, hasMore y filas', () {
      final r = PullResponse.fromJson({
        'cursor': 121,
        'hasMore': false,
        'taskGroups': [_fila()],
        'tasks': [],
        'taskExceptions': [],
        'taskCompletions': [],
        'entidadFutura': [1],
      });
      expect(r.cursor, 121);
      expect(r.hasMore, isFalse);
      expect(r.taskGroups.single!.id, '019310');
      // Un array de una entidad futura se ignora sin fallar.
      expect(r.additionalProperties.containsKey('entidadFutura'), isTrue);
    });
  });

  group('tareas (ejemplos de contracts/api.md de la 003)', () {
    const meta = {
      'createdAt': '2026-12-01T10:00:00.000Z',
      'updatedAt': '2026-12-01T10:00:00.000Z',
      'deletedAt': null,
      'version': 1,
      'serverSeq': 200,
    };

    test('PushRequest lee completado, excepción y tarea', () {
      final r = PushRequest.fromJson({
        'changes': [
          {
            'changeId': '0193b1',
            'entity': 'taskCompletion',
            'op': 'upsert',
            'id': 'c1',
            'baseVersion': null,
            'taskCompletion': {
              'taskId': '0193x20',
              'occurrenceDate': '2026-12-07',
              'completedAt': '2026-12-07T17:10:00.000Z',
            },
          },
          {
            'changeId': '0193b2',
            'entity': 'taskException',
            'op': 'upsert',
            'id': 'e1',
            'baseVersion': null,
            'taskException': {
              'taskId': '0193x20',
              'occurrenceDate': '2026-12-10',
              'kind': 'MOVE',
              'newDate': null,
              'newStartTime': '20:00',
              'newDurationMinutes': null,
            },
          },
          {
            'changeId': '0193b3',
            'entity': 'task',
            'op': 'upsert',
            'id': '0193x20',
            'baseVersion': null,
            'task': {
              'groupId': null,
              'title': 'Correr',
              'notes': null,
              'scheduledDate': null,
              'startTime': '09:30',
              'durationMinutes': 45,
              'alarmOffsetMinutes': 10,
              'alarmTime': null,
              'recurrenceType': 'WEEKLY',
              'recurrenceDays': [1, 4],
              'recurrenceStartDate': '2026-12-01',
              'recurrenceEndDate': null,
            },
          },
        ],
      });
      expect(
        r.changes[0].taskCompletion!.completedAt,
        DateTime.utc(2026, 12, 7, 17, 10),
      );
      expect(r.changes[1].taskException!.kind, ExceptionKind.move);
      expect(r.changes[1].taskException!.newStartTime, '20:00');
      final t = r.changes[2].task!;
      expect(t.recurrenceType, RecurrenceType.weekly);
      expect(t.recurrenceDays, [1, 4]);
      expect(t.startTime, '09:30');
      expect(t.durationMinutes, 45);
      expect(t.scheduledDate, isNull);
    });

    test('PullResponse lee tareas, excepciones y completados', () {
      final r = PullResponse.fromJson({
        'cursor': 210,
        'hasMore': false,
        'taskGroups': [],
        'tasks': [
          {
            'id': 't1',
            'groupId': null,
            'title': 'Pagar el alquiler',
            'notes': 'Transferencia',
            'scheduledDate': '2026-12-31',
            'startTime': null,
            'durationMinutes': null,
            'alarmOffsetMinutes': null,
            'alarmTime': '08:00',
            'recurrenceType': null,
            'recurrenceDays': null,
            'recurrenceStartDate': null,
            'recurrenceEndDate': null,
            ...meta,
          },
        ],
        'taskExceptions': [
          {
            'id': 'e1',
            'taskId': 't1',
            'occurrenceDate': '2026-12-10',
            'kind': 'SKIP',
            'newDate': null,
            'newStartTime': null,
            'newDurationMinutes': null,
            ...meta,
          },
        ],
        'taskCompletions': [
          {
            'id': 'c1',
            'taskId': 't1',
            'occurrenceDate': '2026-12-31',
            'completedAt': '2026-12-31T09:00:00.000Z',
            'pointsAwarded': 1,
            'cupDate': '2026-12-31',
            // Spec 009: la parte social del completado (la clave de la foto nunca viaja).
            'comment': 'Por fin',
            'publishedAt': '2026-12-31T09:00:01.234Z',
            'postId': '01890000-0000-4000-8000-000000000001',
            'hasPhoto': true,
            ...meta,
          },
        ],
      });
      expect(r.tasks.single!.title, 'Pagar el alquiler');
      expect(r.tasks.single!.alarmTime, '08:00');
      expect(r.tasks.single!.serverSeq, 200);
      expect(r.taskExceptions.single!.kind, ExceptionKind.skip);
      expect(r.taskCompletions.single!.occurrenceDate, '2026-12-31');
      expect(r.taskCompletions.single!.pointsAwarded, 1);
      expect(r.taskCompletions.single!.cupDate, '2026-12-31');
      expect(r.taskCompletions.single!.comment, 'Por fin');
      expect(r.taskCompletions.single!.publishedAt, DateTime.utc(2026, 12, 31, 9, 0, 1, 234));
      expect(r.taskCompletions.single!.postId, '01890000-0000-4000-8000-000000000001');
      expect(r.taskCompletions.single!.hasPhoto, isTrue);
    });

    test('UpdateMeRequest admite la zona horaria', () {
      final r = UpdateMeRequest.fromJson({'timezone': 'America/Bogota'});
      expect(r.timezone, 'America/Bogota');
      expect(r.displayName, isNull);
      expect(r.toJson()['timezone'], 'America/Bogota');
    });
  });

  test('SQLite en memoria se abre en el test', () async {
    final db = NativeDatabase.memory();
    await db.ensureOpen(_Usuario());
    await db.runCustom('CREATE TABLE t (id INTEGER PRIMARY KEY, v TEXT)');
    await db.runInsert('INSERT INTO t (v) VALUES (?)', ['hola']);
    final filas = await db.runSelect('SELECT v FROM t', []);
    expect(filas.single['v'], 'hola');
    await db.close();
  });
}

class _Usuario extends QueryExecutorUser {
  @override
  int get schemaVersion => 1;

  @override
  Future<void> beforeOpen(
    QueryExecutor executor,
    OpeningDetails details,
  ) async {}
}
