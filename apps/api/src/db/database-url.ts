// Validación compartida por la API (config.ts) y las migraciones (migrate.ts): en producción la
// conexión a la base de datos debe ir cifrada. El error nunca incluye la URL (lleva la contraseña).

const SSLMODE_SEGUROS = new Set(['require', 'verify-ca', 'verify-full']);

export function assertSecureDatabaseUrl(url: string, nodeEnv: string | undefined): void {
  if (nodeEnv !== 'production') return;
  let sslmode: string | null;
  try {
    sslmode = new URL(url).searchParams.get('sslmode');
  } catch {
    throw new Error('DATABASE_URL: no es una URL válida');
  }
  if (!sslmode || !SSLMODE_SEGUROS.has(sslmode)) {
    throw new Error(
      'DATABASE_URL: en producción debe llevar sslmode=require (o verify-ca / verify-full)',
    );
  }
}
