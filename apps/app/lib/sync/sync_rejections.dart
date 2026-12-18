import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/generated/models/sync_entity.dart';
import '../features/auth/auth_providers.dart';

/// Máximo de rechazos que se guardan en memoria (research.md R8).
const kMaxSyncRejections = 20;

/// Un cambio que el servidor rechazó. Vive solo en memoria: la etiqueta puede
/// llevar el título o el nombre, así que nunca va al log ni al disco.
class SyncRejection {
  const SyncRejection({required this.entity, required this.code, this.label});

  final SyncEntity entity;

  /// Título de la tarea o nombre del grupo, si la entrada lo traía.
  final String? label;

  /// Código de error del servidor (`validation_error`, `task_gone`...).
  final String? code;

  /// Frase para el diálogo, por ejemplo "La tarea «X» no se pudo guardar:
  /// la tarea ya no existe".
  String get mensaje {
    final motivo = textoDeCodigoRechazo(code);
    final l = label?.trim();
    final conEtiqueta = l != null && l.isNotEmpty;
    final sujeto = switch (entity) {
      SyncEntity.taskGroup =>
        conEtiqueta ? 'El grupo «$l»' : 'Un cambio en un grupo',
      SyncEntity.task =>
        conEtiqueta ? 'La tarea «$l»' : 'Un cambio en una tarea',
      SyncEntity.taskException => 'Un cambio en una ocurrencia de tarea',
      SyncEntity.taskCompletion => 'Una marca de tarea hecha',
    };
    return '$sujeto no se pudo guardar: $motivo';
  }
}

/// Motivo en español por código de error (research.md R8).
String textoDeCodigoRechazo(String? code) => switch (code) {
  'validation_error' => 'datos no válidos',
  'task_gone' => 'la tarea ya no existe',
  'id_conflict' => 'conflicto de identificador',
  _ => 'error del servidor',
};

/// Etiqueta legible sacada del `payload` JSON de una entrada de la cola:
/// `title` (tarea) o `name` (grupo). Null si no hay payload o no es válido.
String? etiquetaDePayload(String? payload) {
  if (payload == null) return null;
  try {
    final j = jsonDecode(payload);
    if (j is! Map) return null;
    final v = j['title'] ?? j['name'];
    return v is String && v.trim().isNotEmpty ? v : null;
  } on FormatException {
    return null;
  }
}

/// Lista en memoria de cambios rechazados, del más antiguo al más reciente.
class SyncRejectionsNotifier extends Notifier<List<SyncRejection>> {
  @override
  List<SyncRejection> build() => const [];

  /// Añade un rechazo de la cuenta [owner]; al pasar de [kMaxSyncRejections]
  /// descarta los más antiguos. Si la sesión ya no es de [owner] (o no hay),
  /// no se guarda: lleva títulos de tareas de esa cuenta.
  void add(String owner, SyncRejection r) {
    if (sessionUserIdOf(ref.read(sessionProvider)) != owner) return;
    final l = [...state, r];
    state = l.length > kMaxSyncRejections
        ? l.sublist(l.length - kMaxSyncRejections)
        : l;
  }

  /// "Entendido": vacía la lista.
  // sesión: no añade datos de cuenta (vacía la lista)
  void clear() => state = const [];
}

final syncRejectionsProvider =
    NotifierProvider<SyncRejectionsNotifier, List<SyncRejection>>(
      SyncRejectionsNotifier.new,
    );
