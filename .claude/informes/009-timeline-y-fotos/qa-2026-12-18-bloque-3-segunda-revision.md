# QA 009 · bloque 3, segunda revisión (T026 a T029) · 2026-12-18

**Resultado:** PASS (sin hallazgos graves ni medios; dos leves y una nota)

Commits revisados: `90756fe` (T026), `334eb2c` (T027), `c93166b` (T028) y `6860a17` (T029), con las decisiones
del 2026-12-18 de `decisiones.md`. Solo se revisan las correcciones del informe `qa-2026-12-18-bloque-3.md`, más un
muestreo de lo que ya se había auditado en el bloque 3. No se leyó `.env` ni se usó R2 real.

**API de Docker.** La reconstruí con `docker compose up -d --build api`, así que lleva el código de `6860a17`. La base
de desarrollo ya tenía la 0010: es la fila 11 de `drizzle.__drizzle_migrations` y su hash `5d266bce…` coincide con
el `sha256` del fichero. `post_comments` tiene `client_id uuid NOT NULL`, `id DEFAULT gen_random_uuid()` y
`post_comments_client_key UNIQUE (post_id, user_id, client_id)`. Durante las pruebas reinicié la API 11 veces por
pasada (`docker compose restart api`) para vaciar el limitador en memoria (`postComment`, 10/min).

## Tests ejecutados

Todo se ejecutó en serie y con la máquina libre.

**API**
- `pnpm typecheck`: OK.
- `pnpm test`: 93 ficheros, 2059 aprobados, 1 omitido (`mail.test.ts`, como antes) y 0 fallidos, en 521 s.
- `pnpm build`: OK.
- `pnpm contrato` y `pnpm db:generate` ("No schema changes"): sin diferencias.

**App**
- `dart run swagger_parser` (102 ficheros) y `dart run build_runner build` (0 salidas): sin diferencias.
- `flutter analyze`: sin problemas.
- `flutter test --exclude-tags golden`: 2034 aprobados y 0 fallidos.

**Carreras y pruebas contra la API real**
- `test/posts/race.test.ts`, repetido 5 veces: 7/7 aprobados cada vez.
- Pruebas adversariales contra la API de Docker con un script propio fuera del repositorio. Usé cuentas `qa9b_*`
  creadas por SQL, con datos `SECRETO-…` y zona `America/Bogota`. El resto se hizo por las rutas reales: push para
  publicar, desmarcar, borrar la tarea y borrar el grupo; `POST /blocks`, `DELETE …/publication`, `PUT …/comment`
  y `logout-all`. La cuenta se borró por SQL, porque no hay ruta.
  - Tres pasadas completas: 648, 649 y 652 comprobaciones bien.
  - Las 16 "mal" de cada pasada son un error de mi script, no de la API. Envío `X` en mayúsculas a la misma
    publicación PE donde Ana acababa de mandar `X`, y la API responde 200, que es la idempotencia correcta. Es igual
    antes y después de cada retirada, así que no depende de P1.
  - Al final quedan 0 filas `qa9b_%`.
  - En `docker compose logs api` no hay ningún 500, ningún `"level":"error"` ni ningún texto de las pruebas.
- Migración 0010 sobre datos reales, en una base temporal `qa9b_mig` (ya borrada): apliqué de la 0000 a la 0009 con
  `psql`, metí 500 comentarios de dos autores y apliqué la 0010.
  - Con un `SELECT 1/0` después del relleno, todo vuelve atrás: 500 filas y sin columna `client_id`.
  - Aplicada de verdad: 500 de 500 con `client_id = id`, `NOT NULL` y la restricción única.
  - El migrador de drizzle 0.45.4 ejecuta las migraciones pendientes dentro de `session.transaction`.
  - `git log` confirma que la 0008 y la 0009 no se tocaron después de sus commits (T002 y T025).
- Mutaciones temporales: 25, cada una revertida con `git checkout`. Muestran 24 y sobrevive 1 (leve 1). El detalle
  está en "Guardias".
- Árbol al final: solo `.claude/settings.json` modificado (no es mío).

## Criterios de aceptación

- [x] **Hallazgo 1 (grave, repetido): el oráculo del `clientId` ya no existe.** Comprobado contra la API de Docker
  con el oráculo original y cuatro finales distintos, cada uno con un Beto distinto.
  - **Pasos.** Ana comenta P1 de Beto (201, `commentId` C distinto del `clientId` X). Carla también comenta P1
    (CC). Beto bloquea a Ana y `GET /posts/P1` da el 404 uniforme. Después, Beto retira P1, la desmarca por push,
    borra la tarea por push o se borra su cuenta.
  - **Sondas,** antes y después de cada final, cada fase en una publicación nueva de Eva: `POST /posts/PE/comments`
    con `clientId` X, C y CC.
    - Todas dan 201 con un comentario nuevo y la misma forma que una referencia con un `clientId` cualquiera:
      estado, cabeceras salvo `date` y `content-length`, y claves y tipos del cuerpo.
    - La forma es idéntica antes y después de los cuatro finales, y la referencia es la misma en todos los
      escenarios.
    - Ninguna respuesta lleva C, CC ni `SECRETO`. Los comentarios de P1 ya no existen tras el final.
    - Medianas de tiempo: 8,2 ms antes y 9,0 ms después. Es el mismo camino de código y no hay diferencia útil.
  - **En P1:** `DELETE /posts/PE/comments/{C|CC|X}` da 204 sin efecto en las dos fases. `DELETE /posts/P1/comments/…`,
    `PUT`/`DELETE …/like`, `POST …/hide`, `GET …/comments` y `POST …/comments` dan el 404 uniforme (bytes y
    cabeceras) en las dos fases.
  - **Validación antes del acceso.** Probé `clientId` `"abc"`, vacío, ausente, `{uuid}`, sin guiones, número o
    `null`, `commentId` en lugar de `clientId` y los dos a la vez. Dan 422 con el mismo cuerpo en bytes en una
    publicación con acceso, en un id inexistente y en el id de un usuario. Un JSON roto también da 422.
  - **Idempotencia legítima.**
    - El mismo `clientId` en mayúsculas da 200 con el `commentId` y el texto originales, aunque el reenvío traiga
      otro texto.
    - El mismo `clientId` de otra persona en la misma publicación da 201 con otro `commentId`.
    - El `commentId` de otro usuario usado como `clientId` da 201.
    - `DELETE` con el `clientId` da 204 sin efecto. Tras borrar el comentario por su `commentId`, el mismo
      `clientId` da 201 nuevo.
    - 10 `POST` simultáneos con el mismo `clientId` dan un 201 y nueve 200, con una sola fila y un solo
      `commentId`.
    - Un comentario "de antes de la 0010" (`client_id = id`) reenviado por su autor da 200 con ese mismo id y su
      texto.
  - **Otras vías de oráculo** en comentarios, me gusta y ocultar: no encontré ninguna.
    - Me gusta y ocultar no llevan ids del cliente. El `id` del comentario lo pone el servidor.
    - La única unicidad que puede chocar es `(post_id, user_id, client_id)`, y solo se intenta tras pasar el
      acceso a esa publicación.
    - Los 422 dependen solo de la entrada. Ninguna ruta social documenta ni devuelve `id_conflict` (guardia nueva).
    - Queda el `id_conflict` del `push` de la 002, que es un residuo aceptado en `decisiones.md`.
  - **El reintento del alta (tres veces) y su 500 final no lo puede provocar un tercero.** El bucle solo se repite
    si la fila `(post_id, viewer, client_id)` existe al hacer el `INSERT` y ha desaparecido al hacer el `SELECT`.
    Esa fila es de quien llama, y solo la pueden borrar él mismo o el dueño de la publicación, que ya tiene acceso.
    Además, tras un borrado, el siguiente `INSERT` ya no choca y crea la fila. Para fallar tres veces haría falta
    recrearla y borrarla con su propio `clientId` entre cada par de sentencias. Solo puede hacerlo el propio
    usuario contra sus datos, y recibe un 500 sin datos. Si la retirada cae en medio, el siguiente `INSERT` choca
    con la FK y da el 404 uniforme. No es una frontera cruzada, así que no lo cuento como hallazgo.
- [x] **Hallazgos 2 y 4: carreras y aislamiento.**
  - `race.test.ts` (40 vueltas de me gusta, comentar, ocultar, detalle, lista y retirar), 5 veces: nunca 500, cada
    404 es el uniforme y nada queda colgado.
  - Por HTTP contra Docker: 3 × 24 vueltas de las mismas seis peticiones. Estados {200, 201, 204, 404}, ningún 500,
    cada 404 igual en bytes al uniforme y 0 filas colgadas del `post_id` retirado.
  - `isPostGone` recorre `cause`, solo traduce `code === '23503'` con `constraint_name` en las tres FK previstas, y
    cualquier otro error sube. En la base, las tres FK existen y no son diferibles. Su guardia es parcial: ver el
    leve 1.
  - `readPost` sin fila da `{ denied: 'not_found' }`.
  - `readTimeline`, `readPost` y `listComments` piden `{ isolationLevel: 'repeatable read', accessMode: 'read only' }`.
    Un test espía `db.transaction` y falla si se quitan las opciones de cualquiera de las tres, o si se deja solo
    `read only`.
- [x] **Hallazgo 3: regla del texto.** Probado contra Docker en `POST …/comments`, `PUT /me/completions/{id}/comment`
  y el push.
  - **Rechazados en los dos sitios:** U+200B, el guion blando, U+FFA0 y U+FE0F solos dan 422 en la publicación y
    `null` en el completado.
  - **Admitidos:** U+200F y U+200E dentro del texto, hebreo y árabe legítimos, la familia con ZWJ, 👍 con
    selector de variante y U+200B dentro de "hola" (se guardan tal cual).
  - **Controles bidireccionales:** RLO dentro del texto, RLO solo, LRI…PDI, PDI solo y LRE dan 422 en las dos
    rutas.
  - **Push:** con RLO da `rejected`. Con solo invisibles, `applied` con `comment: null`.
  - El cuerpo en bruto del 422 y del `rejected` nunca repite el texto.
  - La publicación y el completado aplican la misma regla (`src/lib/text.ts`). `textos.json` tiene 26 casos, y
    `comment-text.test.ts`, `publication.test.ts` y `push-publication.test.ts` los recorren todos.
  - **U+202E solo, rechazado y no `null`:** me parece correcto. La regla (b), contener un control bidireccional, se
    evalúa antes que la (a), no tener ningún carácter visible, y es independiente de ella. Un control de dirección
    no es "vacío", sino un carácter prohibido. Cuadra con el `\u0000` solo, que también da `invalido` y no `null`.
    No hay riesgo para el push: la app (T015 y T020) quitará esos controles antes de enviar, y entonces el texto
    queda vacío y se manda `null`. Falta el caso en `textos.json` (leve 2).
- [x] **Hallazgos 7 y 6.**
  - **Grupo borrado y la tarea aún apuntándole (por SQL),** con el grupo `SECRETO-GRUPO` y el color `#ABCDEF`:
    `GET /posts/{id}` del dueño da `groupName: null` y `colorHex: null`, sin el nombre ni el color en el cuerpo en
    bruto. Para un amigo, el 404 uniforme.
  - **Grupo borrado por push:** lo mismo, y el timeline del dueño no lo nombra.
  - **Hallazgo 6:** está anotado en `decisiones.md` como residuo aceptado ("deja de emitirse"); no toca código.
- [x] **Muestreo del bloque 3 contra Docker** (comprobado en las tres pasadas).
  - **Timeline paginado con `limit=2`:**
    - No hay repetidos y aparece la publicación visible.
    - Cada elemento tiene exactamente 14 claves, y `author` solo `userId`, `username` y `displayName`.
    - No salen el grupo no visible, su comentario, la publicación de un no amigo, las notas ni ids de completado,
      tarea o grupo. Tampoco el correo, la zona, `photoKey`, `pointsAwarded` ni `cupDate`.
  - **404 uniforme** (bytes y cabeceras) en `GET` y en `POST …/comments` con: grupo no visible, no amigo, id del
    completado, id de la tarea, id mal formado e inyección.
  - **Cursores manipulados:** 422.
  - **Me gusta:** idempotente en los dos sentidos (1 y 0).
  - **Ocultar:** 204, 204 y después 404. La propia da 404.
  - **`PostComment`:** exactamente 5 claves, sin `userId` ni `clientId`.
  - **`photo`:** `null` en el detalle.
  - **Sesión:** tras `logout-all`, 401.
  - Las fotos (URL firmada, caducidad, borrado) se cubren con el almacenamiento en memoria en la batería, que pasa
    entera. No se subió ninguna foto a la API de Docker.

## Hallazgos

1. **[leve]** El guardia de "solo se traducen esas tres FK" de T027 es parcial.
   - Si se añaden a `POST_FKEYS` en `src/posts/post-gone.ts` las restricciones `post_comments_user_fkey` y
     `hidden_posts_user_fkey`, `test/posts` y `uniform-404` siguen en verde: 209 aprobados. El test solo prueba un
     nombre ajeno (`post_likes_user_fkey`), y solo falla si se amplía con ese, o con cualquier 23503.
   - **Impacto:** ninguno de privacidad. Una cuenta borrada en medio de su propia petición daría 404 en lugar de
     500. Pero la fila de `reglas-de-errores.md` dice "otro 23503 sigue dando 500; comprobado por mutación", y eso
     solo es cierto para una muestra.
   - **Pasos:** en `post-gone.ts`, cambiar el conjunto a `new Set([..., 'hidden_posts_post_fkey',
     'post_comments_user_fkey'])` y ejecutar `npx vitest run test/posts`. Todo queda en verde.
   - **Esperado:** que falle. **Obtenido:** pasa.
   - **Guardia propuesto:** en `race.test.ts`, leer de `pg_constraint` todas las FK (`contype = 'f'`) de
     `post_likes`, `post_comments` y `hidden_posts`, y comprobar que `isPostGone` solo devuelve `true` para las
     tres `*_post_fkey`. Así entra también cualquier FK futura. Otra opción es exportar `POST_FKEYS` y exigir que
     sea exactamente esas tres.
2. **[leve]** Faltan dos casos límite en `packages/contrato/casos/textos.json`.
   - **U+2800 (patrón braille en blanco):** `normalizeCommentBody("⠀")` devuelve `"⠀"`, que se acepta y se
     pinta como un comentario en blanco. Es una variante conocida del comentario invisible del hallazgo 3. No la
     marco como repetida: la regla acordada (`White_Space` + `Default_Ignorable_Code_Point`) se cumple al pie de la
     letra, y U+2800 no es ninguna de las dos (es un símbolo, `So`). Decide el Director si entra en "invisible". Si
     entra, hay que añadirla a `VISIBLE` en `src/lib/text.ts` y como caso `invalido`/`null` en `textos.json`, que
     la app también lee en T015 y T020.
   - **U+202E solo:** no hay un caso que fije que un control bidireccional solo es `invalido` y no `null`. Conviene
     añadirlo ahora, antes de que la app implemente su normalización contra esos casos en T015 y T020.

**Nota (no es hallazgo).** El 500 final del reintento de `addComment` solo lo puede provocar el propio autor
contra sus datos (está razonado en el criterio del hallazgo 1). Si algún día se quiere quitar, se puede devolver el
404 uniforme en lugar de lanzar el error, pero no cruza ninguna frontera.

## Guardias (muestreo por mutación)

Fallan, como deben:

| Mutación | Test que falla |
| :--- | :--- |
| `id_conflict` 409 de vuelta en `routes/posts.ts` | `route-guards` ("ningún fichero… lo devuelve") |
| Clave con ámbito global (comprobación previa de `client_id`/`id` en toda la tabla) | `comments.test.ts`: 6 casos del oráculo y "mismo clientId de otra persona" |
| Clave con ámbito por usuario (mismo `clientId` del autor en otra publicación) | `comments.test.ts`: los 6 casos del oráculo |
| `isPostGone` con cualquier 23503 | `race.test.ts` ("cualquier otro error sigue subiendo") |
| `isPostGone` sin recorrer `cause` | `race.test.ts`: bucle HTTP y los tres deterministas |
| `setLike` sin `unlessPostGone` | `race.test.ts`: bucle y determinista |
| `hidePost` sin `unlessPostGone` | `race.test.ts`: bucle y determinista |
| `isPostGone` + `post_likes_user_fkey` | `race.test.ts` |
| Sin opciones de transacción en `readTimeline` (M10), `readPost` (M24) o `listComments` | `race.test.ts` (guardia de aislamiento) |
| `readPost` solo con `accessMode: 'read only'` | `race.test.ts` (guardia de aislamiento) |
| `readPost` con `row!` (sin el `if (!row)`) | `race.test.ts` ("readPost sin fila") |
| `LEFT JOIN task_groups` de `readPost` sin `deleted_at IS NULL` | `timeline.test.ts` (T029) |
| Sin `deleted_at` en el `JOIN` de grupos del timeline | `timeline.test.ts` (2 casos) |
| Publicación sin la regla bidi | `comment-text.test.ts` (4 casos bidi) |
| Publicación sin `hasVisibleChar` | `comment-text.test.ts` (casos invisibles) |
| Completado sin la regla bidi | `comment-text.test.ts` |
| Completado sin `hasVisibleChar` | `comment-text.test.ts`, `publication.test.ts` y `push-publication.test.ts` |
| `BIDI_CONTROL` que incluye U+200F | `comment-text.test.ts` (RLM válido) |
| `VISIBLE` sin `Default_Ignorable_Code_Point` | `comment-text.test.ts` |
| 404 a mano en `src/posts/post-gone.ts` (fichero nuevo) | `route-guards` ("ningún fichero vigilado escribe un 404") |
| 404 a mano en el alta de comentarios de `routes/posts.ts` | `route-guards` |
| Registro: la petición de ejemplo de `POST …/comments` con `commentId` | `uniform-404` ("404 dinámico… cada ruta del registro") |

Sobrevive: `isPostGone` ampliado con `post_comments_user_fkey` y `hidden_posts_user_fkey` (leve 1).

Las cinco filas nuevas de `reglas-de-errores.md` (T026 a T029) apuntan a guardias que existen y fallan al mutar lo
que vigilan. La de T027 exagera un poco su alcance ("otro 23503 sigue dando 500"): ver el leve 1.
