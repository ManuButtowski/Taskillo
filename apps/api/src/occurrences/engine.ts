// Motor de ocurrencias puro (data-model.md "Motor de ocurrencias", research R3 y R4).
// Sin E/S ni zonas horarias: fechas `YYYY-MM-DD` y horas `HH:MM` de reloj, con la aritmética de
// fechas sobre `Date.UTC`. La misma API vive en `apps/app/lib/domain/occurrences/engine.dart` y los
// dos lados pasan la batería `packages/contrato/casos/ocurrencias.json`.
// Quien llama pasa solo filas vivas (sin `deletedAt`) del usuario.

export type RecurrenceType = 'DAILY' | 'WEEKLY' | 'MONTHLY';
export type RangeMode = 'belongs' | 'touches';

export interface EngineTask {
  id: string;
  groupId: string | null;
  scheduledDate: string | null;
  startTime: string | null;
  durationMinutes: number | null;
  recurrenceType: RecurrenceType | null;
  recurrenceDays: number[] | null;
  recurrenceStartDate: string | null;
  recurrenceEndDate: string | null;
}

export interface EngineException {
  taskId: string;
  occurrenceDate: string;
  kind: 'SKIP' | 'MOVE';
  newDate: string | null;
  newStartTime: string | null;
  newDurationMinutes: number | null;
}

export interface EngineCompletion {
  taskId: string;
  occurrenceDate: string;
}

export interface EngineInput {
  tasks: readonly EngineTask[];
  exceptions: readonly EngineException[];
  completions: readonly EngineCompletion[];
}

/** Rango de fechas inclusive. */
export interface DateRange {
  from: string;
  to: string;
}

export interface Occurrence {
  taskId: string;
  occurrenceDate: string;
  date: string;
  startTime: string | null;
  durationMinutes: number | null;
  endDate: string | null;
  endTime: string | null;
  moved: boolean;
  done: boolean;
  groupId: string | null;
}

export interface UndatedTask {
  taskId: string;
  groupId: string | null;
  done: boolean;
}

const MS_PER_DAY = 86_400_000;
const MINUTES_PER_DAY = 1440;

/** Días desde 1970-01-01 de una fecha `YYYY-MM-DD`. */
function toDays(date: string): number {
  const y = Number(date.slice(0, 4));
  const m = Number(date.slice(5, 7));
  const d = Number(date.slice(8, 10));
  return Date.UTC(y, m - 1, d) / MS_PER_DAY;
}

function fromDays(days: number): string {
  return new Date(days * MS_PER_DAY).toISOString().slice(0, 10);
}

function toMinutes(time: string): number {
  return Number(time.slice(0, 2)) * 60 + Number(time.slice(3, 5));
}

function fromMinutes(minutes: number): string {
  return `${String(Math.floor(minutes / 60)).padStart(2, '0')}:${String(minutes % 60).padStart(2, '0')}`;
}

/** Día ISO de la semana: lunes = 1 … domingo = 7. */
function isoWeekday(days: number): number {
  const dow = new Date(days * MS_PER_DAY).getUTCDay(); // domingo = 0
  return dow === 0 ? 7 : dow;
}

function lastDayOfMonth(year: number, month: number): number {
  return new Date(Date.UTC(year, month, 0)).getUTCDate(); // día 0 del mes siguiente
}

function isOccurrenceDays(task: EngineTask, days: number): boolean {
  if (task.recurrenceType === null || task.recurrenceStartDate === null) return false;
  if (days < toDays(task.recurrenceStartDate)) return false;
  if (task.recurrenceEndDate !== null && days > toDays(task.recurrenceEndDate)) return false;
  const ruleDays = task.recurrenceDays ?? [];
  switch (task.recurrenceType) {
    case 'DAILY':
      return true;
    case 'WEEKLY':
      return ruleDays.includes(isoWeekday(days));
    case 'MONTHLY': {
      const target = ruleDays[0];
      if (target === undefined) return false;
      const date = new Date(days * MS_PER_DAY);
      const last = lastDayOfMonth(date.getUTCFullYear(), date.getUTCMonth() + 1);
      return date.getUTCDate() === Math.min(target, last);
    }
  }
}

/** ¿Es `date` una ocurrencia original de la regla de `task`? (Falso si no es recurrente.) */
export function isOccurrence(task: EngineTask, date: string): boolean {
  return isOccurrenceDays(task, toDays(date));
}

const key = (taskId: string, occurrenceDate: string) => `${taskId}:${occurrenceDate}`;

function build(
  task: EngineTask,
  occurrenceDate: string,
  date: string,
  startTime: string | null,
  durationMinutes: number | null,
  moved: boolean,
  done: boolean,
): Occurrence {
  let endDate: string | null = null;
  let endTime: string | null = null;
  if (startTime !== null && durationMinutes !== null) {
    const end = toDays(date) * MINUTES_PER_DAY + toMinutes(startTime) + durationMinutes;
    endDate = fromDays(Math.floor(end / MINUTES_PER_DAY));
    endTime = fromMinutes(end % MINUTES_PER_DAY);
  }
  return { taskId: task.id, occurrenceDate, date, startTime, durationMinutes, endDate, endTime, moved, done, groupId: task.groupId };
}

const cmp = (a: string, b: string) => (a < b ? -1 : a > b ? 1 : 0);

function compareOccurrences(a: Occurrence, b: Occurrence): number {
  return (
    cmp(a.date, b.date) ||
    (a.startTime === b.startTime ? 0 : a.startTime === null ? 1 : b.startTime === null ? -1 : cmp(a.startTime, b.startTime)) ||
    cmp(a.taskId, b.taskId) ||
    cmp(a.occurrenceDate, b.occurrenceDate)
  );
}

/**
 * Ocurrencias de las tareas en `[range.from, range.to]` (inclusive).
 * - `belongs`: la ocurrencia empieza en el rango.
 * - `touches`: además, las que empiezan el día anterior y acaban después de las 00:00 de `from`
 *   (el fin es exclusivo).
 * Orden: fecha efectiva; hora (las "sin hora" al final); `taskId`; `occurrenceDate`.
 */
export function occurrences(input: EngineInput, range: DateRange, mode: RangeMode): Occurrence[] {
  const from = toDays(range.from);
  const to = toDays(range.to);

  const exceptions = new Map<string, EngineException>();
  const movesByTask = new Map<string, EngineException[]>();
  for (const e of input.exceptions) {
    exceptions.set(key(e.taskId, e.occurrenceDate), e);
    if (e.kind === 'MOVE') {
      const list = movesByTask.get(e.taskId) ?? [];
      list.push(e);
      movesByTask.set(e.taskId, list);
    }
  }
  const completed = new Set<string>();
  const completedTasks = new Set<string>();
  for (const c of input.completions) {
    completed.add(key(c.taskId, c.occurrenceDate));
    completedTasks.add(c.taskId);
  }

  const all: Occurrence[] = [];
  for (const task of input.tasks) {
    if (task.recurrenceType === null) {
      if (task.scheduledDate === null) continue; // "Sin fecha": undated()
      all.push(
        build(task, task.scheduledDate, task.scheduledDate, task.startTime, task.startTime === null ? null : task.durationMinutes, false, completedTasks.has(task.id)),
      );
      continue;
    }
    if (task.recurrenceStartDate === null) continue;

    const candidates = new Set<number>();
    const start = Math.max(mode === 'touches' ? from - 1 : from, toDays(task.recurrenceStartDate));
    const end = task.recurrenceEndDate === null ? to : Math.min(to, toDays(task.recurrenceEndDate));
    for (let d = start; d <= end; d++) if (isOccurrenceDays(task, d)) candidates.add(d);
    for (const e of movesByTask.get(task.id) ?? []) {
      const d = toDays(e.occurrenceDate);
      if (isOccurrenceDays(task, d)) candidates.add(d);
    }

    for (const d of candidates) {
      const occurrenceDate = fromDays(d);
      const e = exceptions.get(key(task.id, occurrenceDate));
      if (e?.kind === 'SKIP') continue;
      const date = e?.newDate ?? occurrenceDate;
      const startTime = e?.newStartTime ?? task.startTime;
      const duration = startTime === null ? null : (e?.newDurationMinutes ?? task.durationMinutes);
      all.push(build(task, occurrenceDate, date, startTime, duration, e !== undefined, completed.has(key(task.id, occurrenceDate))));
    }
  }

  const fromMinute = from * MINUTES_PER_DAY;
  return all
    .filter((o) => {
      const d = toDays(o.date);
      if (d >= from && d <= to) return true;
      if (mode !== 'touches' || d !== from - 1 || o.endDate === null || o.endTime === null) return false;
      return toDays(o.endDate) * MINUTES_PER_DAY + toMinutes(o.endTime) > fromMinute;
    })
    .sort(compareOccurrences);
}

/** Tareas de la bandeja "Sin fecha" (sin fecha ni recurrencia), ordenadas por `taskId`. */
export function undated(input: EngineInput): UndatedTask[] {
  const completedTasks = new Set(input.completions.map((c) => c.taskId));
  return input.tasks
    .filter((t) => t.recurrenceType === null && t.scheduledDate === null)
    .map((t) => ({ taskId: t.id, groupId: t.groupId, done: completedTasks.has(t.id) }))
    .sort((a, b) => cmp(a.taskId, b.taskId));
}
