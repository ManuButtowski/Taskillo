// Servicio push (research R5 y R6). Pendiente de implementar (T004, segundo commit).
import type { Database } from '../db/client.js';
import type { PushResultValue, SyncOpName } from './schemas.js';

/**
 * Cambio tal como llega al servicio. El campo de la entidad (`taskGroup`...) viaja sin validar:
 * el servicio lo valida con el `inputSchema` del registro para que una fila inválida dé
 * `rejected` en su resultado y no tumbe el lote.
 */
export interface PushChangeInput {
  changeId: string;
  entity: string;
  op: SyncOpName;
  id: string;
  baseVersion: number | null;
  [entityField: string]: unknown;
}

export async function pushChanges(
  _db: Database['db'],
  _userId: string,
  _changes: readonly PushChangeInput[],
): Promise<PushResultValue[]> {
  throw new Error('pushChanges: no implementado');
}
