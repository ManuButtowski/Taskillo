# QA 009 · bloque 4, segunda revisión (T030 a T035) · 2026-12-18

**Resultado:** PASS (sin hallazgos graves ni medios; un leve y dos notas)

Commits revisados: `0d85c8e` (T030), `7cc84cb` (T031), `ec04c70` (T032), `1cbcb37` (T033), `5ce7425` (T034) y
`1c526ee` (T035), contra el informe `qa-2026-12-18-bloque-4.md` y las decisiones del 2026-12-18 de `decisiones.md`
(commit `7aa7225`). También leí `tasks.md`, `data-model.md` y `contracts/` (§6 y `casos-compartidos.md`). Solo se
revisan las correcciones, más un muestreo de lo que ya se aprobó en el bloque 4. No leí `.env` ni usé R2 real.

**Entorno.** Reconstruí la API de Docker con `docker compose up -d --build api`, porque la imagen era de las 00:05
y no tenía `d738ff3` ni `59282a9`. A mitad de la revisión Docker Desktop se paró solo y la primera pasada de
`pnpm test` dio 63 suites con `ECONNREFUSED :5433`. Arranqué Docker Desktop y `docker compose up -d postgres mailpit
api`, y repetí la batería entera de la API. Los resultados de abajo son de la segunda pasada.

Las pruebas propias (un test de integración fuera de `test/`, un test del compresor y las mutaciones) se hicieron
con ficheros temporales que ya están borrados. Cada mutación se revirtió con `git checkout`. Las cuentas `qa4r2_*`
de la base de Docker se borraron por SQL (quedan 0). Al final el árbol solo tiene modificado
`.claude/settings.json`, que no es mío. Flutter y vitest nunca corrieron a la vez.

## Tests ejecutados

**API**, en serie:
- `pnpm typecheck`: OK.
- `pnpm test`: 94 ficheros, 2075 aprobados, 1 omitido (`mail.test.ts`, como siempre) y 0 fallidos, en 513 s.
- `pnpm build`: OK.
- `pnpm contrato`: sin diferencias.
- `pnpm db:generate`: "No schema changes, nothing to migrate".

**App**, en serie:
- `dart run swagger_parser` (102 ficheros) y `dart run build_runner build` (0 salidas): sin diferencias en
  `git status`.
- `flutter analyze`: "No issues found!".
- `flutter test --exclude-tags golden`: 2238 aprobados y 0 fallidos (eran 2177 en la primera revisión).

**Integración contra la API real de Docker** (`qa_tmp/e2e_test.dart`, ya borrado). Usa la app de verdad:
`TasksRepository`, `GroupsRepository`, `Outbox` y `SyncEngine`, sobre drift en memoria, con dio contra
`http://localhost:3000/api/v1`. Las dos cuentas (Ana y Bea) se crearon con el registro real y el código de
Mailpit. Lo social y la amistad se pusieron por SQL. Los 7 escenarios pasan:

1. **Preparar.** Grupo creado y sincronizado, `PATCH /groups/{id}/privacy` a visible, tarea diaria y completado
   con «Publicar» y comentario "Primero". Bea ve la publicación `62977a48…`, le da me gusta y comenta: (1, 1).
2. **T030 con «Publicar».** Sin red: `uncomplete` y `complete(comment: 'Segundo', publish: true)`. La cola queda
   `[taskCompletion:delete, taskCompletion:upsert{taskId, occurrenceDate, completedAt, comment: "Segundo",
   publish: true}]`, con dos `changeId` distintos. Tras `sync()`:
   - La fila local tiene `postId` nuevo (`f5cdca49…`), `comment` "Segundo", `publishPending = false` y la cola
     está vacía.
   - En el timeline de Bea ya no está la publicación vieja. La nueva tiene comentario "Segundo", `likeCount` 0,
     `commentCount` 0 y `likedByMe` false.
   - `GET /posts/{viejo}` y `GET /posts/{viejo}/comments` dan 404.
   - En la base: 0 filas de `post_likes` y 0 de `post_comments` de la publicación vieja.
3. **Sin «Publicar».** `[delete, upsert]`. Se retira la publicación, la fila queda con `postId` y `publishedAt`
   nulos y comentario "Tercero", y Bea no ve nada de esa tarea.
4. **Desmarcar, completar y desmarcar sin red.** Solo queda `[delete]`. Al sincronizar, la fila local desaparece.
5. **Lote cortado entre el delete y el upsert.** Hay 99 altas de grupos delante, así que el `delete` es el cambio
   100 y el `upsert` el 101.
   - El segundo `push` falla por red. El `delete` está aplicado (Bea ya no ve la vieja), la fila local sigue viva
     con `publishPending` y en la cola solo queda el `upsert`, con su `changeId`.
   - Reintento en el que el `push` llega al servidor y se pierde la respuesta: hay una publicación nueva y la cola
     sigue con el mismo `changeId`.
   - Tercer intento: `duplicate`. La fila local toma el **mismo** `postId` que ya había creado el servidor
     (`30178ebc…` en los dos), no se crea otro, y Bea ve una sola publicación.
6. **Excepción `SKIP` subida, deshecha y vuelta a saltar sin red.** Cola `[taskException:delete,
   taskException:upsert]`. Tras sincronizar, la excepción local y la del `pull` desde 0 son `SKIP` y están vivas.
7. **Copas.** El completado vivo queda con `pointsAwarded` 1 y `cupDate` de hoy, decididos por el servidor.

En `docker compose logs api` no hay ningún 500 ni ninguna línea de error.

**Compresor** (test temporal y `validateAndSanitizeWebp` de la API con `tsx`). Todas las salidas son WebP
**válidas**, sin `EXIF`/`XMP `/`ICCP`/`ALPH`/`VP8X`/`VP8L`, y el saneado no les cambia ni un byte.

| Entrada | Salida |
| :--- | :--- |
| 20000×10 | 1600×1 |
| 10×20000 | 1×1600 |
| 40000×10 | 1600×1 |
| 10×40000 | 1×1600 |
| 1601×1 | 1600×1 |
| 3×1 | 3×1 |

`app-comprimida.webp` sigue pasando (900×1200).

## Criterios de aceptación

**T030 (grave del informe anterior).**
- [x] Desmarcar un completado publicado y volver a completarlo sin red retira la publicación vieja (con sus me
  gusta y comentarios) y, con la casilla, publica una nueva con otro `postId` y el comentario nuevo. Comprobado
  de punta a punta contra Docker (escenarios 2 y 3).
- [x] La foto vieja: Docker no tiene R2, así que no subí ninguna. Lo cubre el test nuevo de la API
  (`push-publication.test.ts`, "[delete, upsert] del mismo completado en un solo push", con `MemoryPhotoStorage`):
  `photo_key` nulo y el objeto recogido en la pasada inmediata.
- [x] Lote cortado y reintento con los mismos `changeId`: escenario 5. En la API, lo mismo con
  `duplicate`/`duplicate` y sin cambiar la versión ni el `postId`.
- [x] Otras entidades:
  - **Excepciones**: escenario 6.
  - **Tareas y grupos** (`tombstone`): ya añadían otra entrada sobre un `delete`, así que no cambian.
  - **Plantillas y alarmas**: no son entidades de la cola. No hay `SyncEntity` de plantilla y las alarmas son
    campos de la tarea.
- [x] Nada que dependiera de la fusión se ha roto:
  - Copas de la 007: el test de la API compara un `push` contra dos y da las mismas copas. En Docker, la copa
    queda bien.
  - `received_on`: es el de hoy tras revivir (test de la API).
  - `SKIP`: escenario 6.
  - Borrar, completar y borrar: escenario 4 y `outbox_test`.
  - Orden: `sync_engine_test` entero en verde, incluidos los casos de un lote y de dos lotes.
  - Tamaño de la cola: queda acotado a dos entradas por fila, porque el siguiente desmarcado quita el `upsert`
    nunca enviado.
  - Rendimiento: no hay regresión. Es una entrada más solo en ese caso y el motor sigue mirando `hasPending` por
    entrada, como antes.
- [x] La decisión sobre copas y `received_on` (no explotable) es correcta. El revivir recalcula todo como si se
  hiciera con red en dos ciclos, y `completedAt` sigue acotado a `now()`.

**T031 (medio repetido del informe anterior).**
- [x] Cambio de u1 a u2 con una subida de foto en espera: el test de `completion_wiring_test.dart` reproduce los
  pasos 1 a 5 del hallazgo 2 y los avisos de u2 siguen vacíos.
  - Quitar la comprobación del dueño en `addAll` (T031a): detectado.
  - Quitar a la vez esa comprobación y `sameSession()` (T031ab): detectado (3 fallos).
  - Quitar solo `sameSession()` (T031b) **sobrevive**, porque lo cubre `addAll`. Son dos capas, como M3 y M20 en
    la primera revisión.
- [x] El vigilante depende de la cuenta de la sesión (`ref.watch(sessionProvider.select(...))`) y fija el dueño al
  crearse, antes de cualquier espera. Sin sesión no hace nada.
- [x] `PUT …/photo` lleva `sendTimeout` 90 s y `receiveTimeout` 30 s solo en esa petición (quitar el primero,
  T031c: detectado). Un tiempo agotado se trata como `network`/`unreachable`, que reintenta.
- [x] Guardia `test/core/session_sinks_test.dart`:
  - Un método nuevo sin `owner` ni marcador en `CompletionNotices` (T031d): detectado.
  - Una clase nueva que vigila `sessionProvider` y asigna `state` tras una espera (G1): detectada.
  - **No cierra la clase del todo** (leve 1).
- [x] Las marcas "no añade datos de cuenta" son seis, no cuatro, y las seis son correctas:
  - `CompletionNotices.dismissFirst` y `CommentDrafts.clear` solo quitan.
  - `SelectedFriend.select`, `SelectedPost.select` y `CommentDrafts.setText` se llaman solo desde la interfaz, de
    forma síncrona.
  - `CommentDrafts.beginAttempt` (T034) la llama `send` antes de su primera espera.

**T032.**
- [x] `Retry-After` de la subida con reloj fijo:
  - 3600 s → +1 h.
  - Fecha HTTP a 6 h → +6 h.
  - 200000 s → +24 h.
  - 503 sin cabecera → la espera creciente.
  - `0`, negativos, basura o una fecha pasada: `null`, así que también la espera creciente (revisado en el
    código; el negativo lo cubre `espera <= 0`).
- [x] La sincronización sigue topada a 5 min.
- [x] Mutaciones:
  - Sin `maximo` en la subida (T032a): detectada.
  - Tope de la sincronización a 24 h (T032b): detectada.
  - Aceptar esperas ≤ 0 (T032c): detectada.

**T033.**
- [x] Al partir, el alta en la tarea nueva lleva `comment` normalizado y nunca `publish`.
- [x] La foto pendiente se reasigna al id nuevo antes de borrar el completado antiguo y conserva `createdAt`.
- [x] La publicación vieja la retira el servidor al recibir el borrado, y la foto ya subida se recoge (mismo
  disparador que en T030).
- [x] Si la subida de la foto vieja está en vuelo al partir, el borrado de la fila pendiente busca el id antiguo y
  no la encuentra, así que la foto se sube después con el id nuevo. No se pierde.
- [x] El diálogo avisa con el texto de §6 solo si se mueve algo publicado, con `publishPending` o con `hasPhoto`,
  tanto al editar como al asignar la hora. "Solo esta" y partir en su sitio no avisan.
- [x] Mutaciones:
  - Sin reasignar la foto (T033a): detectada.
  - Con `publish` en el alta (T033b): detectada.
  - Sin `hasPhoto` en `movesSocialCompletions` (T033c): detectada.
  - Sin aviso en el Cuadrante (T033d): detectada.
  - Sin aviso al editar (T033e): detectada.

**T034 y T035.**
- [x] `ref.mounted` antes de leer `state` en `PostSource.toggleLike` (T034a) y en `PostCommentsSource.delete`
  (T034g): las dos mutaciones se detectan.
- [x] Renovación de la foto una vez por URL. Volver a "una por publicación" (T034b): detectada.
- [x] Me gusta serializado. Sin el filtro de petición en vuelo (T034c): detectada.
- [x] `clientId`:
  - El mismo en el reintento sin cambios. Siempre nuevo (T034e): detectada.
  - Nuevo si cambia el texto. Siempre el mismo (T034d): detectada.
- [x] Compresor con mínimo de 1 px: tabla de arriba. Sin `max(1, …)` (T034f): detectada.
- [x] Guardia recursivo del contrato (components y paths, anidadas, `items`, composiciones y
  `additionalProperties`), con su test propio. Volver a recorrer solo `components.schemas` hace fallar ese test.
- [x] `autorSocial` en `privacidad.json` con dos casos, que leen la forma (`casos.test.ts`), el montaje real
  (`push-publication.test.ts`, con `users.social_enabled` según el caso) y Dart (`publish_rule_test.dart`).
  - Mutación en la API: exigir `social_enabled` para publicar en `sync/entities.ts`. Fallan 5 tests, entre ellos
    "privacidad.json → publicar: cada caso, montado de verdad" y "se puede publicar con lo social apagado".

**Lo ya aprobado del bloque 4 (muestreo).**
- [x] Nada del timeline va a disco:
  - Fuente con clave fija `'u1'`: detectada (4 fallos).
  - `_borrarTodo` sin vaciar `pending_photos`: detectada (2).
- [x] Normalización del texto: sin quitar los bidireccionales, 5 fallos.
- [x] Compresor: lo de arriba, más `photo_compressor_test` en verde.

## Hallazgos

1. **[leve]** **La guardia `session_sinks_test.dart` no ve todos los estados de sesión.** Detecta el caso del
   hallazgo 2 y cualquier `Notifier` cuyo `build` nombre `sessionProvider`, `timelineOwnerProvider` o
   `socialSessionProvider`, pero hay huecos.
   - **No documentados**:
     - G3: un `Notifier` que vigila otro provider derivado de la sesión que no está en la lista fija (por ejemplo
       `userTimeZoneProvider`, que lee `sessionProvider`). **Sobrevive**.
     - G4: un `build` que delega en un método privado que es el que vigila la sesión. **Sobrevive**.
   - **Documentado**: `state` asignado en un método privado que llama uno público (G2). **Sobrevive**.
   - **Fuera de su definición**: los estados que se vacían a mano desde `SessionController` y no vigilan la sesión
     en `build`. Son `SyncRejectionsNotifier`, que guarda títulos de tareas, y `GamificationSettingsController`.
   - **Hoy no hay fuga**: el motor comprueba el dueño en la transacción antes de emitir rechazos, y gamificación se
     protege con su época, que sube al borrar. Pero un estado nuevo con esa forma no lo detectaría nadie.
   - **Pasos:** añadir al final de `lib/features/completions/completion_providers.dart` una clase `QaAvisos extends
     Notifier<List<String>>` cuyo `build` haga `ref.watch(userTimeZoneProvider)` (G3) o delegue en `_inicio()`,
     que hace `ref.watch(sessionProvider)` (G4), y con un `Future<void> cargar()` que espere y luego haga `state =
     [...state, 'x']`. Ejecutar `flutter test test/core/session_sinks_test.dart`.
   - **Esperado:** falla. **Obtenido:** pasa.
   - **Guardia propuesto:**
     - Calcular la lista de providers de sesión leyendo `lib/`: todo provider cuyo inicializador nombre
       `sessionProvider`, de forma transitiva.
     - Mirar también los métodos privados que llama `build`.
     - Exigir el marcador (o `owner`) en los `Notifier` que `SessionController` vacía a mano (`.clear()` sobre su
       `.notifier`).
     - Anotar los límites que queden en la cabecera del test.

**Notas (no son hallazgos):**
- `CommentDraft`: si el texto vuelve al de un intento anterior ("A" → "B" → "A"), toma un `clientId` nuevo. Si el
  primer "A" llegó al servidor, el comentario sale duplicado. Es el peor caso que aceptó el Director (decisiones del
  2026-12-18) y se puede borrar.
- Docker Desktop se paró solo durante la revisión. Si vuelve a pasar en la CI local, la primera señal es
  `ECONNREFUSED ::1:5433` en masa, no un fallo de código.

## Guardias (mutaciones)

Todas revertidas con `git checkout`.

| Id | Mutación | Test | Resultado |
| :--- | :--- | :--- | :--- |
| T030a | Fusionar el `delete` con el `upsert` en `taskCompletion` y `taskException` | `outbox_test`, `tasks_repository_test` | Detectada (10) |
| T030b | Fusionar solo en `taskException` | ídem | Detectada (2) |
| T031a | `addAll` sin comprobar el dueño | `completion_wiring_test` | Detectada (1) |
| T031b | Vigilante sin `sameSession()` | ídem | Sobrevive: la cubre `addAll` |
| T031ab | Las dos capas a la vez | ídem | Detectada (3) |
| T031c | Subida sin `sendTimeout` | `pending_photos_test` | Detectada (2) |
| T031d | Método público sin `owner` ni marcador | `session_sinks_test` | Detectada (1) |
| G1 | Clase nueva que vigila `sessionProvider` y asigna tras esperar | ídem | Detectada (1) |
| G2 | Igual, con `state` en un método privado | ídem | Sobrevive (límite documentado) |
| G3 | Igual, vigilando `userTimeZoneProvider` | ídem | **Sobrevive** (leve 1) |
| G4 | Igual, con `build` que delega en un privado | ídem | **Sobrevive** (leve 1) |
| T032a | Subida de fotos sin `maximo` | `pending_photos_test` | Detectada (3) |
| T032b | Tope de la sincronización a 24 h | `retry_after_test`, `sync_engine_test` | Detectada (2) |
| T032c | Aceptar esperas ≤ 0 | `retry_after_test`, `pending_photos_test` | Detectada (1) |
| T033a | Partir sin reasignar la foto pendiente | `tasks_repository_test` | Detectada (1) |
| T033b | Partir con `publish` en el alta | ídem | Detectada (1) |
| T033c | `movesSocialCompletions` sin `hasPhoto` | repositorio, diálogo y cuadrante | Detectada (1) |
| T033d | Cuadrante sin aviso | `assign_start_time_test` | Detectada (1) |
| T033e | Editar sin aviso | `calendar_screen_test` y `test/features/tasks` | Detectada (1) |
| T034a | `PostSource.toggleLike` sin `ref.mounted` | `timeline_providers_test` | Detectada (1) |
| T034g | `PostCommentsSource.delete` sin `ref.mounted` | ídem | Detectada (1) |
| T034b | Renovar una vez por publicación | ídem | Detectada (2) |
| T034c | Me gusta sin filtro de petición en vuelo | ídem | Detectada (2) |
| T034d | `clientId` siempre el mismo | ídem | Detectada (1) |
| T034e | `clientId` siempre nuevo | ídem | Detectada (2) |
| T034f | `fitLongSide` sin mínimo de 1 px | `photo_compressor_test` | Detectada (1) |
| T035-API | Publicar exige `social_enabled` | `push-publication.test.ts` | Detectada (5) |
| T035-contrato | Guardia que solo recorre `components.schemas` | `contrato.test.ts` | Detectada (1) |
| R-bidi | Normalizar sin quitar los bidireccionales | `test/domain/social` | Detectada (5) |
| R-borrarTodo | `_borrarTodo` sin `pending_photos` | `local_session_test` | Detectada (2) |
| R-fuente | Timeline con clave fija `'u1'` | `timeline_providers_test` | Detectada (4) |

**Filas de `reglas-de-errores.md` (T030 a T035):** cada guardia que anotan se ha visto fallar con su mutación. La
única reserva es el alcance de la guardia general de T031 (leve 1).
