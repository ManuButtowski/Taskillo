// Almacenamiento de fotos (spec 009, research R4; principio V): interfaz propia y fábrica desde la
// configuración. Cambiar de proveedor no toca el resto. Sin las variables R2_* las fotos quedan
// desactivadas (`null`): la API arranca igual, la subida responde 503 y `photosEnabled` es false.
import type { Config } from '../config.js';
import type { Logger } from '../lib/logger.js';
import { S3PhotoStorage, type S3StorageDeps } from './s3-storage.js';

/** Validez de la URL de lectura de una foto (supuesto de la spec). */
export const PHOTO_URL_TTL_SECONDS = 300;
export const PHOTO_CONTENT_TYPE = 'image/webp';
export const PHOTO_CACHE_CONTROL = 'private, no-store';

export interface PresignedGet {
  url: string;
  expiresAt: Date;
}

export interface PhotoStorage {
  /** Guarda el objeto (bytes ya validados y saneados) con `image/webp` y `private, no-store`. */
  put(key: string, bytes: Uint8Array): Promise<void>;
  /** Borra el objeto; idempotente (borrar uno que no existe no es un error). */
  delete(key: string): Promise<void>;
  /** URL de lectura firmada; cálculo local, sin llamar al proveedor. */
  presignGet(key: string, ttlSeconds: number): PresignedGet;
}

/**
 * Fallo del almacenamiento. El mensaje es fijo y no lleva causa: nunca la URL firmada, las cabeceras
 * ni la respuesta del proveedor (acabarían en un log; test/photos/logs.test.ts).
 */
export class PhotoStorageError extends Error {
  readonly op: 'put' | 'delete';
  readonly status: number | null;
  constructor(op: 'put' | 'delete', status: number | null) {
    super(`photo_storage_${op}_failed`);
    this.name = 'PhotoStorageError';
    this.op = op;
    this.status = status;
  }
}

export type PhotoStorageConfig = Partial<Pick<Config, 'R2_ACCOUNT_ID' | 'R2_ACCESS_KEY_ID' | 'R2_SECRET_ACCESS_KEY' | 'R2_BUCKET'>>;

/** Se llama una vez al arrancar. `loadConfig` garantiza que las R2_* van las cuatro o ninguna. */
export function createPhotoStorage(config: PhotoStorageConfig, logger: Logger, deps: S3StorageDeps = {}): PhotoStorage | null {
  if (!config.R2_ACCOUNT_ID || !config.R2_ACCESS_KEY_ID || !config.R2_SECRET_ACCESS_KEY || !config.R2_BUCKET) {
    logger.warn('photos_disabled');
    return null;
  }
  return new S3PhotoStorage(
    {
      accountId: config.R2_ACCOUNT_ID,
      accessKeyId: config.R2_ACCESS_KEY_ID,
      secretAccessKey: config.R2_SECRET_ACCESS_KEY,
      bucket: config.R2_BUCKET,
    },
    logger,
    deps,
  );
}
