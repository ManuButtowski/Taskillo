@Tags(['golden'])
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/features/social/social_screen.dart';
import 'package:taskillo/sync/sync_status.dart';

class _Fijo extends SyncStatusNotifier {
  @override
  SyncStatus build() => const SyncStatus(SyncKind.synced, pending: 0);
}

/// Pestaña Social en compacto (lámina 9). Referencia generada en Linux con
/// `scripts/goldens.sh`.
void main() {
  testWidgets('Social en compacto', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [syncStatusProvider.overrideWith(_Fijo.new)],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: temaClaro(),
          home: const SocialScreen(),
        ),
      ),
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('referencias/social_compacto.png'),
    );
  });
}
