import 'package:material_ui/material_ui.dart';
import 'package:taskillo/shared/ui/top_bar.dart';
import 'package:taskillo/sync/sync_indicator.dart';

/// Plantillas (FR-015): de momento, pantalla vacía con su título; el contenido
/// llega en T022.
class TemplatesScreen extends StatelessWidget {
  const TemplatesScreen({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(
    key: Key('pantalla-plantillas'),
    appBar: TopBar(title: 'Plantillas', sync: SyncIndicator()),
  );
}
