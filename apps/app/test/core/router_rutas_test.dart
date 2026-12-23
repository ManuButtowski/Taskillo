import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/router.dart';
import 'package:taskillo/data/generated/exports.dart' show User;
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/schedule/schedule_providers.dart';
import 'package:taskillo/features/tasks/task_detail.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';
import 'package:taskillo/shared/ui/app_icons.dart';

import '../support/app_harness.dart';
import '../support/fake_adapter.dart';
import '../support/fake_launch_source.dart';
import '../support/fakes.dart';

/// Recorre cada ruta de `specs/005-diseno-interfaz/contracts/README.md` con el
/// router real (`routerProvider`) y sesión iniciada: una ruta nueva sin su caso
/// aquí puede acabar en la pantalla equivocada sin que ningún test lo note.
void main() {
  Future<AppDePrueba> montar(WidgetTester tester) => montarApp(
        tester,
        usuario: usuarioEjemplo(),
        handler: rutas({
          'GET /me/sessions': (o) async => json(200, {'sessions': []}),
        }),
      );

  Future<void> ir(AppDePrueba app, WidgetTester tester, String ruta,
      {Object? extra}) async {
    app.container.read(routerProvider).go(ruta, extra: extra);
    await tester.pumpAndSettle();
  }

  Finder titulo(String texto) =>
      find.descendant(of: find.byType(AppBar), matching: find.text(texto));

  // Pestaña marcada en el raíl (la app de prueba mide 1000 dp: raíl).
  int pestana(WidgetTester tester) => tester
      .widget<NavigationRail>(find.byKey(const Key('nav-rail')))
      .selectedIndex!;

  testWidgets('las cinco pestañas muestran su pantalla', (tester) async {
    final app = await montar(tester);
    await ir(app, tester, '/');
    expect(find.byKey(const Key('pantalla-calendario')), findsOneWidget);
    expect(pestana(tester), 0);
    await ir(app, tester, '/cuadrante');
    expect(find.byKey(const Key('pantalla-cuadrante')), findsOneWidget);
    expect(pestana(tester), 1);
    await ir(app, tester, '/grupos');
    expect(titulo('Grupos'), findsOneWidget);
    expect(pestana(tester), 2);
    await ir(app, tester, '/social');
    expect(find.byKey(const Key('pantalla-social')), findsOneWidget);
    expect(pestana(tester), 3);
    await ir(app, tester, '/perfil');
    expect(titulo('Perfil'), findsOneWidget);
    expect(find.text('Dispositivos'), findsOneWidget);
    expect(pestana(tester), 4);
  });

  testWidgets('/sin-fecha y /plantillas cuelgan de Calendario, con la barra',
      (tester) async {
    final app = await montar(tester);
    await ir(app, tester, '/sin-fecha');
    expect(find.byKey(const Key('pantalla-sin-fecha')), findsOneWidget);
    expect(find.byKey(const Key('nav-rail')), findsOneWidget);
    expect(pestana(tester), 0);
    expect(find.byType(BackButton), findsOneWidget);

    await ir(app, tester, '/plantillas');
    expect(find.byKey(const Key('pantalla-plantillas')), findsOneWidget);
    expect(find.byKey(const Key('nav-rail')), findsOneWidget);
    expect(pestana(tester), 0);
    expect(find.byType(BackButton), findsOneWidget);
  });

  testWidgets('los atajos del Calendario abren /sin-fecha y /plantillas y '
      'la flecha atrás vuelve (FR-005)', (tester) async {
    final app = await montar(tester);
    await ir(app, tester, '/');
    for (final (atajo, pantalla) in [
      ('atajo-sin-fecha', 'pantalla-sin-fecha'),
      ('atajo-plantillas', 'pantalla-plantillas'),
    ]) {
      await tester.tap(find.byKey(Key(atajo)));
      await tester.pumpAndSettle();
      expect(find.byKey(Key(pantalla)), findsOneWidget);
      expect(pestana(tester), 0);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('pantalla-calendario')), findsOneWidget);
    }
  });

  testWidgets('/plantillas: tocar una abre /tareas/editar con "esta y las '
      'siguientes", a pantalla completa (T022)', (tester) async {
    final app = await montar(tester);
    final repo = app.container.read(tasksRepositoryProvider);
    final hoy = app.container.read(todayProvider)();
    await repo.create(TaskValues(
      title: 'Regar las plantas',
      recurrenceType: RecurrenceType.daily,
      recurrenceStartDate: hoy,
    ));
    await ir(app, tester, '/plantillas');
    await tester.tap(find.text('Regar las plantas'));
    await tester.pumpAndSettle();
    expect(titulo('Editar esta y las siguientes'), findsOneWidget);
    expect(find.byKey(const Key('nav-rail')).hitTestable(), findsNothing);
  });

  testWidgets('/perfil/estadisticas cuelga de Perfil, con la barra y la flecha atrás',
      (tester) async {
    final app = await montar(tester);
    await ir(app, tester, '/perfil/estadisticas');
    expect(find.byKey(const Key('pantalla-estadisticas')), findsOneWidget);
    expect(titulo('Estadísticas'), findsOneWidget);
    expect(find.byKey(const Key('nav-rail')), findsOneWidget);
    expect(pestana(tester), 4);
    expect(find.byType(BackButton), findsOneWidget);
    // Sin copas: el estado vacío, no otra pantalla (Hoy, Perfil...).
    expect(find.byKey(const Key('estadisticas-vacio')), findsOneWidget);
    expect(find.byKey(const Key('pantalla-calendario')), findsNothing);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(titulo('Perfil'), findsOneWidget);
    expect(find.byKey(const Key('pantalla-estadisticas')), findsNothing);
    expect(pestana(tester), 4);
  });

  testWidgets('/perfil/historial cuelga de Perfil, con la barra y la flecha atrás',
      (tester) async {
    final app = await montar(tester);
    await ir(app, tester, '/perfil/historial');
    expect(find.byKey(const Key('pantalla-historial')), findsOneWidget);
    expect(titulo('Historial de completados'), findsOneWidget);
    expect(pestana(tester), 4);
    expect(find.byType(BackButton), findsOneWidget);
    expect(find.byKey(const Key('historial-vacio')), findsOneWidget);
    expect(find.byKey(const Key('pantalla-calendario')), findsNothing);
    expect(find.byKey(const Key('pantalla-estadisticas')), findsNothing);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(titulo('Perfil'), findsOneWidget);
    expect(find.byKey(const Key('pantalla-historial')), findsNothing);
  });

  testWidgets('sin sesión, /perfil/historial redirige al login (privacidad)',
      (tester) async {
    final app = await montarApp(tester);
    await ir(app, tester, '/perfil/historial');
    expect(find.byKey(const Key('login-correo')), findsOneWidget);
    expect(find.byKey(const Key('pantalla-historial')), findsNothing);
  });

  testWidgets('/calendario redirige al Calendario de inicio', (tester) async {
    final app = await montar(tester);
    await ir(app, tester, '/perfil');
    await ir(app, tester, '/calendario');
    expect(find.byKey(const Key('pantalla-calendario')), findsOneWidget);
    expect(pestana(tester), 0);
  });

  testWidgets('/grupos/nuevo y /grupos/editar, a pantalla completa',
      (tester) async {
    final app = await montar(tester);
    await ir(app, tester, '/grupos/nuevo');
    expect(titulo('Nuevo grupo'), findsOneWidget);
    expect(find.byKey(const Key('grupo-form-nombre')), findsOneWidget);
    expect(find.byKey(const Key('nav-rail')).hitTestable(), findsNothing);

    const grupo = LocalTaskGroup(isVisibleToFriends: false, privateScheduleMode: 'BUSY', 
      id: 'g1',
      name: 'Casa',
      colorHex: '#3B82F6',
      sortOrder: 0,
      isVisibleInWidget: true,
    );
    await ir(app, tester, '/grupos/editar', extra: grupo);
    expect(titulo('Editar grupo'), findsOneWidget);
    expect(find.byKey(const Key('nav-rail')).hitTestable(), findsNothing);
  });

  testWidgets('/grupos/editar sin grupo vuelve a la lista', (tester) async {
    final app = await montar(tester);
    await ir(app, tester, '/grupos/editar');
    expect(titulo('Grupos'), findsOneWidget);
    expect(titulo('Editar grupo'), findsNothing);
  });

  testWidgets('/tareas/nueva abre el formulario a pantalla completa',
      (tester) async {
    final app = await montar(tester);
    await ir(app, tester, '/tareas/nueva');
    expect(titulo('Nueva tarea'), findsOneWidget);
    expect(find.byKey(const Key('tarea-form-titulo')), findsOneWidget);
    expect(find.byKey(const Key('pantalla-calendario')), findsNothing);
    expect(find.byKey(const Key('nav-rail')).hitTestable(), findsNothing);
  });

  testWidgets('/asistente abre el asistente a pantalla completa, con sesión',
      (tester) async {
    final app = await montar(tester);
    await ir(app, tester, '/asistente');
    expect(titulo('Asistente'), findsOneWidget);
    expect(find.byKey(const Key('pantalla-asistente')), findsOneWidget);
    expect(find.byKey(const Key('asistente-campo')), findsOneWidget);
    expect(find.byKey(const Key('pantalla-calendario')), findsNothing);
    expect(find.byKey(const Key('nav-rail')).hitTestable(), findsNothing);
  });

  testWidgets('/asistente con un día como extra lo propone si la frase no '
      'dice cuándo', (tester) async {
    final app = await montar(tester);
    await ir(app, tester, '/asistente', extra: LocalDate(2027, 1, 15));
    await tester.enterText(
        find.byKey(const Key('asistente-campo')), 'comprar pan');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('asistente-fecha')), findsOneWidget);
    expect(find.byKey(const Key('asistente-atajo-hoy')), findsNothing);
  });

  testWidgets('/tareas/editar abre la tarea; sin ella vuelve al Calendario',
      (tester) async {
    final app = await montar(tester);
    await ir(app, tester, '/tareas/editar',
        extra: const LocalTask(id: 't1', title: 'Pagar luz'));
    expect(titulo('Editar tarea'), findsOneWidget);
    expect(find.byKey(const Key('tarea-form-titulo')), findsOneWidget);
    expect(find.byKey(const Key('nav-rail')).hitTestable(), findsNothing);

    await ir(app, tester, '/tareas/editar');
    expect(find.byKey(const Key('pantalla-calendario')), findsOneWidget);
  });

  testWidgets('/tareas redirige al Calendario', (tester) async {
    final app = await montar(tester);
    await ir(app, tester, '/tareas');
    expect(find.byKey(const Key('pantalla-calendario')), findsOneWidget);
  });

  testWidgets('con sesión, las rutas de acceso llevan al Calendario',
      (tester) async {
    final app = await montar(tester);
    for (final ruta in ['/cargando', '/entrar', '/registro', '/olvide']) {
      await ir(app, tester, ruta);
      expect(find.byKey(const Key('pantalla-calendario')), findsOneWidget,
          reason: ruta);
    }
  });

  testWidgets('sin sesión, /entrar, /registro y /olvide muestran su pantalla',
      (tester) async {
    final app = await montarApp(tester);
    await ir(app, tester, '/registro');
    expect(find.byKey(const Key('reg-correo')), findsOneWidget);
    expect(find.byKey(const Key('login-correo')), findsNothing);
    expect(find.byKey(const Key('nav-rail')), findsNothing);
    await ir(app, tester, '/olvide');
    expect(find.byKey(const Key('olvide-correo')), findsOneWidget);
    expect(find.byKey(const Key('login-correo')), findsNothing);
    await ir(app, tester, '/entrar');
    expect(find.byKey(const Key('login-correo')), findsOneWidget);
  });

  testWidgets('sin sesión, /perfil/estadisticas redirige al login (privacidad)',
      (tester) async {
    final app = await montarApp(tester);
    await ir(app, tester, '/perfil/estadisticas');
    expect(find.byKey(const Key('login-correo')), findsOneWidget);
    expect(find.byKey(const Key('pantalla-estadisticas')), findsNothing);
    expect(find.byKey(const Key('nav-rail')), findsNothing);
  });

  // Enlaces del widget y la notificación (spec 006, contracts/widget-snapshot.md
  // §4). Hoy es el 2027-01-10 (domingo) en Madrid.
  group('enlaces al abrir la app', () {
    const id = '01930000-0000-7000-8000-000000000001';
    const otro = '01930000-0000-7000-8000-000000000002';
    final ahora = DateTime.utc(2027, 1, 10, 8);
    final hoy = LocalDate(2027, 1, 10);

    Future<AppDePrueba> montarConEnlaces(
      WidgetTester tester,
      FakeLaunchSource enlaces, {
      bool conSesion = true,
    }) => montarApp(
      tester,
      usuario: conSesion ? usuarioEjemplo() : null,
      handler: rutas({
        'GET /me/sessions': (o) async => json(200, {'sessions': []}),
        'POST /auth/login': (o) async =>
            json(200, {'user': userJson(), 'tokens': tokensJson('A1', 'R1')}),
      }),
      enlaces: enlaces,
      overrides: [clockProvider.overrideWithValue(() => ahora)],
    );

    Future<void> tocarEnlace(
      WidgetTester tester,
      FakeLaunchSource enlaces,
      String uri,
    ) async {
      enlaces.tocar(uri);
      await tester.pumpAndSettle();
    }

    Future<void> diaria(AppDePrueba app) => app.db
        .into(app.db.tasks)
        .insert(
          TasksCompanion.insert(
            id: id,
            title: 'Gimnasio',
            recurrenceType: const Value('DAILY'),
            recurrenceStartDate: const Value('2027-01-01'),
          ),
        );

    LocalDate dia(AppDePrueba app) => app.container.read(calendarDayProvider);

    OccurrenceKey? detalle(AppDePrueba app) => app.container.read(
      selectedOccurrenceProvider(DetailDestination.calendar),
    );

    void enElCalendario(WidgetTester tester) {
      expect(find.byKey(const Key('pantalla-calendario')), findsOneWidget);
      expect(pestana(tester), 0);
      expect(find.byKey(const Key('tarea-form-titulo')), findsNothing);
    }

    testWidgets('taskillo://today abre el Calendario en hoy y sin detalle', (
      tester,
    ) async {
      final enlaces = FakeLaunchSource();
      final app = await montarConEnlaces(tester, enlaces);
      await diaria(app);
      app.container
          .read(calendarSelectedDayProvider.notifier)
          .select(LocalDate(2027, 3, 5));
      app.container
          .read(calendarAnchorProvider.notifier)
          .set(LocalDate(2027, 3, 5));
      app.container
          .read(selectedOccurrenceProvider(DetailDestination.calendar).notifier)
          .select((taskId: id, occurrenceDate: hoy, date: hoy));
      await ir(app, tester, '/perfil');

      await tocarEnlace(tester, enlaces, 'taskillo://today');

      enElCalendario(tester);
      expect(dia(app), hoy);
      expect(app.container.read(calendarAnchorDayProvider), hoy);
      expect(detalle(app), isNull);
    });

    testWidgets('taskillo://occurrence abre su día con el detalle', (
      tester,
    ) async {
      final enlaces = FakeLaunchSource();
      final app = await montarConEnlaces(tester, enlaces);
      await diaria(app);
      await ir(app, tester, '/grupos');

      await tocarEnlace(
        tester,
        enlaces,
        'taskillo://occurrence?task=$id&date=2027-01-22',
      );

      enElCalendario(tester);
      expect(dia(app), LocalDate(2027, 1, 22));
      expect(app.container.read(calendarAnchorDayProvider), dia(app));
      expect(detalle(app), (
        taskId: id,
        occurrenceDate: LocalDate(2027, 1, 22),
        date: LocalDate(2027, 1, 22),
      ));
      expect(find.byKey(const Key('detalle-tarea')), findsOneWidget);
    });

    // cableado: calendarDayProvider (falla si el día sin elegir no sigue a hoy)
    testWidgets('una ocurrencia movida abre el día al que se movió', (
      tester,
    ) async {
      final enlaces = FakeLaunchSource();
      final app = await montarConEnlaces(tester, enlaces);
      await diaria(app);
      await app.db
          .into(app.db.taskExceptions)
          .insert(
            TaskExceptionsCompanion.insert(
              id: 'e1',
              taskId: id,
              occurrenceDate: '2027-01-09',
              kind: 'MOVE',
              newDate: const Value('2027-01-10'),
            ),
          );

      await tocarEnlace(
        tester,
        enlaces,
        'taskillo://occurrence?task=$id&date=2027-01-09',
      );

      enElCalendario(tester);
      expect(dia(app), hoy);
      expect(detalle(app), (
        taskId: id,
        occurrenceDate: LocalDate(2027, 1, 9),
        date: hoy,
      ));
      expect(find.byKey(const Key('detalle-tarea')), findsOneWidget);
    });

    testWidgets('si la ocurrencia ya no existe, solo abre el día', (
      tester,
    ) async {
      final enlaces = FakeLaunchSource();
      final app = await montarConEnlaces(tester, enlaces);
      await diaria(app);

      for (final (tarea, fecha) in [(otro, '2027-01-12'), (id, '2026-12-30')]) {
        await ir(app, tester, '/perfil');
        await tocarEnlace(
          tester,
          enlaces,
          'taskillo://occurrence?task=$tarea&date=$fecha',
        );

        enElCalendario(tester);
        expect(dia(app), LocalDate.parse(fecha));
        expect(detalle(app), isNull);
        expect(find.byKey(const Key('detalle-tarea')), findsNothing);
      }
    });

    // Spec 010, T015 (US4): el `+` del widget y «Añadir» abren el asistente con
    // el día del enlace por defecto; el formulario queda a un toque.
    Future<void> expectAsistenteConDia(WidgetTester tester) async {
      expect(find.byKey(const Key('pantalla-asistente')), findsOneWidget);
      expect(titulo('Nueva tarea'), findsNothing);
      // El foco del campo (teclado) lo cubre assistant_screen_test; con el router
      // real, la pestaña de debajo lo recupera al montarse: se comprueba a mano
      // (T018, escenario del `+`).
      await tester.enterText(
        find.byKey(const Key('asistente-campo')),
        'comprar pan',
      );
      await tester.pumpAndSettle();
      // No dice cuándo: propone el día del enlace, no hoy.
      expect(find.byKey(const Key('asistente-fecha')), findsOneWidget);
      expect(find.byKey(const Key('asistente-atajo-hoy')), findsNothing);
    }

    testWidgets('taskillo://new-task abre el asistente con ese día y atrás '
        'vuelve', (tester) async {
      final enlaces = FakeLaunchSource();
      final app = await montarConEnlaces(tester, enlaces);
      await ir(app, tester, '/cuadrante');

      await tocarEnlace(
        tester,
        enlaces,
        'taskillo://new-task?date=2027-01-15',
      );

      await expectAsistenteConDia(tester);
      // Un toque en «Más opciones»: el formulario con lo escrito y el día.
      await tester.tap(find.byKey(const Key('asistente-mas-opciones')));
      await tester.pumpAndSettle();
      expect(titulo('Nueva tarea'), findsOneWidget);
      expect(find.text('Viernes, 15 de enero de 2027'), findsOneWidget);
      await tester.tap(find.byIcon(AppIcons.close));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('asistente-cerrar')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Descartar'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('pantalla-cuadrante')), findsOneWidget);
    });

    testWidgets('el enlace que arranca la app se aplica al cargar la sesión', (
      tester,
    ) async {
      final enlaces = FakeLaunchSource(
        'taskillo://new-task?date=2027-01-15',
      );

      await montarConEnlaces(tester, enlaces);

      await expectAsistenteConDia(tester);
      await tester.enterText(find.byKey(const Key('asistente-campo')), '');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('asistente-cerrar')));
      await tester.pumpAndSettle();
      enElCalendario(tester);
    });

    testWidgets('otras URI no hacen nada', (tester) async {
      final enlaces = FakeLaunchSource('taskillo://grupos');
      final app = await montarConEnlaces(tester, enlaces);
      await ir(app, tester, '/perfil');

      await tocarEnlace(tester, enlaces, 'taskillo://occurrence?task=x');
      await tocarEnlace(tester, enlaces, 'https://today');

      expect(titulo('Perfil'), findsOneWidget);
      expect(pestana(tester), 4);
    });

    // QA 006 bloque 5, hallazgo 2 (repetido del QA del bloque 6 de la 005): un
    // enlace no puede descartar sin preguntar lo escrito en un formulario.
    group('con un formulario con cambios', () {
      const descartar = '¿Descartar los cambios?';
      const formularios = [
        ('tarea', '/tareas/nueva', 'tarea-form-titulo'),
        ('grupo', '/grupos/nuevo', 'grupo-form-nombre'),
      ];
      const enlacesDelContrato = [
        'taskillo://today',
        'taskillo://occurrence?task=$id&date=2027-01-10',
        'taskillo://new-task?date=2027-01-15',
      ];

      Future<AppDePrueba> conBorrador(
        WidgetTester tester,
        FakeLaunchSource enlaces,
        String ruta,
        String campo,
      ) async {
        final app = await montarConEnlaces(tester, enlaces);
        await diaria(app);
        await ir(app, tester, ruta);
        await escribir(tester, campo, 'Borrador a medias');
        await tester.pumpAndSettle();
        return app;
      }

      for (final (formulario, ruta, campo) in formularios) {
        for (final uri in enlacesDelContrato) {
          testWidgets('$uri sobre el formulario de $formulario pregunta o lo '
              'conserva', (tester) async {
            final enlaces = FakeLaunchSource();
            await conBorrador(tester, enlaces, ruta, campo);

            await tocarEnlace(tester, enlaces, uri);

            if (find.text(descartar).evaluate().isNotEmpty) {
              await tester.tap(find.text('Seguir editando'));
              await tester.pumpAndSettle();
              // El de grupo repite el nombre en la vista previa.
              expect(find.text('Borrador a medias'), findsWidgets);
            } else {
              expect(
                find.text('Borrador a medias', skipOffstage: false),
                findsWidgets,
              );
            }
          });
        }

        testWidgets('al descartar el formulario de $formulario, '
            'taskillo://today abre el Calendario', (tester) async {
          final enlaces = FakeLaunchSource();
          await conBorrador(tester, enlaces, ruta, campo);

          await tocarEnlace(tester, enlaces, 'taskillo://today');
          expect(find.text(descartar), findsOneWidget);
          await tester.tap(find.text('Descartar'));
          await tester.pumpAndSettle();

          enElCalendario(tester);
          expect(
            find.text('Borrador a medias', skipOffstage: false),
            findsNothing,
          );
        });
      }

      testWidgets('sin cambios, el enlace no pregunta', (tester) async {
        final enlaces = FakeLaunchSource();
        final app = await montarConEnlaces(tester, enlaces);
        await ir(app, tester, '/tareas/nueva');

        await tocarEnlace(tester, enlaces, 'taskillo://today');

        expect(find.text(descartar), findsNothing);
        enElCalendario(tester);
      });
    });

    testWidgets('sin sesión no hacen nada, tampoco al entrar después', (
      tester,
    ) async {
      final enlaces = FakeLaunchSource(
        'taskillo://new-task?date=2027-01-15',
      );
      await montarConEnlaces(tester, enlaces, conSesion: false);
      await tocarEnlace(tester, enlaces, 'taskillo://today');
      expect(find.byKey(const Key('login-correo')), findsOneWidget);
      expect(find.byKey(const Key('tarea-form-titulo')), findsNothing);

      await escribir(tester, 'login-correo', 'ana@ejemplo.com');
      await escribir(tester, 'login-clave', 'una-clave-larga-1');
      await tocar(tester, find.byKey(const Key('login-enviar')));

      enElCalendario(tester);
    });
  });

  // Spec 008, T020 (research R7): `/invitacion#<token>` guarda el token en
  // memoria y abre la vista previa; sin sesión pasa por el inicio de sesión y
  // la retoma una sola vez.
  group('/invitacion', () {
    const token = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJ012-_xy';
    Map<String, Handler> servidor() => {
      'GET /me/sessions': (o) async => json(200, {'sessions': []}),
      'POST /auth/login': (o) async =>
          json(200, {'user': userJson(), 'tokens': tokensJson('A1', 'R1')}),
      'POST /invites/preview': (o) async => json(200, {
        'inviter': {'username': 'bea', 'displayName': 'Bea Ruiz'},
        'relation': 'none',
      }),
    };

    Iterable<Object?> vistas(AppDePrueba app) => app.adapter
        .to('/invites/preview')
        .map((r) => (r.data as Map)['token']);

    testWidgets('con sesión: abre Social y la vista previa con el token', (
      tester,
    ) async {
      final app = await montarApp(
        tester,
        usuario: usuarioEjemplo(),
        handler: rutas(servidor()),
      );
      await ir(app, tester, '/invitacion#$token');

      expect(find.byKey(const Key('pantalla-social')), findsOneWidget);
      expect(pestana(tester), 3);
      expect(find.byKey(const Key('pantalla-calendario')), findsNothing);
      expect(find.text('Bea Ruiz te invita a ser su amigo.'), findsOneWidget);
      expect(vistas(app), [token]);
    });

    testWidgets('un enlace sin token válido no abre nada', (tester) async {
      final app = await montarApp(
        tester,
        usuario: usuarioEjemplo(),
        handler: rutas(servidor()),
      );
      await ir(app, tester, '/invitacion#corto');

      expect(find.byKey(const Key('pantalla-social')), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      expect(vistas(app), isEmpty);
    });

    testWidgets('sin sesión: pasa por el inicio de sesión y la retoma una vez', (
      tester,
    ) async {
      final app = await montarApp(tester, handler: rutas(servidor()));
      await ir(app, tester, '/invitacion#$token');

      expect(find.byKey(const Key('login-correo')), findsOneWidget);
      expect(vistas(app), isEmpty);

      await escribir(tester, 'login-correo', 'ana@ejemplo.com');
      await escribir(tester, 'login-clave', 'una-clave-larga-1');
      await tocar(tester, find.byKey(const Key('login-enviar')));

      expect(find.text('Bea Ruiz te invita a ser su amigo.'), findsOneWidget);
      expect(vistas(app), [token]);

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      await ir(app, tester, '/perfil');
      await ir(app, tester, '/social');
      expect(find.byType(AlertDialog), findsNothing);
      expect(vistas(app), [token]);
    });
  });

  // Spec 008, T021.
  testWidgets('/perfil/privacidad y /perfil/privacidad/bloqueados cuelgan de '
      'Perfil, con la barra y la flecha atrás', (tester) async {
    final app = await montarApp(
      tester,
      usuario: usuarioEjemplo(),
      handler: rutas({
        'GET /me/sessions': (o) async => json(200, {'sessions': []}),
        'GET /blocks': (o) async => json(200, {'blocked': <Object?>[]}),
      }),
    );
    await ir(app, tester, '/perfil');
    await tester.tap(find.byKey(const Key('perfil-privacidad')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pantalla-privacidad')), findsOneWidget);
    expect(find.byKey(const Key('nav-rail')), findsOneWidget);
    expect(pestana(tester), 4);

    await ir(app, tester, '/perfil/privacidad/bloqueados');
    expect(find.byKey(const Key('pantalla-bloqueados')), findsOneWidget);
    expect(find.text('No has bloqueado a nadie'), findsOneWidget);
    expect(pestana(tester), 4);
    expect(find.byKey(const Key('pantalla-calendario')), findsNothing);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pantalla-privacidad')), findsOneWidget);
  });

  // Spec 008, T023.
  testWidgets('/social/anadir y /social/solicitudes cuelgan de Social, con la '
      'barra y la flecha atrás', (tester) async {
    final app = await montarApp(
      tester,
      usuario: User.fromJson({
        ...usuarioEjemplo().toJson(),
        'socialEnabled': true,
      }),
      handler: rutas({
        'GET /friends': (o) async => json(200, {
          'friends': <Object?>[],
          'incoming': <Object?>[],
          'outgoing': <Object?>[],
        }),
        'GET /invites': (o) async => json(200, {'invites': <Object?>[]}),
      }),
    );
    await ir(app, tester, '/social/anadir');
    expect(find.byKey(const Key('pantalla-anadir-amigo')), findsOneWidget);
    expect(pestana(tester), 3);
    expect(find.byKey(const Key('pantalla-calendario')), findsNothing);

    await ir(app, tester, '/social/solicitudes');
    expect(find.byKey(const Key('pantalla-solicitudes')), findsOneWidget);
    expect(find.byKey(const Key('solicitudes-vacio')), findsOneWidget);
    expect(pestana(tester), 3);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pantalla-social')), findsOneWidget);
  });

  // Spec 009, T020.
  testWidgets('/social/publicaciones/:postId cuelga de Social, con la barra y '
      'la flecha atrás', (tester) async {
    const post = '00000000-0000-4000-8000-0000000000f1';
    final publicacion = {
      'postId': post,
      'author': {
        'userId': '00000000-0000-4000-8000-0000000000a1',
        'username': 'ana',
        'displayName': 'Ana',
      },
      'taskTitle': 'Salir a correr',
      'groupName': null,
      'colorHex': null,
      'completedAt': '2026-12-17T07:42:10.123Z',
      'completedOn': '2026-12-17',
      'publishedAt': '2026-12-17T07:42:12.000Z',
      'comment': null,
      'photo': null,
      'likeCount': 0,
      'likedByMe': false,
      'commentCount': 0,
      'isMine': false,
    };
    final app = await montarApp(
      tester,
      usuario: User.fromJson({
        ...usuarioEjemplo().toJson(),
        'socialEnabled': true,
      }),
      handler: rutas({
        'GET /timeline': (o) async => json(200, {
          'items': [publicacion],
          'nextCursor': null,
        }),
        'GET /posts/$post': (o) async => json(200, {'post': publicacion}),
        'GET /posts/$post/comments': (o) async =>
            json(200, {'items': <Object?>[], 'nextCursor': null}),
        'GET /friends': (o) async => json(200, {
          'friends': <Object?>[],
          'incoming': <Object?>[],
          'outgoing': <Object?>[],
        }),
        'GET /friends/ranking': (o) async => json(200, {
          'period': 'week',
          'from': '2026-12-14',
          'to': '2026-12-20',
          'lateDays': 7,
          'entries': <Object?>[],
        }),
      }),
    );
    await ir(app, tester, '/social/publicaciones/$post');
    expect(find.byKey(const Key('pantalla-publicacion')), findsOneWidget);
    expect(titulo('Publicación'), findsOneWidget);
    expect(
      find.textContaining('Salir a correr', findRichText: true),
      findsOneWidget,
    );
    expect(find.byKey(const Key('comentarios-vacio')), findsOneWidget);
    expect(pestana(tester), 3);
    expect(find.byKey(const Key('pantalla-calendario')), findsNothing);
  });

  // Spec 008, T024.
  testWidgets('/social/amigos/:userId y su /cuadrante cuelgan de Social, con '
      'la barra y la flecha atrás', (tester) async {
    const ana = '00000000-0000-4000-8000-0000000000a1';
    final app = await montarApp(
      tester,
      usuario: User.fromJson({
        ...usuarioEjemplo().toJson(),
        'socialEnabled': true,
      }),
      handler: rutas({
        'GET /friends': (o) async => json(200, {
          'friends': [
            {
              'userId': ana,
              'username': 'ana',
              'displayName': 'Ana',
              'sharesSchedule': true,
            },
          ],
          'incoming': <Object?>[],
          'outgoing': <Object?>[],
        }),
        'GET /friends/$ana/cups': (o) async => json(200, {
          'period': 'week',
          'from': '2026-12-14',
          'to': '2026-12-20',
          'total': 0,
          'groups': <Object?>[],
          'others': 0,
        }),
        'GET /friends/$ana/schedule': (o) async => json(200, {
          'date': o.queryParameters['date'],
          'items': <Object?>[],
        }),
        'GET /friends/ranking': (o) async => json(200, {
          'period': 'week',
          'from': '2026-12-14',
          'to': '2026-12-20',
          'lateDays': 7,
          'entries': <Object?>[],
        }),
      }),
    );
    await ir(app, tester, '/social/amigos/$ana');
    expect(find.byKey(const Key('pantalla-amigo')), findsOneWidget);
    expect(titulo('Amigo'), findsOneWidget);
    expect(pestana(tester), 3);
    expect(find.byKey(const Key('pantalla-calendario')), findsNothing);

    await tester.tap(find.byKey(const Key('detalle-ver-cuadrante')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pantalla-cuadrante-amigo')), findsOneWidget);
    expect(titulo('Cuadrante'), findsOneWidget);
    expect(pestana(tester), 3);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pantalla-amigo')), findsOneWidget);
  });
}
