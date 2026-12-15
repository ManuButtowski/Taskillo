import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../data/local/database.dart';

/// Espera máxima por nombre (research R4). Un nombre que no esté aquí espera
/// lo mismo que `today`.
const kLeaseMaxWait = <String, Duration>{
  'refresh': Duration(seconds: 40),
  'sync': Duration(seconds: 60),
  'today': Duration(seconds: 10),
  'alarms': Duration(seconds: 10),
  'push': Duration(seconds: 30),
};

/// No se pudo tomar el arrendamiento a tiempo. Quien llama lo trata como un
/// fallo transitorio (se reintenta más tarde).
class LeaseTimeoutException implements Exception {
  const LeaseTimeoutException(this.name);

  final String name;

  @override
  String toString() => 'LeaseTimeoutException($name)';
}

/// Exclusión entre motores de Flutter que comparten la base local (la app y los
/// de `workmanager`, spec 006, research R4). Los cerrojos en memoria solo valen
/// dentro de un aislado.
///
/// Orden fijo para no interbloquearse: `sync` y `push` pueden tomar `refresh`
/// dentro, y los tres pueden tomar `today` o `alarms` (la sesión caducada a
/// mitad de una renovación los toma); `today` y `alarms` nunca toman otro.
abstract interface class CrossIsolateLease {
  /// Ejecuta [body] con el arrendamiento [name] tomado y lo libera al acabar,
  /// también si [body] lanza. Lanza [LeaseTimeoutException] si no llega.
  Future<T> run<T>(String name, Future<T> Function() body);

  /// No bloquea: para los tests y los usos que no comparten base.
  static const CrossIsolateLease none = _NoLease();
}

class _NoLease implements CrossIsolateLease {
  const _NoLease();

  @override
  Future<T> run<T>(String name, Future<T> Function() body) => body();
}

/// Arrendamientos en la tabla `cross_isolate_leases`.
///
/// Tomar es una sola sentencia atómica (sin transacción explícita, para no caer
/// en `SQLITE_BUSY` al promocionar un lector): si cambia la fila, es nuestro.
/// Mientras dura el cuerpo, un latido alarga la caducidad; si el aislado muere,
/// otro lo toma cuando caduca.
class SqliteCrossIsolateLease implements CrossIsolateLease {
  SqliteCrossIsolateLease(
    this._db, {
    int Function()? nowMs,
    Duration Function(String name)? maxWait,
    this.ttl = const Duration(seconds: 60),
    this.heartbeat = const Duration(seconds: 20),
    this.pollInterval = const Duration(milliseconds: 100),
  }) : _nowMs = nowMs ?? (() => DateTime.now().millisecondsSinceEpoch),
       _maxWait = maxWait ?? _esperaPorDefecto;

  /// Para la plataforma de la app. En Windows la instancia es única (mutex
  /// `Local\` de `main.cpp`) y no hay motores de segundo plano: cualquier
  /// arrendamiento que haya en la base es de un proceso que murió, así que se
  /// vacían al arrancar y el primer ciclo no espera a que caduquen. En Android
  /// puede haber otro motor vivo con el suyo, y no se tocan.
  factory SqliteCrossIsolateLease.forPlatform(
    AppDatabase db,
    TargetPlatform platform, {
    Duration Function(String name)? maxWait,
  }) {
    final lease = SqliteCrossIsolateLease(db, maxWait: maxWait);
    // Las sentencias de una conexión van en orden: esta termina antes de
    // cualquier `run` que se pida después.
    if (platform == TargetPlatform.windows) unawaited(lease._releaseAll());
    return lease;
  }

  Future<void> _releaseAll() async {
    try {
      await _db.customUpdate('UPDATE cross_isolate_leases SET holder = NULL');
    } catch (_) {
      // Si no se puede, caducan solas.
    }
  }

  static Duration _esperaPorDefecto(String name) =>
      kLeaseMaxWait[name] ?? kLeaseMaxWait['today']!;

  final AppDatabase _db;
  final int Function() _nowMs;
  final Duration Function(String name) _maxWait;

  /// Caducidad de cada toma y de cada renovación.
  final Duration ttl;

  /// Cada cuánto se renueva mientras dura el cuerpo.
  final Duration heartbeat;

  /// Cada cuánto se vuelve a intentar mientras otro lo tiene.
  final Duration pollInterval;

  static const _uuid = Uuid();

  @override
  Future<T> run<T>(String name, Future<T> Function() body) async {
    final holder = _uuid.v4();
    await _acquire(name, holder);
    final latido = Timer.periodic(heartbeat, (_) => _renew(name, holder));
    try {
      return await body();
    } finally {
      latido.cancel();
      await _release(name, holder);
    }
  }

  Future<void> _acquire(String name, String holder) async {
    final espera = Stopwatch()..start();
    final limite = _maxWait(name);
    var creada = false;
    while (true) {
      try {
        if (!creada) {
          await _db.customStatement(
            'INSERT OR IGNORE INTO cross_isolate_leases (name) VALUES (?)',
            [name],
          );
          creada = true;
        }
        final ahora = _nowMs();
        final cambiadas = await _db.customUpdate(
          'UPDATE cross_isolate_leases SET holder = ?, expires_at = ? '
          'WHERE name = ? AND (holder IS NULL OR expires_at < ?)',
          variables: [
            Variable.withString(holder),
            Variable.withInt(ahora + ttl.inMilliseconds),
            Variable.withString(name),
            Variable.withInt(ahora),
          ],
        );
        if (cambiadas == 1) return;
      } on Object catch (e) {
        // Con el diario clásico de SQLite, si el otro motor está confirmando en
        // ese instante, la sentencia falla al momento con "database is locked"
        // sin esperar a `busy_timeout` (SQLite evita así un interbloqueo). Es
        // lo mismo que encontrarlo ocupado: se reintenta hasta agotar la espera.
        if (!_esBloqueo(e)) rethrow;
      }
      if (espera.elapsed >= limite) throw LeaseTimeoutException(name);
      await Future<void>.delayed(pollInterval);
    }
  }

  /// `SQLITE_BUSY` (código 5) o `SQLITE_LOCKED` (6), que `drift` envuelve en
  /// una `DriftRemoteException` al venir de otro aislado.
  static bool _esBloqueo(Object e) {
    final texto = e.toString();
    return texto.contains('database is locked') ||
        texto.contains('(code 5)') ||
        texto.contains('(code 6)');
  }

  Future<void> _renew(String name, String holder) async {
    try {
      await _db.customUpdate(
        'UPDATE cross_isolate_leases SET expires_at = ? '
        'WHERE name = ? AND holder = ?',
        variables: [
          Variable.withInt(_nowMs() + ttl.inMilliseconds),
          Variable.withString(name),
          Variable.withString(holder),
        ],
      );
    } catch (_) {
      // Un latido perdido no rompe el cuerpo: el siguiente lo intenta otra vez
      // y la caducidad da margen para dos fallos seguidos.
    }
  }

  Future<void> _release(String name, String holder) async {
    // Un bloqueo momentáneo del otro motor se reintenta unas veces: si no, la
    // fila seguiría tomada hasta caducar y el otro motor esperaría ese rato.
    for (var intento = 0; intento < 20; intento++) {
      try {
        await _db.customUpdate(
          'UPDATE cross_isolate_leases SET holder = NULL '
          'WHERE name = ? AND holder = ?',
          variables: [Variable.withString(name), Variable.withString(holder)],
        );
        return;
      } on Object catch (e) {
        // Si no se puede liberar (base cerrada), caduca sola; no tapa el
        // resultado ni el error del cuerpo.
        if (!_esBloqueo(e)) return;
        await Future<void>.delayed(pollInterval);
      }
    }
  }
}

/// El arrendamiento real sobre la base local de la app.
final crossIsolateLeaseProvider = Provider<CrossIsolateLease>(
  (ref) => SqliteCrossIsolateLease.forPlatform(
    ref.watch(appDatabaseProvider),
    kIsWeb ? TargetPlatform.android : defaultTargetPlatform,
  ),
);
