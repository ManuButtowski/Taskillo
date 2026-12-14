// Fábrica de avisos (spec 006, research R11): sin FCM_* no se avisa y se dice una vez al arrancar.
import { describe, expect, it } from 'vitest';
import { createLogger } from '../../src/lib/logger.js';
import { createPushSender } from '../../src/push/index.js';
import { NoopPushSender } from '../../src/push/sender.js';

function spy() {
  const logs: string[] = [];
  return { logs, logger: createLogger({ write: (line: string) => void logs.push(line) }) };
}

describe('createPushSender', () => {
  it('sin FCM_* devuelve NoopPushSender y registra push_disabled una sola vez', async () => {
    const { logs, logger } = spy();
    const sender = createPushSender({}, logger);
    expect(sender).toBeInstanceOf(NoopPushSender);
    await sender.send('un-token');
    await sender.send('otro-token');
    expect(logs).toHaveLength(1);
    expect(JSON.parse(logs[0]!)).toMatchObject({ level: 'warn', msg: 'push_disabled' });
  });
});
