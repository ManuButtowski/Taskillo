// Cableado de `cupMarksProvider` (QA del bloque 3 de la 007): con los providers reales, la copa de
// la lista usa el tope de la copia de ajustes y la zona del perfil. Los demás tests de la copa
// construyen `CupMarks` a mano y no notarían que el provider pasara un tope o una zona fijos.
// cableado: cupMarksProvider dailyCupCapProvider
import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/data/generated/models/user.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/auth/auth_providers.dart';
import 'package:taskillo/features/stats/gamification_repository.dart';
import 'package:taskillo/features/tasks/cup_marks.dart';

import '../../support/fakes.dart';

class _Sesion extends SessionController {
  _Sesion(this.zona);

  final String zona;

  @override
  SessionState build() => SessionActive(
    User.fromJson({...usuarioEjemplo().toJson(), 'timezone': zona}),
  );
}

void main() {
  setUpAll(initTimeZones);

  late AppDatabase db;
  late SharedPreferences prefs;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  ProviderContainer contenedor({String zona = 'Europe/Madrid'}) {
    final c = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        sharedPreferencesProvider.overrideWithValue(prefs),
        sessionProvider.overrideWith(() => _Sesion(zona)),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  Future<void> provisional(String id, DateTime instante, {String? dia}) => db
      .into(db.taskCompletions)
      .insert(
        TaskCompletionsCompanion.insert(
          id: id,
          taskId: 't$id',
          occurrenceDate: '2026-12-15',
          completedAt: instante.millisecondsSinceEpoch,
          cupDate: Value(dia),
        ),
      );

  Future<CupMarks> marcas(ProviderContainer c, bool Function(CupMarks) listo) {
    final r = Completer<CupMarks>();
    final sub = c.listen<AsyncValue<CupMarks>>(cupMarksProvider, (_, v) {
      final m = v.value;
      if (m != null && !r.isCompleted && listo(m)) r.complete(m);
    }, fireImmediately: true);
    return r.future.timeout(const Duration(seconds: 5)).whenComplete(sub.close);
  }

  test('la estimación usa el tope de la copia de ajustes', () async {
    await prefs.setString(
      kGamificationKey,
      jsonEncode({'dailyCupCap': 2, 'streakGoals': <Object?>[]}),
    );
    for (var i = 0; i < 3; i++) {
      await provisional(
        '$i',
        DateTime.utc(2026, 12, 15, 9, i),
        dia: '2026-12-15',
      );
    }
    final c = contenedor();

    final m = await marcas(
      c,
      (m) => m.dayTotal(LocalDate(2026, 12, 15)).cups > 0,
    );
    expect(c.read(dailyCupCapProvider), 2);
    expect(m.dayTotal(LocalDate(2026, 12, 15)), (cups: 2, provisional: true));
  });

  test('una fila sin día de copas toma el de la zona del perfil', () async {
    // 01:00 UTC del 15 = 14:00 del 14 en Pago Pago (UTC-11).
    await provisional('p', DateTime.utc(2026, 12, 15, 1));
    final c = contenedor(zona: 'Pacific/Pago_Pago');

    final m = await marcas(
      c,
      (m) =>
          m.dayTotal(LocalDate(2026, 12, 14)).cups +
              m.dayTotal(LocalDate(2026, 12, 15)).cups >
          0,
    );
    expect(m.dayTotal(LocalDate(2026, 12, 14)).cups, 1);
    expect(m.dayTotal(LocalDate(2026, 12, 15)).cups, 0);
  });
}
