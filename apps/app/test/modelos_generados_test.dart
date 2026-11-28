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
  'createdAt': '2026-12-01T10:00:00.000Z',
  'updatedAt': '2026-12-01T10:00:00.000Z',
  'deletedAt': deletedAt,
  'version': version,
  'serverSeq': serverSeq,
};

void main() {
  test('los modelos generados leen la respuesta de login del contrato', () {
    final r = AuthResponse.fromJson({
      'user': {
        'id': 'u1',
        'email': 'a@b.com',
        'username': 'ana',
        'displayName': 'Ana',
        'timezone': 'Europe/Madrid',
      },
      'tokens': {'accessToken': 'a', 'refreshToken': 'r', 'expiresIn': 900},
    });
    expect(r.user.username, 'ana');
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
          {
            'changeId': '0193a1',
            'status': 'applied',
            'taskGroup': _fila(),
          },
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
        'entidadFutura': [1],
      });
      expect(r.cursor, 121);
      expect(r.hasMore, isFalse);
      expect(r.taskGroups.single!.id, '019310');
      // Un array de una entidad futura se ignora sin fallar.
      expect(r.additionalProperties.containsKey('entidadFutura'), isTrue);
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
