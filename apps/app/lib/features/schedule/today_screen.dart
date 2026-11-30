import 'package:material_ui/material_ui.dart';

/// Lista del día. Provisional hasta T006.
class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const Center(key: Key('pantalla-hoy'), child: Text('Tareas de hoy'));
}
