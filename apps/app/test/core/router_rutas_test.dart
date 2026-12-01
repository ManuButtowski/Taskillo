import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/router.dart';
import 'package:taskillo/data/local/database.dart';

import '../support/app_harness.dart';
import '../support/fake_adapter.dart';
import '../support/fakes.dart';

/// Recorre cada ruta con el router real (`routerProvider`) y sesión iniciada:
/// una ruta nueva sin su caso aquí puede acabar en la pantalla equivocada sin
/// que ningún test lo note.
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

  testWidgets('las pestañas principales muestran su pantalla', (tester) async {
    final app = await montar(tester);
    await ir(app, tester, '/');
    expect(find.byKey(const Key('pantalla-hoy')), findsOneWidget);
    await ir(app, tester, '/cuadrante');
    expect(find.byKey(const Key('pantalla-cuadrante')), findsOneWidget);
    await ir(app, tester, '/calendario');
    expect(find.byKey(const Key('pantalla-calendario')), findsOneWidget);
  });

  testWidgets('/sin-fecha muestra Sin fecha', (tester) async {
    final app = await montar(tester);
    await ir(app, tester, '/sin-fecha');
    expect(find.byKey(const Key('pantalla-sin-fecha')), findsOneWidget);
  });

  testWidgets('/grupos, /grupos/nuevo y /grupos/editar', (tester) async {
    final app = await montar(tester);
    await ir(app, tester, '/grupos');
    expect(titulo('Grupos'), findsOneWidget);

    await ir(app, tester, '/grupos/nuevo');
    expect(titulo('Nuevo grupo'), findsOneWidget);
    expect(find.byKey(const Key('grupo-form-nombre')), findsOneWidget);

    const grupo = LocalTaskGroup(
      id: 'g1',
      name: 'Casa',
      colorHex: '#3B82F6',
      sortOrder: 0,
    );
    await ir(app, tester, '/grupos/editar', extra: grupo);
    expect(titulo('Editar grupo'), findsOneWidget);
  });

  testWidgets('/grupos/editar sin grupo vuelve a la lista', (tester) async {
    final app = await montar(tester);
    await ir(app, tester, '/grupos/editar');
    expect(titulo('Grupos'), findsOneWidget);
    expect(titulo('Editar grupo'), findsNothing);
  });

  testWidgets('/tareas/nueva abre el formulario y no acaba en Hoy',
      (tester) async {
    final app = await montar(tester);
    await ir(app, tester, '/tareas/nueva');
    expect(titulo('Nueva tarea'), findsOneWidget);
    expect(find.byKey(const Key('tarea-form-titulo')), findsOneWidget);
    expect(find.byKey(const Key('pantalla-hoy')), findsNothing);
  });

  testWidgets('/tareas/editar abre la tarea; sin ella vuelve a Hoy',
      (tester) async {
    final app = await montar(tester);
    await ir(app, tester, '/tareas/editar',
        extra: const LocalTask(id: 't1', title: 'Pagar luz'));
    expect(titulo('Editar tarea'), findsOneWidget);
    expect(find.byKey(const Key('tarea-form-titulo')), findsOneWidget);

    await ir(app, tester, '/tareas/editar');
    expect(find.byKey(const Key('pantalla-hoy')), findsOneWidget);
  });

  testWidgets('/tareas redirige a Hoy y /perfil muestra el perfil',
      (tester) async {
    final app = await montar(tester);
    await ir(app, tester, '/tareas');
    expect(find.byKey(const Key('pantalla-hoy')), findsOneWidget);
    await ir(app, tester, '/perfil');
    expect(titulo('Perfil'), findsOneWidget);
    expect(find.text('Dispositivos'), findsOneWidget);
  });
}
