import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/fallo_de_red.dart';
import 'package:taskillo/core/router.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/features/shell/app_shell.dart';
import 'package:taskillo/features/social/social_providers.dart';
import 'package:taskillo/features/tasks/task_form.dart';
import 'package:taskillo/shared/marca/taskillo_logo.dart';
import 'package:taskillo/shared/ui/top_bar.dart';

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
    List<Override> extra = const [],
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
              ('/d', 'D'),
              ('/e', 'E'),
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
          ...extra,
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

  // Spec 008, T022.
  for (final (tamano, nombre) in [
    (const Size(400, 800), 'barra'),
    (const Size(800, 800), 'raíl'),
  ]) {
    testWidgets(
      'insignia de Social con las solicitudes recibidas ($nombre); apagado, '
      'sin insignia',
      (tester) async {
        final lista = FriendsResponse(
          friends: const [],
          incoming: [
            for (var i = 0; i < 3; i++)
              IncomingRequest(
                userId: 'u$i',
                username: 'u$i',
                displayName: 'U$i',
                sentAt: DateTime.utc(2026, 12, 15),
              ),
          ],
          outgoing: const [],
        );
        for (final encendido in [true, false]) {
          await montarArmazon(
            tester,
            tamano: tamano,
            extra: [
              socialSessionProvider.overrideWithValue(
                (userId: 'yo', enabled: encendido),
              ),
              friendsListSourceProvider.overrideWith(
                (ref, _) async => SocialSnapshot.fresh(lista),
              ),
            ],
          );
          final insignia = tester.widget<Badge>(
            find.byKey(const Key('nav-social-insignia')),
          );
          expect(insignia.isLabelVisible, encendido, reason: '$encendido');
          if (encendido) expect(find.text('3'), findsOneWidget);
          await desmontar(tester);
        }
      },
    );
  }

  const nombres = ['Calendario', 'Cuadrante', 'Grupos', 'Social', 'Perfil'];

  testWidgets('cinco destinos: Calendario, Cuadrante, Grupos, Social y Perfil',
      (tester) async {
    await montarArmazon(tester, tamano: const Size(400, 800));
    final barra = find.byKey(const Key('nav-bar'));
    expect(barra, findsOneWidget);
    for (final d in nombres) {
      expect(find.descendant(of: barra, matching: find.text(d)), findsOneWidget);
    }
    expect(find.byType(NavigationDestination), findsNWidgets(5));
    // Sin menú en la barra superior: Grupos y Perfil son pestañas.
    expect(find.byKey(const Key('menu-principal')), findsNothing);
    await desmontar(tester);
  });

  testWidgets('a 400 dp hay barra inferior y a 800 dp raíl con el logo', (
    tester,
  ) async {
    await montarArmazon(tester, tamano: const Size(400, 800));
    expect(find.byKey(const Key('nav-bar')), findsOneWidget);
    expect(find.byKey(const Key('nav-rail')), findsNothing);
    expect(find.byKey(const Key('nav-rail-logo')), findsNothing);

    tester.view.physicalSize = const Size(800, 800);
    await tester.pumpAndSettle();
    final rail = find.byKey(const Key('nav-rail'));
    expect(rail, findsOneWidget);
    expect(find.byKey(const Key('nav-bar')), findsNothing);
    expect(
      find.descendant(of: rail, matching: find.byKey(const Key('nav-rail-logo'))),
      findsOneWidget,
    );
    for (final d in nombres) {
      expect(find.descendant(of: rail, matching: find.text(d)), findsOneWidget);
    }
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

    await tester.tap(find.text('Perfil'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('contador-E')));
    await tester.pump();
    expect(find.text('E: 1'), findsOneWidget);

    await tester.tap(find.text('Calendario'));
    await tester.pumpAndSettle();
    expect(find.text('A: 2'), findsOneWidget);

    await tester.tap(find.text('Cuadrante'));
    await tester.pumpAndSettle();
    expect(find.text('B: 1'), findsOneWidget);

    await tester.tap(find.text('Perfil'));
    await tester.pumpAndSettle();
    expect(find.text('E: 1'), findsOneWidget);
    await desmontar(tester);
  });

  testWidgets('el destino elegido se marca en la barra y en el raíl', (
    tester,
  ) async {
    await montarArmazon(tester, tamano: const Size(400, 800));
    await tester.tap(find.text('Social'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<NavigationBar>(find.byKey(const Key('nav-bar'))).selectedIndex,
      3,
    );
    tester.view.physicalSize = const Size(800, 800);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<NavigationRail>(find.byKey(const Key('nav-rail')))
          .selectedIndex,
      3,
    );
    expect(find.text('D: 0'), findsOneWidget);
    await desmontar(tester);
  });

  group('con la app completa', () {
    testWidgets('arranca en Calendario con el indicador de sincronización', (
      tester,
    ) async {
      await montarApp(tester, usuario: usuarioEjemplo());
      expect(find.byKey(const Key('pantalla-calendario')), findsOneWidget);
      expect(find.byKey(const Key('sync-indicator')), findsOneWidget);
    });

    testWidgets('las pestañas abren Grupos, Social y Perfil', (tester) async {
      await montarApp(
        tester,
        usuario: usuarioEjemplo(),
        handler: rutas({
          'GET /me/sessions': (o) async => json(200, {'sessions': []}),
        }),
      );
      expect(find.byKey(const Key('menu-principal')), findsNothing);
      await irAPestana(tester, 'Grupos');
      expect(
        find.descendant(of: find.byType(AppBar), matching: find.text('Grupos')),
        findsOneWidget,
      );
      await irAPestana(tester, 'Social');
      expect(find.byKey(const Key('pantalla-social')), findsOneWidget);
      await irAPestana(tester, 'Perfil');
      expect(find.text('Dispositivos'), findsOneWidget);
      await irAPestana(tester, 'Calendario');
      expect(find.byKey(const Key('pantalla-calendario')), findsOneWidget);
    });

    testWidgets('cada pestaña tiene su barra superior: logo solo en Calendario y '
        '"Hoy" en Calendario y Cuadrante', (tester) async {
      await montarApp(
        tester,
        usuario: usuarioEjemplo(),
        handler: rutas({
          'GET /me/sessions': (o) async => json(200, {'sessions': []}),
        }),
      );
      for (final (destino, logo, hoy) in [
        ('Calendario', true, true),
        ('Cuadrante', false, true),
        ('Grupos', false, false),
        ('Social', false, false),
        ('Perfil', false, false),
      ]) {
        await irAPestana(tester, destino);
        final barra = find.byType(TopBar);
        expect(barra, findsOneWidget, reason: destino);
        expect(
          find.descendant(of: barra, matching: find.text(destino)),
          findsOneWidget,
          reason: destino,
        );
        expect(
          find.descendant(of: barra, matching: find.byType(TaskilloLogo)),
          logo ? findsOneWidget : findsNothing,
          reason: destino,
        );
        expect(
          find.descendant(of: barra, matching: find.text('Hoy')),
          hoy ? findsOneWidget : findsNothing,
          reason: destino,
        );
        expect(
          find.descendant(
            of: barra,
            matching: find.byKey(const Key('sync-indicator')),
          ),
          findsOneWidget,
          reason: destino,
        );
      }
    });

    testWidgets('/tareas ya no es una pantalla: lleva al Calendario', (
      tester,
    ) async {
      final a = await montarApp(tester, usuario: usuarioEjemplo());
      a.container.read(routerProvider).go('/tareas');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('pantalla-calendario')), findsOneWidget);
    });

    testWidgets('/tareas/nueva abre el formulario (no lo redirige al inicio)',
        (tester) async {
      final a = await montarApp(tester, usuario: usuarioEjemplo());
      a.container.read(routerProvider).push('/tareas/nueva');
      await tester.pumpAndSettle();
      expect(find.byType(TaskFormScreen), findsOneWidget);
    });
  });
}
