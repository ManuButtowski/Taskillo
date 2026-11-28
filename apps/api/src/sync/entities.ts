// Registro de entidades sincronizables (plan.md, data-model.md "Cómo añadir una entidad").
// push.ts, pull.ts y la purga recorren este registro: la 003 solo añade entradas (FR-012).
import type { AnyPgTable } from 'drizzle-orm/pg-core';
import { taskGroups } from '../db/schema.js';
import type { SqlExecutor } from './lock.js';
import { TaskGroupInput, type SyncEntityName, type TaskGroupInputValue, type TaskGroupRowValue } from './schemas.js';
import type { z } from '@hono/zod-openapi';

/** `tombstone`: una fila borrada no vuelve a vivir. `revive`: una edición posterior la revive. */
export type DeletionPolicy = 'tombstone' | 'revive';

/** Valores de columna que escribe la API (nunca version, server_seq ni marcas de tiempo). */
export type EntityValues = Record<string, unknown>;

export interface SyncEntityDef<Row = unknown, Input = unknown, Db = Record<string, unknown>> {
  /** Nombre de la entidad en `SyncEntity` y en `PushChange.entity`. */
  readonly name: SyncEntityName;
  /** Clave del array en `PullResponse`. */
  readonly pullKey: string;
  /** Campo de `PushChange` / `PushResult` que lleva la fila. */
  readonly pushField: string;
  readonly table: AnyPgTable;
  /** Esquema del campo de entrada del `push`. */
  readonly inputSchema: z.ZodType<Input>;
  readonly policy: DeletionPolicy;
  /** Fila de la BD → fila de la API (fechas en ISO, `serverSeq` como número). */
  toRow(db: Db): Row;
  /** Entrada normalizada → columnas a escribir (el `user_id` lo pone el servicio, del token). */
  toValues(input: Input): EntityValues;
  /** ¿La fila de la BD ya tiene este contenido? Si sí, el cambio es `unchanged` y no se escribe. */
  sameContent(db: Db, input: Input): boolean;
  /** Validación opcional contra la BD (referencias a otras filas del usuario). */
  validate?(tx: SqlExecutor, userId: string, input: Input): Promise<{ code: string; message: string } | null>;
}

type TaskGroupDb = typeof taskGroups.$inferSelect;

const taskGroupDef: SyncEntityDef<TaskGroupRowValue, TaskGroupInputValue, TaskGroupDb> = {
  name: 'taskGroup',
  pullKey: 'taskGroups',
  pushField: 'taskGroup',
  table: taskGroups,
  inputSchema: TaskGroupInput,
  policy: 'tombstone',
  toRow: (r) => ({
    id: r.id,
    name: r.name,
    colorHex: r.colorHex,
    icon: r.icon,
    sortOrder: r.sortOrder,
    createdAt: r.createdAt.toISOString(),
    updatedAt: r.updatedAt.toISOString(),
    deletedAt: r.deletedAt ? r.deletedAt.toISOString() : null,
    version: r.version,
    serverSeq: Number(r.serverSeq),
  }),
  toValues: (i) => ({ name: i.name, colorHex: i.colorHex, icon: i.icon, sortOrder: i.sortOrder }),
  sameContent: (r, i) =>
    r.name === i.name && r.colorHex === i.colorHex && r.icon === i.icon && r.sortOrder === i.sortOrder,
};

/** Registro de la 002: solo `taskGroup`. */
export const SYNC_ENTITY_REGISTRY: readonly SyncEntityDef<any, any, any>[] = [taskGroupDef];

export function getSyncEntity(name: string): SyncEntityDef<any, any, any> | undefined {
  return SYNC_ENTITY_REGISTRY.find((e) => e.name === name);
}
