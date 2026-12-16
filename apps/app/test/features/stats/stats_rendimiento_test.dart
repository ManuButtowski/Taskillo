// Presupuesto de rendimiento de las estadísticas (spec 007, T013; SC-004, research R5): con
// 21 900 completados (3 años a 20 al día) en 6 grupos, sin red, cargar el resumen, un mes, un año
// y el ranking cuesta ≤ 300 ms en total en una base drift en memoria. El criterio de la spec es
// 1 s en el dispositivo; la medida en el móvil real va en el quickstart (escenario D).
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/stats/stats_queries.dart';

const _presupuestoMs = 300;

void main() {
  test('21 900 completados en 3 años con 6 grupos: resumen, mes, año y '
      'ranking en ≤ $_presupuestoMs ms', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final hoy = LocalDate(2026, 12, 15);
    const dias = 1095;
    const porDia = 20;

    await db.batch((b) {
      for (var g = 0; g < 6; g++) {
        b.insert(
          db.taskGroups,
          TaskGroupsCompanion.insert(
            id: 'g$g',
            name: 'Grupo $g',
            colorHex: '#336699',
            sortOrder: g,
          ),
        );
      }
      // 70 tareas: 10 por grupo y 10 sin grupo.
      for (var t = 0; t < 70; t++) {
        b.insert(
          db.tasks,
          TasksCompanion.insert(
            id: 't$t',
            title: 'Tarea $t',
            groupId: Value(t < 60 ? 'g${t ~/ 10}' : null),
          ),
        );
      }
      for (var d = 0; d < dias; d++) {
        final dia = hoy.addDays(-d);
        final base = DateTime.utc(dia.year, dia.month, dia.day, 7);
        for (var i = 0; i < porDia; i++) {
          // Hoy, lo último sin confirmar: un día provisional.
          final provisional = d == 0 && i >= 15;
          b.insert(
            db.taskCompletions,
            TaskCompletionsCompanion.insert(
              id: 'c${d.toString().padLeft(4, '0')}-${i.toString().padLeft(2, '0')}',
              taskId: 't${(d + i) % 70}',
              occurrenceDate: dia.toString(),
              completedAt: base
                  .add(Duration(minutes: 30 * i))
                  .millisecondsSinceEpoch,
              pointsAwarded: Value(provisional ? null : 1),
              cupDate: Value(dia.toString()),
            ),
          );
        }
      }
    });

    final q = StatsQueries(db, cap: 20, timeZone: 'Europe/Madrid');
    final reloj = Stopwatch()..start();

    // Resumen: total de siempre y totales por día (para la racha).
    final total = await q.total();
    final porDiaTotales = await q.dailyTotals(to: hoy);
    // Un mes y un año.
    final mes = periodRange(StatsPeriod.month, hoy)!;
    final delMes = await q.dailyTotals(from: mes.from, to: mes.to);
    final delAno = await q.monthlyTotals(hoy.year);
    // Ranking de siempre.
    final ranking = await q.groupTotals();

    reloj.stop();
    // ignore: avoid_print
    print('BENCH|estadisticas|21900|${reloj.elapsedMilliseconds} ms');

    expect(total.completed, dias * porDia);
    expect(total.cups, dias * porDia);
    expect(total.provisional, isTrue);
    expect(porDiaTotales.length, dias);
    expect(delMes.length, 15);
    expect(delAno.fold(0, (s, m) => s + m.completed), greaterThan(0));
    expect(ranking.length, 7);
    expect(
      reloj.elapsedMilliseconds,
      lessThanOrEqualTo(_presupuestoMs),
      reason: 'SC-004: presupuesto de $_presupuestoMs ms',
    );
  });
}
