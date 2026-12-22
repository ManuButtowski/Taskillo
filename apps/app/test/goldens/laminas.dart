// Datos de las láminas compartidos por los golden tests (calendario y cuadrante).
import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:material_ui/material_ui.dart' show MemoryImage;
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/tasks/cup_marks.dart';
import 'package:taskillo/sync/sync_status.dart';

import '../support/fake_adapter.dart';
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
    isVisibleToFriends: false,
    privateScheduleMode: 'BUSY',
    id: 'casa',
    name: 'Casa',
    colorHex: '#168F3F',
    icon: 'home',
    sortOrder: 2,
    isVisibleInWidget: true,
  ),
  LocalTaskGroup(
    isVisibleToFriends: false,
    privateScheduleMode: 'BUSY',
    id: 'estudios',
    name: 'Estudios',
    colorHex: '#8B5CF6',
    icon: 'school',
    sortOrder: 3,
    isVisibleInWidget: true,
  ),
  LocalTaskGroup(
    isVisibleToFriends: false,
    privateScheduleMode: 'BUSY',
    id: 'trabajo',
    name: 'Trabajo',
    colorHex: '#2F6FEB',
    icon: 'work',
    sortOrder: 0,
    isVisibleInWidget: true,
  ),
  LocalTaskGroup(
    isVisibleToFriends: false,
    privateScheduleMode: 'BUSY',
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
            hasPhoto: false,
            publishPending: false,
          ),
        ],
        cap: kDefaultDailyCupCap,
        timeZone: 'Europe/Madrid',
      ),
    ),
  ),
];

/// Reloj de las láminas de copas: miércoles 9 de diciembre de 2026, 10:15 en Madrid.
DateTime relojLamina() => DateTime.utc(2026, 12, 9, 9, 15);

/// Copas de tres años para las láminas de estadísticas (spec 007), hasta el 9 de diciembre de
/// 2026: los cuatro grupos de las láminas y una tarea en cada uno, otra sin grupo y otra borrada.
/// Cada día tiene entre 0 y 10 copas, con un hueco cada 13 días (racha máxima de 12), febrero
/// de 2024 entero sin completados, un día de 20 copas con 2 completadas sobre el tope (3 de
/// diciembre) y la racha actual de 9 días (del 1 al 9; el 30 de noviembre queda vacío). Hoy
/// tiene una copa provisional: la racha de la estimación (9) difiere de la confirmada (8).
Future<void> sembrarCopasLamina(AppDatabase db) async {
  final tareasPorGrupo = {
    for (final g in gruposLamina) g.id: 'tarea-${g.id}',
    null: 'tarea-libre',
    'borrada': 'tarea-borrada',
  };
  await db.batch((b) {
    b.insertAll(db.taskGroups, [
      for (final g in gruposLamina)
        TaskGroupsCompanion.insert(
          id: g.id,
          name: g.name,
          colorHex: g.colorHex,
          icon: Value(g.icon),
          sortOrder: g.sortOrder,
        ),
    ]);
    b.insertAll(db.tasks, [
      for (final MapEntry(:key, :value) in tareasPorGrupo.entries)
        if (key != 'borrada')
          TasksCompanion.insert(id: value, title: value, groupId: Value(key)),
    ]);
  });
  final ids = tareasPorGrupo.values.toList();
  final filas = <TaskCompletionsCompanion>[];
  var n = 0;
  void completado(LocalDate dia, int copas, {int pasadasDelTope = 0}) {
    final cupDate = dia.toString();
    for (var i = 0; i < copas + pasadasDelTope; i++) {
      n++;
      filas.add(
        TaskCompletionsCompanion.insert(
          id: 'lamina-$n',
          taskId: ids[(dia.day + i) % ids.length],
          occurrenceDate: cupDate,
          completedAt: DateTime.utc(
            dia.year,
            dia.month,
            dia.day,
            8,
            i % 60,
          ).millisecondsSinceEpoch,
          pointsAwarded: Value(i < copas ? 1 : 0),
          cupDate: Value(cupDate),
        ),
      );
    }
  }

  final inicio = LocalDate(2023, 12, 10);
  for (var dia = inicio; dia.compareTo(hoyLamina) <= 0; dia = dia.addDays(1)) {
    final indice = dia.epochDay - inicio.epochDay;
    final vacio =
        (dia.year == 2024 && dia.month == 2) ||
        indice % 13 == 12 ||
        dia == LocalDate(2026, 11, 30);
    if (vacio && dia.compareTo(LocalDate(2026, 12, 1)) < 0) continue;
    if (dia == LocalDate(2026, 12, 3)) {
      completado(dia, 20, pasadasDelTope: 2);
    } else if (dia == hoyLamina) {
      // Una copa provisional: el servidor aún no la ha visto.
      n++;
      filas.add(
        TaskCompletionsCompanion.insert(
          id: 'lamina-$n',
          taskId: ids.first,
          occurrenceDate: dia.toString(),
          completedAt: DateTime.utc(2026, 12, 9, 8).millisecondsSinceEpoch,
          cupDate: Value(dia.toString()),
        ),
      );
    } else {
      completado(dia, 1 + (indice * 7) % 10);
    }
  }
  await db.batch((b) => b.insertAll(db.taskCompletions, filas));
}

// --- Social (spec 008, T025) --------------------------------------------------

const amigaLamina = '00000000-0000-4000-8000-0000000000a1';

Map<String, Object?> _personaLamina(String id, String usuario, String nombre) =>
    {'userId': id, 'username': usuario, 'displayName': nombre};

/// Respuestas de la API social de las láminas: tres amigos (Lucía comparte su cuadrante), una
/// solicitud recibida y otra enviada, el ranking de la semana del 7 al 13 de diciembre con un
/// empate, el desglose de copas de Lucía con dos grupos que se llaman igual y su cuadrante del
/// día con tareas visibles, ocupadas y una sin duración.
Map<String, Handler> rutasSocialLamina() => {
  'GET /friends': (o) async => json(200, {
    'friends': [
      {
        ..._personaLamina(amigaLamina, 'lucia_m', 'Lucía Martín'),
        'sharesSchedule': true,
      },
      {
        ..._personaLamina(
          '00000000-0000-4000-8000-0000000000a2',
          'jorge.p',
          'Jorge Pérez',
        ),
        'sharesSchedule': false,
      },
      {
        ..._personaLamina(
          '00000000-0000-4000-8000-0000000000a3',
          'sara_g',
          'Sara Gómez',
        ),
        'sharesSchedule': true,
      },
    ],
    'incoming': [
      {
        ..._personaLamina(
          '00000000-0000-4000-8000-0000000000b1',
          'pablo_r',
          'Pablo Ruiz',
        ),
        'sentAt': '2026-12-08T18:00:00.000Z',
      },
    ],
    'outgoing': [
      {
        'userId': '00000000-0000-4000-8000-0000000000c1',
        'username': 'marta.l',
        'sentAt': '2026-12-07T10:00:00.000Z',
      },
    ],
  }),
  'GET /friends/ranking': (o) async => json(200, {
    'period': o.queryParameters['period'],
    'from': '2026-12-07',
    'to': '2026-12-13',
    'lateDays': 7,
    'entries': [
      {
        ..._personaLamina(amigaLamina, 'lucia_m', 'Lucía Martín'),
        'isMe': false,
        'position': 1,
        'cups': 34,
        'currentStreak': 12,
      },
      {
        ..._personaLamina('u1', 'ana', 'Ana'),
        'isMe': true,
        'position': 2,
        'cups': 21,
        'currentStreak': 5,
      },
      {
        ..._personaLamina(
          '00000000-0000-4000-8000-0000000000a3',
          'sara_g',
          'Sara Gómez',
        ),
        'isMe': false,
        'position': 2,
        'cups': 21,
        'currentStreak': 0,
      },
      {
        ..._personaLamina(
          '00000000-0000-4000-8000-0000000000a2',
          'jorge.p',
          'Jorge Pérez',
        ),
        'isMe': false,
        'position': 4,
        'cups': 8,
        'currentStreak': 2,
      },
    ],
  }),
  'GET /friends/$amigaLamina/cups': (o) async => json(200, {
    'period': o.queryParameters['period'],
    'from': '2026-12-07',
    'to': '2026-12-13',
    'total': 34,
    'groups': [
      {'name': 'Deporte', 'colorHex': '#16A34A', 'cups': 14},
      {'name': 'Deporte', 'colorHex': '#2563EB', 'cups': 9},
      {'name': 'Estudios', 'colorHex': '#8B5CF6', 'cups': 6},
    ],
    'others': 5,
  }),
  'GET /friends/$amigaLamina/schedule': (o) async {
    final d = o.queryParameters['date'];
    Map<String, Object?> visible(
      String id,
      String hora,
      int? min,
      String titulo,
      String grupo,
      String color,
    ) => {
      'id': id,
      'date': d,
      'startTime': hora,
      'durationMinutes': min,
      'masked': false,
      'title': titulo,
      'groupName': grupo,
      'colorHex': color,
    };
    Map<String, Object?> ocupado(String id, String hora, int? min) => {
      'id': id,
      'date': d,
      'startTime': hora,
      'durationMinutes': min,
      'masked': true,
      'title': 'OCUPADO',
      'colorHex': '#9CA3AF',
    };
    return json(200, {
      'date': d,
      'items': [
        visible(
          'v1',
          '08:00',
          60,
          'Correr por el parque',
          'Deporte',
          '#16A34A',
        ),
        ocupado('o1', '09:30', 90),
        visible('v2', '10:00', 60, 'Repasar tema 4', 'Estudios', '#8B5CF6'),
        ocupado('o2', '12:15', null),
        visible('v3', '13:00', 45, 'Natación', 'Deporte', '#2563EB'),
      ],
    });
  },
  'GET /invites': (o) async => json(200, {'invites': <Object?>[]}),
  'GET /blocks': (o) async => json(200, {
    'blocked': [
      {'userId': '00000000-0000-4000-8000-0000000000d1', 'username': 'spam_99'},
    ],
  }),
};

/// Los grupos de las láminas en la base, con su privacidad: Estudios y Gimnasio visibles para
/// los amigos, Trabajo oculto y Casa como "Ocupado".
Future<void> sembrarGruposLamina(AppDatabase db) async {
  const visibles = {'estudios', 'gimnasio'};
  for (final g in gruposLamina) {
    await db
        .into(db.taskGroups)
        .insert(
          TaskGroupsCompanion.insert(
            id: g.id,
            name: g.name,
            colorHex: g.colorHex,
            icon: Value(g.icon),
            sortOrder: g.sortOrder,
            isVisibleToFriends: Value(visibles.contains(g.id)),
            privateScheduleMode: Value(g.id == 'trabajo' ? 'HIDDEN' : 'BUSY'),
          ),
        );
  }
}

// --- Timeline y fotos (spec 009, T021) ---------------------------------------

/// La foto de las láminas: un PNG de 8 × 6 (cielo y hierba), inyectado con
/// `postPhotoImageSourceProvider` en lugar de pedirla por red. Una sola
/// instancia, para precargarla antes de la foto.
final fotoLamina = MemoryImage(
  base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAgAAAAGCAIAAABxZ0isAAAAcklEQVR4nAXBoQHAIAwEQMZBVla8QCKRlR2jOhodjX6NiUFnkp+jd+WjjJqUU4sitalDlS9koRny0AoxtEMnVL6UpWbKUyvF1E6dVKmGy3AbmqEbhuExvIZSHZfjdjRHdwzH43gdpRIXcRON6MQgHuIlfvegT4FwBChsAAAAAElFTkSuQmCC',
  ),
);

const publicacionLamina = '00000000-0000-4000-8000-0000000000f1';

Map<String, Object?> _postLamina({
  required String id,
  required Map<String, Object?> autor,
  required String tarea,
  String? grupo,
  String? color,
  String? comentario,
  bool foto = false,
  required String completada,
  required String dia,
  int likes = 0,
  bool meGusta = false,
  int comentarios = 0,
  bool mia = false,
}) => {
  'postId': id,
  'author': autor,
  'taskTitle': tarea,
  'groupName': grupo,
  'colorHex': color,
  'completedAt': completada,
  'completedOn': dia,
  'publishedAt': completada,
  'comment': comentario,
  'photo': foto
      ? {
          'url': 'https://fotos.taskillo.test/p/1.webp?X-Amz-Signature=lamina',
          'expiresAt': '2026-12-09T09:20:00.000Z',
        }
      : null,
  'likeCount': likes,
  'likedByMe': meGusta,
  'commentCount': comentarios,
  'isMine': mia,
};

Map<String, Object?> get _postLucia => _postLamina(
  id: publicacionLamina,
  autor: _personaLamina(amigaLamina, 'lucia_m', 'Lucía Martín'),
  tarea: 'Correr 5 km por el parque',
  grupo: 'Gimnasio',
  color: '#EA580C',
  comentario: 'Por fin bajo de 30 minutos.\nMañana, series.',
  foto: true,
  completada: '2026-12-09T07:40:00.000Z',
  dia: '2026-12-09',
  likes: 4,
  meGusta: true,
  comentarios: 2,
);

/// Respuestas del timeline de las láminas: Lucía con foto, comentario y me
/// gusta; Jorge ayer, sin grupo; y una publicación propia. La de Lucía tiene
/// dos comentarios (el segundo, mío, se puede borrar).
Map<String, Handler> rutasTimelineLamina() => {
  'GET /timeline': (o) async => json(200, {
    'items': [
      _postLucia,
      _postLamina(
        id: '00000000-0000-4000-8000-0000000000f2',
        autor: _personaLamina(
          '00000000-0000-4000-8000-0000000000a2',
          'jorge.p',
          'Jorge Pérez',
        ),
        tarea: 'Leer un capítulo de «La Regenta»',
        completada: '2026-12-08T21:10:00.000Z',
        dia: '2026-12-08',
        likes: 1,
      ),
      _postLamina(
        id: '00000000-0000-4000-8000-0000000000f3',
        autor: _personaLamina('u1', 'manuel', 'Manuel'),
        tarea: 'Repasar TypeScript',
        grupo: 'Estudios',
        color: '#8B5CF6',
        comentario: 'Genéricos, por fin.',
        completada: '2026-12-07T18:00:00.000Z',
        dia: '2026-12-07',
        likes: 2,
        comentarios: 1,
        mia: true,
      ),
    ],
    'nextCursor': null,
  }),
  'GET /posts/$publicacionLamina': (o) async => json(200, {'post': _postLucia}),
  'GET /posts/$publicacionLamina/comments': (o) async => json(200, {
    'items': [
      {
        'commentId': 'k1',
        'author': {
          'username': 'jorge.p',
          'displayName': 'Jorge Pérez',
          'isMe': false,
        },
        'body': '¡Vaya ritmo! El sábado vamos juntos.',
        'createdAt': '2026-12-09T08:05:00.000Z',
        'canDelete': false,
      },
      {
        'commentId': 'k2',
        'author': {'username': 'manuel', 'displayName': 'Manuel', 'isMe': true},
        'body': 'Enhorabuena, Lucía.',
        'createdAt': '2026-12-09T08:30:00.000Z',
        'canDelete': true,
      },
    ],
    'nextCursor': null,
  }),
};

/// Completados del historial de las láminas: hoy con comentario, publicado y
/// con foto; ayer, con copa y sin publicar.
Future<void> sembrarHistorialLamina(AppDatabase db) async {
  for (final (id, titulo, grupo) in [
    ('h1', 'Correr 5 km por el parque', 'gimnasio'),
    ('h2', 'Repasar TypeScript', 'estudios'),
  ]) {
    await db
        .into(db.tasks)
        .insert(
          TasksCompanion.insert(
            id: id,
            title: titulo,
            groupId: Value(grupo),
            scheduledDate: const Value('2026-12-09'),
            version: const Value(1),
          ),
        );
  }
  for (final (id, tarea, cuando, comentario, publicada, copa) in [
    (
      'c1',
      'h1',
      DateTime.utc(2026, 12, 9, 7, 40),
      'Por fin bajo de 30 minutos.',
      true,
      1,
    ),
    ('c2', 'h2', DateTime.utc(2026, 12, 8, 18), null, false, 1),
  ]) {
    await db
        .into(db.taskCompletions)
        .insert(
          TaskCompletionsCompanion.insert(
            id: id,
            taskId: tarea,
            occurrenceDate: cuando.toIso8601String().substring(0, 10),
            completedAt: cuando.millisecondsSinceEpoch,
            version: const Value(1),
            comment: Value(comentario),
            publishedAt: Value(
              publicada ? cuando.millisecondsSinceEpoch : null,
            ),
            postId: Value(publicada ? publicacionLamina : null),
            hasPhoto: Value(publicada),
            pointsAwarded: Value(copa),
          ),
        );
  }
}
