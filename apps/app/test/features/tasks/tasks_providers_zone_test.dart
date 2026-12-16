// cableado: tasksRepositoryProvider
// Cableado de la zona del perfil en el repositorio de la app (QA del bloque 2
// de la 007, hallazgo 1): el resto de tests inyectan la zona a mano y no
// notarían que `tasksRepositoryProvider` dejara de pasar la del perfil.
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/data/generated/models/user.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/auth/auth_providers.dart';
import 'package:taskillo/features/groups/groups_providers.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';

import '../../support/fakes.dart';

class _SesionEnPagoPago extends SessionController {
  @override
  SessionState build() => SessionActive(
    User.fromJson({
      ...usuarioEjemplo().toJson(),
      'timezone': 'Pacific/Pago_Pago',
    }),
  );
}

void main() {
  setUpAll(initTimeZones);

  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
  });

  ProviderContainer contenedor(DateTime ahora, {bool conSesion = true}) {
    final c = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        onLocalChangeProvider.overrideWithValue(() {}),
        clockProvider.overrideWithValue(() => ahora),
        if (conSesion) sessionProvider.overrideWith(_SesionEnPagoPago.new),
        deviceTimeZoneProvider.overrideWith(
          (ref) async => 'Pacific/Kiritimati',
        ),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  Future<String?> completarYLeerDia(ProviderContainer c) async {
    final repo = c.read(tasksRepositoryProvider);
    final t = await repo.create(
      TaskValues(title: 'Llamar', scheduledDate: LocalDate(2027, 3, 10)),
    );
    await repo.complete(t.id);
    final fila = await db.select(db.taskCompletions).getSingle();
    expect(fila.pointsAwarded, isNull);
    return fila.cupDate;
  }

  test('con sesión, el día de copas es el de la zona del perfil', () async {
    // 08:00 UTC del 10 de marzo = 21:00 del 9 en Pago Pago (UTC−11).
    final c = contenedor(DateTime.utc(2027, 3, 10, 8));
    expect(await completarYLeerDia(c), '2027-03-09');
  });

  test('sin sesión, el de la zona del dispositivo', () async {
    // 12:00 UTC del 10 de marzo = 02:00 del 11 en Kiritimati (UTC+14).
    final c = contenedor(DateTime.utc(2027, 3, 10, 12), conSesion: false);
    await c.read(deviceTimeZoneProvider.future);
    expect(await completarYLeerDia(c), '2027-03-11');
  });

  // Guardia del cableado (QA del bloque 3 de la 007): "hoy" del repositorio
  // sale de `todayProvider` (zona del perfil y reloj de la app); una tarea sin
  // fecha se completa en ese día.
  test(
    'una tarea sin fecha se completa en el hoy de la zona del perfil',
    () async {
      // 08:00 UTC del 10 de marzo = 21:00 del 9 en Pago Pago (UTC−11).
      final c = contenedor(DateTime.utc(2027, 3, 10, 8));
      final repo = c.read(tasksRepositoryProvider);
      final t = await repo.create(const TaskValues(title: 'Sin fecha'));
      await repo.complete(t.id);
      final fila = await db.select(db.taskCompletions).getSingle();
      expect(fila.occurrenceDate, '2027-03-09');
    },
  );
}
