// FcmPushSender (spec 006, research R11, contracts/api.md §5). Test-primero. La clave RSA se genera
// aquí y el `fetch` es falso: no sale ninguna petición a Google.
import { generateKeyPairSync } from 'node:crypto';
import { decodeProtectedHeader, importSPKI, jwtVerify } from 'jose';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { createLogger } from '../../src/lib/logger.js';
import { FcmPushSender } from '../../src/push/fcm-sender.js';
import { createPushSender } from '../../src/push/index.js';

const { privateKey, publicKey } = generateKeyPairSync('rsa', {
  modulusLength: 2048,
  privateKeyEncoding: { type: 'pkcs8', format: 'pem' },
  publicKeyEncoding: { type: 'spki', format: 'pem' },
});

const PROJECT = 'proyecto-de-test';
const EMAIL = 'avisos@proyecto-de-test.iam.gserviceaccount.com';
const TOKEN = 'dGVzdA:APA91bH-fcm_token-de-prueba';
const USER_ID = '01928f4e-7a10-7c3b-9d2e-5a6b7c8d9e0f';
const ACCESS = 'ya29.token-de-acceso-de-prueba';
const OAUTH_URL = 'https://oauth2.googleapis.com/token';
const SEND_URL = `https://fcm.googleapis.com/v1/projects/${PROJECT}/messages:send`;
const NOW = new Date('2026-12-14T10:00:00Z');

beforeEach(() => {
  vi.useFakeTimers({ toFake: ['Date', 'setTimeout', 'clearTimeout'], now: NOW });
});
afterEach(() => {
  vi.useRealTimers();
});

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } });
const oauthOk = () => json(200, { access_token: ACCESS, expires_in: 3600, token_type: 'Bearer' });
const sendOk = () => json(200, { name: `projects/${PROJECT}/messages/1` });
const fcmError = (status: number, grpcStatus: string, errorCode?: string) =>
  json(status, {
    error: {
      code: status,
      status: grpcStatus,
      // Google puede repetir en el mensaje lo que recibió: nunca debe acabar en el log.
      message: `mensaje con ${TOKEN} y ${USER_ID}`,
      ...(errorCode
        ? { details: [{ '@type': 'type.googleapis.com/google.firebase.fcm.v1.FcmError', errorCode }] }
        : {}),
    },
  });

type Handler = (init: RequestInit) => Response | Promise<Response>;

function build(handlers: { oauth?: Handler; send?: Handler } = {}) {
  const logs: string[] = [];
  const calls: { url: string; init: RequestInit }[] = [];
  const fetchFn = vi.fn(async (url: unknown, init?: RequestInit) => {
    calls.push({ url: String(url), init: init! });
    const handler =
      String(url) === OAUTH_URL ? (handlers.oauth ?? oauthOk) : (handlers.send ?? sendOk);
    return handler(init!);
  });
  const sender = new FcmPushSender(
    { projectId: PROJECT, clientEmail: EMAIL, privateKey },
    createLogger({ level: 'debug', write: (line: string) => void logs.push(line) }),
    fetchFn as unknown as typeof fetch,
  );
  const to = (url: string) => calls.filter((c) => c.url === url);
  return { sender, logs, calls, oauthCalls: () => to(OAUTH_URL), sendCalls: () => to(SEND_URL) };
}

/** Petición que solo termina si se aborta, como una conexión colgada. */
const hang: Handler = (init) =>
  new Promise<Response>((_resolve, reject) => {
    init.signal!.addEventListener('abort', () => reject(new DOMException('abortada', 'AbortError')));
  });

function expectNothingSensitive(logs: string[]) {
  const text = logs.join('\n');
  for (const secret of [TOKEN, USER_ID, ACCESS, privateKey.split('\n')[1]!, 'PRIVATE KEY', 'eyJ']) {
    expect(text).not.toContain(secret);
  }
}

describe('FcmPushSender: token OAuth', () => {
  it('pide el token con un JWT RS256 firmado con la clave: iss, scope, aud, iat y exp', async () => {
    const { sender, oauthCalls, sendCalls } = build();
    expect(await sender.send(TOKEN)).toBe('ok');

    const [oauth] = oauthCalls();
    expect(oauth!.init.method).toBe('POST');
    expect(new Headers(oauth!.init.headers).get('content-type')).toBe('application/x-www-form-urlencoded');
    const form = new URLSearchParams(String(oauth!.init.body));
    expect([...form.keys()].sort()).toEqual(['assertion', 'grant_type']);
    expect(form.get('grant_type')).toBe('urn:ietf:params:oauth:grant-type:jwt-bearer');
    const assertion = form.get('assertion')!;
    expect(decodeProtectedHeader(assertion)).toEqual({ alg: 'RS256', typ: 'JWT' });
    const { payload } = await jwtVerify(assertion, await importSPKI(publicKey, 'RS256'));
    const iat = Math.floor(NOW.getTime() / 1000);
    expect(payload).toEqual({
      iss: EMAIL,
      scope: 'https://www.googleapis.com/auth/firebase.messaging',
      aud: OAUTH_URL,
      iat,
      exp: iat + 3600,
    });
    expect(new Headers(sendCalls()[0]!.init.headers).get('authorization')).toBe(`Bearer ${ACCESS}`);
  });

  it('reutiliza el token de acceso hasta 5 minutos antes de que caduque', async () => {
    const { sender, oauthCalls, sendCalls } = build();
    await sender.send(TOKEN);
    vi.setSystemTime(NOW.getTime() + 55 * 60_000 - 1000);
    await sender.send(TOKEN);
    expect(oauthCalls()).toHaveLength(1);
    vi.setSystemTime(NOW.getTime() + 55 * 60_000);
    await sender.send(TOKEN);
    expect(oauthCalls()).toHaveLength(2);
    expect(sendCalls()).toHaveLength(3);
  });

  it('dos envíos a la vez sin token en memoria comparten la petición', async () => {
    const { sender, oauthCalls } = build();
    expect(await Promise.all([sender.send(TOKEN), sender.send(TOKEN)])).toEqual(['ok', 'ok']);
    expect(oauthCalls()).toHaveLength(1);
  });

  it.each<[string, Handler]>([
    ['un 401', () => json(401, { error: 'invalid_grant', error_description: `mala ${TOKEN}` })],
    ['una respuesta sin access_token', () => json(200, {})],
    ['un error de red', () => Promise.reject(new TypeError(`fetch failed ${privateKey}`))],
  ])('si el OAuth da %s → error, no se envía nada y el siguiente lo vuelve a pedir', async (_n, oauth) => {
    const { sender, oauthCalls, sendCalls, logs } = build({ oauth });
    expect(await sender.send(TOKEN)).toBe('error');
    expect(sendCalls()).toHaveLength(0);
    expect(await sender.send(TOKEN)).toBe('error');
    expect(oauthCalls()).toHaveLength(2);
    expect(logs.join('\n')).toContain('push_send_failed');
    expectNothingSensitive(logs);
  });

  it('un 401 de FCM al enviar vacía el token de acceso en caché y el siguiente envío pide uno nuevo', async () => {
    let sends = 0;
    const { sender, oauthCalls, sendCalls } = build({
      send: () => (++sends === 1 ? fcmError(401, 'UNAUTHENTICATED') : sendOk()),
    });
    expect(await sender.send(TOKEN)).toBe('error');
    expect(await sender.send(TOKEN)).toBe('ok');
    expect(oauthCalls()).toHaveLength(2);
    expect(sendCalls()).toHaveLength(2);
  });

  it('una clave que no es un PEM válido → error, sin imprimirla', async () => {
    const logs: string[] = [];
    const fetchFn = vi.fn();
    const sender = new FcmPushSender(
      { projectId: PROJECT, clientEmail: EMAIL, privateKey: 'esto-no-es-una-clave' },
      createLogger({ write: (line: string) => void logs.push(line) }),
      fetchFn as unknown as typeof fetch,
    );
    expect(await sender.send(TOKEN)).toBe('error');
    expect(fetchFn).not.toHaveBeenCalled();
    expect(logs.join('\n')).not.toContain('esto-no-es-una-clave');
  });
});

describe('FcmPushSender: envío', () => {
  // Guardia de FR-009: el mensaje solo dice "hay cambios". Si alguien añade un campo, falla.
  it('el cuerpo de messages:send es exactamente el de contracts/api.md §5', async () => {
    const { sender, sendCalls } = build();
    await sender.send(TOKEN);
    const [call] = sendCalls();
    expect(call!.init.method).toBe('POST');
    expect(new Headers(call!.init.headers).get('content-type')).toBe('application/json');
    expect(JSON.parse(String(call!.init.body))).toStrictEqual({
      message: {
        token: TOKEN,
        data: { type: 'sync' },
        android: { priority: 'HIGH', ttl: '86400s', collapse_key: 'sync' },
      },
    });
  });

  it.each<[string, Handler]>([
    ['404 UNREGISTERED', () => fcmError(404, 'NOT_FOUND', 'UNREGISTERED')],
    ['400 INVALID_ARGUMENT', () => fcmError(400, 'INVALID_ARGUMENT', 'INVALID_ARGUMENT')],
  ])('%s → invalid_token, con el borrado en el log y sin datos', async (_n, send) => {
    const { sender, logs } = build({ send });
    expect(await sender.send(TOKEN)).toBe('invalid_token');
    expect(logs).toHaveLength(1);
    expect(JSON.parse(logs[0]!)).toMatchObject({
      level: 'warn',
      msg: 'push_token_invalid',
      status: expect.any(Number),
      errorCode: expect.stringMatching(/^(UNREGISTERED|INVALID_ARGUMENT)$/),
    });
    expectNothingSensitive(logs);
  });

  it.each<[string, Handler]>([
    // Un proyecto mal escrito también da 404: no puede borrar los tokens de todos.
    ['404 sin UNREGISTERED', () => fcmError(404, 'NOT_FOUND')],
    ['400 de otro tipo', () => fcmError(400, 'FAILED_PRECONDITION')],
    // Sin `details[].errorCode` el 400 puede ser culpa del mensaje o de la configuración: borraría
    // los tokens de todos los móviles.
    ['400 INVALID_ARGUMENT sin details', () => fcmError(400, 'INVALID_ARGUMENT')],
    [
      '400 INVALID_ARGUMENT de un campo del mensaje (google.rpc.BadRequest)',
      () =>
        json(400, {
          error: {
            code: 400,
            status: 'INVALID_ARGUMENT',
            details: [
              {
                '@type': 'type.googleapis.com/google.rpc.BadRequest',
                fieldViolations: [{ field: 'message.android.ttl', description: TOKEN }],
              },
            ],
          },
        }),
    ],
    ['403', () => fcmError(403, 'PERMISSION_DENIED', 'SENDER_ID_MISMATCH')],
    ['429', () => fcmError(429, 'RESOURCE_EXHAUSTED', 'QUOTA_EXCEEDED')],
    ['500', () => fcmError(500, 'INTERNAL', 'INTERNAL')],
    ['503 sin JSON', () => new Response('<html>', { status: 503 })],
    ['un error de red', () => Promise.reject(new TypeError(`fetch failed ${TOKEN}`))],
  ])('%s → error, con el fallo en el log y sin datos', async (_n, send) => {
    const { sender, sendCalls, logs } = build({ send });
    expect(await sender.send(TOKEN)).toBe('error');
    expect(sendCalls()).toHaveLength(1); // no se reintenta
    expect(logs).toHaveLength(1);
    expect(JSON.parse(logs[0]!)).toMatchObject({ level: 'warn', msg: 'push_send_failed', stage: 'send' });
    expectNothingSensitive(logs);
  });

  it('el log del fallo lleva el estado y el código de FCM', async () => {
    const { sender, logs } = build({ send: () => fcmError(429, 'RESOURCE_EXHAUSTED', 'QUOTA_EXCEEDED') });
    await sender.send(TOKEN);
    expect(JSON.parse(logs[0]!)).toMatchObject({ status: 429, errorCode: 'QUOTA_EXCEEDED' });
  });

  it.each(['oauth', 'send'] as const)('%s colgado → error a los 5 s, no antes', async (stage) => {
    let started!: () => void;
    const requested = new Promise<void>((resolve) => (started = resolve));
    const { sender, logs } = build({
      [stage]: (init: RequestInit) => {
        started();
        return hang(init);
      },
    });
    let result: string | undefined;
    const done = sender.send(TOKEN).then((r) => (result = r));
    await requested;
    await vi.advanceTimersByTimeAsync(4999);
    expect(result).toBeUndefined();
    await vi.advanceTimersByTimeAsync(1);
    await done;
    expect(result).toBe('error');
    expect(JSON.parse(logs[0]!)).toMatchObject({ msg: 'push_send_failed', stage, reason: 'AbortError' });
    expectNothingSensitive(logs);
  });
});

describe('createPushSender con FCM', () => {
  it('con las tres variables devuelve FcmPushSender y no registra push_disabled', () => {
    const logs: string[] = [];
    const sender = createPushSender(
      { FCM_PROJECT_ID: PROJECT, FCM_CLIENT_EMAIL: EMAIL, FCM_PRIVATE_KEY: privateKey },
      createLogger({ write: (line: string) => void logs.push(line) }),
    );
    expect(sender).toBeInstanceOf(FcmPushSender);
    expect(logs).toHaveLength(0);
  });
});
