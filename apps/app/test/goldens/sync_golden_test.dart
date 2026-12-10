@Tags(['golden'])
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/shared/ui/top_bar.dart';
import 'package:taskillo/sync/offline_notice.dart';
import 'package:taskillo/sync/sync_indicator.dart';
import 'package:taskillo/sync/sync_status.dart';

class _Fijo extends SyncStatusNotifier {
  _Fijo(this.valor);
  final SyncStatus valor;

  @override
  SyncStatus build() => valor;
}

Future<void> _montar(WidgetTester tester, Size tamano, SyncStatus s) async {
  tester.view.physicalSize = tamano;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [syncStatusProvider.overrideWith(() => _Fijo(s))],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: temaClaro(),
        home: Scaffold(
          appBar: TopBar(
            title: 'Calendario',
            showLogo: true,
            onToday: () {},
            sync: const SyncIndicator(),
          ),
          body: const OfflineNoticeArea(child: SizedBox()),
        ),
      ),
    ),
  );
}

/// Aviso sin conexión bajo la barra (lámina 10) y el indicador con texto en
/// amplio (lámina 12). Referencias generadas en Linux con `scripts/goldens.sh`.
void main() {
  testWidgets('aviso sin conexión en compacto', (tester) async {
    await _montar(
      tester,
      const Size(400, 240),
      const SyncStatus(SyncKind.offline, pending: 2),
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('referencias/sin_conexion_compacto.png'),
    );
  });

  testWidgets('indicador sincronizado con texto en amplio', (tester) async {
    await _montar(
      tester,
      const Size(1280, 120),
      const SyncStatus(SyncKind.synced, pending: 0),
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('referencias/indicador_amplio.png'),
    );
  });
}
