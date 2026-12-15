// Envío por FCM HTTP v1 (spec 006, research R11). Sin firebase-admin: el token OAuth de la cuenta de
// servicio se firma con `jose`. En el log nunca van el token del dispositivo, la clave ni mensajes de
// error (podrían repetir lo enviado): solo la fase, el estado HTTP y el código.
import { importPKCS8, SignJWT } from 'jose';
import type { Logger } from '../lib/logger.js';
import type { PushResult, PushSender } from './sender.js';

const OAUTH_URL = 'https://oauth2.googleapis.com/token';
const SCOPE = 'https://www.googleapis.com/auth/firebase.messaging';
const JWT_TTL_SECONDS = 3600;
/** El token de acceso se renueva este rato antes de que caduque. */
const RENEW_BEFORE_MS = 5 * 60_000;
const TIMEOUT_MS = 5000;

export interface FcmCredentials {
  projectId: string;
  clientEmail: string;
  /** PEM PKCS#8 con saltos de línea reales. */
  privateKey: string;
}

interface HttpResult {
  status: number;
  ok: boolean;
  body: unknown;
}

class OauthError extends Error {
  constructor(readonly status: number) {
    super('oauth');
  }
}

export class FcmPushSender implements PushSender {
  private cached: { value: string; renewAt: number } | undefined;
  private pending: Promise<string> | undefined;

  constructor(
    private readonly credentials: FcmCredentials,
    private readonly logger: Logger,
    private readonly fetchFn: typeof fetch = fetch,
  ) {}

  async send(token: string): Promise<PushResult> {
    let stage: 'oauth' | 'send' = 'oauth';
    try {
      const accessToken = await this.accessToken();
      stage = 'send';
      const res = await this.post(
        `https://fcm.googleapis.com/v1/projects/${encodeURIComponent(this.credentials.projectId)}/messages:send`,
        { Authorization: `Bearer ${accessToken}`, 'Content-Type': 'application/json' },
        // FR-009: solo "hay cambios". Ni títulos, ni ids, ni usuario.
        JSON.stringify({
          message: {
            token,
            data: { type: 'sync' },
            android: { priority: 'HIGH', ttl: '86400s', collapse_key: 'sync' },
          },
        }),
      );
      if (res.ok) return 'ok';
      // Solo `details[].errorCode` de FCM invalida el token: un proyecto mal escrito también da 404, y
      // un 400 del mensaje o de la configuración solo trae el estado gRPC y borraría todos los tokens.
      const { fcmCode, grpcStatus } = fcmError(res.body);
      if (
        (res.status === 404 && fcmCode === 'UNREGISTERED') ||
        (res.status === 400 && fcmCode === 'INVALID_ARGUMENT')
      ) {
        this.logger.warn('push_token_invalid', { status: res.status, errorCode: fcmCode });
        return 'invalid_token';
      }
      // 401: el token de acceso en caché ya no vale (revocado o caducado antes de tiempo).
      if (res.status === 401) this.cached = undefined;
      this.logger.warn('push_send_failed', { stage, status: res.status, errorCode: fcmCode ?? grpcStatus });
    } catch (err) {
      this.logger.warn('push_send_failed', {
        stage,
        ...(err instanceof OauthError ? { status: err.status } : { reason: (err as Error)?.name }),
      });
    }
    return 'error';
  }

  private async accessToken(): Promise<string> {
    if (this.cached && Date.now() < this.cached.renewAt) return this.cached.value;
    this.pending ??= this.requestAccessToken().finally(() => {
      this.pending = undefined;
    });
    return this.pending;
  }

  private async requestAccessToken(): Promise<string> {
    const { clientEmail, privateKey } = this.credentials;
    const now = Math.floor(Date.now() / 1000);
    const assertion = await new SignJWT({ scope: SCOPE })
      .setProtectedHeader({ alg: 'RS256', typ: 'JWT' })
      .setIssuer(clientEmail)
      .setAudience(OAUTH_URL)
      .setIssuedAt(now)
      .setExpirationTime(now + JWT_TTL_SECONDS)
      .sign(await importPKCS8(privateKey, 'RS256'));
    const res = await this.post(
      OAUTH_URL,
      { 'Content-Type': 'application/x-www-form-urlencoded' },
      new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion }).toString(),
    );
    const body = res.body as { access_token?: unknown; expires_in?: unknown } | null;
    if (!res.ok || typeof body?.access_token !== 'string') throw new OauthError(res.status);
    const expiresIn = typeof body.expires_in === 'number' ? body.expires_in : JWT_TTL_SECONDS;
    this.cached = { value: body.access_token, renewAt: now * 1000 + expiresIn * 1000 - RENEW_BEFORE_MS };
    return body.access_token;
  }

  /** POST con tope de 5 s para la respuesta entera; un cuerpo que no sea JSON queda en `null`. */
  private async post(url: string, headers: Record<string, string>, body: string): Promise<HttpResult> {
    const abort = new AbortController();
    const timer = setTimeout(() => abort.abort(), TIMEOUT_MS);
    try {
      const res = await this.fetchFn(url, { method: 'POST', headers, body, signal: abort.signal });
      return { status: res.status, ok: res.ok, body: await res.json().catch(() => null) };
    } finally {
      clearTimeout(timer);
    }
  }
}

/** Código de FCM (`details[].errorCode`) y estado gRPC del error, cada uno solo si parece un código. */
function fcmError(body: unknown): { fcmCode?: string; grpcStatus?: string } {
  const error = (body as { error?: { status?: unknown; details?: unknown } } | null)?.error;
  const details = Array.isArray(error?.details) ? (error.details as { errorCode?: unknown }[]) : [];
  const asCode = (v: unknown) => (typeof v === 'string' && /^[A-Z_]{1,64}$/.test(v) ? v : undefined);
  return {
    fcmCode: asCode(details.find((d) => typeof d?.errorCode === 'string')?.errorCode),
    grpcStatus: asCode(error?.status),
  };
}
