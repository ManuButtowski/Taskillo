import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/core/cross_isolate_lease.dart';
import 'package:taskillo/data/local/database.dart';

/// La misma espera ante bloqueos que la app. De nivel superior para poder
/// enviarla al aislado de la conexión.
// ignore: avoid_dynamic_calls
void _esperarSiOcupada(dynamic db) => db.execute('PRAGMA busy_timeout = 5000');

// ignore: avoid_dynamic_calls
void _noEsperar(dynamic db) => db.execute('PRAGMA busy_timeout = 0');

/// Dos conexiones independientes sobre el mismo fichero, como la app y el motor
/// de `workmanager` (cada una en su aislado, sin compartir nada de drift).
Future<(AppDatabase, AppDatabase)> _dosConexiones() async {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  addTearDown(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false);
  final dir = await Directory.systemTemp.createTemp('taskillo_lease_');
  addTearDown(() => dir.delete(recursive: true));
  final fichero = File('${dir.path}/taskillo.sqlite');
  AppDatabase abrir() => AppDatabase(
    NativeDatabase.createInBackground(fichero, setup: _esperarSiOcupada),
  );
  final a = abrir();
  // La primera crea la base; así la segunda la encuentra hecha.
  await a.select(a.crossIsolateLeases).get();
  final b = abrir();
  addTearDown(() async {
    await a.close();
    await b.close();
  });
  return (a, b);
}

SqliteCrossIsolateLease _lease(
  AppDatabase db, {
  int Function()? nowMs,
  Duration maxWait = const Duration(seconds: 5),
  Duration ttl = const Duration(seconds: 60),
  Duration heartbeat = const Duration(seconds: 20),
}) => SqliteCrossIsolateLease(
  db,
  nowMs: nowMs,
  maxWait: (_) => maxWait,
  ttl: ttl,
  heartbeat: heartbeat,
  pollInterval: const Duration(milliseconds: 10),
);

/// Espera a que alguien tenga el arrendamiento [name]. Sustituye a las esperas
/// con tiempo fijo: en una máquina cargada (la CI de Linux) el otro aislado
/// puede tardar más en abrir la base y tomarlo, y el test que depende de que ya
/// lo tenga falla de forma intermitente.
Future<void> _esperarTomado(AppDatabase db, String name) async {
  final limite = Stopwatch()..start();
  while (true) {
    final filas = await (db.select(
      db.crossIsolateLeases,
    )..where((l) => l.name.equals(name))).get();
    if (filas.isNotEmpty && filas.single.holder != null) return;
    if (limite.elapsed > const Duration(seconds: 10)) {
      fail('Nadie tomó el arrendamiento $name');
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

void main() {
  test('solo uno entra a la vez y el otro espera', () async {
    final (a, b) = await _dosConexiones();
    final leaseA = _lease(a);
    final leaseB = _lease(b);
    final dentro = <String>[];
    var simultaneos = 0;
    var maximo = 0;

    Future<void> cuerpo(String quien) async {
      simultaneos++;
      maximo = simultaneos > maximo ? simultaneos : maximo;
      dentro.add('$quien+');
      await Future<void>.delayed(const Duration(milliseconds: 150));
      dentro.add('$quien-');
      simultaneos--;
    }

    final soltar = Completer<void>();
    final primero = leaseA.run('sync', () async {
      await cuerpo('A');
      await soltar.future;
    });
    // A ya está dentro antes de que B lo intente.
    await _esperarTomado(a, 'sync');
    final segundo = leaseB.run('sync', () => cuerpo('B'));
    // Sin tiempos fijos: en una máquina cargada A puede tardar más de 300 ms.
    while (!dentro.contains('A-')) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(dentro, ['A+', 'A-'], reason: 'B espera mientras A lo tiene');
    soltar.complete();
    await Future.wait([primero, segundo]);

    expect(dentro, ['A+', 'A-', 'B+', 'B-']);
    expect(maximo, 1);
  });

  test('agotar la espera lanza LeaseTimeoutException', () async {
    final (a, b) = await _dosConexiones();
    final soltar = Completer<void>();
    final primero = _lease(a).run('refresh', () => soltar.future);
    await _esperarTomado(a, 'refresh');

    var entro = false;
    await expectLater(
      _lease(
        b,
        maxWait: const Duration(milliseconds: 200),
      ).run('refresh', () async => entro = true),
      throwsA(
        isA<LeaseTimeoutException>().having((e) => e.name, 'name', 'refresh'),
      ),
    );
    expect(entro, isFalse);
    soltar.complete();
    await primero;
  });

  test('una caducada (de un aislado que murió) la toma el otro', () async {
    final (a, b) = await _dosConexiones();
    var ahora = 1000000;
    // Un aislado la tomó y murió sin liberarla: caduca a los 60 s.
    await a
        .into(a.crossIsolateLeases)
        .insert(
          CrossIsolateLeasesCompanion.insert(
            name: 'sync',
            holder: const Value('muerto'),
            expiresAt: Value(ahora + 60000),
          ),
        );

    final leaseB = _lease(
      b,
      nowMs: () => ahora,
      maxWait: const Duration(milliseconds: 150),
    );
    await expectLater(
      leaseB.run('sync', () async {}),
      throwsA(isA<LeaseTimeoutException>()),
      reason: 'aún no ha caducado',
    );

    ahora += 60001;
    expect(await leaseB.run('sync', () async => 'dentro'), 'dentro');
    final fila = await b.select(b.crossIsolateLeases).getSingle();
    expect(fila.holder, isNull, reason: 'al terminar la libera');
  });

  test(
    'el latido la renueva durante un cuerpo más largo que la caducidad',
    () async {
      final (a, b) = await _dosConexiones();
      // Reloj inyectado compartido y esperas sobre el estado de la fila, no
      // sobre el tiempo real: en un runner cargado el latido llega tarde y un
      // test con ventanas de cientos de ms falla de forma intermitente.
      var ahora = 1000000;
      final leaseA = _lease(
        a,
        nowMs: () => ahora,
        ttl: const Duration(seconds: 10),
        heartbeat: const Duration(milliseconds: 20),
      );
      final soltar = Completer<void>();
      final primero = leaseA.run('sync', () => soltar.future);
      await _esperarTomado(a, 'sync');
      final inicial = (await a.select(a.crossIsolateLeases).getSingle())
          .expiresAt!;

      Future<void> esperarRenovada(int mayorQue) async {
        final limite = Stopwatch()..start();
        while (true) {
          final f = await a.select(a.crossIsolateLeases).getSingle();
          if ((f.expiresAt ?? 0) > mayorQue) return;
          if (limite.elapsed > const Duration(seconds: 10)) {
            fail('El latido no renovó el arrendamiento');
          }
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
      }

      // Pasa más de una caducidad en dos saltos, y tras cada uno el latido
      // renueva: sin latido, la original ya habría caducado y B la tomaría.
      ahora += 6000;
      await esperarRenovada(inicial);
      ahora += 6000;
      expect(ahora, greaterThan(inicial), reason: 'la original ya caducó');
      await esperarRenovada(inicial + 6000);
      await expectLater(
        _lease(
          b,
          nowMs: () => ahora,
          maxWait: const Duration(milliseconds: 300),
        ).run('sync', () async {}),
        throwsA(isA<LeaseTimeoutException>()),
      );
      soltar.complete();
      await primero;

      // Tras soltarla, el latido se para: la fila queda libre y sin renovar.
      final fila = await a.select(a.crossIsolateLeases).getSingle();
      expect(fila.holder, isNull);
      final caducidad = fila.expiresAt;
      await Future<void>.delayed(const Duration(milliseconds: 200));
      final despues = await a.select(a.crossIsolateLeases).getSingle();
      expect(despues.expiresAt, caducidad);
    },
  );

  test('un bloqueo inmediato de la base se trata como ocupado y se reintenta '
      '(la CI de Linux falló con "database is locked")', () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    addTearDown(
      () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false,
    );
    final dir = await Directory.systemTemp.createTemp('taskillo_lease_');
    addTearDown(() => dir.delete(recursive: true));
    final fichero = File('${dir.path}/taskillo.sqlite');
    final a = AppDatabase(NativeDatabase.createInBackground(fichero));
    await a.select(a.crossIsolateLeases).get();
    // B no espera nada: falla al instante si la base está bloqueada.
    final b = AppDatabase(
      NativeDatabase.createInBackground(fichero, setup: _noEsperar),
    );
    addTearDown(() async {
      await a.close();
      await b.close();
    });

    // A escribe y tarda en confirmar: la base está bloqueada para B.
    final escribiendo = Completer<void>();
    final terminar = Completer<void>();
    final bloqueo = a.transaction(() async {
      await a.customStatement(
        "INSERT OR IGNORE INTO cross_isolate_leases (name) VALUES ('otra')",
      );
      escribiendo.complete();
      await terminar.future;
    });
    await escribiendo.future;

    final entrada = _lease(b).run('sync', () async => 'dentro');
    await Future<void>.delayed(const Duration(milliseconds: 150));
    terminar.complete();
    await bloqueo;
    expect(await entrada, 'dentro');
  });

  test('una excepción en el cuerpo la libera y se propaga', () async {
    final (a, b) = await _dosConexiones();
    await expectLater(
      _lease(a).run<void>('today', () async => throw StateError('falla')),
      throwsA(isA<StateError>()),
    );
    final fila = await a.select(a.crossIsolateLeases).getSingle();
    expect(fila.holder, isNull);
    expect(
      await _lease(
        b,
        maxWait: const Duration(seconds: 5),
      ).run('today', () async => 7),
      7,
    );
  });

  test('liberar no suelta la de otro', () async {
    final (a, b) = await _dosConexiones();
    var ahora = 1000000;
    final leaseA = _lease(a, nowMs: () => ahora);
    final leaseB = _lease(b, nowMs: () => ahora);

    final soltarA = Completer<void>();
    final entroB = Completer<void>();
    final soltarB = Completer<void>();
    final primero = leaseA.run('sync', () => soltarA.future);
    await _esperarTomado(a, 'sync');

    // A se queda colgado más allá de la caducidad y B la toma.
    ahora += 60001;
    final segundo = leaseB.run('sync', () async {
      entroB.complete();
      await soltarB.future;
    });
    await entroB.future;
    final deB = (await b.select(b.crossIsolateLeases).getSingle()).holder;
    expect(deB, isNotNull);

    // A termina por fin: su liberación no toca la de B.
    soltarA.complete();
    await primero;
    expect((await a.select(a.crossIsolateLeases).getSingle()).holder, deB);

    soltarB.complete();
    await segundo;
    expect((await a.select(a.crossIsolateLeases).getSingle()).holder, isNull);
  });

  test('nombres distintos no se bloquean', () async {
    final (a, b) = await _dosConexiones();
    final soltar = Completer<void>();
    final primero = _lease(a).run('sync', () => soltar.future);
    await _esperarTomado(a, 'sync');

    // `sync` puede tomar `refresh` dentro (research R4).
    expect(
      await _lease(
        b,
        maxWait: const Duration(seconds: 5),
      ).run('refresh', () async => 'ok'),
      'ok',
    );
    soltar.complete();
    await primero;
  });

  group('al arrancar en Windows (instancia única)', () {
    Future<void> filaHuerfana(AppDatabase db) => db.customStatement(
      'INSERT INTO cross_isolate_leases (name, holder, expires_at) VALUES (?, ?, ?)',
      ['sync', 'motor-muerto', DateTime.now().millisecondsSinceEpoch + 60000],
    );

    test('vacía los arrendamientos: el primer ciclo no espera', () async {
      final (a, _) = await _dosConexiones();
      await filaHuerfana(a);
      final lease = SqliteCrossIsolateLease.forPlatform(
        a,
        TargetPlatform.windows,
        maxWait: (_) => const Duration(seconds: 30),
      );
      final reloj = Stopwatch()..start();
      await lease.run('sync', () async {});
      // Sin vaciar, esperaría 60 s a que caducase (o agotaría los 30 s).
      expect(reloj.elapsed, lessThan(const Duration(seconds: 15)));
    });

    test('en Android no se vacían: otro motor puede tenerlos vivos', () async {
      final (a, _) = await _dosConexiones();
      await filaHuerfana(a);
      final lease = SqliteCrossIsolateLease.forPlatform(
        a,
        TargetPlatform.android,
        maxWait: (_) => const Duration(milliseconds: 100),
      );
      await expectLater(
        lease.run('sync', () async {}),
        throwsA(isA<LeaseTimeoutException>()),
      );
    });
  });

  test('las esperas máximas son las de research R4', () {
    expect(kLeaseMaxWait['refresh'], const Duration(seconds: 40));
    expect(kLeaseMaxWait['sync'], const Duration(seconds: 60));
    expect(kLeaseMaxWait['today'], const Duration(seconds: 10));
  });

  test('el arrendamiento que no bloquea ejecuta el cuerpo sin base', () async {
    expect(await CrossIsolateLease.none.run('sync', () async => 3), 3);
  });
}
