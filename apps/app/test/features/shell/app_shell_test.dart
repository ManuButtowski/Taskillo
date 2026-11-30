import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/fallo_de_red.dart';
import 'package:taskillo/core/router.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/features/shell/app_shell.dart';
import 'package:taskillo/features/tasks/task_form.dart';

import '../../support/app_harness.dart';
import '../../support/fake_adapter.dart';
import '../../support/fakes.dart';

/// Pantalla con un contador propio para comprobar que su estado sobrevive al
/// cambio de destino.
class _Contador extends StatefulWidget {
  const _Contador(this.nombre);
  final String nombre;

  @override
  State<_Contador> createState() => _ContadorState();
}

class _ContadorState extends State<_Contador> {
  int n = 0;

  @override
  Widget build(BuildContext context) => Center(
    child: TextButton(
      key: Key('contador-${widget.nombre}'),
      onPressed: () => setState(() => n++),
      child: Text('${widget.nombre}: $n'),
    ),
  );
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  Future<void> montarArmazon(
    WidgetTester tester, {
    required Size tamano,
  }) async {
    tester.view.physicalSize = tamano;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final router = GoRouter(
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (_, _, shell) => AppShell(navigationShell: shell),
          branches: [
            for (final (ruta, nombre) in [
              ('/', 'A'),
              ('/b', 'B'),
              ('/c', 'C'),
            ])
              StatefulShellBranch(
                routes: [
                  GoRoute(path: ruta, builder: (_, _) => _Contador(nombre)),
                ],
              ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          hayRedProvider.overrideWithValue(() async => false),
          connectivityChangesProvider.overrideWithValue(
            () => const Stream<List<ConnectivityResult>>.empty(),
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> desmontar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('tres destinos: Hoy, Cuadrante y Calendario', (tester) async {
    await montarArmazon(tester, tamano: const Size(400, 800));
    final barra = find.byKey(const Key('nav-bar'));
    expect(barra, findsOneWidget);
    for (final d in ['Hoy', 'Cuadrante', 'Calendario']) {
      expect(find.descendant(of: barra, matching: find.text(d)), findsOneWidget);
    }
    expect(find.byType(NavigationDestination), findsNWidgets(3));
    await desmontar(tester);
  });

  testWidgets('a 400 dp hay barra inferior y a 800 dp raíl lateral', (
    tester,
  ) async {
    await montarArmazon(tester, tamano: const Size(400, 800));
    expect(find.byKey(const Key('nav-bar')), findsOneWidget);
    expect(find.byKey(const Key('nav-rail')), findsNothing);

    tester.view.physicalSize = const Size(800, 800);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('nav-rail')), findsOneWidget);
    expect(find.byKey(const Key('nav-bar')), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const Key('nav-rail')),
        matching: find.text('Calendario'),
      ),
      findsOneWidget,
    );
    await desmontar(tester);
  });

  testWidgets('el cambio de barra a raíl ocurre justo en 600 dp', (
    tester,
  ) async {
    await montarArmazon(tester, tamano: const Size(599, 800));
    expect(find.byKey(const Key('nav-bar')), findsOneWidget);
    expect(find.byKey(const Key('nav-rail')), findsNothing);

    tester.view.physicalSize = const Size(600, 800);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('nav-rail')), findsOneWidget);
    expect(find.byKey(const Key('nav-bar')), findsNothing);

    tester.view.physicalSize = const Size(599, 800);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('nav-bar')), findsOneWidget);
    expect(find.byKey(const Key('nav-rail')), findsNothing);
    await desmontar(tester);
  });

  testWidgets('cambiar de destino conserva el estado de cada uno', (
    tester,
  ) async {
    await montarArmazon(tester, tamano: const Size(400, 800));
    await tester.tap(find.byKey(const Key('contador-A')));
    await tester.tap(find.byKey(const Key('contador-A')));
    await tester.pump();
    expect(find.text('A: 2'), findsOneWidget);

    await tester.tap(find.text('Cuadrante'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('contador-B')));
    await tester.pump();
    expect(find.text('B: 1'), findsOneWidget);

    await tester.tap(find.text('Hoy'));
    await tester.pumpAndSettle();
    expect(find.text('A: 2'), findsOneWidget);

    await tester.tap(find.text('Cuadrante'));
    await tester.pumpAndSettle();
    expect(find.text('B: 1'), findsOneWidget);
    await desmontar(tester);
  });

  testWidgets('el título de la barra sigue al destino', (tester) async {
    await montarArmazon(tester, tamano: const Size(800, 800));
    String titulo() => tester
        .widget<Text>(
          find
              .descendant(of: find.byType(AppBar), matching: find.byType(Text))
              .first,
        )
        .data!;
    expect(titulo(), 'Hoy');
    await tester.tap(find.descendant(
      of: find.byKey(const Key('nav-rail')),
      matching: find.text('Calendario'),
    ));
    await tester.pumpAndSettle();
    expect(titulo(), 'Calendario');
    await desmontar(tester);
  });

  group('con la app completa', () {
    testWidgets('arranca en Hoy con el indicador de sincronización', (
      tester,
    ) async {
      await montarApp(tester, usuario: usuarioEjemplo());
      expect(find.byKey(const Key('pantalla-hoy')), findsOneWidget);
      expect(find.byKey(const Key('sync-indicator')), findsOneWidget);
    });

    testWidgets('el menú abre Sin fecha, Grupos y Perfil', (tester) async {
      final a = await montarApp(
        tester,
        usuario: usuarioEjemplo(),
        handler: rutas({
          'GET /me/sessions': (o) async => json(200, {'sessions': []}),
        }),
      );
      await tester.tap(find.byKey(const Key('menu-principal')));
      await tester.pumpAndSettle();
      for (final o in ['Sin fecha', 'Grupos', 'Perfil']) {
        expect(find.widgetWithText(ListTile, o), findsOneWidget);
      }
      await tester.tapAt(const Offset(5, 5)); // cierra el menú
      await tester.pumpAndSettle();

      final router = a.container.read(routerProvider);
      await elegirDelMenu(tester, 'Grupos');
      expect(find.text('Grupos'), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();

      await elegirDelMenu(tester, 'Perfil');
      expect(find.text('Dispositivos'), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();

      await elegirDelMenu(tester, 'Sin fecha');
      expect(find.byKey(const Key('pantalla-sin-fecha')), findsOneWidget);
    });

    testWidgets('/tareas ya no es una pantalla: lleva a Hoy', (tester) async {
      final a = await montarApp(tester, usuario: usuarioEjemplo());
      a.container.read(routerProvider).go('/tareas');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('pantalla-hoy')), findsOneWidget);
    });

    testWidgets('/tareas/nueva abre el formulario (no lo redirige a Hoy)',
        (tester) async {
      final a = await montarApp(tester, usuario: usuarioEjemplo());
      a.container.read(routerProvider).push('/tareas/nueva');
      await tester.pumpAndSettle();
      expect(find.byType(TaskFormScreen), findsOneWidget);
    });
  });
}
