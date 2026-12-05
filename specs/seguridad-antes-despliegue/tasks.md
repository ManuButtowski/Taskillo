# Tasks: Seguridad antes del primer despliegue

**Input**: `spec.md` de esta carpeta, `.claude/informes/seguridad/auditoria-completa-2026-12-04.md` y
`.claude/informes/seguridad-antes-despliegue/decisiones.md`.

**Formato**: `- [ ] Txxx (Hn) Descripción`. Una tarea, sus tests y un commit. **Tests primero** (principio
VII): el test se ve fallar antes del arreglo. `[MANUEL]` = necesita a Manuel en persona; guion en
`quickstart.md`. No hay tareas `[OPUS]`: ninguna rediseña la sincronización (T007 solo añade un límite
de concurrencia delante del push, sin cambiar su semántica; si el Desarrollador ve que exige tocarla,
parar y avisar al Director). QA revisa al acabar cada bloque; bloques en orden.

**Reglas comunes**: cada variable de entorno nueva se añade a `.env.example` (y a
`deploy/README.md` si es de producción) en la misma tarea. No se toca `apps/api/src/db/schema.ts` ni
migraciones. El único cambio de contrato es T006 (`pnpm contrato` + `dart run swagger_parser` y subir
ambos resultados). Los límites nuevos no deben dejar claves con datos personales en logs.

## Bloque 1 — Límites de abuso en la API (hallazgos 1 y 3, pendientes 6 y 7)

- [x] T001 (H1) Login: contar solo los fallos de credenciales. En `apps/api/src/lib/rate-limit.ts` y `apps/api/src/routes/auth.ts`, `login:email` pasa a patrón `peek` y se registra tras el fallo (como `changePasswordFailures`), con clave correo+IP o umbral mayor; el límite por IP sigue de freno principal. Tests en `apps/api/test/`: 5 fallos desde la IP A no dan 429 a un login correcto desde la IP B; 5 fallos desde la misma IP sí dan 429; un login correcto no gasta cupo.
- [x] T002 (H1) Forgot y register: limitar solo el envío del correo y responder siempre 202 con el mismo cuerpo (`routes/recovery.ts`, `routes/auth.ts`). Tests: 4 solicitudes de forgot al mismo correo desde IPs distintas responden 202 y solo se envían 3 correos; la víctima puede seguir haciendo login y recuperando tras el abuso de otra IP; mismo cuerpo y tiempo similar exista o no el correo (sin enumeración).
- [x] T003 (H3) Límite por usuario a los cambios de contraseña correctos (10 por hora, `hit()`) además de la reserva de fallos, en `routes/me.ts`. Test: el cambio número 11 en una hora da 429 con `Retry-After`; los fallos siguen con su reserva propia.
- [x] T004 (P6) `/auth/refresh`: limitador por IP y por familia de sesión (umbral holgado, p. ej. 60 por minuto por IP y 30 por minuto por familia; valores en constantes). Y `runSyncMaintenance` (`apps/api/src/sync/maintenance.ts`) purga las filas rotadas de `sessions` de más de 24 h que no sean la vigente de su familia. Tests: la petición 61 da 429; la purga borra rotadas antiguas, conserva la vigente y las recientes, y respeta `batchSize`. Un refresh legítimo repetido a los 14 min no se ve afectado.
- [x] T005 (P7 parcial) En `clientIp` agrupar IPv6 por `/64`, y normalizar el correo para las claves de límite (minúsculas y sin `+tag`; los puntos no se tocan) sin alterar el correo guardado. Tests unitarios: dos IPv6 del mismo `/64` comparten clave, de `/64` distintos no; `a+x@d.com` y `a@d.com` comparten clave y la cuenta real no cambia. Sin tope global de envíos (aplazado).

## Bloque 2 — Sincronización, contrato y resiliencia del proceso (hallazgos 2 y 4)

- [x] T006 (H4, contrato) `recurrenceDays` con `.max(7)` en `TaskInputBody` y `TaskInput` (`apps/api/src/sync/schemas.ts`, líneas ~112 y ~137). Tests: 8 elementos se rechazan en el sobre (422 en la entidad o el sobre, según el esquema), 7 pasan, y no se valida dos veces con el cerrojo tomado si el sobre ya falló. Después `pnpm contrato` y `dart run swagger_parser`; subir `packages/contrato/openapi.json` y `apps/app/lib/data/generated/`. Comprobar antes que el motor Dart y el TS no generan más de 7.
- [x] T007 (H2) Un solo `POST /sync/push` en vuelo por usuario: semáforo en memoria (`apps/api/src/sync/`), 429 con `Retry-After` si ya hay uno (la app ya respeta `Retry-After`). Se libera siempre (`finally`). `lock_timeout` y `statement_timeout` con `SET LOCAL` en la transacción del push, y `max` del pool explícito y configurable en `apps/api/src/db/client.ts` (variable `DB_POOL_MAX`, defecto 10, a `.env.example`). Tests: dos pushes simultáneos de la misma cuenta, el segundo da 429 y el primero termina bien; de cuentas distintas van en paralelo; el semáforo se libera tras un error; con el cerrojo retenido por otra conexión el push falla con 503/409 limpio al vencer `lock_timeout` y no deja conexión colgada.
- [x] T008 (resiliencia) `unhandledRejection` y `uncaughtException` registran (sin datos de usuario) y cierran el servidor con gracia (`apps/api/src/index.ts`), y `statement_timeout` por defecto en la conexión (opción `connection` de postgres-js; valor configurable, `DB_STATEMENT_TIMEOUT_MS`, a `.env.example`). Tests: un handler con promesa rechazada llama al cierre ordenado (función extraída y probada con `process.emit` simulado o inyección); una consulta con `pg_sleep` mayor que el límite falla con el timeout.

## Bloque 3 — App: reintento tras 401 con otra cuenta (pendiente 8)

- [x] T009 (P8) **Primero el test que lo demuestra.** En `apps/app/test/core/` con Dio real y adaptador simulado: push de la cuenta A en vuelo, cierre de sesión de A, inicio de B, el push de A recibe 401: comprobar con qué token se reintenta. Si el reintento sale con el token de B, el test falla en rojo (carrera confirmada); si no puede reproducirse, anotarlo en `decisiones.md`, dejar el test como regresión en verde y saltar T010.
- [x] T010 (P8) Arreglo en `apps/app/lib/core/api_client.dart` (`_AuthInterceptor`): guardar en `options.extra` el access usado y no reintentar si el `TokenStore` ya pertenece a otra sesión. Cancelar el ciclo de sincronización con un `CancelToken` en `cerrarSesion`, `cerrarSesionEnTodos` y `sesionCaducada`. Los pasos y el sondeo del ciclo no cambian (restricción D4): declararlo en el commit si se toca `apps/app/lib/sync/`. Tests: el de T009 en verde; tras cerrar sesión no sale ninguna petición pendiente; el flujo normal de 401 y refresh de la misma cuenta sigue reintentando una vez.
- [x] T011 (nota) Corregir el comentario de `apps/app/lib/core/token_store.dart`: en Windows `flutter_secure_storage` 11.2.0 usa un fichero protegido con DPAPI, no Credential Locker. Solo comentario; `flutter analyze` limpio.

## Bloque 4 — Endurecimiento de producción (código y configuración)

- [x] T012 `PUBLIC_BASE_URL` obligatoria y `https` cuando `NODE_ENV=production` (`apps/api/src/config.ts`); en desarrollo sigue el defecto local. Tests de config: producción sin ella, con `http://` o con ruta/credenciales, falla con mensaje claro (sin imprimir secretos); con `https://api.ejemplo.es` pasa; desarrollo sin ella pasa. Actualizar `.env.example` y `deploy/README.md`.
- [x] T013 `DATABASE_URL` en producción exige `sslmode=require` o `verify-full`; la misma validación en `apps/api/src/migrate.ts` (`dist/migrate.js`). Función compartida con test: `sslmode=disable`, ausente o `prefer` rechazan en producción; los tests y el desarrollo local (puerto 5433) no se ven afectados. No imprimir la URL en el error.
- [x] T014 `requireTLS: true` en el transporte SMTP cuando `SMTP_SECURE=false` y no es entorno local de pruebas (`apps/api/src/mail/smtp-mailer.ts`). Mailpit local (puerto 1025 sin TLS) debe seguir funcionando: se decide por una variable explícita (`SMTP_REQUIRE_TLS`, defecto `true` en producción y `false` en otro caso; a `.env.example`). Test de opciones del transporte en los tres casos.
- [x] T015 `deploy/docker-compose.prod.yml`: `mem_limit`, `cpus` y `pids_limit` de la API, `logging` con `driver: json-file`, `max-size` y `max-file`, y `healthcheck` contra `/health`. Validar con `docker compose -f deploy/docker-compose.prod.yml config` y documentar en `deploy/README.md`. Caddy también con rotación de logs. Sin cambiar puertos ni redes.
- [x] T016 `.github/workflows/deploy.yml`: la reescritura de `API_IMAGE` en el `.env` del VPS pasa después de que la migración termine bien (si migra mal, el contenedor en marcha y el `.env` quedan como estaban). Además el despliegue por tag `v*` exige que el commit esté en `main` (`git merge-base --is-ancestor` o `git branch -r --contains`), como defensa mientras Manuel no protege los tags (T019). Validar con actionlint (comando en `CLAUDE.md`).
- [x] T017 APK de release firmado con keystore propio: en `apps/app/android/app/build.gradle*` leer `key.properties` (ignorado por Git, plantilla `key.properties.example` sin secretos) y que `flutter build apk --release` falle si falta, sin romper el debug de la CI. Documentar en `deploy/README.md`. `.gitignore` incluye `key.properties` y `*.jks`. Prueba: `flutter build apk --debug` sigue pasando; release sin `key.properties` falla con mensaje claro.
- [x] T012a (QA bloque 3) Test del guardián del motor de sync (`apps/app/test/sync/sync_engine_test.dart`): con un Dio sin `CancelToken`, el dueño cambia en `syncState` con el push en vuelo; el ciclo falla con `StateError` y la base y la cola del nuevo dueño quedan intactas. No se toca `lib/sync`.
- [x] T012b (QA bloque 2) `DB_STATEMENT_TIMEOUT_MS` opcional: sin valor o 0 no se envía como parámetro de arranque (el pooler de Neon puede rechazarlo). Documentar `DB_POOL_MAX` y `DB_STATEMENT_TIMEOUT_MS` en `deploy/README.md` con la nota de Neon.
- [x] T012c (QA cierre) `assertSecureDatabaseUrl` exige un único `sslmode` seguro: con `sslmode` repetido (p. ej. `require&sslmode=disable`, donde postgres.js usaría el último) falla. Test en `apps/api/test/db/database-url.test.ts`.

## Bloque 5 — Manuel y cierre

- [ ] T018 [MANUEL] Keystore de release: generarlo, guardarlo fuera del repositorio y con copia de seguridad, crear `key.properties` local y compilar el APK de release (guion en `quickstart.md`, parte A). Las claves nunca se escriben en el repositorio.
- [ ] T019 [MANUEL] Proteger los tags `v*` en GitHub (regla de tags o entorno de despliegue con revisor requerido; guion, parte B).
- [ ] T020 [MANUEL] En el VPS, comprobar qué IP ve la API detrás de Caddy y Docker (docker-proxy, IPv6); si es la del puente, ajustar `clientIp`/Caddy antes de abrir al público (guion, parte C). Anotar el resultado y si el dominio tiene registro AAAA.
- [x] T021 Batería completa (API, app, `pnpm contrato` al día, modelos generados al día, actionlint), informe `.claude/informes/seguridad-antes-despliegue/bateria.md` y, con QA en `PASS`, cierre del Director (`cierre.md`, `specs/README.md`). Los `[MANUEL]` no bloquean el cierre del código pero sí el primer despliegue. **Hecho:** la batería está en `qa-2026-12-05-bloque4-y-cierre.md`; cierre en `cierre.md`.
