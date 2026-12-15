// La sesión guardada, tal como la ven todos los motores de Flutter que comparten
// la base local (la app y las tareas de `workmanager`, spec 006).
import '../../data/generated/exports.dart' show User;
import '../../data/local/database.dart';
import 'profile_cache.dart';

/// El usuario de la sesión guardada, releído del almacén compartido, solo si la
/// base local es suya; `null` = sin sesión (perdida o cerrada en otro motor) o
/// base de otro usuario. Quien publica tareas o programa alarmas lo mira justo
/// antes, dentro de su arrendamiento (QA 006, bloque 5, hallazgo 1).
Future<User?> storedSessionUser(AppDatabase db, ProfileCache profile) async {
  final user = await profile.readFresh();
  if (user == null) return null;
  final estado = await (db.select(
    db.syncState,
  )..where((s) => s.id.equals(1))).getSingleOrNull();
  return estado?.ownerUserId == user.id ? user : null;
}
