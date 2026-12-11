import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Se ejecuta antes de cada fichero de test (research R16). Carga las fuentes
/// que declara la app y sus paquetes en `FontManifest.json` (Roboto,
/// `MaterialIcons` y, cuando esté, Material Symbols Rounded) para que los
/// golden tests pinten texto e iconos reales en lugar de cajas.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await cargarFuentes();
  await testMain();
}

Future<void> cargarFuentes() async {
  final manifiesto =
      json.decode(await rootBundle.loadString('FontManifest.json')) as List;
  for (final familia in manifiesto.cast<Map<String, dynamic>>()) {
    final nombre = familia['family'] as String;
    // La app solo usa el estilo redondeado de Material Symbols (research R7);
    // los otros dos pesan ~20 MB y alargarían cada fichero de test.
    if (nombre.endsWith('MaterialSymbolsOutlined') ||
        nombre.endsWith('MaterialSymbolsSharp')) {
      continue;
    }
    final cargador = FontLoader(nombre);
    for (final fuente in (familia['fonts'] as List).cast<Map>()) {
      cargador.addFont(rootBundle.load(fuente['asset'] as String));
    }
    await cargador.load();
  }
}
