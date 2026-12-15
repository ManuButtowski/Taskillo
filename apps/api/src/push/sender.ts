// Avisos a los móviles (spec 006, research R11). Interfaz propia (principio V): el resto de la API
// no sabe que detrás está FCM.

/** `invalid_token`: ese token ya no vale y hay que olvidarlo. `error`: fallo pasajero, no se reintenta. */
export type PushResult = 'ok' | 'invalid_token' | 'error';

export interface PushSender {
  /** Avisa de que hay cambios; no lleva ningún dato (FR-009). No lanza. */
  send(token: string): Promise<PushResult>;
}

/** Sin FCM configurado no se envía nada: la app sincroniza al abrirse y cada 30 s. */
export class NoopPushSender implements PushSender {
  async send(_token: string): Promise<PushResult> {
    return 'ok';
  }
}
