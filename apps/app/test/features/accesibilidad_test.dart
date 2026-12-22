// T031: guardia de SC-005 (360 dp con la letra al 130 %) y del tema oscuro.
//
// Monta cada pantalla a 360 × 740 dp con `textScaler` 1,3, en claro y en
// oscuro, con datos largos (títulos de 80 caracteres y un grupo de nombre
// largo) y falla si hay un desbordamiento (o cualquier otra excepción), un
// control de menos de 48 dp, un control sin etiqueta o texto por debajo de
// WCAG AA. Las dos excepciones de 48 dp aceptadas están en `_excepcionTactil`
// y en `diferencias.md` (61 y 62).
import 'package:dio/dio.dart' show DioException;
import 'package:drift/drift.dart' show Value;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/router.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/data/generated/exports.dart' show User;
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/assistant/assistant_providers.dart';
import 'package:taskillo/features/assistant/assistant_screen.dart';
import 'package:taskillo/features/assistant/speech/speech_input.dart';
import 'package:taskillo/features/assistant/speech/voice_controller.dart';
import 'package:taskillo/features/assistant/speech/voice_notice.dart';
import 'package:taskillo/features/completions/completion_marks.dart';
import 'package:taskillo/features/groups/groups_providers.dart';
import 'package:taskillo/features/schedule/calendar_screen.dart';
import 'package:taskillo/features/schedule/day_screen.dart';
import 'package:taskillo/features/schedule/schedule_providers.dart';
import 'package:taskillo/features/tasks/cup_marks.dart';
import 'package:taskillo/features/tasks/task_form.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/features/today_widget/notification_setting.dart';
import 'package:taskillo/features/today_widget/today_surface.dart';
import 'package:taskillo/features/templates/templates_screen.dart';

import '../goldens/laminas.dart';
import '../support/app_harness.dart';
import '../support/fake_adapter.dart';
import '../support/fake_speech_input.dart';
import '../support/fake_tasks_repo.dart';
import '../support/fake_today_surface.dart';
import '../support/fakes.dart';
import '../support/se_lee_entero.dart';

const _tamano = Size(360, 740);

/// Miércoles 9 de diciembre de 2026 a las 10:15 en Madrid (reloj de las láminas).
DateTime _reloj() => DateTime.utc(2026, 12, 9, 9, 15);

/// 80 caracteres.
const _largo =
    'Preparar la presentación trimestral con las cifras de ventas de todo el equipo';

const _grupoLargo = LocalTaskGroup(
  isVisibleToFriends: false,
  privateScheduleMode: 'BUSY',
  id: 'largo',
  name: 'Proyectos personales de bricolaje y reformas',
  colorHex: '#0E7490',
  icon: 'construction',
  sortOrder: 4,
  isVisibleInWidget: true,
);

final _grupos = [...gruposLamina, _grupoLargo];

void _datos(FakeTasksRepo r) {
  laminaTrece(r);
  r
    ..anadir(
      'l1',
      _largo,
      fecha: hoyLamina,
      hora: 11 * 60,
      duracion: 60,
      grupo: 'largo',
    )
    ..anadir('l2', _largo, fecha: hoyLamina, grupo: 'largo')
    ..anadir('l3', _largo, fecha: hoyLamina, hora: 16 * 60, grupo: 'largo');
}

void _plantillas(FakeTasksRepo r) {
  laminaPlantillas(r);
  r.anadirRecurrente(
    'l4',
    _largo,
    tipo: RecurrenceType.weekly,
    dias: const [1, 3, 5],
    desde: LocalDate(2026, 11, 2),
    hora: 7 * 60,
    duracion: 45,
    grupo: 'largo',
  );
}

final _tamanoEncontrado = RegExp(r'but found Size\(([\d.]+), ([\d.]+)\)');
final _rangoDeHoras = RegExp(r'(\d\d):(\d\d) a (\d\d):(\d\d)');
final _deLaSemana = RegExp(
  r'label: "[^"]*, (lunes|martes|miércoles|jueves|viernes|sábado|domingo) '
  r'\d+"',
);

/// Las excepciones de 48 dp aceptadas (`diferencias.md`):
/// - 61: Cuadrante en Semana por debajo de 388 dp. Las siete columnas miden
///   44 dp, así que la cabecera de los días, los bloques (42 dp; menos si se
///   solapan) y las marcas no llegan a 48 dp de ancho. Es la vista de conjunto
///   de la lámina 13 en compacto; cada tarea se abre también desde Día (48 dp)
///   o desde la fila del Calendario, y el día, con "Día" y las flechas. Se
///   reconocen por la pista "Abre el día" o por la etiqueta que acaba en
///   ", día-de-la-semana número", y nunca bajan de 32 dp de alto.
/// - 62: bloques de 15 y 30 min del Cuadrante, 32 dp de alto (PU-25 de la 004).
bool _excepcionTactil(String fallo) {
  final m = _tamanoEncontrado.firstMatch(fallo);
  if (m == null) return false;
  final ancho = double.parse(m[1]!);
  final alto = double.parse(m[2]!);
  if ((fallo.contains('hint: "Abre el día"') || _deLaSemana.hasMatch(fallo)) &&
      alto >= 32) {
    return true;
  }
  final h = _rangoDeHoras.firstMatch(fallo);
  if (h != null && ancho >= 48 && alto >= 32) {
    final inicio = int.parse(h[1]!) * 60 + int.parse(h[2]!);
    final fin = int.parse(h[3]!) * 60 + int.parse(h[4]!);
    if ((fin - inicio + 1440) % 1440 <= 30) return true;
  }
  return false;
}

/// La pista "dd/mm/aaaa" bajo Desde y Hasta (12 pt, color `onSurfaceVariant`
/// del tema, que cumple AA) sale en la CI de Linux con 2,9 y 4,0:1, y en
/// Windows pasa. Una captura en Linux la muestra con su color normal, así que
/// se achaca a cómo la pauta de Flutter mide los píxeles del nodo (fallo de la
/// CI del PR 13). Es la única excepción de contraste; si se vuelve a tocar el
/// estilo de la ayuda de los campos, revisarla.
bool _ruidoDeMedida(String fallo) => fallo.contains('label: "dd/mm/aaaa"');

/// Sin excepciones (desbordamientos), con 48 dp, etiquetas y contraste AA.
Future<void> _comprobar(WidgetTester tester, String que) async {
  expect(tester.takeException(), isNull, reason: '$que: excepción');
  for (final (nombre, pauta) in [
    ('48 dp', androidTapTargetGuideline),
    ('etiqueta', labeledTapTargetGuideline),
    ('contraste', textContrastGuideline),
  ]) {
    final ev = await pauta.evaluate(tester);
    if (ev.passed) continue;
    final fallos = [
      for (final f in ev.reason!.split(RegExp(r'(?=SemanticsNode#)')))
        if (f.trim().isNotEmpty &&
            !(identical(pauta, androidTapTargetGuideline) &&
                _excepcionTactil(f)) &&
            !(identical(pauta, textContrastGuideline) && _ruidoDeMedida(f)))
          f.trim(),
    ];
    expect(fallos, isEmpty, reason: '$que · $nombre');
  }
}

/// Lleva al final el primer desplazable vertical bajo [de].
Future<void> _alFinal(WidgetTester tester, Finder de) async {
  final s = find
      .descendant(of: de, matching: find.byType(Scrollable))
      .evaluate()
      .map((e) => e.widget as Scrollable)
      .firstWhere((s) => axisDirectionToAxis(s.axisDirection) == Axis.vertical);
  final estado = tester.state<ScrollableState>(find.byWidget(s));
  estado.position.jumpTo(estado.position.maxScrollExtent);
  await tester.pumpAndSettle();
}

/// Un test por tema (claro y oscuro), a 360 dp y con la letra al 130 %.
void _enLosDosTemas(
  String descripcion,
  Future<void> Function(WidgetTester tester, Brightness brillo) cuerpo,
) {
  for (final brillo in Brightness.values) {
    testWidgets(
      '$descripcion (${brillo == Brightness.dark ? 'oscuro' : 'claro'})',
      (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        tester.platformDispatcher.platformBrightnessTestValue = brillo;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        final semantica = tester.ensureSemantics();
        await cuerpo(tester, brillo);
        semantica.dispose();
        // Desmonta y deja correr el reloj (consultas vigiladas de drift).
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      },
    );
  }
}

ThemeData _tema(Brightness b) =>
    b == Brightness.dark ? temaOscuro() : temaClaro();

Future<void> _vista(
  WidgetTester tester,
  Brightness brillo,
  Widget pantalla, {
  void Function(FakeTasksRepo)? preparar,
  List<Override> overrides = const [],
}) async {
  await montarVista(
    tester,
    pantalla: pantalla,
    preparar: preparar ?? _datos,
    grupos: _grupos,
    reloj: _reloj,
    tamano: _tamano,
    tema: _tema(brillo),
    overrides: [...sincronizado, ...overrides],
  );
}

Future<AppDePrueba> _app(
  WidgetTester tester, {
  User? usuario,
  Map<String, Handler> rutasExtra = const {},
  TodaySurface superficie = TodaySurface.noop,
  List<Override> overrides = const [],
}) async {
  final a = await montarApp(
    tester,
    usuario: usuario,
    superficie: superficie,
    overrides: overrides,
    handler: rutas({
      'GET /me/sessions': (o) async => json(200, {
        'sessions': [
          for (final (id, nombre, plataforma, actual) in [
            (
              'd-1',
              'Ordenador de sobremesa del despacho de casa',
              'windows',
              true,
            ),
            ('d-2', 'Teléfono móvil personal con Android', 'android', false),
          ])
            {
              'deviceId': id,
              'platform': plataforma,
              'name': nombre,
              'lastSeenAt': '2026-11-20T10:00:00.000Z',
              'createdAt': '2026-11-01T10:00:00.000Z',
              'current': actual,
            },
        ],
      }),
      'POST /auth/register': (o) async => json(202, {}),
      ...rutasExtra,
    }),
  );
  tester.view.physicalSize = _tamano;
  await tester.pumpAndSettle();
  return a;
}

User _usuarioLargo() => User.fromJson({
  'id': 'u1',
  'email': 'maria.fernandez.de.la.fuente@correo-de-ejemplo.com',
  'username': 'maria_fernandez_fuente',
  'displayName': 'María Fernández de la Fuente Rodríguez',
  'timezone': 'Europe/Madrid',
  'socialEnabled': false,
  'shareSchedule': false,
  'photosEnabled': false,
});

// --- Social (spec 008, T025) ------------------------------------------------

const _amigoId = '00000000-0000-4000-8000-0000000000a1';

/// 30 caracteres, el máximo de un nombre de usuario.
const _usuarioSocial = 'maria_fernandez_de_la_fuente_r';

/// 100 caracteres, el máximo de un nombre visible.
const _nombreSocial =
    'María Fernández de la Fuente Rodríguez, de Castilla y León, '
    'ingeniera de caminos, canales y puertos.';

Map<String, Object?> _persona(String id) => {
  'userId': id,
  'username': _usuarioSocial,
  'displayName': _nombreSocial,
};

Future<AppDePrueba> _appSocial(
  WidgetTester tester, {
  Map<String, Handler> extra = const {},
}) {
  assert(_usuarioSocial.length == 30 && _nombreSocial.length == 100);
  return _app(
    tester,
    usuario: User.fromJson({
      ..._usuarioLargo().toJson(),
      'socialEnabled': true,
      'shareSchedule': true,
    }),
    rutasExtra: {
      'GET /friends': (o) async => json(200, {
        'friends': [
          {..._persona(_amigoId), 'sharesSchedule': true},
          {
            ..._persona('00000000-0000-4000-8000-0000000000a2'),
            'sharesSchedule': false,
          },
        ],
        'incoming': [
          {
            ..._persona('00000000-0000-4000-8000-0000000000b1'),
            'sentAt': '2026-12-08T09:00:00.000Z',
          },
        ],
        'outgoing': [
          {
            'userId': '00000000-0000-4000-8000-0000000000c1',
            'username': _usuarioSocial,
            'sentAt': '2026-12-08T09:00:00.000Z',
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
            ..._persona(_amigoId),
            'isMe': false,
            'position': 1,
            'cups': 120,
            'currentStreak': 45,
          },
          {
            'userId': 'u1',
            'username': _usuarioLargo().username,
            'displayName': _usuarioLargo().displayName,
            'isMe': true,
            'position': 2,
            'cups': 99,
            'currentStreak': 3,
          },
        ],
      }),
      'GET /friends/$_amigoId/cups': (o) async => json(200, {
        'period': 'week',
        'from': '2026-12-07',
        'to': '2026-12-13',
        'total': 120,
        'groups': [
          {'name': _grupoLargo.name, 'colorHex': '#0E7490', 'cups': 100},
          {'name': 'Casa', 'colorHex': '#168F3F', 'cups': 10},
        ],
        'others': 10,
      }),
      'GET /friends/$_amigoId/schedule': (o) async => json(200, {
        'date': o.queryParameters['date'],
        'items': [
          {
            'id': 'v1',
            'date': o.queryParameters['date'],
            'startTime': '09:00',
            'durationMinutes': 60,
            'masked': false,
            'title': _largo,
            'groupName': _grupoLargo.name,
            'colorHex': '#0E7490',
          },
          {
            'id': 'o1',
            'date': o.queryParameters['date'],
            'startTime': '10:00',
            'durationMinutes': 90,
            'masked': true,
            'title': 'OCUPADO',
            'colorHex': '#9CA3AF',
          },
          {
            'id': 'o2',
            'date': o.queryParameters['date'],
            'startTime': '12:30',
            'durationMinutes': null,
            'masked': true,
            'title': 'OCUPADO',
            'colorHex': '#9CA3AF',
          },
        ],
      }),
      'POST /social/lookup': (o) async => json(200, {
        'user': {
          'username': _usuarioSocial,
          'displayName': _nombreSocial,
          'relation': 'none',
        },
      }),
      'POST /invites': (o) async => json(201, {
        'invite': {
          'id': 'inv1',
          'url': 'https://taskillo.test/invitacion#AbCdEfGhIjKlMnOpQrStUvWxYz0123456789-_abcde',
          'token': 'AbCdEfGhIjKlMnOpQrStUvWxYz0123456789-_abcde',
          'expiresAt': '2026-12-16T09:00:00.000Z',
        },
      }),
      'GET /invites': (o) async => json(200, {
        'invites': [
          {
            'id': 'inv1',
            'createdAt': '2026-12-09T09:00:00.000Z',
            'expiresAt': '2026-12-16T09:00:00.000Z',
          },
        ],
      }),
      'GET /blocks': (o) async => json(200, {
        'blocked': [
          {
            'userId': '00000000-0000-4000-8000-0000000000d1',
            'username': _usuarioSocial,
          },
        ],
      }),
      ..._rutasTimeline,
      ...extra,
    },
  );
}

// --- Timeline y fotos (spec 009, T021) ---------------------------------------

/// Un texto de [n] caracteres con palabras (para títulos de 200 y comentarios
/// de 500).
String _texto(int n) {
  const frase =
      'Repasar con calma las cuentas de la comunidad de vecinos y anotarlo todo. ';
  return (frase * (n ~/ frase.length + 1))
      .substring(0, n)
      .trimRight()
      .padRight(n, 'a');
}

final _titulo200 = _texto(200);
final _comentario200 = _texto(200);
final _comentario500 = _texto(500);

const _postId = '00000000-0000-4000-8000-0000000000f1';

Map<String, Object?> _publicacion(String id, {bool mia = false}) => {
  'postId': id,
  'author': _persona(_amigoId),
  'taskTitle': _titulo200,
  'groupName': _grupoLargo.name,
  'colorHex': '#0E7490',
  'completedAt': '2026-12-09T08:42:10.123Z',
  'completedOn': '2026-12-09',
  'publishedAt': '2026-12-09T08:42:12.000Z',
  'comment': _comentario200,
  'photo': null,
  'likeCount': 1234,
  'likedByMe': true,
  'commentCount': 2,
  'isMine': mia,
};

Map<String, Handler> get _rutasTimeline => {
  'GET /timeline': (o) async => json(200, {
    'items': [
      if (o.queryParameters['cursor'] == null) ...[
        _publicacion(_postId),
        _publicacion('00000000-0000-4000-8000-0000000000f2', mia: true),
      ],
    ],
    // Una segunda página vacía: el final de la lista.
    'nextCursor': o.queryParameters['cursor'] == null ? 'c2' : null,
  }),
  'GET /posts/$_postId': (o) async =>
      json(200, {'post': _publicacion(_postId)}),
  'GET /posts/$_postId/comments': (o) async => json(200, {
    'items': [
      for (final (id, mio) in [('k1', false), ('k2', true)])
        {
          'commentId': id,
          'author': {
            'username': _usuarioSocial,
            'displayName': _nombreSocial,
            'isMe': mio,
          },
          'body': _comentario500,
          'createdAt': '2026-12-09T09:00:00.000Z',
          'canDelete': mio,
        },
    ],
    'nextCursor': null,
  }),
};

Future<void> _ir(AppDePrueba a, WidgetTester tester, String ruta) async {
  a.container.read(routerProvider).go(ruta);
  await tester.pumpAndSettle();
}

const _pestanas = ['Calendario', 'Cuadrante', 'Grupos', 'Social', 'Perfil'];

/// Los nombres de las pestañas (barra o raíl) y el título de cada pantalla se leen
/// enteros: una línea, sin partir palabras, dentro de su sitio y con la etiqueta
/// completa para el lector de pantalla.
void _pestanasEnteras() {
  group('nombres de pestañas y títulos enteros', () {
    for (final ancho in [320.0, 360.0, 411.0, 600.0, 1100.0]) {
      for (final letra in [1.0, 1.3, 1.5, 2.0]) {
        testWidgets('a $ancho dp y letra $letra', (tester) async {
          final semantica = tester.ensureSemantics();
          await montarApp(
            tester,
            usuario: usuarioEjemplo(),
            handler: rutas({
              'GET /me/sessions': (o) async => json(200, {'sessions': []}),
            }),
          );
          tester.view.physicalSize = Size(ancho, 900);
          tester.platformDispatcher.textScaleFactorTestValue = letra;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await tester.pumpAndSettle();

          final barra = ancho < 600;
          final nav = find.byKey(Key(barra ? 'nav-bar' : 'nav-rail'));
          for (final nombre in _pestanas) {
            final etiqueta = find.descendant(
              of: nav,
              matching: find.text(nombre),
            );
            seLeeEntero(tester, etiqueta, unaLinea: true);
            final r = tester.getRect(etiqueta);
            final sitio = tester.getRect(
              barra
                  ? find.ancestor(
                      of: etiqueta,
                      matching: find.byType(NavigationDestination),
                    )
                  : nav,
            );
            expect(r.left, greaterThanOrEqualTo(sitio.left - 0.5));
            expect(r.right, lessThanOrEqualTo(sitio.right + 0.5));
            expect(r.bottom, lessThanOrEqualTo(sitio.bottom + 0.5));
            if (barra) {
              expect(sitio.width, greaterThanOrEqualTo(48));
              expect(sitio.height, greaterThanOrEqualTo(48));
            }
            expect(
              find.bySemanticsLabel(RegExp('^$nombre')),
              findsWidgets,
              reason: 'etiqueta de "$nombre" para el lector',
            );
          }

          for (final nombre in _pestanas) {
            await irAPestana(tester, nombre);
            final titulo = find.descendant(
              of: find.byType(AppBar),
              matching: find.text(nombre),
            );
            seLeeEntero(tester, titulo, unaLinea: true);
          }
          semantica.dispose();
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(seconds: 1));
        });
      }
    }
  });
}

void main() {
  _pestanasEnteras();

  group('a 360 dp con la letra al 130 % (SC-005, SC-006)', () {
    _enLosDosTemas('Calendario en semana, en mes y el detalle', (
      tester,
      brillo,
    ) async {
      await _vista(tester, brillo, const CalendarScreen());
      await _comprobar(tester, 'Calendario semana');
      final fila = find.text(_largo).first;
      await tester.ensureVisible(fila);
      await tester.pumpAndSettle();
      await tester.tap(fila);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('detalle-tarea')), findsOneWidget);
      await _comprobar(tester, 'detalle');
      await tester.tap(find.byKey(const Key('detalle-cerrar')));
      await tester.pumpAndSettle();

      await _alFinal(tester, find.byKey(const Key('pantalla-calendario')));
      await _comprobar(tester, 'Calendario semana, abajo');

      final estado = tester.state<ScrollableState>(
        find
            .descendant(
              of: find.byKey(const Key('pantalla-calendario')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      estado.position.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mes'));
      await tester.pumpAndSettle();
      await _comprobar(tester, 'Calendario mes');
    });

    // Spec 007, T009: copa confirmada, pendiente y sin copa por el tope en la
    // lista del día, "N copas" en la cabecera y la línea de la copa en la ficha.
    _enLosDosTemas('copas en la lista del día y en la ficha', (
      tester,
      brillo,
    ) async {
      int a(int hora) => DateTime.utc(2026, 12, 9, hora).millisecondsSinceEpoch;
      LocalTaskCompletion c(String taskId, int hora, int? copa) =>
          LocalTaskCompletion(
            id: 'c-$taskId',
            taskId: taskId,
            occurrenceDate: '2026-12-09',
            completedAt: a(hora),
            pointsAwarded: copa,
            cupDate: '2026-12-09',
            hasPhoto: false,
            publishPending: false,
          );
      await _vista(
        tester,
        brillo,
        const CalendarScreen(),
        preparar: (r) {
          _datos(r);
          for (final id in ['l1', 'l3']) {
            r.completados.add(
              EngineCompletion(taskId: id, occurrenceDate: hoyLamina),
            );
          }
        },
        overrides: [
          cupMarksProvider.overrideWith(
            (_) => Stream.value(
              CupMarks.from(
                [c('a', 7, 1), c('l1', 8, null), c('l3', 9, 0)],
                cap: 2,
                timeZone: 'Europe/Madrid',
              ),
            ),
          ),
        ],
      );
      expect(find.byKey(const Key('copas-del-dia')), findsOneWidget);
      expect(find.byKey(const Key('copa-conseguida')), findsOneWidget);
      expect(find.byKey(const Key('copa-pendiente')), findsOneWidget);
      await _comprobar(tester, 'Calendario con copas');

      for (final (id, texto) in [
        ('l1', 'Copa pendiente de confirmar'),
        ('l3', 'Sin copa: tope diario alcanzado'),
      ]) {
        final fila = find.byKey(ValueKey('fila-$id-2026-12-09'));
        await tester.ensureVisible(fila);
        await tester.pumpAndSettle();
        await tester.tap(fila);
        await tester.pumpAndSettle();
        expect(find.text(texto), findsOneWidget);
        await _comprobar(tester, 'detalle: $texto');
        await tester.tap(find.byKey(const Key('detalle-cerrar')));
        await tester.pumpAndSettle();
      }
    });

    _enLosDosTemas('Asistente vacío y con la tarjeta llena', (
      tester,
      brillo,
    ) async {
      await _vista(tester, brillo, const AssistantScreen());
      await _comprobar(tester, 'Asistente vacío');
      final c = ProviderScope.containerOf(
        tester.element(find.byType(AssistantScreen)),
      );
      // Todo a la vez: repetición, grupo, alarma, hora ambigua, fecha que no
      // existe y un título largo.
      const frase =
          'los lunes y jueves a las 5 el 31 de febrero revisar el presupuesto '
          'trimestral de la asociación de vecinos con todos los documentos '
          'en gimnasio avísame 10 minutos antes';
      await tester.enterText(find.byKey(const Key('asistente-campo')), frase);
      await tester.pumpAndSettle();
      expect(c.read(assistantInputProvider).text, frase);
      await _comprobar(tester, 'Asistente con la tarjeta llena');
      await tester.enterText(
        find.byKey(const Key('asistente-campo')),
        'cada 2 semanas el lunes de 9 a 10 regar las plantas del salón',
      );
      await tester.pumpAndSettle();
      await _comprobar(tester, 'Asistente con avisos');
    });

    _enLosDosTemas('Asistente escuchando y con cada fallo de la voz', (
      tester,
      brillo,
    ) async {
      final voz = FakeSpeechInput();
      await _vista(
        tester,
        brillo,
        const AssistantScreen(),
        overrides: conVoz(voz),
      );
      final micro = find.byKey(const Key('asistente-microfono'));
      await tester.tap(micro);
      await tester.pumpAndSettle();
      await _comprobar(tester, 'Preparando el micrófono');
      voz
        ..emit(const SpeechListening())
        ..emit(const SpeechPartial('mañana a las nueve revisar el informe'));
      await tester.pumpAndSettle();
      await _comprobar(tester, 'Escuchando');
      voz.emit(const SpeechClosing());
      await tester.pumpAndSettle();
      await _comprobar(tester, 'Terminando');
      voz.emit(const SpeechFailed(SpeechFailure.noSpeech));
      for (final f in SpeechFailure.values) {
        await tester.pumpAndSettle();
        await tester.tap(micro);
        voz.emit(SpeechFailed(f));
        await tester.pumpAndSettle();
        expect(find.text(speechFailureText(f)), findsOneWidget);
        await _comprobar(tester, 'Fallo de la voz: ${f.name}');
      }
    });

    _enLosDosTemas('Asistente en el PC con la ayuda del dictado', (
      tester,
      brillo,
    ) async {
      await _vista(
        tester,
        brillo,
        const AssistantScreen(),
        overrides: [
          voiceModeProvider.overrideWithValue(VoiceMode.windowsDictation),
        ],
      );
      await tester.tap(find.byKey(const Key('asistente-microfono')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('asistente-voz-windows')), findsOneWidget);
      await _comprobar(tester, 'Ayuda del dictado de Windows');
    });

    _enLosDosTemas('Cuadrante en día y en semana', (tester, brillo) async {
      await _vista(tester, brillo, const DayScreen());
      await _comprobar(tester, 'Cuadrante día');
      ProviderScope.containerOf(tester.element(find.byType(DayScreen)))
          .read(scheduleModeProvider.notifier)
          .set(ScheduleMode.week);
      await tester.pumpAndSettle();
      await _comprobar(tester, 'Cuadrante semana');
      // La fecha de la cabecera no se corta en una semana que cruza de año.
      ProviderScope.containerOf(tester.element(find.byType(DayScreen)))
          .read(selectedDayProvider.notifier)
          .select(LocalDate(2026, 12, 30));
      await tester.pumpAndSettle();
      final periodo = find.byKey(const Key('cuadrante-periodo'));
      expect(
        tester.renderObject<RenderParagraph>(periodo).didExceedMaxLines,
        isFalse,
        reason: 'periodo recortado',
      );
      expect(
        tester.getRect(periodo).bottom,
        lessThanOrEqualTo(
          tester.getRect(find.byKey(const Key('cuadrante-fecha'))).bottom + 0.5,
        ),
        reason: 'periodo fuera de su botón',
      );
      await _comprobar(tester, 'Cuadrante semana cruzando de año');
    });

    // QA del bloque 4, leve 4: las tarjetas de la bandeja "Sin hora" no cortan
    // los títulos cortos (los de 80 caracteres sí se cortan en dos líneas).
    _enLosDosTemas('la bandeja "Sin hora" no corta los títulos cortos', (
      tester,
      brillo,
    ) async {
      await _vista(tester, brillo, const DayScreen());
      for (final titulo in ['Repasar TypeScript', 'Llamar al banco']) {
        final parrafo = tester.renderObject<RenderParagraph>(
          find.descendant(
            of: find.byKey(const Key('bandeja-sin-hora')),
            matching: find.text(titulo),
          ),
        );
        expect(parrafo.didExceedMaxLines, isFalse, reason: titulo);
      }
    });

    _enLosDosTemas('Plantillas', (tester, brillo) async {
      await _vista(
        tester,
        brillo,
        const TemplatesScreen(),
        preparar: _plantillas,
      );
      await _comprobar(tester, 'Plantillas');
      await _alFinal(tester, find.byType(TemplatesScreen));
      await _comprobar(tester, 'Plantillas, abajo');
    });

    _enLosDosTemas('formulario de tarea con días de la semana', (
      tester,
      brillo,
    ) async {
      tester.view.physicalSize = _tamano;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tasksRepositoryProvider.overrideWithValue(FakeTasksRepo()),
            todayProvider.overrideWithValue(() => hoyLamina),
            groupsProvider.overrideWith((_) => Stream.value(_grupos)),
          ],
          child: MaterialApp(
            theme: _tema(brillo),
            locale: const Locale('es'),
            supportedLocales: const [Locale('es')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: TaskFormScreen(
              tarea: LocalTask(
                id: 't',
                title: _largo,
                groupId: 'largo',
                scheduledDate: hoyLamina.toString(),
                startTime: 9 * 60,
                durationMinutes: 120,
                alarmOffsetMinutes: 15,
                notes:
                    'Llevar el portátil cargado y las cifras del '
                    'trimestre anterior para comparar.',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _comprobar(tester, 'formulario arriba');
      await tester.ensureVisible(
        find.byKey(const Key('tarea-form-repeticion')),
      );
      await tester.tap(find.byKey(const Key('tarea-form-repeticion')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Días de la semana').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('tarea-form-dia-7')));
      await tester.pumpAndSettle();
      // Los siete círculos en una fila (QA del bloque 5, leve 2).
      final fila = {
        for (var i = 1; i <= 7; i++)
          tester.getTopLeft(find.byKey(Key('tarea-form-dia-$i'))).dy,
      };
      expect(fila, hasLength(1), reason: 'L a D en una sola fila');
      await _comprobar(tester, 'formulario, días de la semana');
      await _alFinal(tester, find.byType(TaskFormScreen));
      await _comprobar(tester, 'formulario abajo');
    });

    _enLosDosTemas('Grupos y el editor', (tester, brillo) async {
      final a = await _app(tester, usuario: usuarioEjemplo());
      for (final g in _grupos) {
        await a.db
            .into(a.db.taskGroups)
            .insert(
              TaskGroupsCompanion.insert(
                id: g.id,
                name: g.name,
                colorHex: g.colorHex,
                icon: Value(g.icon),
                sortOrder: g.sortOrder,
              ),
            );
      }
      await irAPestana(tester, 'Grupos');
      await _comprobar(tester, 'Grupos');
      await tester.tap(find.text(_grupoLargo.name));
      await tester.pumpAndSettle();
      expect(find.text('Editar grupo'), findsOneWidget);
      await _comprobar(tester, 'editor de grupo');
      await _alFinal(tester, find.byType(Scaffold).last);
      await _comprobar(tester, 'editor de grupo, abajo');
    });

    // Spec 007, T015: la tarjeta "Tus copas" con copas, racha y pendiente.
    _enLosDosTemas('Perfil con la tarjeta Tus copas', (tester, brillo) async {
      final a = await _app(
        tester,
        usuario: _usuarioLargo(),
        overrides: [clockProvider.overrideWithValue(_reloj)],
      );
      await sembrarCopasLamina(a.db);
      await irAPestana(tester, 'Perfil');
      expect(find.byKey(const Key('tarjeta-tus-copas')), findsOneWidget);
      await _comprobar(tester, 'Perfil con copas');
    });

    // Spec 007, T019: la pantalla de estadísticas con tres años de copas (la provisional de hoy
    // y 20 copas en un día): mes, año, ranking, estado vacío y el diálogo de la meta, con su
    // aviso de falta de red.
    Future<void> abrirEstadisticas(
      WidgetTester tester, {
      bool conDatos = true,
      Map<String, Handler> rutasExtra = const {},
    }) async {
      final a = await _app(
        tester,
        usuario: usuarioEjemplo(),
        rutasExtra: rutasExtra,
        overrides: [clockProvider.overrideWithValue(_reloj)],
      );
      if (conDatos) await sembrarCopasLamina(a.db);
      await irAPestana(tester, 'Perfil');
      await tocar(tester, find.byKey(const Key('ver-estadisticas')));
      expect(find.byKey(const Key('pantalla-estadisticas')), findsOneWidget);
    }

    _enLosDosTemas('Estadísticas: mes, año y ranking', (tester, brillo) async {
      await abrirEstadisticas(tester);
      await _comprobar(tester, 'Estadísticas, mes');
      final pantalla = find.byKey(const Key('pantalla-estadisticas'));
      // La lista es perezosa: se baja hasta el ranking en vez de saltar al final.
      await tester.scrollUntilVisible(
        find.byKey(const Key('ranking-casa')),
        300,
        scrollable: find
            .descendant(of: pantalla, matching: find.byType(Scrollable))
            .first,
      );
      await tester.pumpAndSettle();
      await _comprobar(tester, 'Estadísticas, mes, abajo');
      await tocar(tester, find.byKey(const Key('ranking-periodo-week')));
      await _comprobar(tester, 'Estadísticas, ranking de la semana');

      final estado = tester.state<ScrollableState>(
        find.descendant(of: pantalla, matching: find.byType(Scrollable)).first,
      );
      estado.position.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('selector-mes-anio')),
          matching: find.text('Año'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('grafico-anual')), findsOneWidget);
      await _comprobar(tester, 'Estadísticas, año');
      // Un grupo filtra el gráfico (el chip está fuera de la pantalla: se desplaza la fila).
      await tocar(tester, find.byKey(const Key('filtro-grupo-casa')));
      await _comprobar(tester, 'Estadísticas, año de un grupo');
    });

    _enLosDosTemas('Estadísticas sin copas', (tester, brillo) async {
      await abrirEstadisticas(tester, conDatos: false);
      expect(find.byKey(const Key('estadisticas-vacio')), findsOneWidget);
      await _comprobar(tester, 'Estadísticas vacías');
    });

    _enLosDosTemas('Estadísticas: meta diaria y su error sin red', (
      tester,
      brillo,
    ) async {
      await abrirEstadisticas(
        tester,
        rutasExtra: {
          'PUT /me/gamification/streak-goal': (o) async =>
              throw DioException.connectionError(
                requestOptions: o,
                reason: 'sin red',
              ),
        },
      );
      final pantalla = find.byKey(const Key('pantalla-estadisticas'));
      await tester.scrollUntilVisible(
        find.byKey(const Key('cambiar-meta')),
        300,
        scrollable: find
            .descendant(of: pantalla, matching: find.byType(Scrollable))
            .first,
      );
      await tester.tap(find.byKey(const Key('cambiar-meta')));
      await tester.pumpAndSettle();
      await _comprobar(tester, 'diálogo de la meta');
      await tester.tap(find.byKey(const Key('meta-guardar')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('meta-error')), findsOneWidget);
      await _comprobar(tester, 'diálogo de la meta, sin conexión');
    });

    _enLosDosTemas('Perfil y Social', (tester, brillo) async {
      await _app(tester, usuario: _usuarioLargo());
      await irAPestana(tester, 'Perfil');
      await _comprobar(tester, 'Perfil');
      await _alFinal(tester, find.byType(Scaffold).last);
      await _comprobar(tester, 'Perfil, abajo');
      await irAPestana(tester, 'Social');
      await _comprobar(tester, 'Social');
    });

    // T024 de la 006: solo en Android, con el aviso de permiso denegado.
    _enLosDosTemas('Aviso de la voz y su retirada en Perfil', (
      tester,
      brillo,
    ) async {
      final a = await _app(tester, usuario: _usuarioLargo());
      final aviso = askVoiceNotice(tester.element(find.byType(Navigator).last));
      await tester.pumpAndSettle();
      await _comprobar(tester, 'Aviso de la voz');
      // Los botones se alcanzan sin desplazar.
      expect(
        find.byKey(const Key('voz-aviso-aceptar')).hitTestable(),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('voz-aviso-no')).hitTestable(),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('voz-aviso-aceptar')));
      await tester.pumpAndSettle();
      expect(await aviso, isTrue);
      await a.container.read(voiceConsentProvider.notifier).accept('u1');
      await irAPestana(tester, 'Perfil');
      await tester.scrollUntilVisible(
        find.byKey(const Key('perfil-voz-retirar')),
        200,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('perfil-una-columna')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await _comprobar(tester, 'Perfil con la voz aceptada');
    });

    _enLosDosTemas('Perfil con la notificación', (tester, brillo) async {
      await _app(
        tester,
        usuario: _usuarioLargo(),
        superficie: FakeTodaySurface(),
        overrides: [
          notificationPermissionProvider.overrideWithValue(() async => false),
        ],
      );
      await irAPestana(tester, 'Perfil');
      final interruptor = find.byKey(const Key('perfil-notificacion'));
      await tester.scrollUntilVisible(
        interruptor,
        200,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('perfil-una-columna')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      // Centrado: con la entrada a Privacidad (spec 008), `tocar` lo alineaba
      // arriba, bajo la barra, y el toque caía en otro sitio.
      await Scrollable.ensureVisible(
        tester.element(interruptor),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      await tester.tap(interruptor);
      await tester.pumpAndSettle();
      // El aviso sale bajo el interruptor; con la entrada a Privacidad (spec
      // 008) puede quedar fuera de la vista.
      await tester.scrollUntilVisible(
        find.textContaining('ajustes del sistema'),
        200,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('perfil-una-columna')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.textContaining('ajustes del sistema'), findsOneWidget);
      await _comprobar(tester, 'Perfil, notificación denegada');
    });

    // Spec 008, T025: pantallas sociales con nombres de usuario de 30
    // caracteres y nombres visibles de 100.
    _enLosDosTemas('Social: ranking, amigos y solicitudes', (
      tester,
      brillo,
    ) async {
      final a = await _appSocial(tester);
      await irAPestana(tester, 'Social');
      await tocar(tester, find.text('Ranking'));
      expect(find.byKey(const Key('vista-ranking')), findsOneWidget);
      await _comprobar(tester, 'Social, ranking');
      await _alFinal(tester, find.byKey(const Key('vista-ranking')));
      await _comprobar(tester, 'Social, ranking abajo');
      await tocar(tester, find.text('Amigos'));
      expect(find.byKey(const Key('vista-amigos')), findsOneWidget);
      await _comprobar(tester, 'Social, amigos');
      await _ir(a, tester, '/social/solicitudes');
      await _comprobar(tester, 'Solicitudes');
      await _alFinal(tester, find.byKey(const Key('pantalla-solicitudes')));
      await _comprobar(tester, 'Solicitudes, abajo');
    });

    _enLosDosTemas('Social: añadir amigo', (tester, brillo) async {
      final a = await _appSocial(tester);
      await _ir(a, tester, '/social/anadir');
      await escribir(tester, 'anadir-usuario', _usuarioSocial);
      await tocar(tester, find.byKey(const Key('anadir-buscar')));
      expect(find.byKey(const Key('anadir-resultado')), findsOneWidget);
      await _comprobar(tester, 'Añadir amigo, resultado');
      await tocar(tester, find.byKey(const Key('invitacion-crear')));
      await _alFinal(tester, find.byKey(const Key('pantalla-anadir-amigo')));
      await _comprobar(tester, 'Añadir amigo, abajo');
    });

    _enLosDosTemas('Social: detalle y cuadrante de un amigo', (
      tester,
      brillo,
    ) async {
      final a = await _appSocial(tester);
      await _ir(a, tester, '/social/amigos/$_amigoId');
      expect(find.byKey(const Key('pantalla-amigo')), findsOneWidget);
      await _comprobar(tester, 'detalle del amigo');
      await _alFinal(tester, find.byKey(const Key('pantalla-amigo')));
      await _comprobar(tester, 'detalle del amigo, abajo');
      await _ir(a, tester, '/social/amigos/$_amigoId/cuadrante');
      expect(
        find.byKey(const Key('cuadrante-amigo-bloque-o1')),
        findsOneWidget,
      );
      await _comprobar(tester, 'cuadrante del amigo');
    });

    _enLosDosTemas('Privacidad y Bloqueados', (tester, brillo) async {
      final a = await _appSocial(tester);
      for (final g in [...gruposLamina, _grupoLargo]) {
        await a.db
            .into(a.db.taskGroups)
            .insert(
              TaskGroupsCompanion.insert(
                id: g.id,
                name: g.name,
                colorHex: g.colorHex,
                icon: Value(g.icon),
                sortOrder: g.sortOrder,
              ),
            );
      }
      await _ir(a, tester, '/perfil/privacidad');
      expect(find.byKey(const Key('pantalla-privacidad')), findsOneWidget);
      await _comprobar(tester, 'Privacidad');
      await _alFinal(tester, find.byKey(const Key('pantalla-privacidad')));
      await _comprobar(tester, 'Privacidad, abajo');
      await _ir(a, tester, '/perfil/privacidad/bloqueados');
      expect(find.text('@$_usuarioSocial'), findsOneWidget);
      await _comprobar(tester, 'Bloqueados');
    });

    _enLosDosTemas('Social: timeline y detalle de una publicación', (
      tester,
      brillo,
    ) async {
      final a = await _appSocial(tester);
      await irAPestana(tester, 'Social');
      expect(find.byKey(const Key('post-$_postId')), findsOneWidget);
      await _comprobar(tester, 'timeline');
      await _alFinal(tester, find.byKey(const Key('timeline')));
      await _comprobar(tester, 'timeline, abajo');
      await _ir(a, tester, '/social/publicaciones/$_postId');
      expect(find.byKey(const Key('pantalla-publicacion')), findsOneWidget);
      await _comprobar(tester, 'detalle de la publicación');
      await _alFinal(tester, find.byKey(const Key('publicacion-lista')));
      expect(find.byKey(const Key('comentario-borrar-k2')), findsOneWidget);
      await _comprobar(tester, 'detalle de la publicación, abajo');
    });

    _enLosDosTemas('Social: timeline vacío y sin conexión', (
      tester,
      brillo,
    ) async {
      await _appSocial(
        tester,
        extra: {
          'GET /timeline': (o) async =>
              json(200, {'items': <Object?>[], 'nextCursor': null}),
        },
      );
      await irAPestana(tester, 'Social');
      expect(find.byKey(const Key('timeline-vacio')), findsOneWidget);
      await _comprobar(tester, 'timeline vacío');
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));

      await _appSocial(
        tester,
        extra: {
          'GET /timeline': (o) async => throw DioException.connectionError(
            requestOptions: o,
            reason: 'sin red',
          ),
        },
      );
      await irAPestana(tester, 'Social');
      expect(find.byKey(const Key('timeline-sin-red')), findsOneWidget);
      await _comprobar(tester, 'timeline sin conexión');
    });

    _enLosDosTemas('historial de completados y hoja del completado', (
      tester,
      brillo,
    ) async {
      final a = await _appSocial(tester);
      final db = a.db;
      await db
          .into(db.taskGroups)
          .insert(
            TaskGroupsCompanion.insert(
              id: _grupoLargo.id,
              name: _grupoLargo.name,
              colorHex: _grupoLargo.colorHex,
              icon: Value(_grupoLargo.icon),
              sortOrder: 0,
              isVisibleToFriends: const Value(true),
              version: const Value(1),
            ),
          );
      await db
          .into(db.tasks)
          .insert(
            TasksCompanion.insert(
              id: 't1',
              title: _titulo200,
              groupId: Value(_grupoLargo.id),
              scheduledDate: const Value('2026-12-09'),
              version: const Value(1),
            ),
          );
      for (final (id, hora, publicada) in [('h1', 9, true), ('h2', 8, false)]) {
        await db
            .into(db.taskCompletions)
            .insert(
              TaskCompletionsCompanion.insert(
                id: id,
                taskId: 't1',
                occurrenceDate: '2026-12-09',
                completedAt: DateTime.utc(
                  2026,
                  12,
                  9,
                  hora,
                ).millisecondsSinceEpoch,
                version: const Value(1),
                comment: Value(_comentario200),
                publishedAt: Value(publicada ? 1 : null),
                postId: Value(publicada ? _postId : null),
                pointsAwarded: const Value(1),
              ),
            );
      }
      await _ir(a, tester, '/perfil/historial');
      expect(find.byKey(const Key('historial-h1')), findsOneWidget);
      await _comprobar(tester, 'historial');
      await tocar(tester, find.byKey(const Key('historial-h1')));
      expect(find.byKey(const Key('hoja-completado')), findsOneWidget);
      await _comprobar(tester, 'hoja del completado');
    });

    _enLosDosTemas(
      'ficha: completar con comentario y la sección del completado',
      (tester, brillo) async {
        final hecho = LocalTaskCompletion(
          id: 'c-l1',
          taskId: 'l1',
          occurrenceDate: '2026-12-09',
          completedAt: DateTime.utc(2026, 12, 9, 9).millisecondsSinceEpoch,
          comment: _comentario200,
          publishedAt: 1,
          postId: _postId,
          hasPhoto: false,
          publishPending: false,
        );
        await _vista(
          tester,
          brillo,
          const CalendarScreen(),
          preparar: (r) {
            _datos(r);
            r.completados.add(
              EngineCompletion(taskId: 'l1', occurrenceDate: hoyLamina),
            );
          },
          overrides: [
            socialFlagsProvider.overrideWithValue((
              socialEnabled: true,
              photosEnabled: true,
            )),
            completionIndexProvider.overrideWith(
              (_) => Stream.value(CompletionIndex([hecho])),
            ),
          ],
        );
        // Sin completar: el compositor con "Publicar", comentario y foto.
        final pendiente = find.byKey(const ValueKey('fila-l3-2026-12-09'));
        await tester.ensureVisible(pendiente);
        await tester.pumpAndSettle();
        await tester.tap(pendiente);
        await tester.pumpAndSettle();
        final extras = find.byKey(const Key('completar-extras'));
        if (extras.evaluate().isNotEmpty) {
          await tester.ensureVisible(extras);
          await tester.pumpAndSettle();
          await tester.tap(extras);
          await tester.pumpAndSettle();
        }
        // Sin desplazar: desplazada, el título queda cortado bajo el asa de la
        // hoja y la pauta de contraste mide el asa y el fondo (blanco y gris),
        // no el título. Los desbordamientos se ven igual en toda la hoja.
        await _comprobar(tester, 'ficha: completar con extras');
        await tester.tap(find.byKey(const Key('detalle-cerrar')));
        await tester.pumpAndSettle();

        final fila = find.byKey(const ValueKey('fila-l1-2026-12-09'));
        await tester.ensureVisible(fila);
        await tester.pumpAndSettle();
        await tester.tap(fila);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('detalle-publicacion-published')),
          findsOneWidget,
        );
        await tester.ensureVisible(
          find.byKey(const Key('detalle-publicacion-published')),
        );
        await tester.pumpAndSettle();
        await _comprobar(tester, 'ficha: sección del completado');
      },
    );

    _enLosDosTemas('inicio de sesión y registro', (tester, brillo) async {
      await _app(tester);
      await _comprobar(tester, 'inicio de sesión');
      await tocar(tester, find.text('Crear cuenta'));
      await _comprobar(tester, 'registro, paso 1');
      await escribir(tester, 'reg-correo', _usuarioLargo().email);
      await tocar(tester, find.byKey(const Key('reg-pedir')));
      await _comprobar(tester, 'registro, paso 2');
      await escribir(tester, 'reg-codigo', 'K7QM2XPA');
      await tocar(tester, find.byKey(const Key('reg-comprobar')));
      await _comprobar(tester, 'registro, paso 3');
    });
  });
}
