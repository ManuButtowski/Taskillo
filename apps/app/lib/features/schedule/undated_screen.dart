import 'package:material_ui/material_ui.dart';

/// Bandeja "Sin fecha". Provisional hasta T007.
class UndatedScreen extends StatelessWidget {
  const UndatedScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Sin fecha')),
    body: const Center(key: Key('pantalla-sin-fecha'), child: Text('Sin fecha')),
  );
}
