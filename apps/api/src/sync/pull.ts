// Servicio pull (research R7). Esqueleto con las firmas para los tests de T005 (test-primero).
import type { Database } from '../db/client.js';
import type { PullResponseValue } from './schemas.js';

export const DEFAULT_PULL_LIMIT = 500;
export const MAX_PULL_LIMIT = 1000;

/** El cursor ya no sirve (purga posterior o base restaurada). La API responde 410. */
export class ResyncRequiredError extends Error {
  readonly code = 'resync_required';
  constructor() {
    super('El cursor ya no es válido: hay que descargar todo desde 0');
    this.name = 'ResyncRequiredError';
  }
}

export interface PullAuth {
  userId: string;
  familyId: string;
}

export interface PullOptions {
  since?: number;
  limit?: number;
}

export async function pullChanges(
  _db: Database['db'],
  _auth: PullAuth,
  _options: PullOptions = {},
): Promise<PullResponseValue> {
  throw new Error('pullChanges: sin implementar');
}
