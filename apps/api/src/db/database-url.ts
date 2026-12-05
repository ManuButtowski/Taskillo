// Validación compartida por la API (config.ts) y las migraciones (migrate.ts): en producción la
// conexión a la base de datos debe ir cifrada. El error nunca incluye la URL (lleva la contraseña).

const SSLMODE_SEGUROS = new Set(['require', 'verify-ca', 'verify-full']);

export function assertSecureDatabaseUrl(url: string, nodeEnv: string | undefined): void {
  if (nodeEnv !== 'production') return;
  let valores: string[];
  try {
    valores = new URL(url).searchParams.getAll('sslmode');
  } catch {
    throw new Error('DATABASE_URL: no es una URL válida');
  }
  // Un solo sslmode: si se repite, postgres.js usa el último y podría desactivar el cifrado.
  const sslmode = valores.length === 1 ? valores[0] : undefined;
  if (!sslmode || !SSLMODE_SEGUROS.has(sslmode)) {
    throw new Error(
      'DATABASE_URL: en producción debe llevar un único sslmode=require (o verify-ca / verify-full)',
    );
  }
}
