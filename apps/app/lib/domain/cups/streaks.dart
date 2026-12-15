// Racha diaria (spec 007, research R3 y R4). Dart puro: sin Flutter ni base de datos.
//
// La racha no se guarda: se deriva de las copas de cada día, el historial de metas y la fecha de
// hoy en la zona del perfil. Así un desmarcado antiguo o un completado que llega tarde la corrigen
// solos, y funciona sin conexión. Las fechas son de calendario (`LocalDate`, aritmética en días
// desde 1970), así que el cambio de hora no afecta. Los casos compartidos
// `packages/contrato/casos/rachas.json` lo vigilan (principio VIII).
import '../occurrences/local_date.dart';

/// Meta diaria sin historial (data-model.md, `StreakGoal`).
const kDefaultStreakGoal = 1;

/// Un periodo del historial de metas: [goal] copas al día desde
/// [effectiveFrom] (incluido) hasta el siguiente cambio. Es el
/// `StreakGoalPeriod` del contrato con la fecha ya leída.
class StreakGoal {
  const StreakGoal({required this.effectiveFrom, required this.goal});

  final LocalDate effectiveFrom;
  final int goal;

  @override
  bool operator ==(Object other) =>
      other is StreakGoal &&
      other.effectiveFrom == effectiveFrom &&
      other.goal == goal;

  @override
  int get hashCode => Object.hash(effectiveFrom, goal);

  @override
  String toString() => 'StreakGoal($effectiveFrom, $goal)';
}

/// Racha actual y máxima, en días.
typedef Streak = ({int current, int longest});

/// Meta del día [day] (R4): la del periodo con mayor `effectiveFrom` anterior
/// o igual a [day]; sin ninguno, [kDefaultStreakGoal]. No depende del orden
/// de [goals].
int goalFor(LocalDate day, List<StreakGoal> goals) {
  StreakGoal? vigente;
  for (final g in goals) {
    if (g.effectiveFrom.compareTo(day) > 0) continue;
    if (vigente == null ||
        g.effectiveFrom.compareTo(vigente.effectiveFrom) > 0) {
      vigente = g;
    }
  }
  return vigente?.goal ?? kDefaultStreakGoal;
}

/// Racha actual y máxima (R3). Un día cumple si su total de [totals] (un día
/// ausente vale 0) llega a su meta ([goalFor]).
///
/// - Actual: días seguidos que cumplen hacia atrás desde [today] si hoy
///   cumple, o desde ayer si no (el día en curso no rompe la racha).
/// - Máxima: la serie más larga de días seguidos que cumplen hasta [today]
///   incluido. Siempre ≥ actual.
/// - Los días posteriores a [today] no cuentan.
///
/// Recorre una vez los días desde el primero con copas hasta hoy: unos 1100
/// en tres años.
Streak computeStreak(
  Map<LocalDate, int> totals,
  List<StreakGoal> goals,
  LocalDate today,
) {
  final hoy = today.epochDay;
  final porDia = <int, int>{};
  int? inicio;
  for (final MapEntry(key: dia, value: total) in totals.entries) {
    final e = dia.epochDay;
    if (e > hoy || total <= 0) continue;
    porDia[e] = total;
    if (inicio == null || e < inicio) inicio = e;
  }
  if (inicio == null) return (current: 0, longest: 0);

  final metas = [
    for (final g in goals) (desde: g.effectiveFrom.epochDay, meta: g.goal),
  ]..sort((a, b) => a.desde.compareTo(b.desde));
  var siguiente = 0; // primera meta que aún no rige
  var meta = kDefaultStreakGoal;

  var serie = 0;
  var maxima = 0;
  var serieAyer = 0;
  var cumpleHoy = false;
  for (var e = inicio; e <= hoy; e++) {
    while (siguiente < metas.length && metas[siguiente].desde <= e) {
      meta = metas[siguiente].meta;
      siguiente++;
    }
    final cumple = (porDia[e] ?? 0) >= meta;
    serie = cumple ? serie + 1 : 0;
    if (serie > maxima) maxima = serie;
    if (e == hoy - 1) serieAyer = serie;
    if (e == hoy) cumpleHoy = cumple;
  }
  return (current: cumpleHoy ? serie : serieAyer, longest: maxima);
}
