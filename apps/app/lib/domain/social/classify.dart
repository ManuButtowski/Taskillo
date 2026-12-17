// Clase de una tarea para quien mira el cuadrante de su dueño (spec 008, §5.5; research R3, R12).
// Dart puro, gemela de `apps/api/src/social/classify.ts`; casos compartidos en
// `packages/contrato/casos/privacidad.json` → `clasificacion`. La app la usa para explicar en los
// ajustes qué verán los amigos de cada tarea; quien decide lo que sale es siempre el servidor.
//
// - grupo vivo y visible para amigos → `visible` (el modo no importa);
// - grupo vivo no visible en modo `HIDDEN` → `hidden` (no aparece);
// - todo lo demás (sin grupo, grupo borrado, no visible en `BUSY`) → `busy` (OCUPADO).

/// Qué ven los amigos de las tareas de un grupo no visible.
enum PrivateScheduleMode {
  busy('BUSY'),
  hidden('HIDDEN');

  const PrivateScheduleMode(this.value);

  /// Valor del contrato y de la base local.
  final String value;

  /// Lanza [FormatException] con un valor que no es del contrato.
  static PrivateScheduleMode fromJson(String value) => values.firstWhere(
    (m) => m.value == value,
    orElse: () =>
        throw FormatException('Modo de privacidad desconocido', value),
  );
}

enum TaskVisibility { visible, busy, hidden }

/// El grupo efectivo de la tarea, visto para clasificarla.
class ClassifyGroup {
  const ClassifyGroup({
    required this.alive,
    required this.visible,
    required this.mode,
  });

  final bool alive;
  final bool visible;
  final PrivateScheduleMode mode;
}

/// Clase de una tarea con [group] (`null` = sin grupo).
TaskVisibility classifyTask(ClassifyGroup? group) {
  if (group == null || !group.alive) return TaskVisibility.busy;
  if (group.visible) return TaskVisibility.visible;
  return group.mode == PrivateScheduleMode.hidden
      ? TaskVisibility.hidden
      : TaskVisibility.busy;
}
