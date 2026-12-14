import 'dart:convert';

import 'package:taskillo/features/today_widget/today_surface.dart';

/// Superficie (widget y notificación) falsa: guarda lo publicado.
class FakeTodaySurface implements TodaySurface {
  final publicadas = <Map<String, Object?>>[];

  /// Se espera antes de guardar cada publicación (para retenerla o mirar la
  /// base en ese momento).
  Future<void> Function(Map<String, Object?> instantanea)? alPublicar;

  Map<String, Object?> get ultima => publicadas.last;

  @override
  Future<void> publish(String snapshotJson) async {
    final instantanea = jsonDecode(snapshotJson) as Map<String, Object?>;
    await alPublicar?.call(instantanea);
    publicadas.add(instantanea);
  }
}

/// Títulos de todos los días de una instantánea.
List<Object?> titulosDe(Map<String, Object?> instantanea) => [
  for (final dia in (instantanea['days']! as Map<String, Object?>).values)
    for (final e in dia! as List) (e as Map)['title'],
];
