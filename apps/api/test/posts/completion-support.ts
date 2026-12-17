// Apoyo de los tests de las rutas de mi completado (spec 009, T006 y T007): cuentas, grupos, tareas y
// completados creados por el push real, y lecturas de la base para comprobar lo que quedó.
import { v7 as uuidv7 } from 'uuid';
import { expect } from 'vitest';
import type { Database } from '../../src/db/client.js';
import { completionId } from '../../src/sync/ids.js';
import type { Account } from '../support/accounts.js';
import type { TestApp } from '../support/app.js';
import { bearer, getJson, postJson } from '../support/http.js';

export interface CompletionRow {
  id: string;
  taskId: string;
  comment: string | null;
  publishedAt: string | null;
  postId: string | null;
  hasPhoto: boolean;
  deletedAt: string | null;
  version: number;
  serverSeq: number;
}

export const DAILY = {
  title: 'Correr',
  notes: null,
  scheduledDate: null,
  startTime: null,
  durationMinutes: null,
  alarmOffsetMinutes: null,
  alarmTime: null,
  recurrenceType: 'DAILY',
  recurrenceDays: null,
  recurrenceStartDate: '2020-01-01',
  recurrenceEndDate: null,
};

export const occ = (n: number) => new Date(Date.UTC(2026, 0, 1) + n * 86_400_000).toISOString().slice(0, 10);

export function up(entity: string, id: string, payload: unknown, baseVersion: number | null = null) {
  return { changeId: uuidv7(), entity, op: 'upsert', id, baseVersion, [entity]: payload };
}
export function del(entity: string, id: string, baseVersion: number | null = 1) {
  return { changeId: uuidv7(), entity, op: 'delete', id, baseVersion };
}

export async function push(t: TestApp, who: Account, changes: unknown[]) {
  const res = await postJson(t.app, '/sync/push', { changes }, bearer(who.accessToken));
  const text = await res.text();
  expect(res.status, text).toBe(200);
  return (JSON.parse(text) as { results: { status: string; taskCompletion?: CompletionRow }[] }).results;
}

export async function pull(t: TestApp, who: Account, since = 0) {
  const res = await getJson(t.app, `/sync/pull?since=${since}`, bearer(who.accessToken));
  expect(res.status).toBe(200);
  return (await res.json()) as { taskCompletions: CompletionRow[]; cursor: number };
}

/** Grupo de `who`; la visibilidad se pone por SQL (el push nunca la cambia). */
export async function seedGroup(t: TestApp, sql: Database['client'], who: Account, visible = true): Promise<string> {
  const id = uuidv7();
  const [r] = await push(t, who, [up('taskGroup', id, { name: 'Deporte', colorHex: '#22C55E', icon: null, sortOrder: 0 })]);
  expect(r!.status).toBe('applied');
  await sql`UPDATE task_groups SET is_visible_to_friends = ${visible} WHERE id = ${id}`;
  return id;
}

export async function seedTask(t: TestApp, who: Account, groupId: string | null): Promise<string> {
  const id = uuidv7();
  const [r] = await push(t, who, [up('task', id, { ...DAILY, groupId })]);
  expect(r!.status).toBe('applied');
  return id;
}

/** Completa la ocurrencia `n` de la tarea y devuelve su fila. */
export async function complete(t: TestApp, who: Account, taskId: string, n: number, extra: Record<string, unknown> = {}): Promise<CompletionRow> {
  const id = completionId(taskId, occ(n));
  const [r] = await push(t, who, [
    up('taskCompletion', id, { taskId, occurrenceDate: occ(n), completedAt: `${occ(n)}T08:00:00.000Z`, ...extra }),
  ]);
  expect(r!.status).toBe('applied');
  return r!.taskCompletion!;
}

export async function dbCompletion(sql: Database['client'], id: string) {
  const [row] = await sql<
    { comment: string | null; published_at: Date | null; post_id: string | null; photo_key: string | null; version: number; server_seq: string; deleted: boolean }[]
  >`SELECT comment, published_at, post_id, photo_key, version, server_seq, deleted_at IS NOT NULL AS deleted FROM task_completions WHERE id = ${id}`;
  return row;
}

export async function photoObjects(sql: Database['client']) {
  return sql<{ key: string; owner_id: string | null; byte_size: number; linked: boolean; upload_failed: boolean }[]>`
    SELECT key, owner_id, byte_size, linked_at IS NOT NULL AS linked, upload_failed FROM photo_objects ORDER BY created_at, key`;
}
