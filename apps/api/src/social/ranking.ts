// Ranking entre amigos (spec 008, contracts/api.md §6; research R4; FR-014 a FR-019, SC-005, SC-006).
// - Periodo: semana de lunes a domingo, mes o año naturales que contienen el ancla (`date`, o hoy en
//   la zona de quien consulta). Se filtra por `cup_date`, que ya es el día local de cada persona.
// - Miembros: quien consulta (con lo social encendido) y sus amigos `accepted` con lo social
//   encendido y sin bloqueos. Sin copia en el servidor: un cambio rige en la siguiente consulta.
// - Total: copas vivas del periodo que cuentan para amigos (`received_on - cup_date <= lateDays`,
//   FR-019), de todos los grupos (FR-015). La misma regla para todos, también para mí.
// - Orden `cups DESC, username ASC` (único y en minúsculas); posición de competición (1, 1, 3).
// - Racha actual de cada miembro con su "hoy" y todas sus copas (`cups/streaks.ts`), con una ventana
//   de días que se amplía solo para quien llega a su borde.
// Sin agregados ni caché: consulta directa con `idx_task_completions_cup_day`. Todo se lee en una
// transacción REPEATABLE READ READ ONLY (un único instante).
import { sql } from 'drizzle-orm';
import type { DbExecutor } from '../auth/sessions.js';
import { computeStreak, type StreakGoal } from '../cups/streaks.js';
import type { Database } from '../db/client.js';
import type { FriendRankingOut, RankingEntryOut, RankingPeriodName } from './schemas.js';

type Db = Database['db'];

/** Ventana inicial de días para la racha (research R4); se duplica para quien llega al borde. */
export const STREAK_WINDOW_DAYS = 64;
/** Tope de la ventana (más que todo el rango de fechas que admite la API). */
const MAX_STREAK_WINDOW_DAYS = 65_536;

const MS_PER_DAY = 86_400_000;
const toDate = (s: string) => new Date(`${s}T00:00:00.000Z`);
const iso = (d: Date) => d.toISOString().slice(0, 10);

/** Rango `[from, to]` (incluidos) del periodo que contiene `anchor`. Puro. */
export function periodRange(period: RankingPeriodName, anchor: string): { from: string; to: string } {
  const d = toDate(anchor);
  const y = d.getUTCFullYear();
  const m = d.getUTCMonth();
  switch (period) {
    case 'week': {
      const weekday = (d.getUTCDay() + 6) % 7; // lunes = 0
      const from = new Date(d.getTime() - weekday * MS_PER_DAY);
      return { from: iso(from), to: iso(new Date(from.getTime() + 6 * MS_PER_DAY)) };
    }
    case 'month':
      return { from: iso(new Date(Date.UTC(y, m, 1))), to: iso(new Date(Date.UTC(y, m + 1, 0))) };
    case 'year':
      return { from: `${String(y).padStart(4, '0')}-01-01`, to: `${String(y).padStart(4, '0')}-12-31` };
  }
}

export interface Member {
  id: string;
  username: string;
  displayName: string;
  today: string;
}

/**
 * Quien consulta y sus amigos aceptados con lo social encendido y sin bloqueo en ningún sentido,
 * con el "hoy" de la zona de cada uno. `null` si quien consulta tiene lo social apagado.
 */
export async function rankingMembers(ex: DbExecutor, viewerId: string): Promise<Member[] | null> {
  const rows = (await ex.execute(sql`
    SELECT u.id, u.username::text AS username, u.display_name, (now() AT TIME ZONE u.timezone)::date::text AS today,
           u.social_enabled, (u.id = ${viewerId}::uuid) AS is_me
    FROM users u
    WHERE u.id = ${viewerId}::uuid
       OR (u.social_enabled
           AND EXISTS (
             SELECT 1 FROM friendships f
             WHERE f.status = 'accepted'
               AND ((f.requester_id = ${viewerId}::uuid AND f.addressee_id = u.id)
                 OR (f.addressee_id = ${viewerId}::uuid AND f.requester_id = u.id)))
           AND NOT EXISTS (
             SELECT 1 FROM user_blocks b
             WHERE (b.blocker_id = u.id AND b.blocked_id = ${viewerId}::uuid)
                OR (b.blocker_id = ${viewerId}::uuid AND b.blocked_id = u.id)))`)) as unknown as {
    id: string;
    username: string;
    display_name: string;
    today: string;
    social_enabled: boolean;
    is_me: boolean;
  }[];
  const viewer = rows.find((r) => r.is_me);
  if (!viewer?.social_enabled) return null;
  return rows.map((r) => ({ id: r.id, username: r.username, displayName: r.display_name, today: r.today }));
}

/** Copas que cuentan para amigos de cada miembro en `[from, to]` (FR-019). */
export async function periodCups(
  ex: DbExecutor,
  memberIds: readonly string[],
  from: string,
  to: string,
  lateDays: number,
): Promise<Map<string, number>> {
  const rows = (await ex.execute(sql`
    SELECT m.id, COALESCE((
      SELECT sum(c.points_awarded) FROM task_completions c
      WHERE c.user_id = m.id AND c.deleted_at IS NULL
        AND c.cup_date BETWEEN ${from}::date AND ${to}::date
        AND c.received_on - c.cup_date <= ${lateDays}
    ), 0)::int AS cups
    FROM unnest(${toUuidArray(memberIds)}) AS m(id)`)) as unknown as { id: string; cups: number }[];
  return new Map(rows.map((r) => [r.id, r.cups]));
}

const toUuidArray = (ids: readonly string[]) => sql`ARRAY[${sql.join(ids.map((id) => sql`${id}::uuid`), sql`, `)}]::uuid[]`;

/** Totales diarios (todas las copas vivas) de cada miembro en los `windowDays` días hasta su hoy. */
async function dailyTotals(ex: DbExecutor, members: readonly Member[], windowDays: number) {
  const rows = (await ex.execute(sql`
    SELECT c.user_id, c.cup_date::text AS day, sum(c.points_awarded)::int AS total
    FROM (VALUES ${sql.join(
      members.map((m) => sql`(${m.id}::uuid, ${m.today}::date)`),
      sql`, `,
    )}) AS m(id, today)
    JOIN task_completions c ON c.user_id = m.id
    WHERE c.deleted_at IS NULL AND c.cup_date > m.today - ${windowDays}::int AND c.cup_date <= m.today
    GROUP BY c.user_id, c.cup_date`)) as unknown as { user_id: string; day: string; total: number }[];
  const out = new Map<string, Map<string, number>>(members.map((m) => [m.id, new Map()]));
  for (const r of rows) out.get(r.user_id)!.set(r.day, r.total);
  return out;
}

/** Racha actual de cada miembro con su hoy y su historial de metas (research R4). */
export async function currentStreaks(ex: DbExecutor, members: readonly Member[]): Promise<Map<string, number>> {
  const goalRows = (await ex.execute(sql`
    SELECT user_id, effective_from::text AS effective_from, goal FROM streak_goals
    WHERE user_id = ANY(${toUuidArray(members.map((m) => m.id))})`)) as unknown as {
    user_id: string;
    effective_from: string;
    goal: number;
  }[];
  const goals = new Map<string, StreakGoal[]>(members.map((m) => [m.id, []]));
  for (const g of goalRows) goals.get(g.user_id)!.push({ effectiveFrom: g.effective_from, goal: g.goal });

  const result = new Map<string, number>();
  let pending = [...members];
  let window = STREAK_WINDOW_DAYS;
  while (pending.length > 0) {
    const totals = await dailyTotals(ex, pending, window);
    const next: Member[] = [];
    for (const m of pending) {
      const days = totals.get(m.id)!;
      const { current } = computeStreak(days, goals.get(m.id)!, m.today);
      // Llega al borde de la ventana (la serie podría seguir antes): se amplía solo para él, salvo que
      // la ventana ya cubra toda su historia.
      const reachesEdge = current >= window - 1;
      if (reachesEdge && window < MAX_STREAK_WINDOW_DAYS) next.push(m);
      else result.set(m.id, current);
    }
    pending = next;
    window *= 2;
  }
  return result;
}

export async function friendRanking(
  db: Db,
  viewerId: string,
  period: RankingPeriodName,
  date: string | undefined,
  lateDays: number,
): Promise<{ denied: 'social_disabled' } | { ranking: FriendRankingOut }> {
  return db.transaction(
    async (tx) => {
      const members = await rankingMembers(tx, viewerId);
      if (members === null) return { denied: 'social_disabled' as const };
      const viewer = members.find((m) => m.id === viewerId)!;
      const { from, to } = periodRange(period, date ?? viewer.today);
      const ids = members.map((m) => m.id);
      const cups = await periodCups(tx, ids, from, to, lateDays);
      const streaks = await currentStreaks(tx, members);

      const sorted = [...members].sort((a, b) => {
        const diff = cups.get(b.id)! - cups.get(a.id)!;
        return diff !== 0 ? diff : a.username < b.username ? -1 : a.username > b.username ? 1 : 0;
      });
      const entries: RankingEntryOut[] = [];
      sorted.forEach((m, i) => {
        const c = cups.get(m.id)!;
        const prev = entries[i - 1];
        entries.push({
          userId: m.id,
          username: m.username,
          displayName: m.displayName,
          isMe: m.id === viewerId,
          position: prev !== undefined && prev.cups === c ? prev.position : i + 1,
          cups: c,
          currentStreak: streaks.get(m.id)!,
        });
      });
      return { ranking: { period, from, to, lateDays, entries } };
    },
    { isolationLevel: 'repeatable read', accessMode: 'read only' },
  );
}
