// Racha diaria en el servidor (spec 008, research R4 y R12), para el ranking entre amigos. Puro: sin
// base de datos. Es la misma regla que `apps/app/lib/domain/cups/streaks.dart` (spec 007, R3 y R4) y
// la vigilan los mismos casos compartidos (`packages/contrato/casos/rachas.json`). Las fechas son de
// calendario (`YYYY-MM-DD`, aritmética en días desde 1970 en UTC): el cambio de hora no afecta.

/** Meta diaria sin historial (data-model.md de la 007, `StreakGoal`). */
export const DEFAULT_STREAK_GOAL = 1;

/** Un periodo del historial de metas: `goal` copas al día desde `effectiveFrom` (incluido). */
export interface StreakGoal {
  effectiveFrom: string;
  goal: number;
}

export interface Streak {
  current: number;
  longest: number;
}

const MS_PER_DAY = 86_400_000;
const toDays = (date: string) => Date.parse(`${date}T00:00:00.000Z`) / MS_PER_DAY;

/**
 * Meta del día `day`: la del periodo con mayor `effectiveFrom` ≤ `day`; sin ninguno,
 * `DEFAULT_STREAK_GOAL`. No depende del orden de `goals`.
 */
export function goalFor(day: string, goals: readonly StreakGoal[]): number {
  let current: StreakGoal | null = null;
  for (const g of goals) {
    if (g.effectiveFrom > day) continue;
    if (current === null || g.effectiveFrom > current.effectiveFrom) current = g;
  }
  return current?.goal ?? DEFAULT_STREAK_GOAL;
}

/**
 * Racha actual y máxima. Un día cumple si su total (ausente = 0) llega a su meta (`goalFor`).
 * - Actual: días seguidos que cumplen hacia atrás desde `today` si hoy cumple, o desde ayer si no (el
 *   día en curso no rompe la racha).
 * - Máxima: la serie más larga de días seguidos que cumplen hasta `today` incluido (≥ actual).
 * - Los días posteriores a `today` no cuentan.
 * Recorre una vez los días desde el primero con copas hasta hoy.
 */
export function computeStreak(
  totals: ReadonlyMap<string, number>,
  goals: readonly StreakGoal[],
  today: string,
): Streak {
  const todayDays = toDays(today);
  const byDay = new Map<number, number>();
  let start: number | null = null;
  for (const [day, total] of totals) {
    const d = toDays(day);
    if (d > todayDays || total <= 0) continue;
    byDay.set(d, total);
    if (start === null || d < start) start = d;
  }
  if (start === null) return { current: 0, longest: 0 };

  const sorted = goals.map((g) => ({ from: toDays(g.effectiveFrom), goal: g.goal })).sort((a, b) => a.from - b.from);
  let next = 0; // primera meta que aún no rige
  let goal = DEFAULT_STREAK_GOAL;

  let run = 0;
  let longest = 0;
  let runYesterday = 0;
  let meetsToday = false;
  for (let d = start; d <= todayDays; d++) {
    while (next < sorted.length && sorted[next]!.from <= d) {
      goal = sorted[next]!.goal;
      next++;
    }
    const meets = (byDay.get(d) ?? 0) >= goal;
    run = meets ? run + 1 : 0;
    if (run > longest) longest = run;
    if (d === todayDays - 1) runYesterday = run;
    if (d === todayDays) meetsToday = meets;
  }
  return { current: meetsToday ? run : runYesterday, longest };
}
