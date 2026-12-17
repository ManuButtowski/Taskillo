// Regla de publicar (spec 009, research R2; data-model.md "Regla de publicar"). Dart puro. Su tabla
// de verdad es la batería compartida `packages/contrato/casos/privacidad.json` → `publicar`, la misma
// que lee la regla del servidor (`apps/api/src/posts/publish-rule.ts`). La app solo la usa para
// **ofrecer** "Publicar en el timeline"; quien decide es el servidor.

/// Grupo de la tarea tal como lo ve la app.
class PublishGroup {
  const PublishGroup({required this.alive, required this.visible});

  /// El grupo existe (en la app: está en la base local).
  final bool alive;

  /// Visible para los amigos (`isVisibleToFriends`).
  final bool visible;
}

class PublishFacts {
  const PublishFacts({required this.taskAlive, required this.group});

  final bool taskAlive;

  /// `null` = la tarea no tiene grupo.
  final PublishGroup? group;
}

/// Solo con la tarea viva y un grupo vivo y visible para los amigos. No depende
/// de lo social del autor (se puede publicar con lo social apagado).
bool canOfferPublish(PublishFacts f) {
  final g = f.group;
  return f.taskAlive && g != null && g.alive && g.visible;
}
