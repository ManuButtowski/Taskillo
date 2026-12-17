// Regla de publicar (spec 009, research R2; data-model.md "Regla de publicar"). Su tabla de verdad es
// la batería compartida `packages/contrato/casos/privacidad.json` → `publicar`, que también lee la app
// (`canOfferPublish`). Se publica solo si la tarea está viva y tiene un grupo vivo y visible para los
// amigos; sin grupo, con el grupo borrado o no visible, no. No depende de lo social del autor (se
// puede publicar con lo social apagado: nadie lo ve hasta encenderlo).

export interface PublishFacts {
  taskAlive: boolean;
  /** `null` = la tarea no tiene grupo. */
  group: { alive: boolean; visible: boolean } | null;
}

export function canPublish(f: PublishFacts): boolean {
  return f.taskAlive && f.group !== null && f.group.alive && f.group.visible;
}
