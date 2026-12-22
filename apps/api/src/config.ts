import { z } from 'zod';
import { assertSecureDatabaseUrl } from './db/database-url.js';

const booleanString = z.enum(['true', 'false']).transform((v) => v === 'true');

// Marcas de los secretos de ejemplo del repo (.env.example, ci.yml): en producción no se admite ninguno.
const JWT_SECRET_DE_EJEMPLO = /ejemplo|example|cambialo|changeme/i;

const envSchema = z
  .object({
    NODE_ENV: z.enum(['development', 'test', 'production']).default('development'),
    PORT: z.coerce.number().int().min(1).max(65535).default(3000),
    // Obligatoria en producción (ver refine); en desarrollo vale el defecto local.
    PUBLIC_BASE_URL: z.url().optional(),
    TRUST_PROXY: booleanString.default(false),
    DATABASE_URL: z.string().min(1),
    DB_POOL_MAX: z.coerce.number().int().min(1).max(100).default(10),
    // Opcional: vacío o 0 = no se envía (el pooler de Neon puede rechazar el parámetro de arranque).
    DB_STATEMENT_TIMEOUT_MS: z.coerce
      .number()
      .int()
      .max(600_000)
      .refine((v) => v === 0 || v >= 100, 'debe ser 0 (sin tope) o al menos 100')
      .transform((v) => (v === 0 ? undefined : v))
      .optional(),
    TEST_DATABASE_URL: z.string().min(1).optional(),
    // Spec 007: copas máximas por día y usuario (research R1). Cambiarlo no reescribe días pasados:
    // para eso, SELECT cups_recompute_all(<tope>) (deploy/README.md).
    DAILY_CUP_CAP: z.coerce.number().int().min(1).max(1000).default(20),
    // Spec 008 (research R4, FR-019): una copa cuenta para los rankings entre amigos si el servidor
    // la recibió como mucho estos días después de su día (received_on - cup_date).
    RANKING_LATE_DAYS: z.coerce.number().int().min(0).max(60).default(7),
    // Spec 008 (research R7): huellas SHA-256 del certificado de firma de la app Android, separadas por
    // comas, para /.well-known/assetlinks.json (App Links de /invitacion). Sin ella, esa ruta da 404.
    ANDROID_APP_LINK_SHA256: z
      .string()
      .transform((v) => v.split(',').map((f) => f.trim().toUpperCase()))
      .pipe(z.array(z.string().regex(/^[0-9A-F]{2}(:[0-9A-F]{2}){31}$/, 'huella SHA-256 AA:BB:... (32 pares)')))
      .optional(),
    JWT_SECRET: z.string().min(32),
    MAIL_DRIVER: z.enum(['smtp', 'resend']).default('smtp'),
    MAIL_FROM: z.string().min(1).default('Taskillo <no-reply@devkomp.es>'),
    SMTP_HOST: z.string().default('localhost'),
    SMTP_PORT: z.coerce.number().int().min(1).max(65535).default(1025),
    SMTP_SECURE: booleanString.default(false),
    // Exigir STARTTLS cuando SMTP_SECURE=false. Defecto: true en producción, false en el resto (Mailpit).
    SMTP_REQUIRE_TLS: booleanString.optional(),
    SMTP_USER: z.string().optional(),
    SMTP_PASSWORD: z.string().optional(),
    RESEND_API_KEY: z.string().optional(),
    MAILPIT_URL: z.string().optional(),
    // Avisos a Android (FCM HTTP v1): las tres o ninguna. En un .env la clave va en una línea con \n.
    FCM_PROJECT_ID: z.string().optional(),
    FCM_CLIENT_EMAIL: z.string().optional(),
    FCM_PRIVATE_KEY: z
      .string()
      .transform((v) => v.replace(/\\n/g, '\n'))
      .optional(),
    // Fotos (spec 009, research R4): Cloudflare R2 por su API S3. Las cuatro o ninguna; sin ninguna,
    // fotos desactivadas. Los mensajes de formato no repiten el valor (son secretos).
    R2_ACCOUNT_ID: z.string().regex(/^[0-9a-f]{32}$/i, 'id de la cuenta de Cloudflare: 32 caracteres hexadecimales').optional(),
    R2_ACCESS_KEY_ID: z.string().regex(/^[A-Za-z0-9]{16,128}$/, 'id de la clave de acceso: de 16 a 128 letras y números').optional(),
    R2_SECRET_ACCESS_KEY: z.string().regex(/^[\x21-\x7e]{32,256}$/, 'clave secreta: de 32 a 256 caracteres visibles, sin espacios').optional(),
    R2_BUCKET: z
      .string()
      .regex(/^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$/, 'nombre del bucket: de 3 a 63 minúsculas, números y guiones, sin guion al principio ni al final')
      .optional(),
  })
  .superRefine((e, ctx) => {
    const names = ['R2_ACCOUNT_ID', 'R2_ACCESS_KEY_ID', 'R2_SECRET_ACCESS_KEY', 'R2_BUCKET'] as const;
    const missing = names.filter((name) => !e[name]);
    if (missing.length === 0 || missing.length === names.length) return;
    for (const name of missing) {
      ctx.addIssue({ code: 'custom', path: [name], message: 'las cuatro variables R2_* van juntas (o ninguna)' });
    }
  })
  .superRefine((e, ctx) => {
    const names = ['FCM_PROJECT_ID', 'FCM_CLIENT_EMAIL', 'FCM_PRIVATE_KEY'] as const;
    const missing = names.filter((name) => !e[name]);
    if (missing.length === names.length) return;
    for (const name of missing) {
      ctx.addIssue({ code: 'custom', path: [name], message: 'las tres variables FCM_* van juntas (o ninguna)' });
    }
  })
  .refine((e) => e.NODE_ENV !== 'production' || !JWT_SECRET_DE_EJEMPLO.test(e.JWT_SECRET), {
    path: ['JWT_SECRET'],
    message: 'es un valor de ejemplo de .env.example; genera uno real (openssl rand -base64 48)',
  })
  .superRefine((e, ctx) => {
    try {
      assertSecureDatabaseUrl(e.DATABASE_URL, e.NODE_ENV);
    } catch (err) {
      const message = (err as Error).message.replace(/^DATABASE_URL: /, '');
      ctx.addIssue({ code: 'custom', path: ['DATABASE_URL'], message });
    }
  })
  .superRefine((e, ctx) => {
    if (e.NODE_ENV !== 'production') return;
    const fallo = (message: string) =>
      ctx.addIssue({ code: 'custom', path: ['PUBLIC_BASE_URL'], message });
    if (!e.PUBLIC_BASE_URL) return fallo('obligatoria en producción (https://tu-dominio)');
    // Los enlaces de los correos salen de aquí: solo origen https, sin credenciales ni ruta.
    const u = new URL(e.PUBLIC_BASE_URL);
    if (u.protocol !== 'https:') return fallo('en producción debe usar https');
    if (u.username || u.password || u.search || u.hash || u.pathname !== '/') {
      return fallo('debe ser solo el origen (https://dominio), sin credenciales, ruta ni parámetros');
    }
  })
  .refine((e) => e.MAIL_DRIVER !== 'resend' || !!e.RESEND_API_KEY, {
    path: ['RESEND_API_KEY'],
    message: 'obligatoria con MAIL_DRIVER=resend',
  });

export type Config = Omit<z.infer<typeof envSchema>, 'PUBLIC_BASE_URL' | 'SMTP_REQUIRE_TLS' | 'ANDROID_APP_LINK_SHA256'> & {
  PUBLIC_BASE_URL: string;
  ANDROID_APP_LINK_SHA256: string[];
  SMTP_REQUIRE_TLS: boolean;
};

const BASE_URL_LOCAL = 'http://localhost:3000';

/**
 * Valida las variables de entorno. Si falla, el mensaje nombra las variables
 * erróneas pero nunca sus valores (podrían ser secretos).
 */
export function loadConfig(env: Record<string, string | undefined> = process.env): Config {
  // Una variable vacía (p. ej. `SMTP_USER=` en .env) cuenta como ausente.
  const cleaned = Object.fromEntries(
    Object.entries(env).filter(([, v]) => v !== undefined && v !== ''),
  );
  const result = envSchema.safeParse(cleaned);
  if (!result.success) {
    const detalle = result.error.issues
      .map((i) => `${i.path.join('.') || '(general)'}: ${i.message}`)
      .join('; ');
    throw new Error(`Configuración de entorno no válida: ${detalle}`);
  }
  const d = result.data;
  return {
    ...d,
    PUBLIC_BASE_URL: d.PUBLIC_BASE_URL ?? BASE_URL_LOCAL,
    ANDROID_APP_LINK_SHA256: d.ANDROID_APP_LINK_SHA256 ?? [],
    SMTP_REQUIRE_TLS: d.SMTP_REQUIRE_TLS ?? d.NODE_ENV === 'production',
  };
}
