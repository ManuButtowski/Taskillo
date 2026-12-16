// Clase de una tarea para quien mira el cuadrante de su dueño (spec 008, §5.5; research R3, R12).
// Regla única (casos en `packages/contrato/casos/privacidad.json` → `clasificacion`, que lee también
// `apps/app/lib/domain/social/classify.dart`):
// - grupo vivo y visible para amigos → `visible` (el modo no importa);
// - grupo vivo no visible en modo `HIDDEN` → `hidden` (no aparece);
// - todo lo demás (sin grupo, grupo borrado, no visible en `BUSY`) → `busy` (OCUPADO).
// La consulta del cuadrante (`schedule.ts`) aplica la misma regla en SQL; esta función es su
// referencia y la usa el test de esa consulta.
export type PrivateScheduleMode = 'BUSY' | 'HIDDEN';
export type TaskVisibility = 'visible' | 'busy' | 'hidden';

export interface ClassifyGroup {
  alive: boolean;
  visible: boolean;
  mode: PrivateScheduleMode;
}

export function classifyTask(group: ClassifyGroup | null): TaskVisibility {
  if (group === null || !group.alive) return 'busy';
  if (group.visible) return 'visible';
  return group.mode === 'HIDDEN' ? 'hidden' : 'busy';
}
