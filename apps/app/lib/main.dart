import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'background/background_tasks.dart';
import 'alarms/time_zones.dart';
import 'app.dart';
import 'features/auth/auth_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  initTimeZones();
  _iniciarSegundoPlano();
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
  );
  // Lee la sesión guardada sin esperar al servidor.
  container.read(sessionProvider.notifier).iniciar();
  runApp(
    UncontrolledProviderScope(container: container, child: const TaskilloApp()),
  );
}

/// Android: `workmanager` conoce el `callbackDispatcher` desde cada arranque,
/// no solo al registrar la renovación de alarmas, para que Kotlin pueda encolar
/// trabajos (widget, avisos) aunque aún no se haya registrado (research R8). No
/// retrasa el arranque y un fallo no lo impide.
void _iniciarSegundoPlano() {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
  unawaited(
    Workmanager().initialize(callbackDispatcher).catchError((Object e) {
      debugPrint('segundo plano: no se pudo iniciar (${e.runtimeType})');
    }),
  );
}
