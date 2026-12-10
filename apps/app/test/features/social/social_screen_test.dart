import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/features/social/social_screen.dart';
import 'package:taskillo/sync/offline_notice.dart';
import 'package:taskillo/sync/sync_status.dart';

class _Fijo extends SyncStatusNotifier {
  @override
  SyncStatus build() => const SyncStatus(SyncKind.synced, pending: 0);
}

Future<void> _montar(WidgetTester tester) => tester.pumpWidget(
  ProviderScope(
    overrides: [syncStatusProvider.overrideWith(_Fijo.new)],
    child: MaterialApp(theme: temaClaro(), home: const SocialScreen()),
  ),
);

void main() {
  testWidgets('muestra el aviso "Próximamente" de la lámina 9', (tester) async {
    await _montar(tester);
    expect(find.byKey(const Key('pantalla-social')), findsOneWidget);
    expect(
      find.descendant(of: find.byType(AppBar), matching: find.text('Social')),
      findsOneWidget,
    );
    expect(find.text('Próximamente'), findsOneWidget);
    expect(find.text('Social llegará pronto'), findsOneWidget);
    expect(
      find.text(
        'Podrás añadir amigos, ver lo que completan y animaros entre '
        'vosotros. Tú decidirás qué grupos ven.',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('sync-indicator')), findsOneWidget);
  });

  testWidgets('no tiene botones, campos ni ajustes', (tester) async {
    await _montar(tester);
    // El cuerpo, bajo la barra (el indicador de la barra sí es un botón).
    final cuerpo = find.byType(OfflineNoticeArea);
    expect(cuerpo, findsOneWidget);
    for (final tipo in [
      ButtonStyleButton,
      IconButton,
      FloatingActionButton,
      TextField,
      Switch,
      Checkbox,
      InkWell,
    ]) {
      expect(
        find.descendant(of: cuerpo, matching: find.byType(tipo)),
        findsNothing,
        reason: '$tipo',
      );
    }
  });

  testWidgets('el título se anuncia como encabezado', (tester) async {
    final semantics = tester.ensureSemantics();
    await _montar(tester);
    expect(
      tester.getSemantics(find.text('Social llegará pronto')),
      matchesSemantics(label: 'Social llegará pronto', isHeader: true),
    );
    semantics.dispose();
  });
}
