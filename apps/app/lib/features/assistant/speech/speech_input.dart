/// Por qué no se ha podido dictar (spec 010, FR-013). Ninguno impide escribir.
enum SpeechFailure {
  /// Sin permiso de micrófono (denegado ahora o para siempre).
  permissionDenied,

  /// El dispositivo no tiene servicio de reconocimiento de voz.
  unavailable,

  /// El servicio no tiene el español instalado ni disponible.
  languageMissing,

  /// El servicio necesita Internet y no hay.
  network,

  /// No se ha oído o entendido nada.
  noSpeech,

  /// Otra app, u otra petición, usa el micrófono o el servicio.
  busy,

  /// El plugin quedó con una petición de permiso sin responder (Android
  /// destruyó la actividad) y no se puede recuperar sin reiniciar.
  restartNeeded,

  /// Cualquier otro fallo del servicio.
  other,
}

/// Lo que se le dice a la persona en cada fallo: qué ha pasado y cómo seguir.
String speechFailureText(SpeechFailure f) => switch (f) {
  SpeechFailure.permissionDenied =>
    'Taskillo no tiene permiso para usar el micrófono. Puedes darlo en los '
        'ajustes del sistema (Aplicaciones, taskillo, Permisos). También '
        'puedes escribir la tarea.',
  SpeechFailure.unavailable =>
    'Este dispositivo no tiene reconocimiento de voz. Escribe la tarea.',
  SpeechFailure.languageMissing =>
    'El reconocimiento de voz de Android no tiene el español disponible. '
        'Puedes instalarlo en los ajustes del sistema o escribir la tarea.',
  SpeechFailure.network =>
    'El reconocimiento de voz necesita Internet y ahora no hay conexión. '
        'Escribe la tarea o prueba más tarde.',
  SpeechFailure.noSpeech =>
    'No he entendido nada. Toca el micrófono y habla, o escribe la tarea.',
  SpeechFailure.busy =>
    'El micrófono o el reconocimiento de voz están ocupados. Espera un '
        'momento y prueba otra vez.',
  SpeechFailure.restartNeeded =>
    'Reinicia Taskillo para volver a usar la voz. Mientras tanto, escribe la '
        'tarea.',
  SpeechFailure.other =>
    'El reconocimiento de voz ha fallado. Prueba otra vez o escribe la tarea.',
};

/// Lo que cuenta un [SpeechInput] mientras dicta. [SpeechDone] y [SpeechFailed]
/// son los últimos de cada sesión: tras ellos el micrófono está apagado.
sealed class SpeechEvent {
  const SpeechEvent();
}

/// El micrófono está abierto.
final class SpeechListening extends SpeechEvent {
  const SpeechListening();
}

/// Lo entendido hasta ahora en esta sesión, entero (no solo lo nuevo).
final class SpeechPartial extends SpeechEvent {
  const SpeechPartial(this.text);
  final String text;
}

/// El micrófono se ha apagado y falta el resultado.
final class SpeechClosing extends SpeechEvent {
  const SpeechClosing();
}

final class SpeechDone extends SpeechEvent {
  const SpeechDone(this.text);
  final String text;
}

final class SpeechFailed extends SpeechEvent {
  const SpeechFailed(this.failure);
  final SpeechFailure failure;
}

/// Reconocimiento de voz del sistema (constitución, principio V). No guarda ni
/// registra el audio ni el texto: solo lo entrega a quien lo pide.
abstract interface class SpeechInput {
  /// Pide el permiso si falta y escucha. Una sesión nueva sustituye a la
  /// anterior. Los fallos llegan como [SpeechFailed]: nunca lanza.
  Future<void> start(void Function(SpeechEvent event) onEvent);

  /// Apaga el micrófono y espera el resultado, que llega como evento.
  Future<void> stop();

  /// Apaga el micrófono y olvida la sesión: no llega ningún evento más.
  Future<void> cancel();
}
