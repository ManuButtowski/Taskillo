# Research: Widget y notificación persistente (Android)

**Spec**: [spec.md](spec.md) · **Plan**: [plan.md](plan.md) · **Fecha**: 2026-12-14 · **Modelo**: Opus

Cada decisión lleva su porqué y lo que se descartó. Las marcadas **(supuesto)** salen de
suposiciones de la spec que Manuel aún no ha revisado; se implementan así salvo que él diga otra
cosa (lista en el informe de planificación y en `.claude/informes/006-widget-y-notificacion/decisiones.md`).

---

## R1. Reparto Dart ↔ Kotlin: Dart calcula, Kotlin pinta

**Decisión**: la app Flutter (Dart) calcula una **instantánea** de las ocurrencias pendientes de los
próximos 7 días (hoy + 6) con el motor de ocurrencias y la guarda con `home_widget`
(`HomeWidget.saveWidgetData`, `SharedPreferences` "HomeWidgetPreferences"). El código Kotlin del
módulo `app` **solo pinta** widget y notificación a partir de esa instantánea, elige el día de "hoy"
y oculta al momento lo que el usuario acaba de completar (R6). Formato en
[contracts/widget-snapshot.md](contracts/widget-snapshot.md).

**Por qué**:
- El motor de ocurrencias existe en Dart (y en TS) con su batería compartida; un tercer motor en
  Kotlin rompería el principio de "un único motor por lado".
- Con 7 días en la instantánea, el cambio de día (US1-6) y el reinicio del móvil (US3-5) se
  resuelven en Kotlin sin arrancar Dart.
- La constitución fija "Widget de Android en Kotlin/XML con `home_widget`".

**Descartado**: pintar el widget desde Dart (`home_widget` con imágenes renderizadas: lento, sin
lista desplazable); `glance`/Compose (otra dependencia y otro modelo; no aporta nada aquí); calcular
las ocurrencias en Kotlin.

## R2. "Hoy" del widget = "hoy" de la app

**Decisión**: la instantánea lleva la zona horaria que usa la app (`userTimeZoneProvider`: la del
perfil con sesión) y Kotlin calcula hoy con `LocalDate.now(ZoneId.of(zona))` (java.time con el
desugaring que ya está activado). Si la fecha de hoy no está en la instantánea (más de 7 días sin
que Dart la renueve), el widget muestra "Abre Taskillo para actualizar".

**Por qué**: SC-004 exige que el widget coincida con la lista de hoy de la app, y la app usa la zona
del perfil (research R10 de la 003). En el uso normal coincide con la del móvil, que es lo que dice
la spec. **(supuesto)** Si Manuel prefiere la zona del dispositivo aunque difiera del perfil, solo
cambia una línea en Kotlin y el texto de la spec.

## R3. Qué entra en la lista

**Decisión**: por día, las ocurrencias cuya **fecha efectiva de inicio** (tras `MOVE`) es ese día
(`RangeMode.belongs`, no `touches`: una tarea que empezó ayer y cruza la medianoche no entra), no
completadas, no saltadas, de tareas no borradas, y cuyo grupo no esté oculto en el widget (las
tareas sin grupo siempre entran, FR-007). Orden: con hora por `startTime` ascendente, después sin
hora; en empate, el orden en que las devuelve el motor (estable). Se excluyen también las tareas
con borrado pendiente (`pendingDeletionsProvider`) solo en el aislado principal; en segundo plano
no existe ese estado y no hace falta (el borrado se confirma o se deshace en segundos).

Cada elemento lleva la `occurrenceDate` **original** (la clave del completado, US4-2 de la 003),
no la efectiva.

## R4. Exclusión entre aislados: arrendamientos en SQLite

**Problema**: con el widget y FCM, hasta tres motores de Flutter pueden vivir a la vez en el mismo
proceso (la app, el de `workmanager` y otro `workmanager`). Los cerrojos actuales
(`TokenStore._cola`, `_AuthInterceptor._renovando`, el ciclo único de `SyncEngine`) solo valen
dentro de un aislado. Dos renovaciones con el mismo refresh token hacen que el servidor vea
reutilización y **revoque la familia** (`rotateRefreshToken`, sin margen): se cerraría la sesión.

**Decisión**: tabla local `cross_isolate_leases` (drift, solo local) y un servicio
`CrossIsolateLease` con tres nombres:

| Nombre | Lo que protege | Quién |
| :--- | :--- | :--- |
| `refresh` | leer el refresh token → `POST /auth/refresh` → guardar el nuevo | `_AuthInterceptor._renovar` en todos los aislados |
| `sync` | un ciclo completo de `SyncEngine` (push + pull) | `SyncEngine._cycle` en todos los aislados |
| `today` | leer la base y publicar la instantánea | `TodayPublisher` |

- **Adquirir** es una sola sentencia atómica (sin transacción explícita, para no caer en
  `SQLITE_BUSY` al promocionar un lector):
  `UPDATE cross_isolate_leases SET holder = ?, expires_at = ? WHERE name = ? AND (holder IS NULL OR expires_at < ?)`
  precedida de `INSERT OR IGNORE` de la fila. Si cambia una fila, es nuestro.
- Espera con sondeo cada 100 ms hasta un máximo (`refresh` 40 s, `sync` 60 s, `today` 10 s); si se
  agota, `LeaseTimeoutException` y quien llama lo trata como un fallo transitorio.
- **Caducidad** 60 s, renovada cada 20 s mientras dura el cuerpo; si el aislado muere, otro la toma
  al caducar. Liberar: `UPDATE ... SET holder = NULL WHERE name = ? AND holder = ?`.
- Orden fijo para evitar interbloqueos: `sync` puede tomar `refresh` dentro; `refresh` y `today`
  nunca toman otro.
- Se usa en **todas las plataformas** (en Windows hay un solo aislado y cuesta dos escrituras por
  ciclo): una sola ruta de código, probada en la CI.
- Dentro de `refresh`, el token se lee **otra vez** del almacén seguro: si otro aislado ya rotó, se
  usa el nuevo y nunca se presenta uno rotado.

**Por qué el almacén seguro es coherente entre motores**: `flutter_secure_storage` 11.2.0 en Android
guarda en `SharedPreferences` (`context.getSharedPreferences`), que es una sola instancia en memoria
por proceso; los motores de `workmanager` y el de la app comparten proceso (no se declara
`android:process`). Una escritura hecha por un motor la lee el otro al instante. Si algún día se
mueve un componente a otro proceso, esto deja de valer: lo dice un comentario junto a
`SecureRefreshTokenStorage`.

**Descartado**: margen de gracia en el servidor para la reutilización (debilita una regla de
autenticación del principio VII y la §4.5); bloqueo de fichero (`dart:io` `lock` no es fiable entre
aislados del mismo proceso); `IsolateNameServer` como mutex (no sobrevive a la muerte del aislado
y no hay caducidad); `BEGIN IMMEDIATE` con lectura y escritura (más complejo que una sentencia
atómica, mismo resultado).

## R5. Escrituras de otro motor y los `watch()` de la app abierta

**Problema**: drift solo avisa a los `watch()` de las escrituras de su propia conexión; lo que
escribe el motor de `workmanager` no refresca la app abierta.

**Decisión**:
1. Al terminar una tarea de segundo plano que escribió algo, el aislado de fondo busca el puerto
   `taskillo.db_changed` en `IsolateNameServer` y le envía un mensaje (sin datos). La app lo
   registra al arrancar y, al recibirlo, llama a `db.markTablesUpdated(db.allTables)`; si no hay
   puerto (la app no está viva), no pasa nada.
2. Al volver a primer plano (`AppLifecycleState.resumed`), la app hace lo mismo y pide una
   sincronización (ya lo hace el `SyncScheduler`).

**Por qué**: los dos motores comparten proceso, así que `IsolateNameServer` llega; si la app está
congelada, el mensaje espera en la cola. El paso 2 cubre lo que se escape.

## R6. Completar desde el widget y desde "Completar siguiente"

**Decisión**:
1. La casilla (y la acción `Completar siguiente`) envían un `PendingIntent` de **difusión** a
   `TodayActionReceiver` (Kotlin, `exported=false`) con `taskId`, `occurrenceDate` y la
   `generation` de la instantánea. `Completar siguiente` lleva **la ocurrencia concreta** que era la
   primera al pintar la notificación, no "la primera" calculada al tocar.
2. El receptor, en el hilo principal y sin red: apunta `taskId|occurrenceDate` en el conjunto de
   **ocultas** (preferencias propias `taskillo_today_state`), repinta widget y notificación sin ella
   y encola un trabajo único de `workmanager` (`taskillo.widget_action.task`, nombre único
   `widget-complete:<taskId>:<occurrenceDate>`, política `KEEP`, urgente con
   `RUN_AS_NON_EXPEDITED_WORK_REQUEST`, sin restricciones).
3. El trabajo (Dart): comprueba que la `generation` es la de `sync_state` (si no, descarta: es de
   otra sesión o cuenta), llama a `TasksRepository.complete(taskId, occurrenceDate:)` (idempotente:
   si ya existe el completado no hace nada), reconcilia las alarmas (US2-4), publica la instantánea,
   avisa a la app (R5) y encola `taskillo.sync.task` con red obligatoria (R8), que sube el
   completado ahora o al volver la red (US2-2).
4. Una oculta se olvida cuando llega una instantánea que ya no la contiene, o al cabo de 1 h (si el
   completado falló, la tarea reaparece), o cuando la instantánea pasa a `signedOut`.

**Por qué**: SC-001 pide que desaparezca en menos de 2 s; arrancar un motor de Dart tarda 1-3 s, así
que lo inmediato lo hace Kotlin. Un doble toque completa una sola (caso límite de la spec):

- **Ventana de 500 ms** (corrección del 2026-12-15, tras QA del bloque 6). No basta con que el
  segundo toque lleve la misma ocurrencia: en la casilla el receptor repinta al momento, la fila de
  abajo sube bajo el dedo y el segundo toque la completaría. El receptor ignora un `complete` que
  llegue menos de 500 ms después del anterior aceptado (`TodayModel.acceptsTap`). La marca va en
  preferencias aparte (`taskillo_today_taps`; las ocultas se podan en cuanto llega la instantánea),
  con `elapsedRealtime` (no le afecta cambiar la hora), y se renueva al soltar el proceso: un
  segundo toque en cola durante un arranque lento llega justo entonces. Vale también para
  `Completar siguiente`.
- El mismo toque repetido antes de repintar lleva la misma ocurrencia, y esa no se duplica (nombre
  único `KEEP` y completado idempotente en local y en el servidor).

**Por qué las colas de `workmanager` y no una cola propia**: la entrada del trabajo se guarda en la
base de WorkManager, que sobrevive a reinicios y a la muerte del proceso; Kotlin la construye con
`buildTaskInputData` del plugin (función pública: si el plugin la renombra, falla la compilación,
no la ejecución). El `callbackDispatcher` ya está registrado (renovación de alarmas).

## R7. Abrir la app desde la lista del widget

**Problema**: en una lista de widget (`RemoteViewsService`) todos los elementos comparten **una**
plantilla de `PendingIntent`; la casilla tiene que completar sin abrir la app y el título tiene que
abrirla.

**Decisión**: plantilla de difusión (mutable, componente explícito) hacia `TodayActionReceiver`;
el `fillInIntent` lleva la acción (`complete` u `open`). Para `open`, el receptor arranca
`MainActivity` con el enlace `taskillo://occurrence?task=<id>&date=<occurrenceDate>`. Se espera que el clic
en el widget dé permiso para abrir una actividad desde el receptor, pero las reglas de Android sobre
abrir actividades desde segundo plano cambian entre versiones y no está comprobado. **Comprobación obligatoria** en la tarea del widget, en emulador con API 26, 31, 34 y
la más reciente: si en alguna versión no abre, se cambia la plantilla a una actividad trampolín
transparente (`TodayActionActivity`, `Theme.Translucent.NoTitleBar`, `noHistory`,
`excludeFromRecents`, `taskAffinity=""`) que completa y termina sin pintar o abre la app. La
decisión final se anota en `decisiones.md`.

El botón `+` del widget, `Añadir` de la notificación y el toque en la notificación no van en
lista: usan `HomeWidgetLaunchIntent.getActivity(...)` con
`taskillo://new-task?date=<hoy>` y `taskillo://today`.

En Dart, `HomeWidget.initiallyLaunchedFromHomeWidget()` y `HomeWidget.widgetClicked` dan la URI;
`WidgetLaunchHandler` la traduce: `occurrence` → pestaña Calendario con el día elegido y
`selectedOccurrenceProvider(DetailDestination.calendar)` apuntando a esa ocurrencia;
`new-task` → `/tareas/nueva` con la fecha; `today` → `/`. Si la ocurrencia ya no existe, abre el día
sin detalle. Sin sesión, la URI se descarta (el router ya lleva a login).

## R8. Trabajos en segundo plano (`workmanager`)

| Tarea Dart | Nombre único | Política | Restricciones | Quién la encola |
| :--- | :--- | :--- | :--- | :--- |
| `taskillo.alarm_renewal.task` (existe) | `taskillo.alarm_renewal` | periódica 24 h, `keep` | ninguna | Dart al iniciar sesión. **Ahora también publica la instantánea** |
| `taskillo.sync.task` | `taskillo.sync` | `APPEND_OR_REPLACE` | red conectada; urgente | Kotlin (aviso FCM) y Dart (tras completar desde el widget) |
| `taskillo.widget_action.task` | `widget-complete:<taskId>:<fecha>` | `KEEP` | ninguna; urgente | Kotlin (`TodayActionReceiver`) |
| `taskillo.push_token.task` | `taskillo.push_token` | `REPLACE` | red conectada | Kotlin (`onNewToken`) |

- **«Urgente» solo en API 31 o superior** (corrección del 2026-12-15, tras QA del bloque 5):
  `workmanager_android` 0.10.9 no implementa `getForegroundInfoAsync`, que WorkManager exige para el
  trabajo expedito antes de Android 12. Desde Dart se encola sin `expedited`; desde Kotlin
  (`BackgroundWork.kt`, T021 y T026) `setExpedited` solo con `SDK_INT >= 31`. Vale también para R6.
- Todas pasan por `runBackgroundTask` (hoy en `lib/alarms/background.dart`; pasa a
  `lib/background/background_tasks.dart`) con un contenedor sin Riverpod
  (`BackgroundServices`): base `AppDatabase.enSegundoPlano()`, `TokenStore` con el almacén seguro,
  cliente `dio` de `crearApiClient` con el mismo `API_BASE_URL` compilado, `Outbox`, `SyncEngine`,
  `TasksRepository` (hoy en la zona del perfil), `AlarmService` y `TodayPublisher`, todos con el
  mismo `CrossIsolateLease`.
- Antes de hacer nada: perfil en caché (`prefs.reload()`), `sync_state.owner_user_id` igual al del
  perfil; si no, publica `signedOut` y termina con éxito.
- Sesión perdida en segundo plano (`onSesionCaducada`: refresh inválido o reutilizado): cancela las
  alarmas (como la app, punto 11 de la 003), publica `signedOut` y termina. No borra la base: lo
  hace la app al iniciar sesión otra cuenta, como hoy.
- `APPEND_OR_REPLACE` en `taskillo.sync`: un aviso que llega mientras corre un ciclo encola otro
  detrás (con `KEEP` se perdería el cambio llegado durante el ciclo). El servidor agrupa los avisos
  (R11), así que la cadena es corta.
- La app llama a `Workmanager().initialize(callbackDispatcher)` en cada arranque en Android (no
  solo al registrar la renovación), para que Kotlin pueda encolar aunque la renovación no se haya
  registrado aún.

## R9. Notificación persistente

**Decisión** (Kotlin, `TodayNotification`):
- Canal propio `today` ("Tareas de hoy"), `IMPORTANCE_LOW` (sin sonido ni vibración),
  `setOngoing(true)`, `setOnlyAlertOnce(true)`, `setSilent(true)`, `setShowWhen(false)`, icono
  pequeño de las alarmas (spec 005), etiqueta `taskillo_today` + id 1 (no choca con los ids
  autoincrementales de las alarmas, que no llevan etiqueta).
- Título "Tareas de hoy"; texto "3 pendientes" / "1 pendiente" / "Nada pendiente hoy";
  `InboxStyle` con hasta 6 líneas "09:30  Título" (sin hora, solo el título) y resumen "y N más".
- Acciones: `Completar siguiente` (solo si hay pendientes; R6) y `Añadir` (R7). Tocarla abre `/`.
- **Pantalla de bloqueo: `VISIBILITY_SECRET`** en la notificación y en el canal. **(supuesto)**
  Con `VISIBILITY_PRIVATE` Android muestra el contenido completo si el usuario tiene "Mostrar todo
  el contenido" en la pantalla de bloqueo (lo habitual), y FR-006 no se cumpliría; con `SECRET` no
  aparece en la pantalla de bloqueo, ni siquiera el número. Si Manuel quiere ver el número
  bloqueado, la alternativa es `PRIVATE` + `publicVersion` aceptando que con ese ajuste del sistema
  se ven los títulos.
- Se vuelve a publicar en cada repintado si está activada (Android 14+ permite descartarla:
  reaparece con el siguiente cambio, caso límite de la spec), tras reiniciar (receptor de
  `BOOT_COMPLETED` y `MY_PACKAGE_REPLACED`) y a medianoche (R10). Con `signedOut` o desactivada, se
  cancela.
- El ajuste vive en "HomeWidgetPreferences" (`notification_enabled`) para que Kotlin lo lea al
  arrancar el móvil. Es **del dispositivo**, no de la cuenta: **(supuesto)** cerrar sesión quita la
  notificación pero no apaga el ajuste; al iniciar sesión de nuevo vuelve a aparecer.
- Permiso: al activarlo en Perfil, `requestNotificationsPermission()` de
  `flutter_local_notifications` (ya está). Denegado → el interruptor vuelve a apagado y un
  `AppNotice` explica cómo concederlo en Ajustes del sistema (US3-1).

## R10. Cambio de día y de hora sin Dart

**Decisión**: tras cada repintado, Kotlin programa con `AlarmManager.setWindow` y una ventana de
10 minutos (inexacta, sin permiso de alarmas exactas) un aviso a `TodayRefreshReceiver` para las
00:01 del día siguiente en la zona de la instantánea; además repinta con `ACTION_TIME_CHANGED`,
`ACTION_TIMEZONE_CHANGED`, `BOOT_COMPLETED` y `MY_PACKAGE_REPLACED`. La renovación diaria de 24 h
(R8) regenera la instantánea de 7 días. `updatePeriodMillis = 0` (no se usa el refresco periódico
del sistema: gasta batería y no hace falta).

**Corrección del 2026-12-15** (tras QA del bloque 6): antes se usaba `setAndAllowWhileIdle`, que
programada con horas de antelación queda con una ventana de 1 h (`dumpsys alarm`, API 36): el widget
podía enseñar el día anterior hasta las 01:01. Con `setWindow` el retraso es como mucho de 10 minutos
(el mínimo que respeta Android 12) y se acepta. A cambio, `setWindow` no se entrega con el móvil en
reposo profundo (Doze): llega en una ventana de mantenimiento o al salir del reposo, por ejemplo al
encender la pantalla, así que antes de que se pueda mirar el widget.

## R11. Avisos del servidor (FCM HTTP v1)

**Decisión**:
- Interfaz propia `PushSender` (`apps/api/src/push/`), con `FcmPushSender` y `NoopPushSender`
  (principio V). Sin `firebase-admin`: el token OAuth se obtiene con `jose` (ya es dependencia):
  JWT RS256 firmado con la clave de la cuenta de servicio (`iss` = `FCM_CLIENT_EMAIL`, `scope`
  `https://www.googleapis.com/auth/firebase.messaging`, `aud`
  `https://oauth2.googleapis.com/token`, 1 h) → `POST https://oauth2.googleapis.com/token`; se
  guarda en memoria hasta 5 min antes de caducar.
- Mensaje: `POST https://fcm.googleapis.com/v1/projects/{FCM_PROJECT_ID}/messages:send` con
  exactamente `{ message: { token, data: { type: 'sync' }, android: { priority: 'HIGH', ttl: '86400s', collapse_key: 'sync' } } }`.
  **Nada más** (FR-009; lo comprueba un test sobre el cuerpo enviado).
- Respuesta 404 `UNREGISTERED` o 400 `INVALID_ARGUMENT`, leídos **solo de `details[].errorCode`** (el
  `error.status` gRPC no basta: un 400 del mensaje o de la configuración borraría todos los tokens) →
  se registra `push_token_invalid` (estado y código, sin datos) y el token ya no vale: se borra de ese
  dispositivo (`UPDATE devices SET fcm_token = NULL WHERE id = ? AND fcm_token = ?`) (FR-010).
  Otros errores, tiempo agotado (5 s) o fallo del token OAuth → se registra
  `push_send_failed` con el código, **nunca el token** ni el id de usuario, y no se reintenta: la
  app sincroniza al abrir y cada 30 s (FR-011).
- Sin variables `FCM_*` → `NoopPushSender` y un aviso `push_disabled` al arrancar.

**Cuándo se avisa**: tras un `POST /sync/push` que devuelve 200 con algún resultado `applied` o
`conflict` (los dos cambian datos; `unchanged`, `duplicate`, `gone` y `rejected` no). Se llama
sin esperar (`void`), fuera de la transacción y después de responder; cualquier error se captura
dentro.

**A quién** (`selectPushTargets`, principio II): dispositivos del **mismo `user_id` del token**,
con `fcm_token` no nulo y con al menos una sesión **viva** (no rotada, no revocada, sin caducar),
excluida la familia del emisor (un dispositivo ↔ una familia). Así:
- cerrar sesión borra el dispositivo (ya lo hace `deleteDeviceByFamily`) → no hay fila;
- cerrar todas, cambiar o recuperar la contraseña revocan las sesiones pero no borran el
  dispositivo → el filtro de sesión viva lo excluye;
- la caducidad de 30 días → igual.

**Agrupación**: por dispositivo, como mucho un aviso cada 10 s; si llega otro dentro de la ventana,
se programa uno solo al final de la ventana (con `unref()`). En memoria, en el único proceso de la
API (el VPS corre un contenedor). Un móvil con muchos cambios seguidos recibe 1 aviso por ventana:
SC-002 (< 1 min) y SC-005 (batería).

**Prioridad alta**: Android puede rebajarla si la app no muestra nada al recibirla; con la
notificación desactivada puede llegar como normal y retrasarse en reposo profundo. Es aceptable para
SC-002 (9 de 10), y se mide en la prueba de extremo a extremo.

## R12. Registro del token FCM en el servidor

**Decisión**: `PUT /me/push-token` `{ token }` y `DELETE /me/push-token`, ambos `204`
([contracts/api.md](contracts/api.md)). El dispositivo es el de la familia del token de acceso,
**con una sesión viva** (si no hay, `401`): un token de acceso de una familia revocada (ventana S2
de hasta 15 min) no puede registrar nada. Solo `platform = 'android'` (si no, `409
unsupported_platform`; también lo impone un `CHECK` en la base). Un token es único: en la misma
transacción se quita de cualquier otra fila que lo tuviera (el móvil cambió de cuenta sin cerrar
sesión y su sesión caducó). Esa fila puede ser de otra cuenta: solo se pone a `NULL` su
`fcm_token`, sin leer ni devolver nada de ella.

En la app (`PushRegistration`, solo Android): con sesión activa, al arrancar y tras iniciar sesión,
pide el token a Kotlin (`MethodChannel('taskillo/push').getToken`, `null` si Firebase no está
configurado) y lo registra si `(token, deviceId)` difiere del último registrado (preferencias).
`onNewToken` en Kotlin encola `taskillo.push_token.task` con el token. Al cerrar sesión se borra el
registro local (el servidor ya borra el dispositivo).

## R13. FCM en Android sin `firebase_core` de Flutter

**Decisión**: la dependencia es **solo de Gradle** en `apps/app/android/app`:
`platform("com.google.firebase:firebase-bom:<última>")` + `com.google.firebase:firebase-messaging`.
El plugin `com.google.gms.google-services` se declara en `settings.gradle.kts` con `apply false` y
se aplica en `app/build.gradle.kts` **solo si existe `app/google-services.json`** (ignorado por Git,
lo descarga Manuel de la consola de Firebase). Un `manifestPlaceholders["fcmEnabled"]` habilita el
`TaskilloMessagingService` solo en ese caso. Sin el fichero (CI, PC sin configurar) la app compila
y funciona igual, sin avisos (FR-011 y "móvil sin servicios de Google").

- `TaskilloMessagingService : FirebaseMessagingService`: `onMessageReceived` con `type = sync` →
  si `MainActivity` está en primer plano (bandera estática en `onResume`/`onPause`), llama al canal
  `taskillo/push` método `syncRequested` y la app hace `requestSync()`; si no, encola
  `taskillo.sync.task` (R8). `onNewToken` → R12.
- `MainActivity` registra el canal `taskillo/push` (`getToken`) en `configureFlutterEngine`.

**Por qué**: `firebase_core` de Flutter declara Windows y arrastra el SDK de C++ de Firebase al build
de escritorio (FR-013 dice que Windows no cambia); `firebase_messaging` de Flutter tampoco aporta
nada que no haga el servicio Kotlin de 30 líneas. Coste 0 € (FCM está en la constitución).

**Descartado**: `firebase_messaging` + `firebase_core` (rompe o engorda Windows y la CI); claves en
un `.properties` propio con `FirebaseOptions` a mano (más código que el plugin de Gradle, mismo
resultado).

## R14. Visibilidad por grupo en la sincronización

**Decisión**: `task_groups.is_visible_in_widget BOOLEAN NOT NULL DEFAULT TRUE` (nombre de la §5.2).
En el contrato, `TaskGroupInput.isVisibleInWidget` es **opcional y admite `null`**; si falta o es
`null`, el servidor **conserva** el valor guardado (y en un alta, `TRUE`): `toValues` no incluye la
columna y `sameContent` no la compara. `TaskGroupRow.isVisibleInWidget` es obligatorio.

**Por qué**: el push envía la fila completa y la cola enviada es inmutable: los cambios de grupo ya
encolados por una app anterior (o la app de Windows sin actualizar) no llevan el campo, y no deben
volver a poner `TRUE` lo que otro dispositivo puso a `FALSE`. `null` también vale porque el
generador de Dart podría serializar un opcional como `null`.

En la app: columna `is_visible_in_widget` en `task_groups` de drift (versión 4 del esquema),
`kSyncSchemaVersion` 2 → 3 (las filas sin cambios pendientes se vuelven a descargar y así reciben
el campo: `ALTER TABLE ... ADD COLUMN` no pasa por `sync_touch()` y no cambia su `server_seq`). La
app siempre envía el valor.

**Riesgo aceptado**: un grupo con un cambio pendiente de antes de actualizar la app conserva su fila
local (con `TRUE` por defecto) y, al editarlo otra vez antes de recibir el pull, podría subir `TRUE`
sobre un `FALSE` puesto en otro móvil. Requiere dos móviles y un cambio pendiente justo en la
actualización; se corrige tocando el interruptor.

## R15. Pruebas de la parte nativa

**Decisión**: la lógica Kotlin que no necesita Android (leer la instantánea, elegir hoy, filtrar
ocultas y caducarlas, textos de la notificación y plurales, "siguiente" de `Completar siguiente`,
hora de la próxima medianoche) va en clases puras (`TodayModel`, `TodayTexts`) con **JUnit 4** en
`apps/app/android/app/src/test/`, y la CI añade `./gradlew :app:testDebugUnitTest` tras el APK.
Lo que depende del sistema (widget, notificación, receptores, FCM) se prueba en emulador con
capturas por `adb` en cada tarea (Desarrollo) y en el móvil real ([MANUEL]). Sin Robolectric
(pesado y lento en la CI).

## R16. Diseño del widget

**Decisión**: sigue el estilo de la spec 005 (tokens de `theme.dart`, color del grupo como barra o
punto, gris neutro sin grupo, `colorSinGrupo`). Cabecera con "Hoy" + fecha corta y botón `+`
(48 dp); filas con casilla (icono, 48 dp, `contentDescription` "Completar <título>"), hora y título
en una línea con elipsis. Colores en `values/` y `values-night/` (claro y oscuro). Redimensionable
(`resizeMode="horizontal|vertical"`, mínimo 2×2 celdas), `previewLayout` (API 31+) y
`previewImage`. Estados: lista, vacío ("Nada pendiente hoy"), sin sesión ("Inicia sesión en
Taskillo", toca para abrir) y desactualizado (R2). Un solo diseño, sin ajustes por widget
**(supuesto de la spec)**.
