// Acciones del widget y la notificación que ejecuta Dart en segundo plano
// (contracts/widget-snapshot.md §3, research R6 punto 3 de la spec 006). Las
// encola Kotlin, que ya ha ocultado la fila sin esperar a Dart.
import 'package:flutter/foundation.dart';

import '../../background/background_services.dart';
import '../../data/local/database.dart';
import '../../data/local/db_change_signal.dart';
import '../../domain/occurrences/local_date.dart';

/// Completar una ocurrencia.
class CompleteAction {
  const CompleteAction({
    required this.taskId,
    required this.occurrenceDate,
    required this.generation,
  });

  final String taskId;

  /// Fecha original de la ocurrencia (la clave del completado).
  final LocalDate occurrenceDate;

  /// `generation` de la instantánea que se estaba pintando.
  final String generation;

  /// `null` si los datos no son una acción de completar bien formada.
  static CompleteAction? parse(Map<String, dynamic>? input) {
    if (input case {
      'action': 'complete',
      'taskId': final String taskId,
      'occurrenceDate': final String fecha,
      'generation': final String generation,
    }) {
      try {
        return CompleteAction(
          taskId: taskId,
          occurrenceDate: LocalDate.parse(fecha),
          generation: generation,
        );
      } on FormatException {
        return null;
      }
    }
    return null;
  }
}

/// Completa, reconcilia las alarmas, publica, avisa a la app y encola la subida.
/// Repetirla no duplica nada y vuelve a hacer lo que viene después del
/// completado, por si la primera vez se cortó. Lo que no se puede aplicar se
/// descarta: reintentarlo no lo arreglaría.
Future<bool> runWidgetAction(
  BackgroundServices s,
  Map<String, dynamic>? input,
) async {
  final accion = CompleteAction.parse(input);
  if (accion == null) return true;
  final estado = await (s.db.select(
    s.db.syncState,
  )..where((e) => e.id.equals(1))).getSingleOrNull();
  // Pintada con otra sesión o cuenta.
  if (estado?.generation != accion.generation) return true;
  final LocalTask? tarea = await s.tasks.byId(accion.taskId);
  if (tarea == null) return true;
  try {
    await s.tasks.complete(tarea.id, occurrenceDate: accion.occurrenceDate);
  } on ArgumentError {
    // La regla cambió y esa fecha ya no es una ocurrencia.
    debugPrint('segundo plano: completado descartado');
    return true;
  }
  await s.alarms.reconcile();
  await s.today.publish();
  notifyDbChanged();
  await s.syncQueue.enqueue();
  return true;
}
