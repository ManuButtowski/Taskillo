import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/router.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';

import '../support/app_harness.dart';
import '../support/fake_adapter.dart';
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

    const grupo = LocalTaskGroup(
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
}
