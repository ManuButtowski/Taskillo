@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/features/groups/delete_group.dart';
import 'package:taskillo/features/tasks/edit_scope_dialog.dart';

/// Diálogos de la lámina 11 en compacto: "¿Qué quieres editar?" (claro y oscuro)
/// y el borrado de un grupo con tareas. Referencias generadas en Linux con
/// `scripts/goldens.sh`.
void main() {
  const rutina = LocalTask(
    id: 'r',
    title: 'Rutina de fuerza',
    recurrenceType: 'WEEKLY',
    recurrenceDays: '[1,3,5]',
    recurrenceStartDate: '2026-11-02',
  );

  Future<void> abrir(
    WidgetTester tester,
    ThemeData tema,
    void Function(BuildContext) dialogo,
  ) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: tema,
        locale: const Locale('es'),
        supportedLocales: const [Locale('es')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => dialogo(context),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
  }

  for (final (nombre, tema) in [
    ('claro', temaClaro()),
    ('oscuro', temaOscuro()),
  ]) {
    testWidgets('¿Qué quieres editar?, $nombre', (tester) async {
      await abrir(
        tester,
        tema,
        (c) => showEditScopeDialog(c, permiteSiguientes: true, tarea: rutina),
      );
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('referencias/dialogo_alcance_$nombre.png'),
      );
    });
  }

  testWidgets('borrar un grupo con tareas, claro', (tester) async {
    await abrir(
      tester,
      temaClaro(),
      (c) => pedirDestinoDeTareas(c, n: 8, nombre: 'Trabajo'),
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('referencias/dialogo_borrar_grupo_claro.png'),
    );
  });
}
