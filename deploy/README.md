# Despliegue en el VPS

Arquitectura: `Internet -> Caddy (80/443, HTTPS automático) -> API (red interna, sin puerto
publicado) -> PostgreSQL en Neon`. Todo con `deploy/docker-compose.prod.yml`. Los valores entre
`<ESTOS_MARCADORES>` los pone quien despliega; en el repositorio nunca hay valores reales.

## Qué no negociar

- **`TRUST_PROXY=true` solo con Caddy delante** y el puerto de la API **sin publicar** (el compose
  de producción no tiene `ports:` en `api`). Si la API fuese accesible directamente, cualquiera
  podría falsear `X-Forwarded-For` y saltarse el limitador por IP.
- La API **no arranca** en producción con el `JWT_SECRET` de `.env.example`. Genera uno real:
  `openssl rand -base64 48`.
- Imagen de producción: solo dependencias de producción, usuario `node` (no root), sistema de
  ficheros de solo lectura en el compose.
- **Tope del cuerpo de las peticiones:** Caddy corta a 2 MiB (`request_body { max_size 2MiB }` en el
  Caddyfile) y la API aplica 64 KB en general y 2 MiB solo en `POST /sync/push`; por encima responde
  `413 payload_too_large`. Si se sube uno, hay que subir el otro.
- **Recursos, salud y logs (compose de producción):** la API tiene `mem_limit: 512m`, `cpus: 1.0` y
  `pids_limit: 200`; Caddy `256m`, `0.5` y `100`. Los dos servicios rotan logs con `json-file`
  (`max-size: 10m`, `max-file: 5`, máximo 50 MB por servicio) y la API declara un `healthcheck`
  contra `/health` (`docker compose ps` muestra `healthy`). Si el VPS tiene poca RAM, ajusta los
  topes en el compose. Puertos y redes no cambian.
- **`PUBLIC_BASE_URL` obligatoria en producción**, con `https` y solo el origen
  (`https://<API_DOMAIN>`, sin ruta, parámetros ni credenciales): los enlaces de los correos salen
  de ella y la API no arranca si falta o no cumple.
- **`DATABASE_URL` con TLS:** en producción debe llevar `sslmode=require` (o `verify-ca` /
  `verify-full`); la API y `node dist/migrate.js` se niegan a arrancar con `disable`, `prefer` o sin
  `sslmode`. El error no imprime la URL.
- El `.env` del VPS contiene secretos: legible solo por el usuario de despliegue (`chmod 600`).

## Preparar el VPS (una vez, lo hace quien administra el VPS)

1. Docker Engine y el plugin Compose instalados.
2. DNS: un registro `A` (y `AAAA` si hay IPv6) de `<API_DOMAIN>` hacia la IP del VPS. Puertos 80 y
   443 abiertos en el cortafuegos (el 80 lo necesita Let's Encrypt).
3. Usuario sin privilegios, solo para desplegar, en el grupo `docker`:
   ```bash
   sudo adduser --disabled-password --gecos "" <DEPLOY_USER>
   sudo usermod -aG docker <DEPLOY_USER>
   ```
   Estar en el grupo `docker` equivale a root en ese equipo: no reutilices este usuario ni esta
   clave para nada más y no le des contraseña ni `sudo`.
4. Clave SSH **dedicada** (sin frase de paso, solo para este despliegue), generada fuera del VPS:
   `ssh-keygen -t ed25519 -f taskillo_deploy -C taskillo-deploy`. La pública va a
   `~<DEPLOY_USER>/.ssh/authorized_keys` (permisos `700` en `.ssh` y `600` en el fichero); la privada
   va solo al secreto de GitHub `DEPLOY_SSH_KEY` y se borra del equipo local.
5. Directorio de despliegue y `.env` (copia de `.env.example` con valores reales):
   ```bash
   sudo mkdir -p <DEPLOY_PATH> && sudo chown <DEPLOY_USER>: <DEPLOY_PATH>
   cd <DEPLOY_PATH>
   # copia aquí deploy/docker-compose.prod.yml y deploy/Caddyfile (el workflow los sincroniza)
   cp .env.example .env && chmod 600 .env   # y edítalo
   ```
   Variables a fijar en el `.env` del VPS: `API_DOMAIN`, `ACME_EMAIL`, `API_IMAGE`,
   `PUBLIC_BASE_URL=https://<API_DOMAIN>`, `DATABASE_URL` (Neon, con `?sslmode=require`),
   `JWT_SECRET` real, `MAIL_DRIVER`, `MAIL_FROM`, `SMTP_HOST`, `SMTP_PORT`, `SMTP_SECURE`,
   `SMTP_USER`, `SMTP_PASSWORD`. `SMTP_REQUIRE_TLS` vale `true` por defecto en producción: con
   `SMTP_SECURE=false` (puerto 587) la API exige STARTTLS y no envía correo en claro.
   Variables opcionales de la base de datos (con defecto):

   - `DB_POOL_MAX` (defecto 10, de 1 a 100): conexiones máximas del pool de la API. Neon gratuito
     admite pocas conexiones directas; baja el valor si ves `too many connections`.
   - `DB_STATEMENT_TIMEOUT_MS` (opcional, de 100 a 600000; vacío o `0` = no se envía): tope por
     sentencia como parámetro de arranque de la conexión. Sirve en un PostgreSQL propio, **no en
     Neon**: en producción déjala vacía. El push de sincronización lleva además sus propios
     `lock_timeout` y `statement_timeout` con `SET LOCAL`, que funcionan también con el pooler.

   Variables de la gamificación (spec 007): `DAILY_CUP_CAP` (de 1 a 1000, 20 por defecto) es el tope
   de copas al día; la API lo lee en cada `push`. Avisos:

   - **Orden de despliegue: la API antes que la app.** La app nueva (base local 5, sincronización
     versión 4) espera `pointsAwarded`, `cupDate` y `/me/gamification`; una API antigua no los tiene.
   - La migración `0006_gamification.sql` (la aplica `dist/migrate.js`) añade `cup_date` y
     `points_awarded`, crea `streak_goals` y las funciones `cups_recompute_day` y
     `cups_recompute_all`, y **rellena las copas de los completados que ya existían** en la misma
     transacción. El relleno usa un tope de **20 fijo**, no `DAILY_CUP_CAP`. Si el del VPS es otro,
     repítelo con el real (idempotente: solo escribe lo que cambia, y eso sube `server_seq` para que
     los dispositivos lo bajen): `SELECT cups_recompute_all(<tope>);` desde `psql` o el SQL Editor de
     Neon.
   - **Si bajas `DAILY_CUP_CAP` después de que alguien guardara una meta diaria mayor**, esa meta
     queda inalcanzable: la API la valida contra el tope solo al guardarla. Su racha no podrá
     continuar hasta que la cambie. Avisa o súbelo de nuevo antes de bajarlo.

   Social y privacidad (spec 008):

   - **Orden de despliegue: la API antes que la app.** La app nueva (base local 6, sincronización
     versión 5) espera `isVisibleToFriends` y `privateScheduleMode` en los grupos, `socialEnabled` y
     `shareSchedule` en `/me` y las rutas sociales; una API antigua no los tiene. Una app antigua
     con la API nueva sigue funcionando (no ve lo social).
   - La migración `0007_social.sql` (la aplica `dist/migrate.js`, sin pasos manuales) añade
     `users.social_enabled` y `share_schedule` (apagadas), `task_groups.is_visible_to_friends` y
     `private_schedule_mode` (no visible, `BUSY`), `task_completions.received_on` (rellena las filas
     existentes con el día de su primer alta en el servidor) y crea `friendships`, `user_blocks` y
     `friend_invites`. Todo en una transacción: si falla, la base queda como estaba.
   - `RANKING_LATE_DAYS` (de 0 a 60, 7 por defecto): una copa cuenta en los rankings entre amigos si
     el servidor la recibió como mucho esos días después de su día. Se puede cambiar sin desplegar
     código (se lee al arrancar).
   - `ANDROID_APP_LINK_SHA256` (opcional): huellas SHA-256 del certificado con el que se firma el APK
     de release (`AA:BB:…`, 32 pares; varias separadas por comas). Con ella, la API sirve
     `/.well-known/assetlinks.json`, que necesitarán los App Links de Android (T028 de la 008, abierta: la
     app aún no declara el filtro). Sin ella, esa ruta da 404 y los enlaces
     de invitación se abren en el navegador (página genérica) y se pegan en la app. Se obtiene con
     `keytool -list -v -keystore <keystore>` (línea `SHA256`). No es un secreto, pero va en el
     `.env` del VPS.
   - La página `/invitacion` y `/.well-known/assetlinks.json` salen por el mismo dominio de la API
     (`PUBLIC_BASE_URL`); Caddy no necesita cambios.

   Timeline y fotos (spec 009):

   - **Orden de despliegue: la API antes que la app.** La app nueva (base local 7, sincronización
     versión 6) espera `comment`, `publishedAt`, `postId` y `hasPhoto` en los completados,
     `photosEnabled` en `/me` y las rutas `/me/completions/…`, `/timeline` y `/posts/…`; una API antigua no
     los tiene. Una app de la 008 con la API nueva sigue sincronizando (sus modelos de completados y de
     `/me` ignoran los campos que no conocen), pero no publica ni ve el timeline.
   - Las migraciones `0008_timeline.sql`, `0009_photo_uploads.sql` y `0010_comment_client_id.sql` (las
     aplica `dist/migrate.js`, sin pasos manuales, cada una en su transacción) añaden a `task_completions`
     `comment`, `published_at`, `post_id` y `photo_key` (sin valor por defecto: ninguna fila existente cambia
     de versión), el disparador `trg_task_completions_social` y las tablas `photo_objects`, `photo_uploads`,
     `post_likes`, `post_comments` y `hidden_posts`. Necesitan PostgreSQL 13 o superior
     (`gen_random_uuid()` sin extensiones), que Neon ya cumple.
   - La recolección de fotos sin referencia corre dentro de la API (al momento tras cada cambio y cada
     10 minutos): no hay cron ni servicio aparte. Si la API está parada, tampoco borra.
   - Caddy ya admite cuerpos de 2 MiB; la subida de una foto es de 300 000 bytes como mucho.

   Fotos (spec 009):

   - `R2_ACCOUNT_ID`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY` y `R2_BUCKET` (`taskillo-assets`): Cloudflare
     R2, compatible con S3. Son **secretos del `.env` del VPS** (no de GitHub Actions) y van las cuatro o
     ninguna: con solo alguna, la API no arranca; sin ninguna, las fotos quedan desactivadas y todo lo demás
     funciona igual. El token de R2 tiene permiso de lectura y escritura **solo** en ese bucket, y el bucket
     sigue **sin acceso público** y sin CORS (la app no es un navegador): las fotos se leen con URLs
     prefirmadas de corta duración que emite la API.
   - Antes de desplegar: `pnpm --filter api r2:check` con esas variables (sube un WebP de prueba, firma una URL,
     la lee, borra el objeto y comprueba que la URL ya no sirve) y revisar los límites de la capa gratuita
     de R2 (10 GB y las operaciones de clase A y B; 20 fotos de 300 KB por usuario y día quedan lejos). Es
     la T024 de la 009, de Manuel.
   - Las fotos se suben **a través de la API** (validadas y saneadas antes de guardarlas) y se leen con URLs
     prefirmadas de 300 s. Una URL ya emitida sirve hasta caducar, salvo al retirar o desmarcar, que borran
     el objeto.

   Variables opcionales de los avisos a Android (FCM): `FCM_PROJECT_ID`, `FCM_CLIENT_EMAIL` y
   `FCM_PRIVATE_KEY`. Son **secretos del `.env` del VPS** (no de GitHub Actions) y van las tres o
   ninguna: con solo una o dos la API no arranca; sin ninguna no envía avisos (registra
   `push_disabled` al arrancar) y la sincronización funciona igual. Salen del JSON de la clave de la
   cuenta de servicio de Firebase (consola > Configuración del proyecto > Cuentas de servicio):
   `project_id`, `client_email` y `private_key`. La clave es un PEM `-----BEGIN PRIVATE KEY-----`
   que se escribe **en una sola línea, entre comillas dobles y con los saltos como `\n`**, tal como
   aparece en el JSON. No copies el JSON al VPS ni al repositorio.

   **Neon (comprobado el 2026-12-09, PostgreSQL 16.16, Frankfurt).**

   - `DATABASE_URL`: la cadena del **pooler** (host con `-pooler`) tal como la da Neon, con
     `?sslmode=require&channel_binding=require`. postgres.js admite las dos opciones.
   - Neon **ignora en silencio** los parámetros de arranque de la conexión (`statement_timeout` y
     `TimeZone`), por el pooler y también por la conexión directa: no da error, pero no los aplica.
     Por eso se fijan una vez en la base de datos, desde el SQL Editor de Neon:

     ```sql
     ALTER DATABASE taskillo SET statement_timeout = '30s';
     ALTER DATABASE taskillo SET "TimeZone" = 'UTC';
     ```

     Las conexiones que ya tenía abiertas el pooler conservan los valores antiguos hasta que el
     cómputo se suspende o se reinicia. Comprobación: `SHOW statement_timeout;` y `SHOW TimeZone;`
     por el pooler deben dar `30s` y `UTC`.
   - Las migraciones (`dist/migrate.js`) funcionan a través del pooler: se aplicaron las 5 y una
     segunda ejecución no cambió nada. No hace falta una URL directa aparte para migrar.
   - SSL: desde PostgreSQL, `pg_stat_ssl` muestra `ssl=false` porque el TLS termina en el proxy de
     Neon; el tramo de la API al proxy va cifrado (Neon rechaza conexiones sin TLS).
6. Huella del servidor para `DEPLOY_KNOWN_HOSTS` (se obtiene desde un equipo de confianza, mejor
   comparándola con la que muestra el panel del proveedor):
   `ssh-keyscan -t ed25519 <DEPLOY_HOST>`.

## Secretos de GitHub Actions y entorno `produccion` (solo los nombres)

| Secreto | Contenido |
| :--- | :--- |
| `DEPLOY_SSH_KEY` | Clave privada SSH dedicada del usuario de despliegue |
| `DEPLOY_HOST` | Nombre o IP del VPS |
| `DEPLOY_USER` | Usuario de despliegue (`<DEPLOY_USER>`) |
| `DEPLOY_PATH` | Directorio de despliegue en el VPS (`<DEPLOY_PATH>`) |
| `DEPLOY_KNOWN_HOSTS` | Salida de `ssh-keyscan` del paso 6 (la clave del servidor) |

`GITHUB_TOKEN` (para publicar en GHCR) lo da Actions solo. Los tests de CI no usan secretos.
Los cinco `DEPLOY_*` se crean como secretos **del entorno `produccion`**, no del repositorio
(Settings > Environments > produccion), para que solo los vea un job que haya pasado sus reglas.
Reglas obligatorias del entorno `produccion`:

- *Required reviewers*: al menos un revisor que apruebe cada despliegue.
- *Deployment branches and tags*: solo `main` y el patrón de tags `v*`. (El job también lo
  comprueba con `if:`, pero la regla del entorno es la barrera real.)

### Decisión pendiente de Rafa: privilegios del usuario de despliegue

Un usuario en el grupo `docker` equivale a root en el VPS (puede montar `/` en un contenedor).
Si la clave `DEPLOY_SSH_KEY` se filtrase, el atacante controlaría todo el VPS. Alternativas, de
menos a más trabajo:

1. **Aceptar el riesgo** con las medidas de arriba (entorno con revisores, clave dedicada, usuario
   solo para esto, VPS solo para Taskillo). Es lo que describe este runbook.
2. **`restrict,command=` en `authorized_keys`**: la clave solo puede ejecutar un script fijo
   (`<DEPLOY_PATH>/deploy.sh`) que hace `pull`, migraciones y `up -d` con la imagen recibida en
   `SSH_ORIGINAL_COMMAND` (validada con una expresión regular). Requiere adaptar `deploy.yml`.
3. **Docker rootless** para el usuario de despliegue: un compromiso queda limitado a ese usuario,
   a costa de configurar los puertos 80/443 (p. ej. `net.ipv4.ip_unprivileged_port_start=80`).

## Desplegar

Actions > *Deploy* > *Run workflow* (disparo manual) o subir un tag `v*`. No se ejecuta en ramas ni en PR. El workflow construye y publica
`ghcr.io/<owner>/taskillo-api`, copia el compose y el Caddyfile, y en el VPS ejecuta `pull`,
las migraciones (`node dist/migrate.js`) y `up -d`. Las migraciones de la sincronización
(`0001_sync_tables` y `0002_sync_triggers`) entran con ese mismo paso. La purga diaria de
sincronización no necesita configuración ni cron: corre dentro de la API. El paquete de GHCR es privado por defecto:
o se hace público, o el VPS hace `docker login ghcr.io` una vez con un token de solo lectura
de paquetes.

Spec 003 (tareas, recurrencias y alarmas): las migraciones `0003_tasks` y `0004_tasks_sync`
entran con ese mismo paso de migraciones, sin pasos manuales. `0004` es una migración escrita a
mano (`ON DELETE SET NULL (group_id)`, que Drizzle no genera), pero va en el mismo journal.
Requisitos:

- **PostgreSQL 15 o superior** (`ON DELETE SET NULL` con lista de columnas). Comprueba la
  versión de Neon antes de desplegar con `SHOW server_version;`.
- **API y app a la vez.** Un cliente de la 002 trata como error de formato el `pull` de la API
  003, así que la API 003 y la app 003 se despliegan a la vez.

Comprobación: `curl https://<API_DOMAIN>/health`.

Orden en el VPS: `pull` y migraciones con la imagen nueva pasada por el entorno; solo si las
migraciones terminan bien se reescribe `API_IMAGE` en el `.env` y se hace `up -d`. Si migra mal, el
contenedor en marcha y el `.env` quedan como estaban. Un tag `v*` solo despliega si su commit está en
`main` (el job `imagen` lo comprueba con `git merge-base --is-ancestor`); es una defensa propia mientras
los tags no estén protegidos en GitHub.

El workflow escribe la imagen desplegada (`API_IMAGE=ghcr.io/<owner>/taskillo-api:sha-<sha>`) en el
`.env` del VPS y guarda la anterior en `<DEPLOY_PATH>/.deploy-previous-image`. Tras desplegar, solo
se conservan en el VPS la imagen actual y la anterior; el resto de imágenes de la API se borran
(las de otros proyectos no se tocan).

## Despliegue manual y vuelta atrás

El `.env` ya lleva el `API_IMAGE` (sha) del último despliegue, así que el despliegue manual usa la
misma imagen que el workflow:

```bash
cd <DEPLOY_PATH>
grep '^API_IMAGE=' .env   # comprueba qué imagen se va a usar
docker compose -f docker-compose.prod.yml pull
docker compose -f docker-compose.prod.yml run --rm -T api node dist/migrate.js </dev/null
docker compose -f docker-compose.prod.yml up -d --wait --wait-timeout 120
docker compose -f docker-compose.prod.yml logs -f api
```

**Volver al SHA anterior**: las migraciones solo avanzan, así que solo es seguro si la migración
nueva es compatible con el código anterior.

```bash
cd <DEPLOY_PATH>
anterior=$(cat .deploy-previous-image)
sed -i "s|^API_IMAGE=.*|API_IMAGE=${anterior}|" .env
docker compose -f docker-compose.prod.yml up -d --wait --wait-timeout 120
```

## APK de release firmado

El APK de release se firma con un keystore propio, **nunca** con la clave de debug ni desde el
repositorio:

1. Genera el keystore fuera del repositorio y guarda una copia de seguridad (si lo pierdes no podrás
   actualizar la app instalada): `keytool -genkeypair -v -keystore <RUTA_FUERA_DEL_REPO>/taskillo-release.jks -alias taskillo -keyalg RSA -keysize 2048 -validity 10000`.
2. Copia `apps/app/android/key.properties.example` a `apps/app/android/key.properties` y rellénalo
   (`storeFile`, `storePassword`, `keyAlias`, `keyPassword`). `key.properties` y `*.jks` están en
   `.gitignore`: no los subas ni los pegues en ningún log.
3. Compila: `flutter build apk --release` (desde `apps/app`).

Sin `key.properties` (o con alguna clave vacía) el build de release **falla** con un mensaje claro. El
build debug y la CI no lo necesitan y siguen funcionando.
