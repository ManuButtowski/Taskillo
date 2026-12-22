import { serve } from '@hono/node-server';
import { createApp } from './app.js';
import { loadConfig } from './config.js';
import { createDb, dbOptions } from './db/client.js';
import { installProcessGuards } from './lib/process-guards.js';
import { createLogger } from './lib/logger.js';
import { schedulePrune, SlidingWindowLimiter } from './lib/rate-limit.js';
import { createMailer } from './mail/index.js';
import { PhotoCollector } from './photos/gc.js';
import { createPhotoStorage } from './photos/storage.js';
import { createPushSender } from './push/index.js';
import { scheduleSyncMaintenance } from './sync/maintenance.js';

const config = loadConfig();
const logger = createLogger({ level: config.NODE_ENV === 'production' ? 'info' : 'debug' });
const database = createDb(config.DATABASE_URL, dbOptions(config));
const limiter = new SlidingWindowLimiter();
// Purga periódica del limitador; el timer no impide cerrar el proceso.
schedulePrune(limiter);
// La única instancia del emisor. Sin FCM_* avisa aquí, una vez, de que no habrá avisos a los móviles.
const pushSender = createPushSender(config, logger);
// Spec 009: sin R2_* avisa aquí, una vez (photos_disabled), y las fotos quedan desactivadas.
const photoStorage = createPhotoStorage(config, logger);
// Recolección de fotos: pasadas inmediatas desde las rutas y un barrido cada 10 minutos.
const photoCollector = photoStorage ? new PhotoCollector(database.db, photoStorage, logger) : null;

const app = createApp({
  logger,
  db: database,
  mailer: createMailer(config),
  jwtSecret: config.JWT_SECRET,
  trustProxy: config.TRUST_PROXY,
  publicBaseUrl: config.PUBLIC_BASE_URL,
  limiter,
  pushSender,
  dailyCupCap: config.DAILY_CUP_CAP,
  rankingLateDays: config.RANKING_LATE_DAYS,
  androidAppLinkSha256: config.ANDROID_APP_LINK_SHA256,
  photoStorage,
  photoCollector,
});

const server = serve({ fetch: app.fetch, port: config.PORT }, (info) => {
  logger.info('listening', { port: info.port });
});

const stopMaintenance = scheduleSyncMaintenance(database.db, logger);
const stopPhotoGc = photoCollector?.schedule() ?? (() => {});

const shutdown = (exitCode = 0) => {
  stopMaintenance();
  stopPhotoGc();
  server.close(() => {
    void database.client.end().finally(() => process.exit(exitCode));
  });
};
process.on('SIGTERM', () => shutdown());
process.on('SIGINT', () => shutdown());
installProcessGuards({ proc: process, logger, shutdown, forceExit: (code) => process.exit(code) });
