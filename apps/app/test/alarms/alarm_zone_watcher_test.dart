import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taskillo/alarms/alarm_providers.dart';
import 'package:taskillo/alarms/alarm_scheduler.dart';
import 'package:taskillo/alarms/alarm_service.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/core/cross_isolate_lease.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/features/auth/auth_providers.dart';

import '../support/app_harness.dart';

/// Servicio que solo cuenta las peticiones de reconciliación.
class _Servicio extends AlarmService {
  _Servicio(AppDatabase db, AlarmScheduler s, SharedPreferences p)
    : super(
        db: db,
        scheduler: s,
        prefs: () => p,
        now: DateTime.now,
        zone: () => 'Europe/Madrid',
        sessionActive: () async => true,
        lease: CrossIsolateLease.none,
      );

  int pedidas = 0;

  @override
  void requestReconcile() => pedidas++;
}

class _Zona extends Notifier<String> {
  @override
  String build() => 'Europe/Madrid';

  void poner(String z) => state = z;
}

final _zona = NotifierProvider<_Zona, String>(_Zona.new);

void main() {
  // cableado: alarmZoneWatcherProvider (visto fallar sin su `ref.listen`)
  // Si alguien quita `ref.watch(alarmZoneWatcherProvider)` de `TaskilloApp`,
  // este test falla: con la app montada, cambiar la zona del usuario tiene
  // que pedir una reconciliación de alarmas (research R10).
  testWidgets('cambiar la zona del usuario pide reconciliar las alarmas', (
    tester,
  ) async {
    late _Servicio servicio;
    final app = await montarApp(
      tester,
      overrides: [
        userTimeZoneProvider.overrideWith((ref) => ref.watch(_zona)),
        alarmServiceProvider.overrideWith((ref) {
          servicio = _Servicio(
            ref.watch(appDatabaseProvider),
            ref.watch(alarmSchedulerProvider),
            ref.read(sharedPreferencesProvider),
          );
          ref.onDispose(servicio.dispose);
          return servicio;
        }),
      ],
    );
    // La app mantiene vivo el observador (si deja de vigilarlo, este test falla).
    // ignore: deprecated_member_use
    final vivo = app.container.exists(alarmZoneWatcherProvider);
    expect(vivo, isTrue);
    // Sin cambio de zona no hay reconciliación.
    app.container.read(alarmServiceProvider);
    expect(servicio.pedidas, 0);

    app.container.read(_zona.notifier).poner('America/Bogota');
    await tester.pump();

    expect(servicio.pedidas, 1);

    // La misma zona otra vez no vuelve a pedirla.
    app.container.read(_zona.notifier).poner('America/Bogota');
    await tester.pump();
    expect(servicio.pedidas, 1);
  });

  // Al volver a primer plano (T025) la zona del dispositivo se lee de nuevo:
  // si el sistema la cambió mientras la app dormía, se recalculan las alarmas.
  testWidgets('volver a primer plano relee la zona del dispositivo y pide '
      'reconciliar si cambió', (tester) async {
    var zonaDelSistema = 'Europe/Madrid';
    late _Servicio servicio;
    final app = await montarApp(
      tester,
      overrides: [
        deviceTimeZoneProvider.overrideWith((ref) async => zonaDelSistema),
        alarmServiceProvider.overrideWith((ref) {
          servicio = _Servicio(
            ref.watch(appDatabaseProvider),
            ref.watch(alarmSchedulerProvider),
            ref.read(sharedPreferencesProvider),
          );
          ref.onDispose(servicio.dispose);
          return servicio;
        }),
      ],
    );
    app.container.read(alarmServiceProvider);
    await tester.pump();
    expect(app.container.read(userTimeZoneProvider), 'Europe/Madrid');
    final antes = servicio.pedidas;

    // Sin cambio de zona, volver no pide nada.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(app.container.read(userTimeZoneProvider), 'Europe/Madrid');
    expect(servicio.pedidas, antes);

    zonaDelSistema = 'Asia/Tokyo';
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();

    expect(app.container.read(userTimeZoneProvider), 'Asia/Tokyo');
    expect(servicio.pedidas, antes + 1);
  });
}
