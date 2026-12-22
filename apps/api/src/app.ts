import { OpenAPIHono } from '@hono/zod-openapi';
import { HTTPException } from 'hono/http-exception';
import type { ContentfulStatusCode } from 'hono/utils/http-status';
import type { Database } from './db/client.js';
import { limitBody, MAX_BODY_BYTES } from './lib/body-limit.js';
import { errorBody, validationHook } from './lib/errors.js';
import { ServiceUnavailableError } from './lib/db-unavailable.js';
import { requestLogger, type Logger } from './lib/logger.js';
import { defaultTiming, type Timing } from './lib/min-duration.js';
import { SlidingWindowLimiter } from './lib/rate-limit.js';
import type { Mailer } from './mail/mailer.js';
import { PhotoCollector } from './photos/gc.js';
import type { PhotoStorage } from './photos/storage.js';
import { noopPushNotifier, SyncNotifier, type PushNotifier } from './push/notifier.js';
import { NoopPushSender, type PushSender } from './push/sender.js';
import { dbTargetStore } from './push/targets.js';
import { authRoutes } from './routes/auth.js';
import { completionRoutes } from './routes/completions.js';
import { postRoutes } from './routes/posts.js';
import { gamificationRoutes } from './routes/gamification.js';
import { health } from './routes/health.js';
import { meRoutes } from './routes/me.js';
import { pushTokenRoutes } from './routes/push-token.js';
import { recoveryRoutes } from './routes/recovery.js';
import { sessionRoutes } from './routes/sessions.js';
import { syncRoutes } from './routes/sync.js';
import { groupPrivacyRoutes } from './routes/group-privacy.js';
import { socialRoutes } from './routes/social.js';
import { inviteRoutes } from './routes/invites.js';
import { invitePageRoutes } from './routes/invite-page.js';
import { DEFAULT_DAILY_CUP_CAP } from './cups/recompute.js';

/** Plazo por defecto de FR-019 (`RANKING_LATE_DAYS`, research R4). */
export const DEFAULT_RANKING_LATE_DAYS = 7;
import { DEFAULT_PUSH_TIMEOUTS, PushGate, type PushTimeouts } from './sync/push-gate.js';

export interface AppDeps {
  logger: Logger;
  // Opcionales para poder montar la app solo para documentar el contrato (openapi.ts) o probar
  // /health; si faltan, los manejadores de cuenta fallan con un 500.
  db?: Database;
  mailer?: Mailer;
  jwtSecret?: string;
  /** Leer la IP de X-Forwarded-For (solo con Caddy delante). */
  trustProxy?: boolean;
  /** URL pública de la API (enlace de recuperación). */
  publicBaseUrl?: string;
  /** Limitador de frecuencia; si no se da, la app crea uno propio. */
  limiter?: SlidingWindowLimiter;
  /** Reloj y suelo de tiempo de respuesta del registro (los tests inyectan un reloj falso). */
  timing?: Timing;
  /** Esperas máximas de la transacción del push (los tests las acortan). */
  syncPush?: Partial<PushTimeouts>;
  /** Emisor de avisos a Android (spec 006); sin él, `NoopPushSender`. */
  pushSender?: PushSender;
  /** Notificador tras el push; si no se da, uno real sobre `db` y `pushSender`. */
  syncNotifier?: PushNotifier;
  /** Copas máximas por día (`DAILY_CUP_CAP`, spec 007); por defecto 20. */
  dailyCupCap?: number;
  /** Días de retraso que admite el ranking entre amigos (`RANKING_LATE_DAYS`, spec 008); por defecto 7. */
  rankingLateDays?: number;
  /** Huellas SHA-256 del certificado de la app para App Links (`ANDROID_APP_LINK_SHA256`, spec 008); vacío = sin assetlinks.json. */
  androidAppLinkSha256?: string[];
  /** Almacenamiento de fotos (spec 009); sin él (o `null`), fotos desactivadas. */
  photoStorage?: PhotoStorage | null;
  /** Recolección de fotos (spec 009); por defecto una sobre `db` y `photoStorage`; `null` = sin pasadas inmediatas. */
  photoCollector?: PhotoCollector | null;
}

/** Dependencias ya resueltas que reciben los módulos de rutas. */
export interface AppContext {
  db: Database['db'];
  mailer: Mailer;
  logger: Logger;
  jwtSecret: string;
  trustProxy: boolean;
  publicBaseUrl: string;
  limiter: SlidingWindowLimiter;
  timing: Timing;
  pushGate: PushGate;
  pushTimeouts: PushTimeouts;
  /** Avisa a los otros móviles del usuario tras un push con cambios (spec 006). */
  syncNotifier: PushNotifier;
  /** Copas máximas por día y usuario (spec 007). */
  dailyCupCap: number;
  /** Plazo de FR-019: una copa cuenta para amigos si received_on - cup_date <= rankingLateDays (spec 008). */
  rankingLateDays: number;
  /** Almacenamiento de fotos (spec 009); `null` = fotos desactivadas (sin R2_*). */
  photoStorage: PhotoStorage | null;
  /** Pasada inmediata de la recolección tras un cambio que puede dejar fotos sin referencia (spec 009). */
  photoCollector: PhotoCollector | null;
}

function unavailable<T extends object>(name: string): T {
  return new Proxy({} as T, {
    get() {
      throw new Error(`${name} no está configurado en esta instancia de la app`);
    },
  });
}

export function createApp(deps: AppDeps) {
  const ctx: AppContext = {
    db: deps.db?.db ?? unavailable('db'),
    mailer: deps.mailer ?? unavailable('mailer'),
    logger: deps.logger,
    jwtSecret: deps.jwtSecret ?? '',
    trustProxy: deps.trustProxy ?? false,
    publicBaseUrl: deps.publicBaseUrl ?? 'http://localhost:3000',
    limiter: deps.limiter ?? new SlidingWindowLimiter(),
    timing: deps.timing ?? defaultTiming,
    pushGate: new PushGate(),
    pushTimeouts: { ...DEFAULT_PUSH_TIMEOUTS, ...deps.syncPush },
    dailyCupCap: deps.dailyCupCap ?? DEFAULT_DAILY_CUP_CAP,
    rankingLateDays: deps.rankingLateDays ?? DEFAULT_RANKING_LATE_DAYS,
    photoStorage: deps.photoStorage ?? null,
    photoCollector:
      deps.photoCollector !== undefined
        ? deps.photoCollector
        : deps.db && deps.photoStorage
          ? new PhotoCollector(deps.db.db, deps.photoStorage, deps.logger)
          : null,
    // Uno por app: la agrupación de avisos (10 s por dispositivo) vive en su memoria.
    syncNotifier:
      deps.syncNotifier ??
      (deps.db
        ? new SyncNotifier({
            store: dbTargetStore(deps.db.db),
            sender: deps.pushSender ?? new NoopPushSender(),
            logger: deps.logger,
          })
        : noopPushNotifier),
  };

  const app = new OpenAPIHono({ defaultHook: validationHook });
  app.openAPIRegistry.registerComponent('securitySchemes', 'bearerAuth', {
    type: 'http',
    scheme: 'bearer',
    bearerFormat: 'JWT',
  });
  app.use(requestLogger(deps.logger));
  // 64 KB para todo salvo push (su propio tope de 2 MB, routes/sync.ts) y la subida de la foto de un
  // completado (300 000 bytes, routes/completions.ts).
  app.use(limitBody(MAX_BODY_BYTES, deps.logger, true));
  app.route('/', health);
  app.route('/api/v1', authRoutes(ctx));
  app.route('/api/v1', recoveryRoutes(ctx));
  app.route('/api/v1', meRoutes(ctx));
  app.route('/api/v1', sessionRoutes(ctx));
  app.route('/api/v1', pushTokenRoutes(ctx));
  app.route('/api/v1', gamificationRoutes(ctx));
  app.route('/api/v1', syncRoutes(ctx));
  app.route('/api/v1', groupPrivacyRoutes(ctx));
  app.route('/api/v1', socialRoutes(ctx));
  app.route('/api/v1', inviteRoutes(ctx));
  app.route('/api/v1', completionRoutes(ctx));
  app.route('/api/v1', postRoutes(ctx));
  app.route('/', invitePageRoutes({ androidAppLinkSha256: deps.androidAppLinkSha256 ?? [] }));
  app.onError((err, c) => {
    // Errores del propio cliente (JSON mal formado, tipo de contenido): su estado, sin log de error.
    if (err instanceof HTTPException && err.status < 500) {
      const status = err.status as ContentfulStatusCode;
      const known: Record<number, [string, string]> = {
        400: ['invalid_json', 'El cuerpo de la petición no es un JSON válido.'],
        415: ['unsupported_media_type', 'El tipo de contenido debe ser application/json.'],
      };
      const [code, message] = known[status] ?? ['bad_request', 'Petición no válida.'];
      return c.json(errorBody(code, message), status);
    }
    if (err instanceof ServiceUnavailableError) {
      deps.logger.warn('service_unavailable', { path: c.req.path });
      return c.json(
        errorBody('service_unavailable', 'El servicio no está disponible ahora mismo. Inténtalo de nuevo en unos minutos.'),
        503,
      );
    }
    deps.logger.error('unhandled_error', { err });
    return c.json(errorBody('internal_error', 'Error interno del servidor.'), 500);
  });
  return app;
}
