// Un solo POST /sync/push en vuelo por usuario (spec seguridad-antes-despliegue, T007).
// Semáforo en memoria: la API es un único proceso (sin Redis, presupuesto 0 €). Sin él, 60 pushes
// por minuto de una cuenta podrían quedarse esperando el cerrojo del usuario y agotar el pool.

export class PushGate {
  private readonly inFlight = new Set<string>();

  /** Toma el turno del usuario; `null` si ya hay un push en vuelo. `release` es idempotente. */
  tryAcquire(userId: string): { release: () => void } | null {
    if (this.inFlight.has(userId)) return null;
    this.inFlight.add(userId);
    let released = false;
    return {
      release: () => {
        if (released) return;
        released = true;
        this.inFlight.delete(userId);
      },
    };
  }
}

/** Esperas máximas dentro de la transacción del push. */
export interface PushTimeouts {
  /** Máximo esperando el cerrojo del usuario o una fila (`lock_timeout`). */
  lockTimeoutMs: number;
  /** Máximo por sentencia (`statement_timeout`). */
  statementTimeoutMs: number;
}

export const DEFAULT_PUSH_TIMEOUTS: PushTimeouts = { lockTimeoutMs: 5_000, statementTimeoutMs: 20_000 };

/** `true` si el error (o su causa) es de PostgreSQL por `lock_timeout` (55P03) o `statement_timeout` (57014). */
export function isPushTimeout(err: unknown): boolean {
  for (let e: unknown = err, depth = 0; e && depth < 5; e = (e as { cause?: unknown }).cause, depth++) {
    const code = (e as { code?: unknown }).code;
    if (code === '55P03' || code === '57014') return true;
  }
  return false;
}
