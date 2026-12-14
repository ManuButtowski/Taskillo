// Lee la base y publica la instantánea de hoy (research R4 y R8 de la spec 006).
// Sin Riverpod: la usan el aislado principal y los de segundo plano.
import 'package:flutter/foundation.dart';

import '../../core/cross_isolate_lease.dart';
import '../../data/generated/exports.dart' show User;
import '../../data/local/database.dart';
import 'today_snapshot.dart';
import 'today_surface.dart';

/// Publica bajo el arrendamiento `today` y lee la base **dentro** de él: con
/// varios motores a la vez, la última en escribir es también la última en leer
/// (FR-004, FR-012).
class TodayPublisher {
  TodayPublisher({
    required this._db,
    required this._surface,
    required this._lease,
    required this._readProfile,
    required this._now,
    this._hiddenTaskIds,
  });

  final AppDatabase _db;
  final TodaySurface _surface;
  final CrossIsolateLease _lease;

  /// Perfil de la sesión guardada, releído del almacén compartido
  /// (`ProfileCache.readFresh`); `null` = sin sesión. Se lee dentro del
  /// arrendamiento: quien pierde o cierra la sesión borra el perfil antes de
  /// publicar `signedOut`, así que una publicación posterior ya no lo ve.
  final Future<User?> Function() _readProfile;
  final DateTime Function() _now;

  /// Tareas con borrado pendiente (solo las conoce el aislado principal).
  final Set<String> Function()? _hiddenTaskIds;

  /// Publica lo que haya ahora. Nunca lanza: el widget no puede romper la app.
  Future<void> publish() async {
    if (identical(_surface, TodaySurface.noop)) return;
    try {
      await _lease.run('today', () async {
        final instantanea = await _read();
        await _surface.publish(instantanea.encode());
      });
    } on Object catch (e) {
      // Solo el tipo: nunca títulos ni datos del usuario.
      debugPrint('widget: no se pudo publicar (${e.runtimeType})');
    }
  }

  /// Quita las tareas del widget y la notificación (cierre o pérdida de sesión).
  /// Espera su turno para que una publicación en curso no la pise, pero se
  /// escribe aunque el arrendamiento no llegue. Nunca lanza.
  Future<void> publishSignedOut() async {
    if (identical(_surface, TodaySurface.noop)) return;
    var escrita = false;
    Future<void> escribir() async {
      await _surface.publish(TodaySnapshot.signedOut(now: _now()).encode());
      escrita = true;
    }

    try {
      await _lease.run('today', escribir);
    } on Object catch (e) {
      debugPrint('widget: cierre sin arrendamiento (${e.runtimeType})');
      if (escrita) return;
      try {
        await escribir();
      } on Object catch (e) {
        debugPrint('widget: no se pudo vaciar (${e.runtimeType})');
      }
    }
  }

  Future<TodaySnapshot> _read() async {
    final usuario = await _readProfile();
    if (usuario == null) return TodaySnapshot.signedOut(now: _now());
    // En una transacción: las cinco lecturas ven la misma base.
    return _db.transaction(() async {
      final estado = await (_db.select(
        _db.syncState,
      )..where((s) => s.id.equals(1))).getSingleOrNull();
      final generacion = estado?.generation;
      // La base de otro usuario no se enseña.
      if (generacion == null || estado?.ownerUserId != usuario.id) {
        return TodaySnapshot.signedOut(now: _now());
      }
      return buildTodaySnapshot(
        tasks: await _db.select(_db.tasks).get(),
        exceptions: await _db.select(_db.taskExceptions).get(),
        completions: await _db.select(_db.taskCompletions).get(),
        groups: await _db.select(_db.taskGroups).get(),
        timezone: usuario.timezone,
        generation: generacion,
        now: _now(),
        hiddenTaskIds: _hiddenTaskIds?.call() ?? const {},
      );
    });
  }
}
