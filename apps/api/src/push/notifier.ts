// Aviso a los otros móviles del usuario tras un cambio (spec 006, research R11). Agrupa por
// dispositivo: como mucho un envío cada 10 s; lo que llega dentro de la ventana sale una sola vez al
// final. En memoria: la API corre en un único proceso. Ningún log lleva token, usuario ni dispositivo.
import type { Logger } from '../lib/logger.js';
import type { PushSender } from './sender.js';
import type { PushTarget, PushTargetStore } from './targets.js';

export const NOTIFY_WINDOW_MS = 10_000;

export interface PushNotifier {
  /** Avisa a los dispositivos del usuario salvo el de la familia emisora. Rechaza si no puede consultar los destinos. */
  notify(userId: string, emitterFamilyId: string): Promise<void>;
}

/** Para la app montada sin base de datos (contrato, /health). */
export const noopPushNotifier: PushNotifier = { notify: async () => {} };

interface Pending {
  userId: string;
  emitterFamilyId: string;
}

interface Window {
  /** Aviso recibido dentro de la ventana; se envía al cerrarla. */
  pending?: Pending;
}

export interface SyncNotifierDeps {
  store: PushTargetStore;
  sender: PushSender;
  logger: Logger;
  windowMs?: number;
}

const reason = (err: unknown) => (err instanceof Error ? err.name : typeof err);

export class SyncNotifier implements PushNotifier {
  private readonly windows = new Map<string, Window>();
  private readonly inflight = new Set<Promise<void>>();
  private readonly windowMs: number;

  constructor(private readonly deps: SyncNotifierDeps) {
    this.windowMs = deps.windowMs ?? NOTIFY_WINDOW_MS;
  }

  async notify(userId: string, emitterFamilyId: string): Promise<void> {
    const targets = await this.deps.store.select(userId, emitterFamilyId);
    // El reparto entre "ahora" y "al final de la ventana" es síncrono: dos avisos simultáneos no
    // pueden abrir dos ventanas del mismo dispositivo.
    await Promise.all(targets.map((target) => this.dispatch({ userId, emitterFamilyId }, target)));
  }

  /** Espera los envíos diferidos en curso (para los tests y un cierre ordenado). */
  async idle(): Promise<void> {
    while (this.inflight.size > 0) await Promise.all(this.inflight);
  }

  private dispatch(origin: Pending, target: PushTarget): Promise<void> {
    const open = this.windows.get(target.deviceId);
    if (open) {
      open.pending = origin;
      return Promise.resolve();
    }
    this.openWindow(target.deviceId);
    return this.deliver(origin.userId, target);
  }

  private openWindow(deviceId: string): void {
    this.windows.set(deviceId, {});
    setTimeout(() => this.closeWindow(deviceId), this.windowMs).unref();
  }

  private closeWindow(deviceId: string): void {
    const window = this.windows.get(deviceId);
    this.windows.delete(deviceId);
    if (!window?.pending) return;
    // La ventana siguiente se abre ya, antes de consultar: un aviso que llegue mientras tanto espera.
    this.openWindow(deviceId);
    const work = this.deliverDeferred(deviceId, window.pending).finally(() => this.inflight.delete(work));
    this.inflight.add(work);
  }

  /** Vuelve a consultar: el dispositivo pudo cerrar sesión o cambiar de token durante la ventana. */
  private async deliverDeferred(deviceId: string, origin: Pending): Promise<void> {
    let target: PushTarget | undefined;
    try {
      target = (await this.deps.store.select(origin.userId, origin.emitterFamilyId)).find((t) => t.deviceId === deviceId);
    } catch (err) {
      this.deps.logger.warn('push_notify_failed', { reason: reason(err) });
      return;
    }
    if (target) await this.deliver(origin.userId, target);
  }

  /** No lanza: un envío que falla no afecta a los demás. */
  private async deliver(userId: string, target: PushTarget): Promise<void> {
    let result;
    try {
      result = await this.deps.sender.send(target.token);
    } catch (err) {
      this.deps.logger.warn('push_send_failed', { reason: reason(err) });
      return;
    }
    if (result !== 'invalid_token') return;
    try {
      await this.deps.store.clearInvalid(userId, target.deviceId, target.token);
    } catch (err) {
      this.deps.logger.warn('push_notify_failed', { reason: reason(err) });
    }
  }
}
