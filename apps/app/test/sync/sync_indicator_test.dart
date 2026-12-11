import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/fallo_de_red.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/data/generated/models/sync_entity.dart';
import 'package:taskillo/shared/ui/app_icons.dart';
import 'package:taskillo/shared/ui/top_bar.dart';
import 'package:taskillo/sync/offline_notice.dart';
import 'package:taskillo/sync/sync_indicator.dart';
import 'package:taskillo/sync/sync_rejections.dart';
import 'package:taskillo/sync/sync_scheduler.dart';
import 'package:taskillo/sync/sync_status.dart';

import '../support/fakes.dart';

class _Fijo extends SyncStatusNotifier {
  _Fijo(this.valor);
  final SyncStatus valor;

  @override
  SyncStatus build() => valor;
}

Future<void> _montar(WidgetTester tester, SyncStatus s, {ThemeData? tema}) =>
    tester.pumpWidget(
      ProviderScope(
        overrides: [syncStatusProvider.overrideWith(() => _Fijo(s))],
        child: MaterialApp(
          theme: tema,
          home: const Scaffold(body: Center(child: SyncIndicator())),
        ),
      ),
    );

void main() {
  rechazosTests();
  avisoSinConexionTests();
  final casos = <String, (SyncStatus, IconData, String, String)>{
    'sincronizado': (
      const SyncStatus(SyncKind.synced, pending: 0),
      AppIcons.synced,
      'Sincronizado',
      'Sincronizado',
    ),
    'sincronizando': (
      const SyncStatus(SyncKind.syncing, pending: 0),
      AppIcons.syncing,
      'Sincronizando…',
      'Sincronizando…',
    ),
    'sin conexión': (
      const SyncStatus(SyncKind.offline, pending: 0),
      AppIcons.offline,
      'Sin conexión',
      'Sin conexión',
    ),
    'error': (
      const SyncStatus(
        SyncKind.error,
        pending: 0,
        fallo: FalloDeRed.sinRespuesta,
      ),
      AppIcons.syncError,
      'No se puede contactar con el servidor',
      'Error al sincronizar',
    ),
  };

  test('los cuatro estados tienen iconos distintos', () {
    expect(casos.values.map((c) => c.$2).toSet(), hasLength(4));
  });

  for (final e in casos.entries) {
    testWidgets('estado ${e.key}: icono y etiqueta semántica de botón', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final (estado, icono, etiqueta, _) = e.value;
      await _montar(tester, estado);

      expect(find.byIcon(icono), findsOneWidget);
      final nodo = tester.getSemantics(find.byKey(const Key('sync-indicator')));
      expect(nodo.label, etiqueta);
      expect(nodo.flagsCollection.isButton, isTrue);
      // En compacto, solo el icono.
      expect(find.byKey(const Key('sync-indicator-texto')), findsNothing);
      semantics.dispose();
    });

    testWidgets('estado ${e.key}: en amplio, el texto junto al icono', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final (estado, icono, _, texto) = e.value;
      await _montar(tester, estado);
      expect(find.byIcon(icono), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('sync-indicator-texto'))).data,
        texto,
      );
    });

    // Guardia del hallazgo 2 del QA del bloque 2: el texto del indicador en
    // amplio llega a 4,5:1 en los dos temas.
    for (final (nombreTema, tema) in [
      ('claro', temaClaro()),
      ('oscuro', temaOscuro()),
    ]) {
      testWidgets('estado ${e.key}: texto en amplio con contraste AA (tema '
          '$nombreTema)', (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await _montar(tester, e.value.$1, tema: tema);
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      });
    }
  }

  testWidgets('a 1099 dp no hay texto y a 1100 dp sí', (tester) async {
    tester.view.physicalSize = const Size(1099, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _montar(tester, const SyncStatus(SyncKind.synced, pending: 0));
    expect(find.byKey(const Key('sync-indicator-texto')), findsNothing);
    tester.view.physicalSize = const Size(1100, 800);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sync-indicator-texto')), findsOneWidget);
  });

  testWidgets('al tocarlo explica el fallo y los cambios pendientes '
      '(lámina 10)', (tester) async {
    await _montar(
      tester,
      const SyncStatus(SyncKind.error, pending: 1, fallo: FalloDeRed.ocupado),
    );
    const explicacion =
        'El servidor está ocupado. Se reintentará en un momento. · '
        '1 cambio pendiente';
    expect(find.text(explicacion), findsNothing);
    await tester.tap(find.byKey(const Key('sync-indicator')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(explicacion), findsOneWidget);
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(find.text(explicacion), findsNothing);
  });

  testWidgets('la explicación sin conexión dice que se sube al volver la red', (
    tester,
  ) async {
    await _montar(tester, const SyncStatus(SyncKind.offline, pending: 3));
    await tester.tap(find.byKey(const Key('sync-indicator')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.text(
        'Sin conexión. Tus cambios se guardan en este dispositivo y se suben '
        'al volver la red. · 3 cambios pendientes',
      ),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
  });

  test('pendientes en singular y en plural', () {
    expect(textoDePendientes(1), '1 cambio pendiente');
    expect(textoDePendientes(2), '2 cambios pendientes');
    expect(
      explicacionDeEstado(const SyncStatus(SyncKind.synced, pending: 1)),
      'Tus cambios están guardados en el servidor. · 1 cambio pendiente',
    );
    expect(
      explicacionDeEstado(const SyncStatus(SyncKind.synced, pending: 0)),
      'Tus cambios están guardados en el servidor.',
    );
  });

  testWidgets('la etiqueta semántica incluye los cambios pendientes', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _montar(tester, const SyncStatus(SyncKind.offline, pending: 3));
    expect(
      tester.getSemantics(find.byKey(const Key('sync-indicator'))).label,
      'Sin conexión · 3 cambios pendientes',
    );
    semantics.dispose();
  });

  testWidgets('la zona táctil mide al menos 48 dp', (tester) async {
    await _montar(tester, const SyncStatus(SyncKind.synced, pending: 0));
    final s = tester.getSize(find.byKey(const Key('sync-indicator-boton')));
    expect(s.width, greaterThanOrEqualTo(48));
    expect(s.height, greaterThanOrEqualTo(48));
  });

  testWidgets('no bloquea la interfaz: no captura toques', (tester) async {
    var toques = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          syncStatusProvider.overrideWith(
            () => _Fijo(const SyncStatus(SyncKind.syncing, pending: 0)),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            appBar: AppBar(
              actions: [
                const SyncIndicator(),
                IconButton(
                  icon: const Icon(Icons.add),
                  onPressed: () => toques++,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byIcon(Icons.add));
    expect(toques, 1);
  });
}

class _Rechazos extends SyncRejectionsNotifier {
  _Rechazos(this.inicial);
  final List<SyncRejection> inicial;

  @override
  List<SyncRejection> build() => inicial;
}

Future<void> _montarConRechazos(WidgetTester tester, List<SyncRejection> r) =>
    tester.pumpWidget(
      ProviderScope(
        overrides: [
          syncStatusProvider.overrideWith(
            () => _Fijo(const SyncStatus(SyncKind.synced, pending: 0)),
          ),
          syncRejectionsProvider.overrideWith(() => _Rechazos(r)),
        ],
        child: const MaterialApp(
          home: Scaffold(body: Center(child: SyncIndicator())),
        ),
      ),
    );

void rechazosTests() {
  const una = SyncRejection(
    entity: SyncEntity.task,
    label: 'Pagar',
    code: 'task_gone',
  );

  // Hallazgo 3 del QA del bloque 2 (FR-025): con el teclado se llega al
  // indicador desde la barra superior ("Hoy", marca de rechazos, indicador) y
  // Intro o Espacio abren la explicación.
  for (final (nombreTecla, tecla) in [
    ('Intro', LogicalKeyboardKey.enter),
    ('Espacio', LogicalKeyboardKey.space),
  ]) {
    testWidgets('teclado: Tab llega al indicador y $nombreTecla abre la '
        'explicación', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            syncStatusProvider.overrideWith(
              () => _Fijo(const SyncStatus(SyncKind.offline, pending: 2)),
            ),
            syncRejectionsProvider.overrideWith(() => _Rechazos(const [una])),
          ],
          child: MaterialApp(
            home: Scaffold(
              appBar: TopBar(
                title: 'Calendario',
                onToday: () {},
                todayKey: const Key('hoy'),
                sync: const SyncIndicator(),
              ),
            ),
          ),
        ),
      );

      bool enfocado(Key k) {
        final ctx = FocusManager.instance.primaryFocus?.context;
        if (ctx == null) return false;
        if (ctx.widget.key == k) return true;
        var hallado = false;
        ctx.visitAncestorElements((e) {
          hallado = e.widget.key == k;
          return !hallado;
        });
        return hallado;
      }

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(enfocado(const Key('hoy')), isTrue, reason: 'primero "Hoy"');
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(enfocado(const Key('sync-rejections')), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(enfocado(const Key('sync-indicator-boton')), isTrue);

      const explicacion =
          'Sin conexión. Tus cambios se guardan en este dispositivo y se '
          'suben al volver la red. · 2 cambios pendientes';
      expect(find.text(explicacion), findsNothing);
      await tester.sendKeyEvent(tecla);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(explicacion), findsOneWidget);
      // No abre el diálogo de rechazos: ese es de su propia marca.
      expect(find.text('Entendido'), findsNothing);
      await tester.pump(const Duration(seconds: 7));
      await tester.pumpAndSettle();
    });
  }

  testWidgets('sin rechazos no hay marca de aviso', (tester) async {
    await _montarConRechazos(tester, const []);
    expect(find.byKey(const Key('sync-rejections')), findsNothing);
  });

  testWidgets('un rechazo: texto en singular', (tester) async {
    await _montarConRechazos(tester, const [una]);
    expect(find.byTooltip('1 cambio no se pudo guardar'), findsOneWidget);
  });

  testWidgets('varios rechazos: plural, diálogo y Entendido los vacía', (
    tester,
  ) async {
    await _montarConRechazos(tester, const [una, una]);
    expect(find.byTooltip('2 cambios no se pudieron guardar'), findsOneWidget);

    await tester.tap(find.byKey(const Key('sync-rejections')));
    await tester.pumpAndSettle();
    expect(
      find.text('La tarea «Pagar» no se pudo guardar: la tarea ya no existe'),
      findsNWidgets(2),
    );

    await tester.tap(find.text('Entendido'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sync-rejections')), findsNothing);
    expect(find.text('Entendido'), findsNothing);
  });

  testWidgets('el diálogo de rechazos ofrece "Sincronizar ahora" sin vaciar '
      'la lista', (tester) async {
    final p = SchedulerDePrueba();
    addTearDown(p.scheduler.stop);
    p.scheduler.start();
    final antes = p.ciclos; // `start` ya lanza un ciclo
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          syncStatusProvider.overrideWith(
            () => _Fijo(const SyncStatus(SyncKind.synced, pending: 0)),
          ),
          syncRejectionsProvider.overrideWith(() => _Rechazos(const [una])),
          syncSchedulerProvider.overrideWithValue(p.scheduler),
        ],
        child: const MaterialApp(
          home: Scaffold(body: Center(child: SyncIndicator())),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('sync-rejections')));
    await tester.pumpAndSettle();
    expect(find.text('Sincronizar ahora'), findsOneWidget);

    await tester.tap(find.text('Sincronizar ahora'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(p.ciclos, antes + 1);
    expect(find.text('Sincronizar ahora'), findsNothing); // diálogo cerrado
    // Los avisos siguen hasta que se pulse "Entendido".
    expect(find.byKey(const Key('sync-rejections')), findsOneWidget);
  });
}

Future<void> _montarAviso(WidgetTester tester, SyncStatus s) =>
    tester.pumpWidget(
      ProviderScope(
        overrides: [syncStatusProvider.overrideWith(() => _Fijo(s))],
        child: const MaterialApp(
          home: Scaffold(body: OfflineNoticeArea(child: Text('contenido'))),
        ),
      ),
    );

void avisoSinConexionTests() {
  const ayuda =
      'Puedes seguir usando Taskillo; se sincroniza al volver la red.';

  testWidgets('sin conexión: aviso con los cambios pendientes en plural', (
    tester,
  ) async {
    await _montarAviso(tester, const SyncStatus(SyncKind.offline, pending: 2));
    expect(find.text('Sin conexión · 2 cambios pendientes'), findsOneWidget);
    expect(find.text(ayuda), findsOneWidget);
    // Encima del contenido del destino.
    expect(
      tester.getTopLeft(find.byKey(const Key('aviso-sin-conexion'))).dy,
      lessThan(tester.getTopLeft(find.text('contenido')).dy),
    );
  });

  testWidgets('sin conexión: un cambio pendiente, en singular', (tester) async {
    await _montarAviso(tester, const SyncStatus(SyncKind.offline, pending: 1));
    expect(find.text('Sin conexión · 1 cambio pendiente'), findsOneWidget);
  });

  testWidgets('sin conexión y sin pendientes: solo "Sin conexión"', (
    tester,
  ) async {
    await _montarAviso(tester, const SyncStatus(SyncKind.offline, pending: 0));
    expect(find.text('Sin conexión'), findsOneWidget);
    expect(find.text(ayuda), findsOneWidget);
  });

  for (final k in [SyncKind.synced, SyncKind.syncing, SyncKind.error]) {
    testWidgets('con estado ${k.name} no hay aviso sin conexión', (
      tester,
    ) async {
      await _montarAviso(tester, SyncStatus(k, pending: 3));
      expect(find.byKey(const Key('aviso-sin-conexion')), findsNothing);
      expect(find.text('contenido'), findsOneWidget);
    });
  }
}
