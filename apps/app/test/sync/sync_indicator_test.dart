import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/fallo_de_red.dart';
import 'package:taskillo/data/generated/models/sync_entity.dart';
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

Future<void> _montar(WidgetTester tester, SyncStatus s) => tester.pumpWidget(
  ProviderScope(
    overrides: [syncStatusProvider.overrideWith(() => _Fijo(s))],
    child: const MaterialApp(
      home: Scaffold(body: Center(child: SyncIndicator())),
    ),
  ),
);

void main() {
  rechazosTests();
  final casos = <String, (SyncStatus, IconData, String)>{
    'sincronizado': (
      const SyncStatus(SyncKind.synced, pending: 0),
      Icons.cloud_done_outlined,
      'Sincronizado',
    ),
    'sincronizando': (
      const SyncStatus(SyncKind.syncing, pending: 0),
      Icons.sync,
      'Sincronizando…',
    ),
    'sin conexión': (
      const SyncStatus(SyncKind.offline, pending: 0),
      Icons.cloud_off_outlined,
      'Sin conexión',
    ),
    'error': (
      const SyncStatus(
        SyncKind.error,
        pending: 0,
        fallo: FalloDeRed.sinRespuesta,
      ),
      Icons.sync_problem_outlined,
      'No se puede contactar con el servidor',
    ),
  };

  for (final e in casos.entries) {
    testWidgets('estado ${e.key}: icono, tooltip y etiqueta semántica', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final (estado, icono, texto) = e.value;
      await _montar(tester, estado);

      expect(find.byIcon(icono), findsOneWidget);
      expect(find.byTooltip(texto), findsOneWidget);
      expect(
        tester.getSemantics(find.byKey(const Key('sync-indicator'))),
        matchesSemantics(label: texto),
      );
      semantics.dispose();
    });
  }

  testWidgets('el tooltip incluye los cambios pendientes', (tester) async {
    await _montar(tester, const SyncStatus(SyncKind.offline, pending: 3));
    expect(
      find.byTooltip('Sin conexión · 3 cambios pendientes'),
      findsOneWidget,
    );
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
