// Arnés de las pruebas de widget de las estadísticas (spec 007): un widget suelto montado con los
// providers reales, una base drift en memoria, el reloj fijo y la sesión de Ana. Solo se
// sustituyen la base, las preferencias, el reloj, la sesión y, si se pide, los ajustes.
import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/data/generated/models/user.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/features/auth/auth_providers.dart';
import 'package:taskillo/features/groups/groups_providers.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';

import 'fakes.dart';

class _SesionDeAna extends SessionController {
  @override
  SessionState build() => SessionActive(
    User.fromJson({...usuarioEjemplo().toJson(), 'timezone': 'Europe/Madrid'}),
  );
}

/// Base en memoria que cierra sus consultas vigiladas al momento (como en
/// `montarApp`).
AppDatabase baseEnMemoria() => AppDatabase(
  DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true),
);

/// Monta [hijo] a [tamano] dp con la letra a [letra] y devuelve el contenedor.
/// El reloj marca [ahora] (UTC).
Future<ProviderContainer> montarEstadisticas(
  WidgetTester tester,
  Widget hijo, {
  required AppDatabase db,
  required DateTime ahora,
  Size tamano = const Size(400, 900),
  double letra = 1,
  Brightness brillo = Brightness.light,
  List<Override> overrides = const [],
  bool conScroll = true,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = tamano;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = letra;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        sharedPreferencesProvider.overrideWithValue(prefs),
        onLocalChangeProvider.overrideWithValue(() {}),
        clockProvider.overrideWithValue(() => ahora),
        sessionProvider.overrideWith(_SesionDeAna.new),
        ...overrides,
      ],
      child: MaterialApp(
        theme: brillo == Brightness.dark ? temaOscuro() : temaClaro(),
        home: Scaffold(
          body: SafeArea(
            child: conScroll
                ? SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: hijo,
                  )
                : hijo,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(Scaffold)));
}
