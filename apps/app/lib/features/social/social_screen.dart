import 'package:material_ui/material_ui.dart';
import 'package:taskillo/shared/ui/top_bar.dart';
import 'package:taskillo/sync/sync_indicator.dart';

/// Pestaña Social (FR-016): de momento, pantalla vacía con su título.
class SocialScreen extends StatelessWidget {
  const SocialScreen({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(
    key: Key('pantalla-social'),
    appBar: TopBar(title: 'Social', sync: SyncIndicator()),
  );
}
