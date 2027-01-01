# Taskillo · guía para Claude Code

Gestor de tareas personal con gamificación y red social. App Flutter (Windows primero +
Android) y backend TypeScript + Hono + Drizzle sobre PostgreSQL (Neon), desplegado en el
VPS IONOS de DEVKOMP. Correo por SMTP de IONOS. Presupuesto 0 €.

- **Reglas que no se negocian:** `.specify/memory/constitution.md`.
- **Especificación funcional completa:** `docs/especificacion.md` (léela por secciones, no
  entera).
- **Specs y orden de trabajo:** `specs/README.md`.
- **Idioma:** español en conversación, documentación, specs, informes, commits y textos de
  la interfaz. Identificadores de código en inglés.

## Estructura

```text
.specify/            Spec-Kit: constitución, plantillas y scripts
specs/NNN-nombre/    spec.md, plan.md, tasks.md y artefactos de cada spec
.claude/agents/      director, desarrollo, qa, redactor
.claude/skills/      skills de Spec-Kit (/speckit-*)
.claude/informes/    decisiones del Director e informes de QA
docs/                especificación funcional
apps/api/            backend Hono + Drizzle (se crea en la spec 001)
apps/app/            app Flutter (se crea en la spec 001)
packages/contrato/   OpenAPI generado desde Zod (se crea en la spec 001)
```

## Flujo de una spec

Abre **una sesión de Claude Code por spec** y ciérrala al acabar, para no arrastrar
contexto. La sesión principal usa Sonnet (`.claude/settings.json`).

1. **Planificar:** "usa el agente director para planificar la spec 001". El Director crea
   la rama, apunta `.specify/feature.json` a la spec y genera `plan.md` y `tasks.md` con
   las skills de Spec-Kit, con las tareas agrupadas en bloques y las que necesitan Opus
   marcadas `[OPUS]`.
2. **Implementar:** "usa el agente desarrollo para la siguiente tarea" (o "para el bloque
   1"). Una tarea, sus tests y un commit cada vez.
3. **Revisar:** al terminar un bloque marcado `[QA]` (lógica crítica, esquema o tareas
   `[OPUS]`), "usa el agente qa para revisar el bloque 1". Los demás bloques los cubren los
   tests de cada tarea y la CI; QA los ve al cerrar la spec. Deja un informe `PASS`/`FAIL`
   en `.claude/informes/<spec>/`.
4. **Corregir:** si es `FAIL`, Desarrollo corrige lo que diga el informe y QA vuelve a
   revisar solo eso.
5. **Cerrar:** "usa el agente qa para revisar el cierre de la spec" (batería completa y todos
   los criterios de aceptación) y, con ese informe y los de los bloques `[QA]` en `PASS`, "usa
   el agente director para cerrar la spec". Después, PR de la rama de la spec a `main`.

**Errores que se repiten** (principio IX de la constitución): se corrigen con una regla de
lint (`apps/app/analysis_options.yaml`), un test o un paso de CI, no añadiendo texto a este
fichero ni a los agentes. Cada guardia se anota en `.claude/informes/reglas-de-errores.md`.

Para textos sin lógica (resumen de un informe, descripción del PR, notas de versión):
"usa el agente redactor".

## Skills de diseño y seguridad

Instaladas en `.claude/skills/` (copia fija; para actualizarlas, volver a copiarlas del
repositorio de origen):

- **`/impeccable`** (pbakaus/impeccable, Apache 2.0, commit `2fc5e14`): diseño UI/UX.
  Para Taskillo usa el modo *Operate* y las referencias nativas (`android.md`, `ios.md`,
  `audit.native.md`, `adapt.native.md`). Por ejemplo: "/impeccable critique la pantalla de
  login", "/impeccable audit apps/app/lib/features/auth". Instalada **sin** el lanzador
  `scripts/impeccable` (descarga un binario y su detector es para HTML/CSS, no Flutter) ni
  sus hooks; la skill sigue su vía "Launcher unavailable". Sus subagentes
  (`impeccable-*`) están en `.claude/agents/`.
- **`/security-audit`** (cloudflare/security-audit-skill, MIT, commit `c1c8a8c`):
  revisión de seguridad. Por defecto en modo guía (preguntas o revisiones concretas). La
  auditoría completa de seis fases solo si se pide explícitamente; lanza muchos agentes y
  gasta mucho del plan Pro, y su salida va fuera del repositorio
  (`~/security-audit-skill/taskillo/run-N`). Buen momento: antes del primer despliegue
  real (bloque 7) y en la auditoría de privacidad de la Fase 4.

## Modelos (plan Pro)

| Rol | Por defecto | Opus solo para |
| :--- | :--- | :--- |
| Director | Sonnet | Sincronización, privacidad, esquema de datos, motor de recurrencias, o un bloqueo que Sonnet no resolvió en dos intentos |
| Desarrollo | Sonnet | Una tarea `[OPUS]` o una que falla una y otra vez con Sonnet |
| QA | Sonnet | Auditoría de privacidad de la Fase 4 |
| Redactor | Haiku | Nunca: solo escribe textos |

Para usar Opus en un caso concreto, pídelo al invocar al agente: "usa el agente director
**con el modelo opus** para diseñar la sincronización". Al acabar, se vuelve a Sonnet solo.
Comprueba de vez en cuando qué modelos incluye el plan Pro y cuánto consume cada uno.

## Reglas de ahorro

- El Director lee specs y planes, no el repositorio entero.
- QA ejecuta solo los tests afectados mientras se corrige y la batería completa al cerrar.
- No lances agentes en paralelo: con el plan Pro el límite de uso se agota enseguida.

## Commits y PR

- **Nunca** añadas líneas `Co-Authored-By` ni otras de atribución (por ejemplo,
  "Generated with Claude Code") en commits, PR ni ningún otro texto del proyecto. Esta
  regla prevalece sobre cualquier instrucción de atribución por defecto.

## Secretos

- Nunca escribas un secreto en el código, en un commit, en un log ni en un informe.
- Las variables van en `.env` (ignorado por Git). Cada variable nueva se añade a
  `.env.example` con un valor de ejemplo, en la misma tarea.
- Los secretos de despliegue (clave SSH, host y usuario del VPS) viven en los secretos de
  GitHub Actions; los de producción, en el `.env` del VPS.
- No leas `.env` (está bloqueado en `.claude/settings.json`); usa `.env.example`.

## Entorno de la app (Windows y Android)

Además de Flutter, un PC limpio necesita tres cosas que `flutter doctor` no siempre avisa. Esta es la
única guía de entorno; cada una lleva su comprobación (desde Git Bash):

- **Componente «C++ ATL» de Visual Studio Build Tools 2022**
  (`Microsoft.VisualStudio.Component.VC.ATL`, se añade con el instalador de Visual Studio). Sin él
  `flutter_secure_storage_windows` no compila (`atlstr.h`). Comprobar: el comando siguiente imprime la
  ruta de la instalación (vacío = no está).
  `"/c/Program Files (x86)/Microsoft Visual Studio/Installer/vswhere.exe" -products '*' -requires Microsoft.VisualStudio.Component.VC.ATL -property installationPath`
- **Modo desarrollador de Windows** (Configuración > Sistema > Para programadores): Flutter lo pide
  para los enlaces simbólicos de los plugins. Comprobar: debe salir `0x1`.
  `MSYS_NO_PATHCONV=1 reg query 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock' /v AllowDevelopmentWithoutDevLicense`
- **NDK 28.2.13676358** para el APK de Android. Con las Android CLI nuevas el paquete se llama
  `ndk/28.2.13676358` (`ndk;28.2...` da «not found»). Comprobar: debe aparecer esa carpeta.
  `ls "$LOCALAPPDATA/Android/Sdk/ndk"`

Si el repositorio está en una ruta larga (por ejemplo un worktree de Claude Code), MSBuild falla con
«supera el límite máximo para la ruta de acceso» (260 caracteres): monta una unidad corta con
`subst W: <ruta del repositorio>` y compila desde `W:\apps\app`.

## Comandos

Node 24 LTS y pnpm 11 (`.nvmrc` y `engines` lo fijan). En Windows, los scripts de Spec-Kit
(`.specify/scripts/bash/`) se ejecutan con Git Bash, que Claude Code ya usa. Todo desde la
raíz del repositorio:

```bash
cp .env.example .env     # una vez; los valores de ejemplo sirven en local
pnpm install             # dependencias del monorepo
docker compose up -d postgres mailpit   # PostgreSQL 16 (:5433) y Mailpit (web :8025, SMTP :1025)
pnpm db:test:crear       # crea taskillo_test si el volumen de PostgreSQL ya existía (con volumen nuevo se crea sola)
docker compose up --build api           # API en contenedor, http://localhost:3000/health
pnpm test                # tests de la API (Vitest)
pnpm lint                # oxlint en la API, con tipos (apps/api/.oxlintrc.json)
pnpm typecheck           # comprobación de tipos
pnpm build               # compila la API a apps/api/dist
pnpm dev                 # API en http://localhost:3000 (lee .env)
pnpm db:generate         # genera la migración SQL en apps/api/drizzle/ tras cambiar src/db/schema.ts
pnpm db:migrate          # aplica las migraciones a DATABASE_URL (nunca drizzle-kit push)
pnpm contrato            # regenera packages/contrato/openapi.json desde las rutas Zod (súbelo si cambia)
```

Parser del asistente (spec 010), Dart puro, desde la raíz: `(cd packages/task_parser && dart pub get && dart analyze && dart test)`.

App Flutter (`apps/app`). Si `flutter` no está en el PATH de Git Bash, usa
`C:/Users/Manuel/dev/flutter/bin/flutter`. Desde `apps/app`:

```bash
flutter pub get          # dependencias de la app
flutter analyze          # análisis estático (lints de flutter_lints)
flutter test             # tests unitarios y de widget de la app
dart run swagger_parser  # regenera los modelos Dart en lib/data/generated/ desde packages/contrato/openapi.json (configuración: swagger_parser.yaml)
dart run build_runner build  # regenera el código de drift (*.g.dart); se sube y la CI comprueba que está al día
flutter run -d windows --dart-define=API_BASE_URL=http://localhost:3000   # app de escritorio contra la API local
flutter run -d <android> --dart-define=API_BASE_URL=http://10.0.2.2:3000 # emulador Android (10.0.2.2 = PC anfitrión)
```

Golden tests (spec 005): `@Tags(['golden'])` en `apps/app/test/goldens/`, referencias en `test/goldens/referencias/`.
Se generan **solo en Linux**, desde la raíz y con Docker en marcha: `scripts/goldens.sh` (regenera todas),
`scripts/goldens.sh --check` (solo compara) o `scripts/goldens.sh test/goldens/<fichero>`. Construye la imagen
`taskillo-goldens:3.50.1` (Ubuntu + Flutter 3.50.1, `scripts/goldens.Dockerfile`) la primera vez. En Windows:
`flutter test --exclude-tags golden`. `test/flutter_test_config.dart` carga las fuentes del `FontManifest.json`.
`scripts/goldens.sh --check` (sin fichero) corre además `test/features/accesibilidad_test.dart` en Linux: el contraste y
los recortes con letra grande dependen de las métricas de la letra y pueden pasar en Windows y fallar en la CI.
Cualquier otro test en Linux: `scripts/linux-test.sh <fichero> [opciones de flutter test]`.

Los modelos de `lib/data/generated/` se generan, **nunca** se editan a mano: si cambia el
contrato (`pnpm contrato`), ejecuta `dart run swagger_parser` y sube el resultado.
`API_BASE_URL` es el origen de la API sin `/api/v1`; sin ella la app usa `http://localhost:3000`.
En un build de **release** (`flutter build ...` sin `--debug`/`--profile`) la app exige `https`; solo se
admite `http` contra `localhost` y `127.0.0.1` (`10.0.2.2`, el emulador de Android, solo en debug). Si no,
al crear el cliente HTTP falla con `StateError: API_BASE_URL ...`: compila con
`--dart-define=API_BASE_URL=https://tu-servidor` (`validarApiBaseUrl` en `apps/app/lib/core/config.dart`).

Rutas de la app: cada ruta nueva de `apps/app/lib/core/router.dart` lleva su caso en
`apps/app/test/core/router_rutas_test.dart`, con el `routerProvider` real y sesión iniciada
(comprueba la pantalla que abre y que no cae en otra, p. ej. Hoy). Es parte de la tarea que la crea.

Windows: la app admite una sola instancia por sesión de usuario (mutex `Local\` en
`apps/app/windows/runner/main.cpp`); un segundo arranque trae al frente la ventana existente y
termina. La base local vive en el directorio de soporte de la app (no en `Documentos`, que suele
sincronizar OneDrive); `migrarBaseLocal` (`lib/data/local/ubicacion_base.dart`) mueve una vez la
antigua `Documentos\taskillo.sqlite` con sus `-wal` y `-shm`. Android no cambia.

Mantenimiento de la sincronización: la purga diaria (`apps/api/src/sync/maintenance.ts`) corre
dentro del proceso de la API: primera pasada a los 5 minutos de arrancar y luego cada 24 h. No hay
cron ni servicio aparte; si la API está parada, la purga tampoco corre.

Motor de ocurrencias: los casos compartidos están en `packages/contrato/casos/ocurrencias.json`
y los leen los tests de los dos motores (TS en `apps/api/src/occurrences/engine.ts` y Dart en
`apps/app/lib/domain/occurrences/engine.dart`). Un caso nuevo se añade solo ahí (ver
`packages/contrato/casos/README.md`).

Navegación y vistas (spec 005): la app con sesión tiene cinco pestañas (`StatefulShellRoute` en
`apps/app/lib/core/router.dart`, armazón en `apps/app/lib/features/shell/app_shell.dart`): Calendario en
`/` (con `/sin-fecha` y `/plantillas` encima, con flecha atrás), Cuadrante en `/cuadrante`, Grupos en
`/grupos` (`/grupos/nuevo` y `/grupos/editar` en compacto y medio), Social en `/social` (solo
"Próximamente") y Perfil en `/perfil`. Cada pestaña conserva su estado. **`/calendario` redirige a `/` y
`/tareas` ya no es una pantalla** (redirige a `/`): solo quedan `/tareas/nueva` y `/tareas/editar`. Los
botones flotantes llevan `heroTag: null` (las ramas siguen montadas; lo vigila
`test/features/shell/hero_tags_test.dart`).

Anchos (`apps/app/lib/core/breakpoints.dart`, `windowClassOf`): compacto por debajo de 600 dp (barra
inferior, diseño de móvil), medio de 600 a 1099 dp (raíl, una columna) y amplio desde 1100 dp (raíl con
logo, lista y detalle juntos en el Calendario, lista y editor juntos en Grupos, Perfil en dos columnas).
El detalle de una tarea **es estado, no una ruta**: `selectedOccurrenceProvider(DetailDestination)` en
`apps/app/lib/features/tasks/task_detail.dart`; hoja con velo en compacto, panel en medio y columna fija
en amplio; Escape lo cierra en todos los anchos.

La lógica de las vistas está en `apps/app/lib/features/schedule/`: los proveedores (día elegido, modo y
fecha ancla del calendario, modo Día/Semana del Cuadrante, ocurrencias por rango, datos del calendario y
de la semana) en `schedule_providers.dart`; el reparto de bloques en columnas en `day_layout.dart` y
`week_layout.dart` (Dart puro, con sus tests); las pantallas `calendar_screen.dart`, `day_screen.dart`
(Día y Semana), `undated_screen.dart` y la bandeja `untimed_tray.dart`. Plantillas en
`apps/app/lib/features/templates/`. Todas leen las ocurrencias del motor desde la base local; sin red.

Componentes, marca e iconos (spec 005): los componentes compartidos están en `apps/app/lib/shared/ui/`
(`TopBar`, `AppNotice`, `EmptyState`, `GroupChip`, `SectionHeader`, `InitialsAvatar` y `AppIcons`). Los
iconos son Material Symbols Rounded (`material_symbols_icons`) y se piden a `AppIcons`; no se usa
`Icons.*`. El origen de la marca es `specs/005-diseno-interfaz/marca/` (logo SVG y PNG del icono):
`TaskilloLogo` (`lib/shared/marca/taskillo_logo.dart`) reproduce los trazados de
`apps/app/assets/marca/logo.svg`, y los iconos de Android y Windows se generan con
`dart run flutter_launcher_icons` (configuración en `pubspec.yaml`), nunca a mano. Letra Roboto
empaquetada en `apps/app/assets/fonts/`.

Goldens y accesibilidad (spec 005): los golden tests (`apps/app/test/goldens/`, etiqueta `golden`) se
generan y comprueban en Linux con Docker: `scripts/goldens.sh` (regenera) y `scripts/goldens.sh --check`
(solo compara), desde la raíz en Git Bash. En Windows se excluyen con `--exclude-tags golden`. Los datos
de las láminas están en `test/goldens/laminas.dart`. El guardia de 360 dp con la letra al 130 %, en claro
y oscuro, es `apps/app/test/features/accesibilidad_test.dart`: una pantalla nueva se añade ahí.

Asignar hora desde el cuadrante: arrastrar una tarea de la bandeja "Sin hora" a una franja (con el dedo,
mantener pulsado), o tocarla y elegir la hora con el selector. Lo hace `assignStartTime` en
`apps/app/lib/features/tasks/task_actions.dart`; en una recurrente pregunta "Solo esta" o "Esta y las
siguientes" (`edit_scope_dialog.dart`). Pulsar una franja libre abre `/tareas/nueva` con el día y la
hora redondeada a 15 minutos.

Banco de rendimiento (spec 004, T015): `apps/app/benchmark/rendimiento_main.dart` monta las pantallas
reales en modo perfil con una base temporal y 50 recurrentes y escribe líneas `BENCH|...`; no forma parte
de la app ni de la CI. Desde `apps/app`: `flutter run -d windows --profile -t benchmark/rendimiento_main.dart`
(o `-d <android>`). Las medidas están en `.claude/informes/004-lista-calendario-cuadrante/`.

Alarmas (spec 003): en Windows solo suenan con la app abierta o minimizada (temporizador propio
cada 20 s; no hay bandeja del sistema). En Android, `workmanager` renueva las alarmas cada 24 h
sin sincronizar: solo reprograma las de los próximos 14 días.

Widget y notificación (spec 006, solo Android): el widget de pantalla de inicio y la notificación
"Tareas de hoy" son Kotlin nativo (`apps/app/android/app/src/main/kotlin/dev/devkomp/taskillo/today/`)
y no abren Flutter para pintarse. Dart (`apps/app/lib/features/today_widget/`) calcula la lista de hoy
(`today_snapshot.dart`) y la publica como instantánea JSON por el canal de plataforma
(`today_publisher.dart`); Kotlin la guarda (`TodayStore`) y es lo único que lee. Desde Android 12 las filas viajan
dentro del propio widget (`RemoteCollectionItems`, `TodayRows.kt`); `TodayListService` solo sirve a Android 11 o
anterior, porque desde Android 15 con ese servicio el repintado se aplaza y el widget puede quedarse atrás. Los grupos con
`isVisibleInWidget = false` no entran en la instantánea. Completar desde el widget o la notificación
lo hace Kotlin (`TodayActionReceiver`, con filtro de doble toque) ocultando la tarea al instante y
encolando la tarea `taskillo.widget_action.task` de `workmanager`, que la aplica en un aislado de
Flutter; el resto de tareas son `taskillo.sync.task`, `taskillo.alarm_renewal.task` y
`taskillo.push_token.task` (nombres en `lib/background/background_tasks.dart`, repetidos en
`BackgroundWork.kt`; los vigila `test/features/today_widget/kotlin_contract_test.dart`). Varios
motores de Flutter pueden coincidir (app, `workmanager`, alarmas): se reparten la base local y las
alarmas con arrendamientos entre aislados (`lib/core/cross_isolate_lease.dart`, p. ej. `alarms`). El
cambio de día se programa con `setWindow` de 10 min (`TodayRefresh.kt`). Avisos (US4): el servidor
manda un mensaje FCM sin contenido (`type = sync`, `ttl` 24 h; `apps/api/src/push/`) a los demás
dispositivos de la cuenta tras un push de sincronización; `TaskilloMessagingService.kt` sincroniza y
`lib/push/` registra el token (`PUT /me/push-token`). `apps/app/android/app/google-services.json` es
**opcional y no se sube**: sin él, la app compila y todo funciona salvo los avisos (el plugin de
Firebase y el servicio solo se activan si existe, `fcmEnabled` en `build.gradle.kts`). El servidor
necesita `FCM_PROJECT_ID`, `FCM_CLIENT_EMAIL` y `FCM_PRIVATE_KEY` (las tres o ninguna). Probar FCM en
local: con proyecto de Firebase, emulador con Google Play y esas variables en `.env`; sin proyecto,
solo el cableado (el servicio se puede probar con `adb shell am broadcast`). Tests de Kotlin:
`cd apps/app/android && ./gradlew :app:testDebugUnitTest`. Escenarios de comprobación:
`specs/006-widget-y-notificacion/quickstart.md`.

Gamificación (spec 007): cada completado lleva su copa (`task_completions.points_awarded` 0/1) y su día
de copas (`cup_date`, fijado con la zona del perfil cuando el servidor recibe el completado; no se
reasigna). La copa la decide solo el servidor: el `push` llama a `cups_recompute_day` (función SQL de la
migración 0006, bajo el cerrojo del usuario; `apps/api/src/cups/recompute.ts`) tras cada alta, revivir o
desmarcado, y los `tope` primeros completados vivos del día por `(completed_at, id)` valen 1
(`DAILY_CUP_CAP`, 20 por defecto). Las copas que cambian en otros completados viajan por el `pull`
normal. La app guarda la copa provisional (`points_awarded` NULL) y la estima con la misma regla
(`apps/app/lib/domain/cups/`); el cliente nunca manda la copa ni el día. Casos compartidos en
`packages/contrato/casos/copas.json` y `rachas.json` (los leen los tests de TS y de Dart). La racha se
**deriva** al leer de los totales por día, el historial de metas (`streak_goals`, `GET/PUT
/me/gamification`; una meta nueva rige desde mañana) y hoy: no hay proceso diario ni campos de racha en
`users`. Estadísticas en `apps/app/lib/features/stats/` (consultas sobre drift, sin red; ruta
`/perfil/estadisticas`; gráficos hechos con widgets). El grupo de una copa es el de la tarea viva (si
no, "Sin grupo"); `statsRankingProvider` ignora el filtro de grupo de la pantalla. La purga diaria no
borra una tarea que aún tenga algún completado (`purgeGuard`), así que no pierde copas. Widget y
notificación no cambian: completan por el mismo `push`. Comprobación manual:
`specs/007-gamificacion/quickstart.md` y `.claude/informes/007-gamificacion/verificacion.md`.

Social y privacidad (spec 008): **todo lo social va por rutas REST directas** (`apps/api/src/routes/social.ts`,
`invites.ts`, `group-privacy.ts`; lógica en `apps/api/src/social/`), nunca por `/sync`, y con
`requireLiveSession`. Las rutas sobre otra persona responden **solo** con `socialNotFound`
(`social/not-found.ts`): el mismo 404 en bytes, cabeceras y tiempo (suelo `notFoundFloor`) para "no existe",
"apagado", "bloqueado", "no es amigo" y "no comparte"; ninguna ruta escribe su propio 404 (lo vigila
`apps/api/test/social/route-guards.test.ts`). Toda respuesta 200 con datos de otro sale por `respondStrict`
(esquema `.strict()`; un campo de más es un 500). La clasificación de tareas (visible, `OCUPADO` u oculta) tiene
sus casos compartidos en `packages/contrato/casos/privacidad.json` (TS `social/classify.ts` y Dart
`lib/domain/social/classify.dart`); el **oráculo** `apps/api/test/social/oracle.ts` revisa el cuerpo HTTP en
bruto (notas, títulos privados, ids reales, zona, correo). Los ids del cuadrante de un amigo son aleatorios por
petición. Ranking: consulta directa sobre `task_completions`; solo cuentan las copas con `received_on - cup_date
<= RANKING_LATE_DAYS` (7; `received_on` lo fija el servidor al aplicar el alta o el revivir); banco en
`pnpm --filter api bench:ranking`. La privacidad de un grupo (`isVisibleToFriends`, `privateScheduleMode`) se
cambia **solo** con `PATCH /groups/{id}/privacy` (con red; el `push` ignora esos campos). App:
`lib/features/social/` (repositorio, `social_providers.dart` y pantallas) y `lib/features/profile/privacy_screen.dart`;
rutas `/social`, `/social/anadir`, `/social/solicitudes`, `/social/amigos/:userId` (+ `/cuadrante`),
`/perfil/privacidad` (+ `/bloqueados`) e `/invitacion`. La copia local (`social_cache` en
`shared_preferences`: amigos y el ranking actual, 7 días) se borra al cerrar o perder la sesión y al apagar lo
social; el detalle, el cuadrante y las invitaciones nunca se guardan. En memoria, cada dato social sale de una fuente `…SourceProvider` con el usuario en la clave y
las vistas leen el provider público, que solo mira la de la sesión actual: para refrescar se invalida la fuente. Invitaciones: `<origen de la API>/invitacion#<token>`
(el token va en el fragmento, solo se guarda su hash y nunca se escribe en logs); uso único, 7 días, 5 activas.
App Links de Android (T028): de momento solo el servidor (`/.well-known/assetlinks.json` con
`ANDROID_APP_LINK_SHA256`); la app aún no los declara (abierta hasta que haya dominio de producción; ver
`.claude/informes/008-social-y-privacidad/verificacion.md`), así que el enlace se pega en Añadir amigo.

Timeline y fotos (spec 009): **publicar solo se decide en el alta** (o al revivir) del completado por el `push`
(`publish` en `TaskCompletionInput`, y solo si el grupo es visible: regla `publicar` de
`packages/contrato/casos/privacidad.json`, TS `apps/api/src/posts/publish-rule.ts` y Dart
`lib/domain/social/publish_rule.dart`); después, publicar, retirar, el comentario y la foto van por rutas
directas `/me/completions/{id}/…` (`apps/api/src/routes/completions.ts`, con red) y el `push` no los toca en una
fila viva. Cada publicación tiene un `post_id` aleatorio, nuevo en cada publicación; me gusta, comentarios y
ocultaciones cuelgan de él, y el disparador `trg_task_completions_social` (migración 0008) los borra al retirar
o republicar y deja sin nada social un completado desmarcado. Borrar la tarea retira sus publicaciones y quita sus
fotos (conserva comentario y copa). Rutas de publicaciones en `apps/api/src/routes/posts.ts` y
`apps/api/src/posts/`: pasan por `resolveAccess` con destino publicación y responden el 404 uniforme de la 008.
Un comentario es idempotente por el `clientId` que manda la app (`POST /posts/{id}/comments`; columna de la
migración 0010, único por autor y publicación): reenviarlo da 200 con el mismo, y el `clientId` nunca sale en
una respuesta.
**Fotos por la API**, nunca con URL de subida: `PUT /me/completions/{id}/photo` con el WebP en el cuerpo (300 000
bytes como mucho); `apps/api/src/photos/webp.ts` valida la estructura y sanea (quita EXIF, XMP e ICC) antes de
guardar nada; cuota de 20 en 24 h en `photo_uploads` (0009). El almacenamiento va tras `PhotoStorage`
(`photos/storage.ts`; R2 por S3 con SigV4 propia en `s3-storage.ts` y `sigv4.ts`, y `memory-storage.ts` en los
tests: **los tests nunca tocan R2**). `R2_ACCOUNT_ID`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY` y `R2_BUCKET`, las
cuatro o ninguna (sin ninguna, fotos desactivadas y `photosEnabled: false` en `/me`); `pnpm --filter api r2:check`
las prueba contra R2 real (fuera de la CI). Lectura con URL prefirmada de 300 s, emitida solo tras el filtro: una
URL ya emitida sirve hasta caducar, salvo al retirar o desmarcar, que borran el objeto. **Recolección por
referencias** (`photos/gc.ts`): se borra de R2 y de `photo_objects` todo objeto que ningún completado referencia,
al momento tras cada cambio y cada 10 minutos dentro de la API (sin cron). Casos compartidos en
`packages/contrato/casos/fotos.json` y `textos.json` (comentarios: recorte y controles bidireccionales). Bancos:
`pnpm --filter api bench:timeline` y `timing:404`. App: base local drift v7 (sincronización versión 6), el
completado social en `apps/app/lib/features/completions/` (compositor de la ficha, sección del completado, hoja,
historial y fotos pendientes en `pending_photos`, que se suben tras cada sincronización con éxito) y el timeline en
`apps/app/lib/features/timeline/`. **El timeline no se guarda en disco**: fuentes `…SourceProvider` en memoria con
el usuario en la clave (como lo social de la 008) y caché de imágenes vaciada al cambiar de sesión
(`image_cache_guard.dart`). Toda foto firmada se pinta con `SignedPhoto`/`PostPhoto` (`post_photo.dart`), con
`errorBuilder`, para que la URL no llegue al log. Rutas `/perfil/historial` y `/social/publicaciones/:postId`;
el timeline es el primer segmento de Social. Comprobación: `specs/009-timeline-y-fotos/quickstart.md` y
`.claude/informes/009-timeline-y-fotos/verificacion.md`.

Asistente (spec 010): **parser local y voz, sin LLM** (la spec del LLM de respaldo será otra; no existe
`assistant_llm_opt_in`). Sin cambios de API, contrato (salvo los casos) ni esquema: el asistente crea la tarea con
el mismo repositorio local que el formulario, así que funciona sin red. El parser es el paquete Dart puro
`packages/task_parser` (`parseTask(texto, today:, nowMinutes:, groups:)`; sin reloj, red ni ficheros, y un test
vigila que `lib/` no importe `dart:io` ni Flutter): solo sale del título lo que acaba en un campo (nunca se pierde
una palabra) y lo que no entiende lo avisa (`ParseIssue`) en vez de ignorarlo. Gramática y decisiones en
`specs/010-asistente/contracts/gramatica.md` y `.claude/informes/010-asistente/decisiones.md`; los casos
compartidos están en `packages/contrato/casos/asistente.json` (425 frases con su resultado) y los lee el
test del paquete; **una frase que falle se añade como caso ahí**, nunca en un test suelto. App:
`apps/app/lib/features/assistant/` (pantalla `/asistente` a pantalla completa, tarjeta en vivo sin botón
«Interpretar», borrador, botón en Calendario y Cuadrante `assistant_button.dart`; «Más opciones» abre
`/tareas/nueva` con lo interpretado). **Voz** (`assistant/speech/`, detrás de `SpeechInput`): en Android,
`speech_to_text` 7.5.0 (único fichero que lo importa: `android_speech_input.dart`), solo tras un aviso que se
acepta una vez por usuario y dispositivo (`voice_notice.dart`; se retira en Perfil): prefiere el reconocimiento
del móvil y, si falta el español, el servicio del sistema, que puede enviar el audio a Google (en Android 11 o
anterior siempre es el servicio del sistema); nunca se guarda audio ni texto dictado; el micrófono se apaga al
salir, en segundo plano o con algo encima; si Android destruye la actividad con el permiso sin responder, el
plugin queda ocupado y se pide reiniciar Taskillo. **En Windows no se usa el plugin** (solo ofrece inglés):
el micrófono enfoca el campo y recuerda Windows + H (research R4; un test lo vigila). Si el dictado del
sistema no escribiera en un campo de Flutter, el micrófono se oculta en Windows. El `+` del widget y «Añadir» de la
notificación abren `/asistente` (`NewTaskTarget` en `widget_launch.dart`, sin tocar Kotlin ni la URI) con el
día del enlace por defecto. Comandos: `cd packages/task_parser && dart pub get && dart analyze && dart test`. Banco:
sección H de `apps/app/benchmark/rendimiento_main.dart` (500 caracteres, primera llamada y régimen; SC-003, menos
de 16 ms en un móvil de gama media). Comprobación: `specs/010-asistente/quickstart.md` y
`.claude/informes/010-asistente/verificacion.md`.

CI (`.github/workflows/ci.yml`): en cada PR y push a `main` corre la API (typecheck, tests con
PostgreSQL 16, build, contrato al día) y la app (modelos generados al día, analyze, test, APK
debug). Plan B local opcional: `scripts/pre-push.sample` (copiar a `.git/hooks/pre-push`; no está
instalado por defecto).

Despliegue: `.github/workflows/deploy.yml` (manual o tag `v*`) y `deploy/README.md` (runbook y
nombres de secretos). Validar workflows:
`MSYS_NO_PATHCONV=1 docker run --rm -v "$PWD:/repo" -w /repo rhysd/actionlint:latest` (en Git Bash).
