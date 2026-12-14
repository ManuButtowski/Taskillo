import type { Config } from '../config.js';
import type { Logger } from '../lib/logger.js';
import { FcmPushSender } from './fcm-sender.js';
import { NoopPushSender, type PushSender } from './sender.js';

export type PushConfig = Partial<Pick<Config, 'FCM_PROJECT_ID' | 'FCM_CLIENT_EMAIL' | 'FCM_PRIVATE_KEY'>>;

/** Se llama una vez al arrancar. `loadConfig` garantiza que las FCM_* van las tres o ninguna. */
export function createPushSender(config: PushConfig, logger: Logger): PushSender {
  if (!config.FCM_PROJECT_ID || !config.FCM_CLIENT_EMAIL || !config.FCM_PRIVATE_KEY) {
    logger.warn('push_disabled');
    return new NoopPushSender();
  }
  return new FcmPushSender(
    { projectId: config.FCM_PROJECT_ID, clientEmail: config.FCM_CLIENT_EMAIL, privateKey: config.FCM_PRIVATE_KEY },
    logger,
  );
}

export { NoopPushSender, type PushResult, type PushSender } from './sender.js';
