# Research · 002-grupos-y-sincronizacion

Diseño del motor de sincronización local-first y de los grupos. Decidido por el Director con
Opus (diseño de sincronización y esquema de datos). Cada punto: decisión, porqué y
alternativas descartadas. El detalle de tablas y SQL está en `data-model.md`; el de las
rutas, en `contracts/api.md`.

## R1. Los grupos no tienen API REST propia: todo pasa por `/sync`

- **Decisión:** no hay `GET/POST/PATCH/DELETE /groups`. La app escribe en SQLite y la cola
  sube los cambios con `POST /sync/push`; los demás dispositivos los reciben con
  `GET /sync/pull`.
- **Porqué:** es el motivo de adelantar la sincronización (spec, "Por qué la sincronización
  va aquí"). Con una API REST por entidad habría dos caminos de escritura que mantener y
  probar. FR-012: la 003 solo añade entidades al registro.
- **Alternativas:** REST por entidad + sync solo de lectura (dos caminos, se descarta).

## R2. Orden de commit = orden de `server_seq`: cerrojo por usuario

- **Problema:** `nextval('sync_seq')` se asigna al escribir, pero las transacciones confirman
  en otro orden. Si el dispositivo A sube un cambio (seq 104) y, antes de que confirme, el B
  sube otro (seq 105) que confirma primero, un `pull` puede ver 105, mover el cursor a 105 y
  perder 104 para siempre. Es el fallo clásico de los cursores por secuencia.
- **Decisión:** toda transacción que escribe filas sincronizables de un usuario toma antes un
  cerrojo de aviso de transacción **por usuario**: `pg_advisory_xact_lock(2002,
  hashtext(user_id::text))`, encapsulado en la función SQL `sync_lock_user(uuid)`.
  - El `push` lo toma **al principio** de la transacción, antes de leer ninguna fila (evita
    interbloqueos con cerrojos de fila).
  - El disparador común `sync_touch()` lo vuelve a tomar (reentrante, no cuesta) como red de
    seguridad: ninguna escritura futura puede saltárselo.
  - Con el cerrojo, las escrituras de un mismo usuario se serializan: la siguiente obtiene
    su `nextval` después de que la anterior haya confirmado, así que dentro de un usuario el
    orden de `server_seq` es el de confirmación. PostgreSQL publica el commit (procarray)
    antes de soltar los cerrojos, así que quien obtiene el cerrojo ya ve lo anterior.
  - El `pull` no toma el cerrojo: lee en una transacción `REPEATABLE READ READ ONLY` (una
    sola instantánea para todas las tablas), que siempre contiene un prefijo del orden de
    confirmación del usuario.
- **Porqué:** con pocos dispositivos por usuario (supuesto de la spec), serializar sus
  escrituras no cuesta nada y elimina el problema sin lógica en el cliente. Funciona con el
  pooler de Neon (cerrojo de transacción, no de sesión) y es PostgreSQL estándar
  (principio V). Las colisiones de `hashtext` entre usuarios solo hacen que dos usuarios
  compartan cerrojo de vez en cuando.
- **Alternativas:** cursor por `xmin`/`pg_snapshot` (complejo y frágil con restauraciones);
  "margen de seguridad" releyendo las últimas N secuencias (no garantiza nada); cerrojo
  `SELECT ... FROM users FOR UPDATE` (bloquea también las ediciones de perfil).

## R3. Disparador común `sync_touch()`

- **Decisión:** `BEFORE INSERT OR UPDATE` en cada tabla sincronizable. En `INSERT`:
  `version = 1`, `created_at = now()`. En `UPDATE`: `version = OLD.version + 1`,
  `created_at = OLD.created_at` y error si cambian `id` o `user_id`. Siempre:
  `updated_at = now()`, `server_seq = nextval('sync_seq')`, cerrojo del usuario.
- **Porqué:** FR-006 y §5.1. Ningún código de la API escribe `version`, `server_seq`,
  `created_at` ni `updated_at`: los impone la BD. Un test del esquema comprueba que toda
  tabla con columna `server_seq` tiene el disparador (protege la 003).
- **Alternativas:** mantenerlas desde la API (se olvida en algún sitio; se descarta).

## R4. Formato del `push`: lista ordenada, fila completa por entidad tipada

- **Decisión:** `POST /sync/push {changes: PushChange[]}` (máx. 200). Cada cambio:
  `changeId` (UUIDv7 del cliente), `entity` (`taskGroup`), `op` (`upsert` | `delete`), `id`,
  `baseVersion` (versión del servidor sobre la que se hizo; `null` si la fila se creó en el
  cliente y el servidor no la ha devuelto nunca) y, si `op = upsert`, la fila completa en un
  campo tipado por entidad (`taskGroup: TaskGroupInput`). La 003 añade `task`,
  `taskException`, `taskCompletion` como campos opcionales nuevos (cambio aditivo del
  contrato, el protocolo no cambia).
- **Porqué:** el orden importa (varios cambios de la misma fila, o un grupo creado antes que
  una tarea suya). Un campo tipado por entidad, en vez de un `row` genérico, permite que
  `swagger_parser` genere modelos Dart concretos (principio VIII: nada a mano) sin depender
  de `oneOf` con discriminador, que genera mal.
- **Alternativas:** `row: object` libre (serialización a mano en Dart); arrays por entidad
  en el push (pierde el orden entre entidades).

## R5. Resolución en el servidor: gana el último en llegar, el borrado es definitivo

Por cada cambio, en orden, dentro de una transacción con el cerrojo del usuario y un
`SAVEPOINT` por cambio:

| Situación | Resultado (`status`) | Fila devuelta |
| :--- | :--- | :--- |
| `changeId` ya aplicado antes | `duplicate` (no escribe) | la actual |
| `upsert`, la fila existe viva y los campos son idénticos | `unchanged` (no escribe) | la actual |
| `upsert`, existe viva, `baseVersion` = versión actual | `applied` | la nueva |
| `upsert`, existe viva, `baseVersion` distinta (o `null`) | `conflict`, **se aplica igual** | la nueva |
| `upsert`, la fila está borrada | `gone` (no resucita) | la borrada |
| `upsert`, no existe y `baseVersion` no es `null` (se purgó) | `gone` | `null` |
| `upsert`, no existe y `baseVersion` es `null` | `applied` (`INSERT`) | la nueva |
| `upsert`, el id existe pero es de otro usuario | `rejected` (`id_conflict`) | `null` |
| `delete`, existe viva | `applied` (`deleted_at = now()`) | la borrada |
| `delete`, ya borrada o no existe | `unchanged` | la borrada o `null` |
| Fila inválida (Zod) o la BD la rechaza (`CHECK`) | `rejected` (`validation_error`) | la actual o `null` |

- **Gana el último en llegar sin fusionar** (FR-008, constitución): la fila completa
  sustituye a la anterior.
- **El borrado es definitivo** (tombstone gana): una edición sin conexión de algo que otro
  dispositivo borró no lo resucita. Cumple US3-3 ("el grupo desaparece del móvil") sin
  condiciones y evita grupos resucitados sin sus tareas en la 003. El registro de entidades
  admite la política `revive` para la 003 (completados: desmarcar y volver a marcar la misma
  ocurrencia), sin cambiar el protocolo.
- **`deleted_at` lo pone el servidor** con su reloj: la purga de 90 días no depende del
  reloj del cliente.
- **Un `SAVEPOINT` por cambio:** un cambio rechazado no tumba el lote ni bloquea la cola
  para siempre (sin "píldora venenosa").
- **`user_id` nunca viene del cliente**: el servidor usa el del token. Un id de otro usuario
  se detecta con `INSERT ... ON CONFLICT (id) DO NOTHING RETURNING` vacío, sin leer la fila
  ajena.

## R6. Idempotencia: `changeId` + comparación de contenido

- **Decisión:** tabla `sync_changes(change_id, user_id, entity, row_id, received_at)`. Cada
  cambio no rechazado se registra. Un reintento con el mismo `changeId` devuelve
  `duplicate` y la fila actual sin escribir. Además, un `upsert` idéntico a la fila viva no
  escribe (`unchanged`), así que no mueve `version` ni `server_seq`. Se purga a los 90 días.
- **Porqué:** SC-003 exige que repetir un `push` completo no cambie el estado. Solo con la
  comparación de contenido, un reintento tardío (respuesta perdida, otro dispositivo escribió
  entretanto) volvería a pisar la escritura posterior; con `changeId` el servidor lo
  reconoce. La comparación de contenido cubre reintentos de más de 90 días y evita
  escrituras vacías (reordenar sin cambios).
- **Alternativas:** solo `changeId` (escrituras vacías); solo comparación (reintentos
  tardíos pisan cambios).

## R7. `pull` paginado por cursor

- **Decisión:** `GET /sync/pull?since=<seq>&limit=<n>` (por defecto 500, máximo 1000). En una
  transacción `REPEATABLE READ READ ONLY`, por cada entidad del registro
  `SELECT ... WHERE user_id = $u AND server_seq > $since ORDER BY server_seq LIMIT n+1`, se
  mezclan por `server_seq` y se cortan a `n`. Respuesta: `{cursor, hasMore, taskGroups: []}`
  con `cursor` = `server_seq` de la última fila de la página (o `since` si no hay nada). Las
  filas borradas viajan completas (son datos del propio usuario).
- **Porqué:** FR-009 y el caso límite de muchas filas. Agrupar por entidad en la respuesta da
  modelos Dart tipados; el orden dentro de una página no importa porque el cliente la guarda
  entera en una transacción.
- **El cliente** guarda filas y cursor en **la misma transacción** local ("el cursor solo
  avanza con lo ya guardado") y repite mientras `hasMore` (con un tope de 50 páginas por
  ciclo).
- `devices.last_sync_seq` y `last_seen_at` se actualizan tras el `pull`, fuera de la
  transacción de lectura, buscando el dispositivo por la familia del token
  (`sessions.family_id`), y solo si el cursor avanza o han pasado más de 5 minutos. No hace
  falta cambiar el JWT.

## R8. Purga a 90 días y resincronización completa

- **Decisión:** un mantenimiento diario en el proceso de la API (`setInterval` con `unref`,
  primera pasada 5 min tras arrancar) borra, por lotes de 1000:
  1. Filas sincronizables con `deleted_at < now() - 90 días`, y en la misma transacción sube
     la marca del usuario `sync_purge_marks.purged_seq = GREATEST(actual, max(server_seq
     purgado))`.
  2. `sync_changes` con más de 90 días.
  3. Dispositivos huérfanos: sin ningún token vivo (sin rotar, sin revocar, sin caducar) y
     creados hace más de un día (deuda de la 001, punto 6).
- **`pull` con `since > 0` y `since < purged_seq`** del usuario, o `since` mayor que el último
  valor de `sync_seq` (base restaurada de una copia anterior), responde `410
  resync_required`. El cliente sube su cola, borra las filas locales sin cambios pendientes,
  pone el cursor a 0 y descarga todo. `since = 0` nunca da `410`.
- **Porqué:** FR-011. La marca por usuario es exacta: solo resincroniza quien de verdad pudo
  perderse un borrado, sin depender del reloj del dispositivo ("más de 90 días sin
  sincronizar" es una aproximación de esto). Un `upsert` sobre una fila purgada con
  `baseVersion` no nula da `gone` (R5), así que un dispositivo viejo tampoco resucita lo
  purgado.
- **Alternativas:** marca global (resincroniza a usuarios que no lo necesitan); cron externo
  (otra pieza en el VPS); comparar con `devices.last_seen_at` (impreciso).

## R9. Cliente: `drift`, cola con compactación y protección de cambios pendientes

- **Base local:** `drift` con `drift_flutter` (abre SQLite nativo en Windows y Android) y
  `build_runner`/`drift_dev` para el código generado, que se sube al repositorio y la CI
  comprueba que está al día (igual que los modelos de `swagger_parser`). Tests con
  `NativeDatabase.memory()`.
- **Toda escritura** del usuario es **una transacción local** que cambia la fila y su entrada
  en `sync_outbox` a la vez (FR-004). La interfaz lee con `watch()` de `drift`: responde al
  instante con o sin red (SC-004).
- **Compactación de la cola** (solo sobre entradas **nunca enviadas**, `attempts = 0`; una
  entrada enviada es inmutable porque su `changeId` pudo llegar al servidor):
  - `upsert` sobre una entrada `upsert` pendiente de la misma fila: se sustituye la fila
    (conserva su `baseVersion`).
  - `delete` de una fila que nunca llegó al servidor (sin `version` local y sin ninguna
    entrada enviada): se quita la entrada y no se envía nada.
  - `delete` en otro caso: sustituye a la entrada `upsert` pendiente, o se añade.
- **Filas con cambios pendientes:** ni el `pull` ni las respuestas del `push` pisan una fila
  local que tenga entradas en la cola: el cambio local llegará después y ganará igualmente
  (último en llegar); su respuesta traerá la fila final.
- **Borrados en local:** se borra la fila de SQLite al momento; las filas borradas que llegan
  del servidor también se borran (el cliente no guarda lápidas).
- **Ciclo** (uno cada vez, `single-flight`): subir la cola en lotes de 100 → bajar páginas
  hasta `hasMore = false`. Si el `push` falla por red, el ciclo para (los cambios siguen en
  la cola, caso límite "se corta a mitad de un push"). Si llega una petición de ciclo
  durante otro, se repite al acabar.
- **Versión del esquema de sincronización** (`sync_state.schema_version`): si una versión
  nueva de la app añade una entidad (la 003), el cliente resincroniza desde 0, porque su
  cursor ya pasó filas de esa entidad que antes ignoraba.

## R10. Cuándo se sincroniza

- **Al abrir** con sesión, **al iniciar sesión**, **al recuperar la conexión**
  (`connectivity_plus`: de "ninguna" a otra cosa), **tras cada cambio local** (con 300 ms de
  espera para agrupar, por ejemplo al reordenar) y **cada 25 s** mientras la ventana está
  visible (`AppLifecycleState.resumed` o `inactive`; se para en `hidden`/`paused`). En
  Windows, una ventana sin foco sigue sondeando (el PC al lado del móvil en SC-001).
- **25 s y no 30 s:** con 30 s exactos, el peor caso de SC-001 (cambio justo después de un
  sondeo) es 30 s + latencia, que incumple "menos de 30 s". Se interpreta el "cada 30 s" de
  la constitución como período máximo. Ver "Complexity Tracking" del plan; confirmado por
  Manuel el 2026-11-27.
- Sin FCM, WebSockets ni SSE (Fase 1).
- Tras un error, no hay reintentos en bucle: el siguiente ciclo llega con el temporizador o
  con otro disparador.

## R11. Estado de sincronización (FR-013) y "sin red" frente a "servidor caído"

- **Estados:** `sincronizado` (último ciclo bien y cola vacía), `sincronizando` (ciclo en
  curso), `sin conexión` (`connectivity_plus` dice que no hay red), `error` (hay red pero el
  servidor no responde, tarda más de 15 s o devuelve 5xx/4xx inesperado). El tooltip dice
  cuántos cambios quedan en la cola.
- **Indicador discreto** en la barra superior: icono pequeño con tooltip y etiqueta
  semántica; `sincronizando` solo se muestra si el ciclo dura más de 1 s (sin parpadeo).
  Nunca bloquea la interfaz (US3-4).
- **Deuda 11 de la 001:** el mismo criterio sustituye el texto único "Hace falta
  conexión...": sin red → "No hay conexión a internet"; con red y sin respuesta → "No se
  puede contactar con el servidor".

## R12. Sesión y base local

- **Cerrar sesión** (y "cerrar en todos") borra la base local y la cola (caso límite de la
  spec). Antes intenta un ciclo (máx. 5 s); si siguen quedando cambios en la cola, la app lo
  avisa ("Tienes N cambios sin sincronizar; si cierras sesión se perderán") y pide
  confirmación (deuda 7 de la 001).
- **Sesión caducada** (el refresh falla): se para el motor pero **no** se borra la base: si
  vuelve a entrar el mismo usuario, la cola pendiente sube. Si entra otro usuario,
  `sync_state.owner_user_id` no coincide y se borra todo antes de nada (un usuario nunca ve
  datos de otro).
- **`device_id` estable por instalación** (deuda 6 de la 001): **no** se hace en esta spec. A
  efectos de sincronización cada inicio de sesión empieza de cero (la base se borra al
  cerrar sesión), así que el id estable no aporta nada aquí; la acumulación de dispositivos
  huérfanos se resuelve con la purga de R8. Se reconsidera en la spec 005 (token FCM por
  dispositivo).

## R13. Grupos: orden, color, icono y borrado

- **Orden:** `sort_order` entero ≥ 0. Crear pone `max + 1`; reordenar reescribe en una
  transacción el `sort_order` de las filas que cambian de posición (0..n-1). Empates (dos
  dispositivos reordenando sin conexión) se rompen por `id` (UUIDv7, orden de creación): el
  mismo orden en todos los dispositivos (US1-2). Con pocos grupos no compensa el índice
  fraccionario.
- **Color:** `#RRGGBB`; la API acepta mayúsculas o minúsculas y guarda mayúsculas. La app
  ofrece una paleta fija de 12 colores con contraste suficiente sobre blanco y oscuro.
  Color neutro para "sin grupo": constante del tema `colorSinGrupo` (gris `#9CA3AF`),
  usada desde la 003 (US1-4).
- **Icono:** opcional, clave de un catálogo fijo de la app (unos 20 iconos de Material, como
  `work` o `fitness_center`). El servidor solo valida el formato (`^[a-z0-9_]{1,50}$`), no
  el catálogo; un icono desconocido se muestra sin icono.
- **Nombre:** 1 a 80 caracteres tras recortar espacios; se permiten nombres repetidos.
- **Borrado:** comportamiento fijado en `data-model.md` ("Borrado de un grupo"). En la 002
  no hay tareas, así que la pantalla solo pide confirmación; la pregunta "borrar sus tareas o
  dejarlas sin grupo" se implementa en la 003 con el mismo método del repositorio.

## R14. Límites de la API de sincronización

- Cuerpo de `push` ≤ 1 MiB (`hono/body-limit`, `413 payload_too_large`), ≤ 200 cambios por
  petición (`422`).
- Limitador por usuario: `push` 60/min y `pull` 120/min (constantes en `LIMITS`, `429` con
  `Retry-After`). Con el sondeo a 25 s y pocos dispositivos sobra margen; frena un token
  robado.

## R15. Dependencias nuevas

| Paquete | Dónde | Coste | Motivo |
| :--- | :--- | :--- | :--- |
| `drift`, `drift_flutter` | app | Gratis (MIT) | Base local; lo fija la constitución |
| `drift_dev`, `build_runner` | app (dev) | Gratis | Código generado de `drift` |
| `connectivity_plus` | app | Gratis (BSD) | Detectar reconexión (FR-010) y "sin red" (R11) |

Ninguna tiene coste ni riesgo de coste (principio IV); no necesitan aprobación expresa. En la
API no hay dependencias nuevas (`hono/body-limit` viene con Hono).
