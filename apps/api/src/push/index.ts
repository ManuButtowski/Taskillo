import type { Config } from '../config.js';
import type { Logger } from '../lib/logger.js';
import { NoopPushSender, type PushSender } from './sender.js';

export type PushConfig = Partial<Pick<Config, 'FCM_PROJECT_ID' | 'FCM_CLIENT_EMAIL' | 'FCM_PRIVATE_KEY'>>;

/** Se llama una vez al arrancar. `loadConfig` garantiza que las FCM_* van las tres o ninguna. */
export function createPushSender(config: PushConfig, logger: Logger): PushSender {
  if (!config.FCM_PROJECT_ID || !config.FCM_CLIENT_EMAIL || !config.FCM_PRIVATE_KEY) {
    logger.warn('push_disabled');
    return new NoopPushSender();
  }
  // El envío por FCM llega en T005.
  return new NoopPushSender();
}

export { NoopPushSender, type PushResult, type PushSender } from './sender.js';
