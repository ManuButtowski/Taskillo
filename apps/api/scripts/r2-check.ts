// Comprobación manual del almacenamiento de fotos contra R2 real (spec 009, T004; research R4). Fuera de
// la CI y de los tests: `pnpm --filter api r2:check`, con las R2_* en el `.env` de la raíz.
//
// Sube un WebP de packages/contrato/casos/fotos con una clave nueva, firma una URL de lectura, la lee
// (200 y los mismos bytes), borra el objeto y comprueba que la URL ya no sirve (404 o 403). Solo
// imprime el resultado de cada paso: nunca las credenciales, la clave del objeto ni la URL firmada.
import { readFileSync } from 'node:fs';
import { loadConfig } from '../src/config.js';
import { createLogger } from '../src/lib/logger.js';
import { newPhotoKey } from '../src/photos/keys.js';
import { createPhotoStorage, PHOTO_URL_TTL_SECONDS } from '../src/photos/storage.js';

const FOTO = new URL('../../../packages/contrato/casos/fotos/simple-vp8l.webp', import.meta.url);

function step(name: string, ok: boolean, detail = ''): void {
  console.log(`${ok ? 'OK   ' : 'FALLO'} ${name}${detail ? ` (${detail})` : ''}`);
  if (!ok) process.exitCode = 1;
}

async function main(): Promise<void> {
  const config = loadConfig();
  const logger = createLogger({ level: 'warn' });
  const storage = createPhotoStorage(config, logger);
  if (!storage) {
    console.log('Fotos desactivadas: faltan las variables R2_* en el .env.');
    process.exitCode = 1;
    return;
  }
  const bytes = new Uint8Array(readFileSync(FOTO));
  const key = newPhotoKey();
  let uploaded = false;
  try {
    await storage.put(key, bytes);
    uploaded = true;
    step('subir', true, `${bytes.length} bytes`);

    const { url, expiresAt } = storage.presignGet(key, PHOTO_URL_TTL_SECONDS);
    step('firmar la URL de lectura', true, `caduca ${expiresAt.toISOString()}`);

    const read = await fetch(url);
    const body = new Uint8Array(await read.arrayBuffer());
    step('leer con la URL', read.status === 200, `HTTP ${read.status}`);
    step('mismos bytes', body.length === bytes.length && body.every((b, i) => b === bytes[i]));
    step('Content-Type image/webp', read.headers.get('content-type') === 'image/webp');

    await storage.delete(key);
    uploaded = false;
    step('borrar', true);

    const gone = await fetch(url);
    await gone.body?.cancel();
    step('la URL ya no sirve', gone.status === 404 || gone.status === 403, `HTTP ${gone.status}`);

    await storage.delete(key);
    step('borrar otra vez (idempotente)', true);
  } catch (err) {
    step('operación con R2', false, (err as Error).name);
  } finally {
    if (uploaded) await storage.delete(key).catch(() => undefined);
  }
}

await main();
