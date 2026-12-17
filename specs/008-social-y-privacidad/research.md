# Research: Social y privacidad (spec 008)

Planificado con Opus (contrato de privacidad, esquema y autorización). Cada decisión lleva su
porqué y las alternativas descartadas. Lo marcado **(supuesto)** es un valor por defecto que
Manuel puede cambiar (lista en `.claude/informes/008-social-y-privacidad/decisiones.md`); si lo
cambia, el Director ajusta la tarea afectada.

## R0. Supuestos de la spec que no se cumplen en el código

- **Las columnas de privacidad no existen.** La spec dice que la visibilidad y el modo
  `BUSY`/`HIDDEN` de cada grupo "ya existen en la spec 002" y el encargo da por hechas
  `users.social_enabled` y `share_schedule`. No es así: la 001 y la 002 las dejaron fuera por el
  principio VI (`specs/001-cuenta-y-sesiones/data-model.md`, `specs/002-grupos-y-sincronizacion/
  data-model.md`) y `apps/api/test/db/sync-schema.test.ts` exige que falten. La 008 las crea
  (migración 0007) y añade sus controles en la app (editor de grupo y Privacidad). No cambia el
  alcance de la spec: sus historias ya piden esos controles.
- **`friendships.status = 'blocked'`** de §5.2 no sirve para un bloqueo unilateral y silencioso
  (R1). Se sustituye por una tabla de bloqueos aparte; §5.2 se actualiza al cerrar (T026).
- **Cambiar el nombre de usuario y borrar la cuenta** no existen como funciones (no hay ruta). Los
  casos límite de la spec se cubren solo por construcción: las relaciones van por `user_id` (no por
  nombre) y todas las FK nuevas son `ON DELETE CASCADE`. Test a nivel SQL del borrado (T002).

## R1. Esquema de amistades, bloqueos e invitaciones

**Decisión.** Tres tablas nuevas (detalle en `data-model.md`):

- `friendships`: una fila por pareja (`uq_friendships_pair` sobre `LEAST/GREATEST`), con
  `requester_id`, `addressee_id` y `status` en `pending | accepted | declined`.
- `user_blocks`: `(blocker_id, blocked_id)`, dirigida. Bloquear es unilateral; dos personas pueden
  bloquearse a la vez.
- `friend_invites`: enlaces de invitación con `token_hash`, caducidad, revocación y uso único.

Máquina de estados (todas las transiciones bajo `pg_advisory_xact_lock(2008, hashtext(pareja))`,
para que dos solicitudes cruzadas simultáneas acaben en una sola fila `accepted`, FR-004):

| Acción de V sobre T | Fila existente | Resultado |
| :--- | :--- | :--- |
| Solicitar | ninguna | `pending` (V→T) |
| Solicitar | `pending` o `declined` de V→T | sin cambios; V ve "sin respuesta" (no revela el rechazo) |
| Solicitar | `pending` o `declined` de T→V | pasa a `accepted` (cruzadas o V cambia de idea) |
| Solicitar | `accepted` | `409 already_friends` |
| Aceptar | `pending` de T→V | `accepted`; si no, 404 uniforme |
| Rechazar | `pending` de T→V | `declined`; si no, nada (204 siempre) |
| Eliminar | `accepted`, o `pending`/`declined` de V→T | se borra la fila (204 siempre) |
| Bloquear | `accepted` o `pending`/`declined` de V→T | se borra la fila y se crea el bloqueo |
| Bloquear | `pending` de T→V | pasa a `declined` (T sigue viendo "sin respuesta") y se crea el bloqueo |

**Por qué.**

- `declined` en vez de borrar: si al rechazar desapareciera la solicitud enviada, el emisor sabría
  que le han rechazado (FR-003). Con `declined` el emisor ve lo mismo que con `pending`.
- Bloqueo en tabla aparte: con un único `status = 'blocked'` por pareja no caben dos bloqueos
  mutuos, desbloquear no sabe a qué estado volver y la fila choca con la de amistad (una por pareja).
- Bloquear con una solicitud entrante pendiente la pasa a `declined` y no la borra: así el
  bloqueado no ve ningún cambio (el bloqueo es silencioso). Con una amistad aceptada sí desaparece
  (FR-005), y para el otro eso es indistinguible de que le eliminen, apague lo social o borre la
  cuenta.
- Cerrojo consultivo por pareja: el índice único no basta, porque la decisión depende de quién
  pidió primero (leer, decidir y escribir). El espacio `2008` no choca con el `2006` del token push.

**Alternativas descartadas.**

- Una fila por sentido (dos filas por amistad): duplica el estado y complica "una sola relación".
- `status = 'blocked'` de §5.2: ver arriba.
- Borrar la solicitud al rechazar: revela el rechazo.
- `INSERT ... ON CONFLICT` sobre el índice de expresión sin cerrojo: no cubre la regla de quién
  pidió primero ni el caso "rechazada y vuelta a pedir".

**Lo que ya existe en `users`.** `username` (CITEXT, único, `^[a-z0-9_]{3,30}$`), `display_name`
y `timezone`. Se añaden `social_enabled` y `share_schedule` (`BOOLEAN NOT NULL DEFAULT FALSE`). En
`task_groups` se añaden `is_visible_to_friends` (`FALSE`) y `private_schedule_mode` (`'BUSY'`).

## R2. Respuesta uniforme 404 (FR-010, SC-002) y antienumeración

**Decisión.**

1. **Un solo cuerpo.** Toda petición sobre otro usuario que no supera el filtro responde con el
   mismo `404` y el mismo cuerpo constante `{"error":{"code":"not_found","message":"No
   encontrado."}}` (mismas cabeceras salvo `Date`). Lo produce un único ayudante,
   `socialNotFound(c)` en `apps/api/src/social/not-found.ts`; ninguna ruta escribe su propio 404.
2. **Una sola consulta de acceso.** `resolveAccess` (`apps/api/src/social/access.ts`) obtiene en
   **una** sentencia SQL todos los hechos (existe, lo social y compartir del destino, amistad
   aceptada, bloqueo en cada sentido) y `decideAccess` (función pura) decide. "No existe" y "sin
   permiso" recorren exactamente el mismo camino: una consulta indexada y la misma decisión.
3. **Suelo de tiempo.** Las respuestas 404 de estas rutas no salen antes de un suelo fijo
   (`startMinDuration` con `ctx.timing`, 50 ms, el mismo mecanismo que el registro), para que el
   ruido de una consulta no distinga los casos. El 200 no lo necesita: el estado ya lo dice.
4. **Orden fijo de comprobaciones** (las que no revelan nada del otro van primero):
   1. V tiene lo social apagado → `403 social_disabled` (depende solo de V).
   2. T no existe, T bloqueó a V, T tiene lo social apagado → 404 uniforme. En lecturas de amigo,
      además: sin amistad `accepted` o, en el cuadrante, `share_schedule` apagado → 404.
   3. T es V → `422 self` (búsqueda, solicitud, invitación) o 404 (lecturas por id).
   4. V bloqueó a T → `409 blocked_by_you` (solicitud, invitación). V ya lo sabe.
   5. Estado de la relación (`409 already_friends` y el resto de R1).
5. **Búsqueda exacta y límite.** `POST /social/lookup {username}` (cuerpo, no ruta ni query: no
   acaba en los logs de la API ni del proxy). Sin coincidencias parciales ni listas. Límite por
   usuario compartido por las tres vías que revelan existencia por nombre o token (búsqueda,
   solicitud por nombre e invitación): **10 por minuto y 60 por hora** (`socialLookup`). Cuenta
   todos los intentos, no solo los fallidos (si contara solo los 404, el propio límite revelaría
   qué nombres existen). El 429 llega igual exista o no el nombre.
6. **Las operaciones de escritura sobre una relación son idempotentes** (`DELETE /friends/{id}`,
   rechazar, bloquear, desbloquear, revocar invitación): siempre `204`, sin distinguir si había algo
   que cambiar. Así no sirven para sondear.

**Cómo se prueba.** Tests de la matriz completa (T010): para cada ruta con destino, los casos de
`privacidad.json` (`acceso`) comparan el estado, las cabeceras y los **bytes** del cuerpo del 404
con los de un id o nombre que no existe; un contador de sentencias sobre la conexión comprueba que
los dos caminos lanzan las mismas; el suelo se comprueba con el reloj falso (sin medir tiempo
real, regla de `reglas-de-errores.md`). La comparación de tiempos real (medianas de 200 peticiones)
es un guion de verificación (`quickstart.md`, escenario G), no un test de CI.

**Alternativas descartadas.**

- `403` para "existe sin permiso": revela la existencia.
- Comprobar en varias consultas (primero existe, luego amistad...): el número de consultas delata
  el caso por tiempo.
- Suelo en todas las respuestas (también 200): solo añade latencia.
- Búsqueda con `GET /users/{username}`: el nombre buscado acaba en los logs.

**Residuo aceptado.** El registro (spec 001) revela `username_taken` a quien tiene un código de
correo válido: un atacante con cuentas de correo puede comprobar si un nombre existe aunque su
dueño tenga lo social apagado. Está limitado (registro por IP y correo) y es inherente a nombres
únicos. Se anota para la auditoría.

## R3. Cuadrante de un amigo filtrado en el servidor (§5.5, FR-012, FR-013, FR-021)

**Decisión.** `GET /friends/{userId}/schedule?date=YYYY-MM-DD` en
`apps/api/src/social/schedule.ts`, con privacidad **por construcción** en cuatro capas:

1. **El SQL ya no trae lo que no se puede ver.** La consulta de tareas del amigo hace `LEFT JOIN`
   con su grupo vivo y devuelve `title` solo si el grupo es visible (si no, `NULL`), nombre y color
   del grupo solo si es visible, y **excluye** en el `WHERE` las tareas de grupos no visibles en
   `HIDDEN`. Nunca selecciona `notes`, alarmas ni `id` de grupo hacia fuera del módulo. Las tareas
   sin grupo (o con grupo borrado) son `BUSY` (§5.5). Las excepciones se cargan solo para las
   tareas que quedan.
2. **El motor de siempre.** Se reutiliza `occurrences(input, range, 'touches')` de
   `apps/api/src/occurrences/engine.ts` para el día D (incluye la que empieza a las 23:00 del día
   anterior y cruza la medianoche). Sin completados: el estado "hecha" no se comparte (no lo pide la spec).
   Solo ocurrencias con hora.
3. **Tipo propio de salida.** `FriendScheduleItem` (`apps/api/src/social/schemas.ts`) es una
   unión discriminada por `masked`, con campos en **lista blanca**:
   - visible: `{ id, masked: false, title, date, startTime, durationMinutes, groupName, colorHex }`;
   - ocupado: `{ id, masked: true, title: "OCUPADO", date, startTime, durationMinutes, colorHex:
     "#9CA3AF" }` (`durationMinutes` es `null` si la tarea no tiene duración).

   El mapeo se escribe campo a campo (prohibido `...` sobre filas de la base o del motor). `id` es
   `crypto.randomUUID()` nuevo **en cada petición y para todos los elementos** (también los
   visibles: el contrato no expone ningún id real). Sin `taskId`, `groupId`, `notes`, `done` ni zona.
   Orden: `date`, `startTime`, `durationMinutes` (nulos primero), visibles antes que ocupados,
   `title`.
4. **Respuesta validada en estricto.** Antes de enviar, `respondStrict(c, FriendScheduleResponse,
   body)` hace `parse` con esquemas `.strict()` en todos los niveles: un campo de más es un `500`
   (fallo cerrado), nunca una fuga. Un test fuerza un campo de más y espera el 500.

Acceso y datos se leen en **una transacción `REPEATABLE READ READ ONLY`**: lo que se ve corresponde
a un único instante, y un cambio confirmado antes de la petición ya rige (FR-011).

**Oráculo de QA (FR-021, SC-001).** `apps/api/test/social/oracle.ts`: dado el cuerpo **en bruto**
de la respuesta y la base, reúne todas las cadenas que no pueden salir (título, notas y nombre de
grupo de tareas `BUSY`/`HIDDEN`/sin grupo, nombres y colores de grupos no visibles, todos los
`id` de tareas, grupos, excepciones y completados del amigo, su zona y su correo) y falla si
cualquiera aparece en el texto (sin distinguir mayúsculas, también en su forma escapada JSON).
Además, ningún UUID del cuerpo puede existir en ninguna tabla. Los datos de prueba usan cadenas
centinela únicas (`SECRETO-TITULO-…`) y colores que no usa ningún grupo visible.

**Alternativas descartadas.**

- Cargar las tareas completas y filtrar en TypeScript: los datos ocultos pasarían por la memoria
  del proceso y un error de mapeo los sacaría. Con el filtro en SQL ni siquiera llegan.
- Reutilizar `TaskRow` o el DTO del propietario con campos a `null`: cualquier campo nuevo del
  propietario saldría solo.
- Fusionar bloques `OCUPADO` solapados: más privado, pero §5.5 define un bloque por tarea. Se anota
  como mejora posible, sin implementarla.
- Enviar la zona horaria del amigo para convertir horas: revela su ubicación aproximada
  **(supuesto: no se envía)**; la pantalla dice "Horario local de <nombre>".

## R4. Rankings entre amigos (FR-014 a FR-019, SC-005, SC-006)

**Decisión.** `GET /friends/ranking?period=week|month|year&date=` y
`GET /friends/{userId}/cups?period=&date=` en `apps/api/src/social/ranking.ts`.

- **Periodo.** `date` es el ancla (por defecto, hoy en la zona de quien consulta). Semana de lunes a
  domingo, mes natural, año natural. Se filtra por `cup_date BETWEEN from AND to`: `cup_date` ya es
  el día local de cada persona (spec 007), así que "cada amigo cuenta con su día local" sale solo.
- **Miembros.** Quien consulta (con lo social encendido; si no, `403 social_disabled`) y sus amigos
  `accepted` con `social_enabled`. Un amigo eliminado, bloqueado o que apaga lo social desaparece en
  la siguiente consulta: no hay copia en el servidor.
- **Total.** `SUM(points_awarded)` de completados vivos del periodo que **cuentan para amigos**
  (FR-019, abajo). Incluye todos los grupos (FR-015). La misma regla para todos, también para mí:
  si mi fila usara otra regla, yo vería un orden distinto del que ven mis amigos.
- **Orden y empates (FR-018).** `cups DESC, username ASC` (único y en minúsculas, así que es total y
  reproducible). Posición de competición: empatados comparten posición (1, 1, 3).
- **Desglose (FR-016).** Por grupo **efectivo actual** de la tarea (regla de la 007): grupo vivo y
  visible → `{ name, colorHex, cups }`; el resto (no visible, sin grupo, grupo borrado) suma en
  `others`. Sin `id` de grupo en ninguna entrada. `sum(groups) + others = total`.
- **Racha (FR-014).** La racha actual de cada miembro con la misma regla que la app (`rachas.json`),
  portada a TypeScript (`apps/api/src/cups/streaks.ts`, T013) y calculada en el servidor con el
  "hoy" de la zona de cada miembro. Se leen los totales diarios de los últimos 64 días de todos los
  miembros en una consulta; quien llega al borde de la ventana (su racha podría seguir antes) lee
  además, en **una única consulta** para todos ellos, el resto de su historia (cada fila se lee como
  mucho una vez; el resultado es exacto). Las dos consultas van con `LATERAL` por miembro, por el
  índice `(user_id, cup_date)`. *(Cambio de T016: la primera versión duplicaba la ventana con
  consultas solapadas y el anual quedaba al borde del presupuesto; ver `decisiones.md` y
  `.claude/informes/008-social-y-privacidad/rendimiento.md`.)* Usa **todas** sus copas, igual que la
  ve él en su perfil **(supuesto)**.
- **Sin agregados ni caché.** Consulta directa sobre `task_completions` con el índice existente
  `idx_task_completions_cup_day (user_id, cup_date) WHERE deleted_at IS NULL`. Desmarcar una copa
  de un periodo cerrado la quita del ranking en la siguiente consulta (borrado lógico + reparto de
  la 007).

**FR-019 (reloj manipulado).** Columna nueva `task_completions.received_on DATE NOT NULL`: el día,
en la zona del perfil, en que **el servidor** aplicó el alta o el revivir del completado. La
escribe `normalize` en la misma consulta que ya calcula `cup_date` (`now()` del servidor, nunca un
dato del cliente). Una copa cuenta para amigos si `received_on - cup_date <= RANKING_LATE_DAYS`
(variable de entorno, 0..60, por defecto 7). Fechas puras, sin zona al consultar.

- Completados existentes: se rellenan con `(created_at AT TIME ZONE users.timezone)::date` (el
  primer alta en el servidor). No hay datos en producción, así que la imprecisión con filas
  revividas antes de la 0007 no importa.
- Desmarcar: la copa deja de contar (fila borrada). Revivir más tarde: nuevo `received_on`; si han
  pasado más de 7 días desde su día, ya no cuenta para amigos (sí en las estadísticas personales).
- El relleno **no** debe subir `server_seq` (la columna no viaja en el `pull`): la migración
  desactiva el disparador `trg_task_completions_sync` solo durante el `UPDATE`.
- `received_on` no sale en ninguna respuesta (`TaskCompletionRow` no cambia).

**Rendimiento (SC-005).** Con 201 miembros y un año a 5 completados/día son ~370 000 filas
recorridas por índice para el anual; semana y mes, muchas menos. Guardias (T016): test que comprueba
con `EXPLAIN` que el total usa `idx_task_completions_cup_day` y un banco (`pnpm bench:ranking`, fuera
de la CI) con 200 amigos y un año de datos; presupuesto del servidor 500 ms para el anual (deja
margen para red y pintado dentro de los 2 s). Si no llega, el primer remedio es un índice que
incluya `points_awarded` y `received_on` (`INCLUDE`), decisión del Director.

**Alternativas descartadas.**

- Tabla de agregados diarios mantenida en `cups_recompute_day`: más rápida, pero es una segunda
  fuente de verdad y otro relleno; queda como plan B si el banco falla.
- Caché de racha por usuario: la 007 decidió no guardar la racha; recalcularla con ventana es
  barato y siempre correcto.
- `received_at TIMESTAMPTZ` y comparar con la zona al consultar: un cambio de zona movería la
  regla; con `received_on` la decisión se toma al recibir.
- Fiarse de `created_at`: no cambia al revivir.
- Excluir solo de los rankings de los demás pero no del mío: dos órdenes distintos del mismo
  ranking.

**Sobre el plazo de 7 días.** Ver `decisiones.md`: se mantiene, porque el límite real es el tope
de 20 copas al día (con tareas de relleno se consigue lo mismo sin tocar el reloj), y 7 días cubren
un móvil sin red durante un viaje. Se propone revisarlo con uso real, sin cambiar la spec.

## R5. Interruptor social, compartir y visibilidad de grupo (FR-007, FR-008, FR-011)

**Decisión.**

- **Ajustes del usuario** por `PATCH /me` (`socialEnabled`, `shareSchedule`), que exige red como el
  resto del perfil. `GET /me` los devuelve (solo al propio usuario). Cada dispositivo los relee al
  volver a primer plano (como `/me/gamification`). Compartir efectivo = `social_enabled AND
  share_schedule`.
- **Privacidad de un grupo** por una ruta directa, `PATCH /groups/{groupId}/privacy`, con red. La
  ruta toma el cerrojo de sincronización del usuario y escribe con `sync_touch()` (nueva `version`
  y `server_seq`), así que llega a los demás dispositivos por el `pull` de siempre, y avisa por FCM
  como un `push`. `TaskGroupRow` lleva los dos campos; `TaskGroupInput` **no**: el `push` los ignora
  aunque lleguen (guardia).
- Nada se guarda en caché en el servidor: cada consulta de un amigo lee el estado vigente (FR-011).

**Por qué la visibilidad de grupo no va por la cola offline.** Con "gana el último en llegar", un
dispositivo que lleva días sin red y edita el nombre del grupo subiría la fila entera con la
visibilidad antigua y **volvería a hacer visible** un grupo que el usuario ocultó desde otro
dispositivo. En privacidad eso no es aceptable. Con la ruta directa, el `push` no puede tocar esos
campos y el usuario sabe al momento si el cambio se aplicó. Es una excepción al principio III
justificada en `plan.md` ("Complexity Tracking").

Un grupo creado sin conexión que aún no está en el servidor no puede cambiar su privacidad: la app
sincroniza primero y, si sigue sin estar, dice "Sincroniza el grupo antes de compartirlo". Su valor
por defecto ya es el más privado (no visible, `OCUPADO`).

**Alternativas descartadas.** Campos de privacidad en la cola (riesgo descrito); `PUT
/me/privacy` aparte (más rutas para dos booleanos que encajan en `PATCH /me`).

## R6. Datos de amigos en la app (principio II, sin conexión)

**Decisión.** Solo se guardan la **lista de amigos** (nombres y si comparten) y el **último
ranking visto de cada periodo** (el del periodo actual). Nunca un cuadrante ni un desglose. Van en
una sola copia en `SharedPreferences` (`social_cache`, JSON con `ownerUserId` y `savedAt` por
parte), como el perfil y los ajustes de gamificación.

- Se **sustituye entera** en cada respuesta correcta: un amigo eliminado o que apaga lo social
  desaparece en cuanto hay red.
- Se muestra como caducada ("Actualizado el …") sin conexión; con más de **7 días** se descarta.
- Se **borra** al cerrar sesión, al perder la sesión (también en segundo plano, `endLostSession`),
  al apagar lo social y si el `ownerUserId` no es el de la sesión. Mismo orden que el perfil
  (`reglas-de-errores.md`, "Orden de borrado al perder la sesión").

**Alternativas descartadas.** Tablas de drift (migración, más superficie y la base la comparten
motores de segundo plano que no la necesitan); no guardar nada (la spec pide verlos caducados).

## R7. Invitaciones por enlace (FR-002)

**Decisión.**

- Token de 32 bytes aleatorios en base64url; se guarda solo su SHA-256 en hexadecimal (como los
  tokens de sesión). Se muestra una vez, al crearlo.
- **Uso único**, caduca a los **7 días**, revocable, como mucho **5 activos** por usuario
  **(supuesto)**. Aceptarlo crea la amistad `accepted` directamente: el creador consintió al
  generarlo y quien lo abre consiente al pulsar "Aceptar" (spec, US1-4). Si había una solicitud
  entre los dos, se convierte.
- URL: `${PUBLIC_BASE_URL}/invitacion#<token>`. El token va en el **fragmento**: el navegador no lo
  envía al servidor, así que no acaba en logs, `Referer` ni cachés. La API sirve en `/invitacion`
  una página estática sin datos del invitador ("Abre Taskillo > Social > Añadir amigo > Pegar
  invitación"), con las cabeceras de las páginas de recuperación.
- La app recibe el token pegando el enlace (Windows y Android) o, en Android, abriendo el enlace
  (App Links con `/.well-known/assetlinks.json`, que la API sirve solo si se configura
  `ANDROID_APP_LINK_SHA256`). Con la sesión cerrada, la app guarda el token en memoria y lo retoma
  tras iniciar sesión. Las App Links verificadas necesitan el subdominio de producción: van en una
  tarea final que puede quedar abierta (T028).
- Vista previa y aceptación con el token en el **cuerpo** (`POST /invites/preview`, `POST
  /invites/accept`); el logger ya oculta las claves `token`.
- Token inexistente, caducado, revocado, usado, invitador con lo social apagado o bloqueo en
  cualquier sentido → el 404 uniforme. Purga diaria de invitaciones caducadas, usadas o revocadas
  hace más de 30 días, en la misma pasada de `maintenance.ts`.

**Alternativas descartadas.** Token en la ruta (`/invitacion/<token>`): acaba en logs. Enlace de
varios usos: si se filtra, cualquiera se hace amigo y ve el cuadrante compartido. Esquema propio
`taskillo://`: muchas apps de mensajería no lo convierten en enlace y en Windows obliga a registrar
el protocolo. `share_plus` para compartir: dependencia nueva; basta con "Copiar enlace"
**(supuesto)**.

## R8. Todo lo social va por rutas de red directas, no por la sincronización

**Decisión.** Amigos, solicitudes, bloqueos, invitaciones, cuadrante, ranking y ajustes sociales son
rutas REST con red. No hay entidades sociales en `/sync`.

**Por qué.**

- El `pull` devuelve filas **del usuario** (`user_id` del token) con cursor y purga: meter datos de
  otros rompería esa regla y obligaría a decidir qué hacer con ellos cuando el permiso cambia (FR-011
  exige que rija al instante; una copia sincronizada seguiría en el dispositivo).
- Las acciones dependen del estado del otro en ese momento (bloqueos, lo social apagado): no se
  pueden decidir sin conexión ni reintentar más tarde con sentido.
- La spec lo pide: sin conexión no se envían ni aceptan solicitudes.

Las únicas piezas sociales que sí sincronizan son los dos campos del grupo, y solo de bajada (R5).

## R9. App: navegación y pantallas

**Decisión** (estilo y componentes de la spec 005; detalle en `contracts/api.md` §7):

| Ruta | Qué es |
| :--- | :--- |
| `/social` | Pestaña Social (sustituye "Próximamente"). Con lo social apagado: explicación y botón a Privacidad. Encendido: `SegmentedButton` Ranking / Amigos. Ranking: Semana, Mes, Año con anterior/siguiente, filas con posición, avatar de iniciales, nombre ("Tú"), copas y racha; estado vacío "Añade amigos". Amigos: botón "Añadir amigo", acceso a Solicitudes con su número y la lista. Insignia con el número de solicitudes recibidas en la pestaña |
| `/social/anadir` | Buscar por nombre exacto y enviar; "Invitar con un enlace" (crear, copiar, ver activos y revocar); "Tengo una invitación" (pegar enlace) |
| `/social/solicitudes` | Recibidas (Aceptar, Rechazar, Bloquear) y enviadas ("Sin respuesta", Cancelar) |
| `/social/amigos/:userId` | Detalle: copas del periodo con desglose por grupo y "Otros", racha, "Ver cuadrante" si comparte, Eliminar y Bloquear con confirmación |
| `/social/amigos/:userId/cuadrante` | Cuadrante del día de solo lectura con día anterior y siguiente; reutiliza `day_layout.dart`; bloques grises "OCUPADO"; "Horario local de <nombre>" |
| `/perfil/privacidad` | Interruptor social, compartir cuadrante (desactivado con explicación si lo social está apagado), "Qué ven tus amigos de ti" (cada grupo: "Título y hora", "Ocupado" u "Oculto"; "Tareas sin grupo: Ocupado") y enlace a Bloqueados |
| `/perfil/privacidad/bloqueados` | Lista con Desbloquear |
| `/invitacion` | Recibe el token (enlace de Android) y abre la vista previa; sin sesión, pasa por el inicio de sesión |

Editor de grupo: sección "Amigos" con "Visible para tus amigos" y, si no lo es, "Cómo se ven tus
tareas: Ocupado / Ocultas", con su explicación y aviso de que necesita conexión.

Anchos: compacto, una columna; medio, una columna de 720 dp como máximo; amplio, Ranking o Amigos a
la izquierda y el detalle del amigo a la derecha (como Calendario). Sin conexión: lista y ranking de
la copia con `AppNotice` "Sin conexión · actualizado el …"; acciones desactivadas con "Necesitas
conexión". Cada ruta nueva lleva su caso en `router_rutas_test.dart` y cada pantalla en
`accesibilidad_test.dart` y goldens.

## R10. Límites de frecuencia (por `user_id`, en `LIMITS`)

| Clave | Límite | Rutas |
| :--- | :--- | :--- |
| `socialLookup` | 10/min y 60/h | búsqueda, solicitud por nombre, vista previa y aceptación de invitación |
| `socialWrite` | 30/min | aceptar, rechazar, eliminar, bloquear, desbloquear, privacidad de grupo, crear y revocar invitaciones |
| `socialRead` | 60/min | lista, cuadrante, ranking, desglose, bloqueados, invitaciones |

El 429 lleva `Retry-After` y se da antes de consultar nada (no revela existencia).

## R11. Sesión viva en las rutas sociales (mitigación parcial de la deuda S2)

**Decisión.** Las rutas sociales (y la de privacidad de grupo) exigen, además del JWT, que la
familia de sesión del token siga viva (una consulta por índice a `sessions`). Hoy un token de acceso
vale hasta 15 minutos tras "cerrar sesión en todos" (deuda S2); con datos de otras personas en
juego, esa ventana deja ver cuadrantes de amigos desde un móvil robado. Coste: una consulta por
petición. No resuelve S2 en `sync/*` (sigue siendo deuda).

**Alternativa descartada.** Esperar a la spec de S2: deja la ventana abierta justo en los datos más
sensibles.

## R12. Casos compartidos (principio VIII)

- `packages/contrato/casos/privacidad.json` (nuevo, `contracts/casos-compartidos.md`):
  - `acceso`: tabla de verdad de `decideAccess` (API).
  - `clasificacion`: grupo (visible, modo, borrado, sin grupo) → `visible | busy | hidden`. Lo leen
    la API (`classifyTask`) y la app (resumen "Qué ven tus amigos de ti"): las dos deben decir lo
    mismo.
  - `cuadrante`: escenarios completos (tareas, grupos y el cuerpo esperado salvo los `id`) para los
    tests de la API.
- `packages/contrato/casos/rachas.json`: ahora lo leen también los tests de `computeStreak` en
  TypeScript (antes solo un test de forma).

El cálculo del ranking y del cuadrante solo vive en el servidor: no necesita casos de la app.

## R13. Tests primero y guardias (principios VII y IX)

Tests escritos antes del código en: máquina de estados y concurrencia de amistades, bloqueo,
invitaciones, `decideAccess`, 404 uniforme, cuadrante (oráculo), ranking (FR-019, zonas, lunes,
empates, desmarcados), desglose y la limpieza de la copia local. Guardias nuevos (se anotan en
`reglas-de-errores.md` en la tarea que los crea):

| Guardia | Dónde |
| :--- | :--- |
| El `push` ignora `isVisibleToFriends` y `privateScheduleMode` | `apps/api/test/routes/group-privacy.test.ts` |
| El cliente no fija `received_on` (no está en la entrada; lo escribe `normalize`) | `apps/api/test/social/received-on.test.ts` |
| Respuesta estricta: un campo de más en el cuadrante o el ranking es un 500, nunca sale | `apps/api/test/social/strict-response.test.ts` |
| Oráculo sobre el cuerpo en bruto en cuadrante y desglose | `apps/api/test/social/schedule-privacy.test.ts`, `cups-privacy.test.ts` |
| 404 idéntico en bytes, cabeceras y número de sentencias en todas las rutas | `apps/api/test/social/uniform-404.test.ts` |
| El total del ranking usa el índice por día de copas | `apps/api/test/social/ranking-plan.test.ts` |
| El payload del `push` del grupo no lleva los campos de privacidad (app) | `apps/app/test/sync/...` |
| Cerrar sesión, perderla o apagar lo social borra la copia social | `apps/app/test/features/social/social_cache_test.dart` |
| `cableado:` de todo provider social que lea `todayProvider`/`currentDayProvider`, la zona o la sesión | `apps/app/test/core/cableado_test.dart` y tests marcados |

`cableado_test.dart` amplía su lista vigilada con `socialCacheProvider` y `profileProvider` si la
lectura del ancla del ranking o de la sesión pasa por ellos; Desarrollo lo ajusta en T018.

## R14. Auditoría de privacidad de la Fase 4 y `/security-audit`

La revisión de cierre de QA es la auditoría de privacidad de la Fase 4 (con Opus, `CLAUDE.md`).
Pruebas adversarias previstas (detalle en `quickstart.md`, escenario H):

1. Enumeración: nombres existentes, inexistentes, apagados y bloqueados por la búsqueda, la
   solicitud y la invitación; el 429 llega igual.
2. Temporización: medianas de 200 peticiones de 404 "no existe" frente a "sin permiso" en cada ruta.
3. IDOR en cada ruta: ids de otros usuarios, de invitaciones ajenas, de grupos ajenos; aceptar
   una solicitud que no es para mí.
4. Bloqueo: el bloqueado no puede buscar, solicitar, usar una invitación vieja ni ver nada; el
   bloqueador no recibe nada nuevo.
5. Amigo eliminado o con lo social apagado: desaparece del ranking y su cuadrante da 404 en la
   siguiente consulta.
6. Cambios de visibilidad de grupo, de modo y de compartir entre dos consultas seguidas.
7. Cuerpos HTTP con el oráculo en todas las rutas que devuelven datos de otros.
8. Datos residuales en la app: tras cerrar sesión, perderla, apagar lo social o ser eliminado, la
   copia no conserva datos de amigos (leer `shared_preferences` del dispositivo).
9. Logs: ni tokens de invitación ni nombres buscados en el log de la API.

**`/security-audit`:** se recomienda una pasada **en modo guía** sobre las rutas sociales antes de
desplegar la 008 (T029, de Manuel), o incluir la 008 en la auditoría completa que ya está prevista
antes del primer despliegue, si la 008 se fusiona antes.

## R15. Versión de sincronización y base local

- `TaskGroupRow` lleva dos campos nuevos → base drift **v6** (dos columnas en `task_groups`, con la
  migración atómica de siempre) y `kSyncSchemaVersion` **5**: el dispositivo reinicia el cursor y
  vuelve a bajarlo todo, para que un móvil que actualiza la app tarde tenga la privacidad real de
  sus grupos (si no, un `pull` hecho con la versión anterior habría descartado esos campos).
- `TaskCompletionRow` no cambia.
- Despliegue: API antes que la app (una app vieja ignora los campos nuevos del grupo).
