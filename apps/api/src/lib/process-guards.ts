// Red de seguridad del proceso (T008): una promesa rechazada o una excepción sin capturar dejan el
// proceso en un estado desconocido. Se registra (sin datos del usuario) y se cierra de forma
// ordenada; si el cierre no acaba a tiempo, se fuerza la salida y el orquestador lo reinicia.
import type { Logger } from './logger.js';

export interface ProcessGuardsOptions {
  proc: { on(event: string, fn: (...args: any[]) => void): unknown; off(event: string, fn: (...args: any[]) => void): unknown };
  logger: Logger;
  /** Cierre ordenado (parar mantenimiento, cerrar servidor y pool). */
  shutdown: (exitCode: number) => void;
  /** Salida inmediata si el cierre ordenado no termina en `graceMs`. */
  forceExit: (exitCode: number) => void;
  graceMs?: number;
  setTimer?: (fn: () => void, ms: number) => NodeJS.Timeout;
}

/** Instala los manejadores; devuelve una función que los quita. */
export function installProcessGuards(opts: ProcessGuardsOptions): () => void {
  const { proc, logger, shutdown, forceExit, graceMs = 10_000, setTimer = setTimeout } = opts;
  let closing = false;

  const handle = (event: string) => (reason: unknown) => {
    // Solo la clase, los códigos y la pila de un Error (`summarizeError`); cualquier otra razón se
    // describe por su tipo: el mensaje o el valor pueden llevar datos de usuarios.
    logger.error(event, reason instanceof Error ? { err: reason } : { reasonType: typeof reason });
    if (closing) return;
    closing = true;
    setTimer(() => forceExit(1), graceMs).unref();
    shutdown(1);
  };

  const onRejection = handle('unhandledRejection');
  const onException = handle('uncaughtException');
  proc.on('unhandledRejection', onRejection);
  proc.on('uncaughtException', onException);
  return () => {
    proc.off('unhandledRejection', onRejection);
    proc.off('uncaughtException', onException);
  };
}
