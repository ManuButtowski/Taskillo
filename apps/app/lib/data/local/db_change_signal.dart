// Señal de cambios entre motores de Flutter (spec 006, research R5). drift solo
// avisa a los `watch()` de las escrituras de su propia conexión: lo que escribe
// el motor de `workmanager` (completar desde el widget, sincronizar tras un
// aviso) no refrescaría la app abierta. Los dos motores comparten proceso, así
// que `IsolateNameServer` llega de uno a otro.
import 'dart:isolate';
import 'dart:ui' show IsolateNameServer;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'database.dart';

/// Nombre del puerto que registra la app.
const kDbChangedPortName = 'taskillo.db_changed';

/// Desde un aislado de segundo plano, tras escribir en la base: avisa a la app.
/// Si la app no está viva (sin puerto), no hace nada; si está congelada, el
/// mensaje espera en su cola. No lleva datos.
void notifyDbChanged() {
  IsolateNameServer.lookupPortByName(kDbChangedPortName)?.send(null);
}

/// Aislado principal: al recibir la señal o al volver a primer plano, da por
/// cambiadas todas las tablas para que los `watch()` vuelvan a leer.
class DbChangeSignal {
  DbChangeSignal(this._db);

  final AppDatabase _db;
  ReceivePort? _puerto;

  void start() {
    final puerto = ReceivePort()..listen((_) => refresh());
    _puerto = puerto;
    // Puede quedar uno de un arranque anterior (reinicio en caliente).
    IsolateNameServer.removePortNameMapping(kDbChangedPortName);
    IsolateNameServer.registerPortWithName(puerto.sendPort, kDbChangedPortName);
  }

  void onLifecycle(AppLifecycleState state) {
    // Lo que se escapara a la señal mientras la app dormía.
    if (state == AppLifecycleState.resumed) refresh();
  }

  void refresh() => _db.markTablesUpdated(_db.allTables);

  void dispose() {
    final puerto = _puerto;
    if (puerto == null) return;
    _puerto = null;
    // Solo quita el nombre si sigue siendo el suyo.
    if (IsolateNameServer.lookupPortByName(kDbChangedPortName) ==
        puerto.sendPort) {
      IsolateNameServer.removePortNameMapping(kDbChangedPortName);
    }
    puerto.close();
  }
}

/// La app lo vigila desde el arranque (`TaskilloApp`).
final dbChangeSignalProvider = Provider<void>((ref) {
  final senal = DbChangeSignal(ref.watch(appDatabaseProvider))..start();
  final observador = AppLifecycleListener(onStateChange: senal.onLifecycle);
  ref.onDispose(() {
    observador.dispose();
    senal.dispose();
  });
});
