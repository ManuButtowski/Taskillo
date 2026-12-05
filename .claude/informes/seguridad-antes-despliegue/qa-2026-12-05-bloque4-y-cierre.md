# QA seguridad-antes-despliegue · bloque 4 y batería de cierre (T021) · 2026-12-05

**Resultado:** PASS

Commits revisados: `git log 26c9b57..HEAD` (T012a, T012b, T012 a T017). Sin secretos ni líneas de atribución en los mensajes.

## Tests ejecutados
- `pnpm typecheck`: sin errores.
- `pnpm test` (PostgreSQL :5433 y Mailpit arriba): 39 ficheros, 902 tests aprobados, 0 fallidos.
- `pnpm build`: correcto.
- `pnpm contrato`: sin diff (`git status` limpio).
- `flutter analyze`: sin problemas. `flutter test`: 924 aprobados, 0 fallidos.
- `dart run swagger_parser` y `dart run build_runner build`: sin diff.
- actionlint sobre `.github/workflows/`: sin avisos.
- `docker compose -f deploy/docker-compose.prod.yml config -q` (con `.env` vacío en carpeta temporal): válido.
- `flutter build apk --release` sin `key.properties`: falla con el mensaje claro de T017 (sin firmar con la clave de debug). `flutter build apk --debug`: correcto.

## Criterios de aceptación (bloque 4)
- [x] T012a: test del guardián de dueño sin CancelToken en `sync_engine_test.dart`; pasa y no se toca `lib/sync`.
- [x] T012b: `DB_STATEMENT_TIMEOUT_MS` vacío o 0 no se envía (`dbOptions`), con test; `DB_POOL_MAX` y el parámetro documentados en `deploy/README.md`.
- [x] T012: `PUBLIC_BASE_URL` obligatoria y https en producción; rechaza credenciales, ruta, query y hash; desarrollo conserva el defecto. Con barra final o mayúsculas en el host pasa (la URL se normaliza) y el enlace de recuperación quita las barras finales (`recovery.ts`).
- [x] T013: `assertSecureDatabaseUrl` compartida por config y `migrate.ts`; el error no incluye la URL. `sslmode` en mayúsculas se rechaza (falla del lado seguro).
- [x] T014: `SMTP_REQUIRE_TLS` (defecto true en producción, false en el resto), `requireTLS` solo con `secure=false`; tests en los tres casos y Mailpit local sigue funcionando.
- [x] T015: `mem_limit`, `cpus`, `pids_limit`, logging con rotación en API y Caddy, healthcheck. El healthcheck usa `node -e fetch(...)`, igual que el `HEALTHCHECK` del Dockerfile; `node` existe en la imagen `node:24-slim` (no hace falta curl ni wget). Puertos y redes sin cambios.
- [x] T016: `pull` y migración con `API_IMAGE` por entorno antes de tocar el `.env`; si migra mal, `set -euo pipefail` aborta y el `.env` y el contenedor quedan como estaban. El tag `v*` exige `merge-base --is-ancestor` con `origin/main` (checkout con `fetch-depth: 0`); `workflow_dispatch` y la ejecución en ramas siguen limitados a `main` por el `if` de los dos jobs.
- [x] T017: `key.properties` leído solo si se pide una tarea con "release"; `.gitignore` incluye `**/android/key.properties` y `*.jks`; plantilla sin secretos; documentado.
- [x] CI: `ci.yml` usa `NODE_ENV=test`, sin `PUBLIC_BASE_URL` ni `sslmode`, así que las validaciones de producción no se activan; el APK debug no necesita `key.properties` (comprobado en local).

## Hallazgos
1. **[medio]** `sslmode` repetido evita la validación de T013.
   - Pasos: `NODE_ENV=production` con `DATABASE_URL=postgres://u:p@h/db?sslmode=require&sslmode=disable`.
   - Esperado: rechazo. Obtenido: `assertSecureDatabaseUrl` lee el primer valor (`searchParams.get`) y lo acepta, pero `postgres.js` construye las opciones con el último (`reduce` sobre `searchParams`) y conecta con `ssl: false` (comprobado: `options.ssl === false`). Requiere un error del operador, por eso no es grave ni bloquea el cierre. Corrección sugerida: usar `getAll('sslmode')` y exigir exactamente un valor seguro. Sin test de este caso.
2. **[leve]** No hay prueba automática de que el healthcheck del compose funciona con la imagen real (se ha razonado por el Dockerfile y la sintaxis; la imagen de producción no se ha construido aquí). El puerto 3000 está fijo en el healthcheck del compose, coherente con `PORT: 3000` del mismo fichero.
3. **[leve]** Si `up --wait` falla tras una migración correcta, el `.env` ya apunta a la imagen nueva (la anterior queda en `.deploy-previous-image`). El rollback es manual, documentado en el runbook; las migraciones aplicadas no se revierten.
4. **[leve]** Los mensajes de error de config nombran la variable y el motivo, nunca el valor, para `PUBLIC_BASE_URL`, `DATABASE_URL` y `JWT_SECRET`. Los tests lo comprueban para `DATABASE_URL`; para `PUBLIC_BASE_URL` el mensaje es fijo.

## Resumen de los cuatro bloques
- Bloque 1: PASS (`qa-2026-12-04-bloque1.md`).
- Bloque 2: PASS (`qa-2026-12-05-bloque2.md`); el hallazgo medio del statement_timeout con Neon quedó resuelto en T012b.
- Bloque 3: PASS (`qa-2026-12-05-bloque3.md`); el hallazgo medio del guardián de sync quedó resuelto en T012a.
- Bloque 4: PASS (este informe).

## Deuda leve acumulada
- Bloque 1: `normalizeIp` no reconoce IPv4 mapeada en hexadecimal (`::ffff:102:304`); sin test de tiempo constante en forgot/register; refresh con token purgado da 401 sin revocar la familia (decisión aceptada); fuerza bruta distribuida por cuenta sin tope global (decisión aceptada).
- Bloque 2: `PushGate` en memoria por instancia (válido con un único proceso); `lock_timeout` 5 s y `statement_timeout` 20 s de sync fijos; sin test explícito de máximo 7 `recurrenceDays`.
- Bloque 3: `save()` no cancela el CancelToken anterior (sin fallo observable hoy); `Future.delayed(Duration.zero)` en tests de `api_client`.
- Bloque 4: los hallazgos 1 a 4 de arriba (el 1, de gravedad media, conviene corregirlo antes del primer despliegue).
- Pendientes `[MANUEL]` no bloquean el cierre del código pero sí el primer despliegue.
