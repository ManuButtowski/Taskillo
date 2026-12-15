import 'dart:async';
import 'dart:io';
import 'dart:ui' show IsolateNameServer;

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/data/local/db_change_signal.dart';

// ignore: avoid_dynamic_calls
void _esperarSiOcupada(dynamic db) => db.execute('PRAGMA busy_timeout = 5000');

/// La app (A) y un motor de `workmanager` (B): dos conexiones independientes al
/// mismo fichero.
Future<(AppDatabase, AppDatabase)> _dosConexiones() async {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  addTearDown(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false);
  final dir = await Directory.systemTemp.createTemp('taskillo_senal_');
  addTearDown(() => dir.delete(recursive: true));
  final fichero = File('${dir.path}/taskillo.sqlite');
  AppDatabase abrir() => AppDatabase(
    NativeDatabase.createInBackground(fichero, setup: _esperarSiOcupada),
  );
  final a = abrir();
  await a.select(a.tasks).get();
  final b = abrir();
  addTearDown(() async {
    await a.close();
    await b.close();
  });
  return (a, b);
}

/// Escritura desde el segundo plano: drift de A no se entera.
Future<void> _escribirDesdeB(AppDatabase b) =>
    b.into(b.tasks).insert(TasksCompanion.insert(id: 't1', title: 'Regar'));

/// Títulos de cada emisión del `watch()` de A.
Future<List<List<String>>> _vigilar(AppDatabase a) async {
  final emisiones = <List<String>>[];
  final primera = Completer<void>();
  final sub = a.select(a.tasks).watch().listen((filas) {
    emisiones.add([for (final f in filas) f.title]);
    if (!primera.isCompleted) primera.complete();
  });
  addTearDown(sub.cancel);
  await primera.future;
  return emisiones;
}

Future<void> _unRato() =>
    Future<void>.delayed(const Duration(milliseconds: 200));

void main() {
  tearDown(() => IsolateNameServer.removePortNameMapping(kDbChangedPortName));

  // Por qué existe la señal (research R5): drift solo avisa a los `watch()` de
  // las escrituras de su propia conexión.
  test('sin señal, el watch() de A no ve lo que escribe B', () async {
    final (a, b) = await _dosConexiones();
    final emisiones = await _vigilar(a);

    await _escribirDesdeB(b);
    await _unRato();

    expect(emisiones, [<String>[]]);
  });

  test(
    'con la señal, el watch() de A vuelve a emitir con lo que escribió B',
    () async {
      final (a, b) = await _dosConexiones();
      final senal = DbChangeSignal(a)..start();
      addTearDown(senal.dispose);
      final emisiones = await _vigilar(a);

      await _escribirDesdeB(b);
      notifyDbChanged();
      await _unRato();

      expect(emisiones, [
        <String>[],
        ['Regar'],
      ]);
    },
  );

  test('al volver a primer plano también refresca', () async {
    final (a, b) = await _dosConexiones();
    final senal = DbChangeSignal(a)..start();
    addTearDown(senal.dispose);
    final emisiones = await _vigilar(a);

    await _escribirDesdeB(b);
    senal.onLifecycle(AppLifecycleState.paused);
    await _unRato();
    expect(emisiones, hasLength(1), reason: 'solo al volver, no al irse');

    senal.onLifecycle(AppLifecycleState.resumed);
    await _unRato();
    expect(emisiones.last, ['Regar']);
  });

  test('sin la app viva (sin puerto), notifyDbChanged no hace nada', () {
    expect(IsolateNameServer.lookupPortByName(kDbChangedPortName), isNull);
    expect(notifyDbChanged, returnsNormally);
  });

  test('al cerrarse deja de recibir y quita el puerto; un arranque nuevo lo '
      'vuelve a registrar aunque quedara uno viejo', () async {
    final (a, _) = await _dosConexiones();
    final vieja = DbChangeSignal(a)..start();
    final nueva = DbChangeSignal(a)..start();
    addTearDown(nueva.dispose);
    // La vieja no quita el de la nueva.
    vieja.dispose();
    expect(IsolateNameServer.lookupPortByName(kDbChangedPortName), isNotNull);

    nueva.dispose();
    expect(IsolateNameServer.lookupPortByName(kDbChangedPortName), isNull);
  });
}
