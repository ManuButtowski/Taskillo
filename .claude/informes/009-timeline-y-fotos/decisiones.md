# Decisiones técnicas · 009-timeline-y-fotos

Planificación del 2026-12-17, con Opus (privacidad, esquema de datos, sincronización y almacenamiento
externo). Detalle y alternativas en `specs/009-timeline-y-fotos/research.md` (R0 a R14).

| Fecha | Decisión | Por qué | Modelo |
| :--- | :--- | :--- | :--- |
| 2026-12-17 | La 0008 crea `task_completions.comment`, `published_at`, `post_id` y `photo_key`, y `post_likes`, `post_comments`, `hidden_posts` y `photo_objects` | No existían (la 003 las dejó fuera; un test exigía que faltaran) (R0, R1) | Opus |
| 2026-12-17 | La publicación tiene un id aleatorio propio (`post_id`), nuevo en cada publicación | El id del completado es un UUIDv5 estable: republicar resucitaría ids y me gusta antiguos; así ningún id real sale hacia otros (R1) | Opus |
| 2026-12-17 | Disparador `trg_task_completions_social`: desmarcar vacía la parte social; cambiar o anular `post_id` borra me gusta, comentarios y ocultaciones; restricción que impide un completado borrado con datos sociales | FR-003, FR-005 y FR-016 por construcción, por cualquier camino (push, rutas, SQL) (R1) | Opus |
| 2026-12-17 | Borrar una tarea retira las publicaciones de sus completados y les quita la foto (conservan comentario y copa) | Su título ya no existe para el dueño y no debe seguir a la vista; la foto quedaría inalcanzable (R0, R1) | Opus |
| 2026-12-17 | `comment` y `publish` viajan en el `push` solo en el alta o al revivir; después, publicar, retirar, comentario y foto van por rutas directas con red (`/me/completions/{id}/…`) | Un dispositivo atrasado no puede volver a publicar algo retirado. Excepción al principio III en "Complexity Tracking" (R2) | Opus |
| 2026-12-17 | `publish` solo publica si el grupo de la tarea está vivo y visible cuando el servidor aplica el alta | Lo más privado: si el grupo dejó de ser visible mientras el móvil estaba sin red, no se publica (R2) | Opus |
| 2026-12-17 | Drift v7 (+ `pending_photos`) y `kSyncSchemaVersion` 6 | Que un móvil que actualiza tarde tenga el estado de publicación real (R2) | Opus |
| 2026-12-17 | La foto se sube **a través de la API** (no con URL prefirmada de subida); se lee con URL prefirmada de 300 s | SC-006 (nada inválido llega a guardarse) y coste: R2 no admite `POST` con límite de tamaño. Cambia §4.3 de la especificación (R3) | Opus |
| 2026-12-17 | Validación estructural WebP sin decodificar y saneado de `EXIF`, `XMP ` e `ICCP` en el servidor | Sin dependencias nativas; ninguna ubicación GPS se guarda aunque el cliente la mande (R3) | Opus |
| 2026-12-17 | Interfaz `PhotoStorage` con implementación S3 y SigV4 propia (vectores oficiales de AWS), y otra en memoria para los tests | Principio V; sin SDK de AWS, como FCM sin SDK de Google; plan B `aws4fetch` (R4) | Opus |
| 2026-12-17 | `R2_*` las cuatro o ninguna; sin ninguna, fotos desactivadas (`photosEnabled: false`) y el resto igual | Lo pide la spec; mismo patrón que `FCM_*` (R4) | Opus |
| 2026-12-17 | Registro `photo_objects` + FK desde el completado + recolección por referencias (inmediata y cada 10 min, dentro del proceso de la API) | SC-007 por construcción: borra toda foto sin referencia, venga de donde venga (también la cascada de borrar la cuenta), sin listar el bucket (R5) | Opus |
| 2026-12-17 | Cuota de 20 fotos en 24 h guardada en la base, con cerrojo por usuario | Protege el coste y sobrevive a los reinicios (R5) | Opus |
| 2026-12-17 | Acceso a publicaciones con `resolveAccess` (destino `{ postId }`, misma sentencia única) y `decideAccess('post')`; 404 uniforme de la 008 | Las mismas reglas y guardias para todo lo social; casos en `privacidad.json` (R6) | Opus |
| 2026-12-17 | Timeline con filtro en SQL, cursor por `(published_at, post_id)`, salida `.strict()` y URLs firmadas solo para lo que pasa el filtro; sin caché en el servidor | §5.5 punto 3, FR-011, FR-012; presupuesto 300 ms con banco y guardia de `EXPLAIN` (R7) | Opus |
| 2026-12-17 | Comentarios y me gusta visibles si su autor tiene lo social encendido y no hay bloqueo con quien mira ni con el dueño; conteos con la misma regla | Conteos coherentes con lo que se ve; bloquear saca a esa persona de tu espacio (R8) | Opus |
| 2026-12-17 | Comentarios con id del cliente (idempotentes) y borrado real (sin `deleted_at`) | Doble envío sin duplicar; el texto borrado no se conserva (R8) | Opus |
| 2026-12-17 | Timeline como primer segmento de Social ("Timeline · Ranking · Amigos"), detalle en `/social/publicaciones/:postId`, historial en `/perfil/historial` | Sigue la estructura de la 008 sin tocar las cinco pestañas (R9) | Opus |
| 2026-12-17 | Nada del timeline en disco: fuentes en memoria con el usuario en la clave, caché de imágenes vaciada al cambiar de sesión, sin `Authorization` hacia R2 | FR-013 y la lección del hallazgo 1 del cierre de la 008 (R9) | Opus |
| 2026-12-17 | **Corrección (bloque 2)**: la cuota de 20 fotos en 24 h se cuenta en una tabla nueva `photo_uploads` (`user_id` en cascada, `created_at`, sin clave de foto; purgada a las 24 h en cada pasada de la recolección), con migración nueva `0009_photo_uploads` (la 0008 no se edita: ya está aplicada en bases de desarrollo y la CI); cuentan también las subidas fallidas; se quita `idx_photo_objects_owner_created`. Tarea T025 | Contar filas de `photo_objects` fallaba: la recolección borra la de una foto quitada o sustituida, y subir y quitar en bucle no llegaba nunca a 20 (~14 400 `PUT` de pago al día, solo frenados por el 10/min); las fallidas tampoco contaban. Un registro aparte separa "subida que cuenta" de "objeto que puede estar en R2": la recolección y SC-007 no cambian y la cuota sigue siendo un `count` + alta bajo el cerrojo `2009`. Descartadas: marca de borrado en `photo_objects` (cambia la recolección y SC-007, fila con clave que no debe volver a enlazarse), contador por día (ventana fija, 40 seguidas a medianoche) y tope en memoria (se reinicia) (R5) | Opus |
| 2026-12-18 | **Corrección (bloque 3, hallazgo 1, grave y repetido)**: el `commentId` público lo genera el servidor (`gen_random_uuid()`); la idempotencia del alta va por `clientId` (UUIDv7 del cliente) con unicidad `(post_id, user_id, client_id)`; `POST /posts/{postId}/comments` deja de tener `409 id_conflict`. Migración nueva `0010_comment_client_id` (rellena `client_id = id`; la 0008 y la 0009 no se tocan). Cambia el contrato (`CommentRequest` = `{ clientId, body }`). Guardias: test del oráculo por cada forma de perder el acceso y ninguna ruta social con `id_conflict`. Tarea T026 | Con el id del cliente como clave primaria global, el 409 decía si un comentario (y por tanto su publicación) seguía existiendo en cualquier publicación, también sin acceso (FR-019, FR-020, SC-002). Con el ámbito `(publicación, autor, clave)` el único conflicto es con un comentario propio en una publicación que quien llama ve, y eso ya lo sabe; el reenvío legítimo sigue sin duplicar. Descartadas (research R8): clave por usuario o por publicación (siguen filtrando), id del cliente como id público con unicidad compuesta (ids repetidos), `Idempotency-Key` y 201 falso. La app aún no usa la ruta: el cambio de contrato no rompe nada | Opus |
| 2026-12-18 | Revisión del mismo patrón en el resto: me gusta, ocultaciones y amistades no llevan id del cliente; invitaciones con id del servidor; los ids de completado (UUIDv5) son del servidor de sincronización. Queda el `id_conflict` del `push` de la 002 (id de una fila de otra cuenta) **como residuo aceptado** | El oráculo de la 002 solo sirve a quien conoce un id de tarea, grupo, completado o cambio de otra cuenta, y ninguna respuesta de la 008 ni de la 009 los da (los vigilan los oráculos de cuerpo en bruto: `social/oracle.ts` y `posts/post-oracle.ts`). Si una spec futura expusiera alguno, el `push` necesitaría la misma corrección | Opus |
| 2026-12-18 | **Corrección (bloque 3, hallazgos 2 y 4)**: la violación de FK de la publicación (`post_likes_post_fkey`, `post_comments_post_fkey`, `hidden_posts_post_fkey`) al dar me gusta, comentar u ocultar se responde con el 404 uniforme; `readPost` sin fila → 404; guardia que espía las opciones `REPEATABLE READ READ ONLY` de `readTimeline`, `readPost` y `listComments`, y test de carrera que nunca admite 500. Tarea T027 | Quien pide tenía acceso un instante antes y ya no: el 404 es la respuesta correcta y no filtra nada. Capturar la FK es local y no añade esperas a la retirada; `FOR KEY SHARE` haría lo mismo que ya hace la FK con un cerrojo más. Sin contrato ni esquema nuevos | Opus |
| 2026-12-18 | **Corrección (bloque 3, hallazgo 3)**: un comentario (de publicación o de completado) sin ningún carácter visible tras quitar `White_Space` y `Default_Ignorable_Code_Point` cuenta como vacío (422 / `null`); los controles bidireccionales U+202A–U+202E y U+2066–U+2069 se rechazan (422 / `rejected`), U+200E y U+200F se admiten; la app los quita antes de enviar. Casos compartidos nuevos en `packages/contrato/casos/textos.json`. Tarea T028 | Evita comentarios invisibles y texto que suplanta a otro al pintarse invertido. Rechazar en el servidor (y no borrar en silencio) sigue la regla de los caracteres de control; que la app los quite antes evita que el push rechace un completado. Las marcas LRM y RLM son necesarias en árabe y hebreo y no anulan la dirección | Opus |
| 2026-12-18 | **Corrección (bloque 3, leve 7)**: en el detalle de mi publicación, un grupo borrado sale como `null` (nombre y color), como dice el contrato. Tarea T029 | Datos propios, sin fuga; se alinea el código con la descripción | Opus |
| 2026-12-18 | **Se acepta (bloque 3, leve 5)**: quien mira no puede silenciar ni bloquear a un comentarista que no es su amigo; `PostComment` sigue sin `userId` | Ver "Residuos aceptados". La spec solo pide ocultar la publicación y bloquear a su autor (FR-018, "moderación básica"); exponer el id de no amigos en cada comentario abriría datos a quien no tiene relación, y bloquear a un desconocido cambiaría la regla de la 008 (`POST /blocks` sin relación no hace nada para no revelar si el usuario existe). Candidato a una spec de moderación | Opus |
| 2026-12-18 | **Se confirma (bloque 3, leve 6)**: la URL prefirmada ya emitida sigue sirviendo hasta 300 s cuando la publicación deja de ser visible sin borrarse la foto | Es el residuo "URL prefirmada como portador" (constitución, reglas de privacidad, punto 5: URLs de corta duración solo tras pasar el filtro, que se cumple). Acortar el TTL solo acorta la ventana y multiplica renovaciones. La documentación (T022) precisa US2-4 y SC-003: deja de **emitirse** al instante | Opus |
| 2026-12-18 | **Corrección (bloque 4, hallazgo 1, grave)**: en la cola de la app, un `delete` pendiente **nunca** se fusiona con un `upsert` posterior de la misma fila, en ninguna entidad (sustituye la regla de compactación de la 003); los dos viajan en orden. Sin cambios en la API, el contrato ni `kSyncSchemaVersion`: la API ya aplica los cambios de un `push` en orden, en una transacción, releyendo la fila en cada uno (`applyChange`), y el motor de la app no aplica el resultado del `delete` mientras queda el `upsert` en la cola (`hasPending`). Un test de la API fija `[delete, upsert]` en un mismo `push` (retira, revive, `postId` nuevo, idempotente con los mismos `changeId`). Tarea T030 | Desde la 009 el borrado de un completado tiene efectos en el servidor que el revivir no deshace (el disparador retira la publicación y borra me gusta, comentarios y foto), y el servidor solo aplica `comment`/`publish` al revivir: fusionar convertía "desmarcar y volver a completar" en un `unchanged` y la publicación seguía (FR-005). Descartado el "revivir explícito" en el payload (campo nuevo en `TaskCompletionInput`): cambia el contrato y reabre la puerta a que un payload decida efectos de privacidad, cuando el orden de la cola ya los expresa. Se aplica también a las excepciones, cuyo borrado no tiene efectos (sin `onDeleted`, `afterWrite` ni disparador): una regla única evita que una entidad futura con efectos al borrar caiga en el mismo error; el coste es un cambio más en la cola | Opus |
| 2026-12-18 | Revisión del patrón en copas (007) y `received_on` (008): **no explotable**. Con la fusión, desmarcar y volver a completar sin red conservaba `completedAt`, `cup_date` y `received_on` antiguos; sin ella, el revivir los recalcula (copa repartida de nuevo en el día, `received_on` de hoy), exactamente igual que hacerlo con red en dos ciclos. No da al cliente nada que no pudiera hacer ya: `completedAt` sigue acotado a `now()`, `cup_date` y `received_on` los calcula el servidor y el plazo del ranking (`RANKING_LATE_DAYS`) sigue aplicándose | Lo que cambia es que el camino sin red se comporta como el camino con red; un dispositivo atrasado no gana copas ni plazo | Opus |
| 2026-12-18 | **Corrección (bloque 4, hallazgo 2, repetido de la 008)**: los avisos de sesión llevan dueño (`addAll(owner, …)` descarta si no es la sesión actual); el vigilante de sincronización depende del usuario de la sesión y guarda el dueño antes de esperar; la subida de la foto lleva `sendTimeout` 90 s y `receiveTimeout` 30 s (solo esa petición). **Guardia general** `test/core/session_sinks_test.dart`: todo `Notifier` de sesión con un método público que asigna `state` recibe `String owner` o lleva un marcador con motivo. Tarea T031 | Tercera aparición de "respuesta o pasada en vuelo que escribe tras cambiar de cuenta": el test de comportamiento solo cubre el caso que se prueba; exigir el dueño en la firma obliga a cada escritor nuevo a decir de quién es el dato, y lo vigila la máquina. Los tiempos acotados evitan que una subida colgada deje `_running` esperando para siempre. Descartado un tiempo global en el cliente HTTP: cambiaría la sincronización (`pull` de muchas páginas) sin necesidad | Opus |
| 2026-12-18 | **Corrección (bloque 4, hallazgo 3)**: la subida de fotos respeta `Retry-After` hasta 24 h (`kPhotoRetryAfterMaximo`); la sincronización sigue con 5 min. Tarea T032 | 24 h es la ventana de la cuota de fotos: el servidor nunca pide más (R5). Con 5 min, una cuota agotada daba unos 12 `PUT` por hora, todos 429 y cada uno con el cerrojo `2009` | Opus |
| 2026-12-18 | **Decisión (bloque 4, hallazgo 4)**: al partir una recurrente ("Esta y las siguientes"), **lo privado viaja y lo público se retira con aviso**: el alta del completado en la tarea nueva lleva su `comment` (nunca `publish`) y su foto pendiente se reasigna al id nuevo; la publicación, sus me gusta y comentarios y la foto ya subida se pierden, y el diálogo lo avisa antes (texto nuevo en `contracts/api.md` §6) solo si alguno de los completados que se mueven está publicado, pendiente de publicar o con foto. Se puede volver a publicar desde el historial. Tarea T033 | Conservar la publicación no es posible con el modelo actual: el id del completado se deriva de `(tarea, fecha)` y el de la tarea nueva es otro, así que el servidor ve un borrado (disparador) y un alta; conservar `post_id`, me gusta y foto exigiría una operación de "mover" en el servidor y en el contrato, fuera del alcance (principio VI) para un caso raro (partir el mismo día en que se publicó). Volver a publicar en silencio daría una publicación "nueva" en el timeline de los amigos sin que el usuario lo decida. El comentario es privado y el alta lo admite: perderlo no tenía motivo | Opus |
| 2026-12-18 | **Leves del bloque 4 (T034, T035)**: `ref.mounted` antes de leer `state` tras una petición; renovación de la foto una vez **por URL**; toques al me gusta ignorados con una petición en vuelo; el `clientId` del borrador de comentario se reutiliza solo en los reintentos del **mismo texto normalizado** y es nuevo si el texto cambia; tamaño de destino del compresor con mínimo de 1 px en los dos lados; guardia de `contrato.test.ts` recursivo; caso `publicar` con lo social apagado (campo `autorSocial`); `errorBuilder` obligatorio en la foto del timeline (T019) | `clientId` nuevo si cambia el texto: con el mismo, un primer envío que llegó y falló por tiempo haría que el reenvío editado devolviera el comentario original (200) y la edición se perdería sin aviso; el peor caso con clave nueva es un comentario duplicado visible, que el usuario puede borrar. `errorBuilder`: sin él, el informe de error de Flutter lleva la URL firmada al log. El resto, por el motivo de QA | Opus |
| 2026-12-17 | Compresión: códec de Flutter para decodificar y reducir + codificador WebP del paquete `image` 4.13.1 (MIT, ya en `pubspec.lock`) en un aislado; `image_picker` (BSD-3, flutter.dev) para elegir la foto | Funciona igual en Android y Windows sin binarios nuevos; `flutter_image_compress` no tiene Windows (R9) | Opus |

## Dependencias nuevas

| Paquete | Lado | Licencia | Coste | Motivo |
| :--- | :--- | :--- | :--- | :--- |
| `image_picker` 1.2.4 | app | BSD-3 (flutter.dev); `image_picker_android` e `image_picker_ios` incluyen además código Apache-2.0 (según pub.dev, comprobado el 2026-12-18 en T014) | 0 € | Galería en Android y Windows, cámara en Android, conversión de HEIC en Android. Trae sus implementaciones por plataforma y `cross_file`, `file_selector_*` y `flutter_plugin_android_lifecycle`, todas de flutter.dev con licencia BSD-3. No añade permisos de Android (guardia `apps/app/test/features/completions/photo_permissions_test.dart`); compila en Windows y Android (T014) |
| `image` 4.13.1 | app | MIT | 0 € | Codificador WebP en Dart puro. Ya estaba en `pubspec.lock` (transitiva de `flutter_launcher_icons`); pasa a directa |

Ninguna con coste ni riesgo de coste: no requieren la aprobación del principio IV, pero se anotan aquí.
**R2** sí es un servicio externo con capa gratuita (ya previsto en la constitución): revisar sus límites antes
de desplegar (T024).

## Supuestos de la spec revisados (propuestas; la spec no se ha cambiado)

1. **"`comment`, `photo_key` y `published_at` forman parte del completado"** (Assumptions, §5.2): no existen
   en el código (R0). No cambia el alcance; la 0008 los crea.
2. **Subida de la foto con URL prefirmada** (§4.3 de la especificación, no la spec): se cambia a subida por la
   API (R3). Propuesta: actualizar §4.3 al cerrar (T022).
3. **"Retirar oculta la foto" (FR-003) y "se elimina del almacenamiento al retirar" (FR-008, SC-007)** frente a
   FR-002 (foto sin publicación, solo para el dueño): se aplica la letra: retirar borra la foto también para el
   dueño, con aviso antes de confirmar. Ver duda 1.
4. **"Historial de completados"**: no existía; se crea (`/perfil/historial` y la sección del completado en la
   ficha) (R0, R9).
5. **"Borrar un completado"** es desmarcar; y **borrar la tarea** retira sus publicaciones (interpretación,
   R0).
6. **"Borrar la cuenta"**: no hay función; se cubre por construcción con un test SQL (R0, R5).
7. **"Doble envío del mismo comentario"**: se resuelve con id del cliente (R8).
8. **`post_comments.deleted_at`** de §5.2: se quita (borrado real). Propuesta: actualizar §5.2 al cerrar.

## Dudas para Manuel (con valor por defecto; se implementa el valor por defecto salvo que diga otra cosa)

| # | Duda | Por defecto | Alternativa |
| :--- | :--- | :--- | :--- |
| 1 | Al retirar una publicación, ¿se borra también la foto para mí? | Sí, como dicen FR-008 y SC-007, con aviso antes de confirmar | Conservarla privada (solo yo la veo) y borrarla solo al desmarcar o borrar |
| 2 | ¿Mandar el día del completado del autor (`completedOn`)? Con muchas publicaciones, instante + día permiten deducir su zona horaria aproximada (la 008 evitó mandar la zona) | Sí, lo pide el caso límite "Zona horaria" de la spec | Solo el instante; la app pinta el día en la zona de quien mira |
| 3 | Comentarios de amigos del autor que no son amigos míos: ¿los veo con su nombre? | Sí (M08: "solo los ve quien todavía tiene acceso a la publicación") | Ver solo comentarios del autor y de mis amigos |
| 4 | Topes | 20 fotos en 24 h; comentarios 10/min y 200/día; 500 caracteres por comentario y 200 en el del completado; foto ≤ 300 000 bytes y lado largo 1600 px | Otros valores |
| 5 | Validez de la URL de una foto | 300 s | Más corta (p. ej. 120 s: menos tiempo para una URL copiada, más renovaciones) |
| 6 | ¿Se puede cambiar el comentario del completado después (desde el historial)? | Sí, con red (lo necesita publicar más tarde) | Solo al completar |
| 7 | ¿Salen mis propias publicaciones en mi timeline? | No (la spec dice "de mis amigos"); las veo desde el historial ("Ver publicación") | Sí, mezcladas |
| 8 | Cámara en Android además de la galería | Sí | Solo galería |
| 9 | ¿Deshacer al ocultar una publicación? | No (confirmación antes) | Aviso con "Deshacer" |
| 10 | `/security-audit` antes de desplegar la 009 | Modo guía sobre la subida de fotos, la firma y las rutas de publicaciones (T024), o incluir la 009 en la auditoría completa prevista antes del primer despliegue | Ninguna |
| 11 | ¿Se puede publicar con lo social apagado? | Sí, con aviso: nadie lo ve hasta encenderlo | Ocultar la casilla con lo social apagado |

## Residuos aceptados (para la auditoría de privacidad de la Fase 4)

- **URL prefirmada como portador**: quien tenga la URL ve la foto hasta 300 s, salvo que se borre antes
  (constitución, punto 5). Confirmado el 2026-12-18 (QA bloque 3, leve 6): al ocultar el grupo, bloquear,
  eliminar la amistad o apagar lo social, la URL deja de emitirse al instante, pero la ya emitida sirve hasta
  caducar; al retirar o desmarcar, el objeto se borra y deja de servir enseguida.
- **No se puede silenciar a un comentarista que no es amigo** (QA bloque 3, leve 5; 2026-12-18). Alcance
  real: en una publicación que veo comentan amigos del dueño que no son amigos míos; no puedo bloquearlos
  (`POST /blocks` sin relación previa no hace nada) ni ver su id. Lo que sí hay: ocultar esa publicación (solo
  esa), y el dueño puede borrar sus comentarios y bloquearlos (entonces dejan de verse para todos). Si me
  bloquean o los bloqueo teniendo relación, la regla `comentarios` los oculta en todas partes.
- **Oráculo del `push` de la 002**: `id_conflict` confirma que un id de tarea, grupo, completado o cambio
  existe en otra cuenta; ninguna respuesta da esos ids a otros (2026-12-18).
- **Validación WebP sin decodificar**: un flujo de bits manipulado con cabeceras correctas solo falla al
  pintarse en el cliente.
- **Zona horaria aproximada del autor** deducible de `completedAt` + `completedOn` (duda 2).
- **Comentarios de un ex amigo**: si pierde el acceso a la publicación, no puede verlos ni borrarlos (no hay
  lista de "mis comentarios").
- **Dos dispositivos completan la misma ocurrencia**: el comentario y la intención de publicar del segundo se
  pierden (la app avisa); se puede publicar o comentar después desde el historial.
- **Límites de comentarios en memoria**: se reinician al reiniciar la API (la cuota de fotos no).
- **Una caída de R2 gasta cuota**: las subidas fallidas cuentan (T025), así que reintentos durante una caída
  pueden agotar las 20 del día. Lo limitan el `Retry-After` que respeta la app y el 10/min; se prefiere al
  riesgo de coste.
- **Volver a ocultar una publicación ya oculta da 204** (QA de cierre, leve 2; 2026-12-22): `POST /posts/{id}/hide`
  es idempotente (contrato §4), así que quien la ocultó distingue esa publicación de una que no existe. Solo
  revela algo que ya sabe: que él mismo la ocultó; el 404 uniforme sigue en el detalle, los me gusta y los
  comentarios.
- **Una publicación oculta vuelve a salir si su autor la retira y la publica de nuevo** (QA de cierre, leve 3;
  2026-12-22): ocultar cuelga del `post_id`, y publicar de nuevo da otro (research R2), así que la nueva no
  está oculta. Es el precio de que retirar borre de verdad me gusta, comentarios y ocultaciones; para no verla
  más queda bloquear al autor.
- **Rastro de subidas**: `photo_uploads` guarda quién subió y cuándo durante 24 h (sin clave ni contenido);
  se borra con la cuenta.
- **Partir una recurrente retira las publicaciones de los completados que se mueven** (con aviso en el
  diálogo; conservan comentario y foto pendiente) (T033, 2026-12-18).
- **Un aviso de "no se publicó" en vuelo al cambiar de sesión se descarta**, también si se vuelve a la misma
  cuenta (es otra sesión). Los de fotos descartadas no se consumen si la sesión cambió antes de leerlos y
  salen en una pasada posterior de su cuenta (T031).
- La deuda S2 sigue en `sync/*` (las rutas nuevas llevan `requireLiveSession`).

## Cierre de la spec (2026-12-22)

Spec **cerrada con condiciones**: QA de cierre en PASS (medio y leves corregidos en `3d4e0b0`, `50cde42` y
`e0a8ae8`) y todas las tareas hechas salvo la T024 de Manuel, que queda abierta:

- `pnpm --filter api r2:check` con las credenciales reales y revisión de los límites de la capa gratuita de R2.
- Móvil real: escenarios A y G; SC-004 con cronómetro; SC-005 en la app; TalkBack en las pantallas nuevas.
- `/security-audit` (modo guía) sobre la subida de fotos, la firma y las rutas de publicaciones, o dentro de la
  auditoría completa previa al primer despliegue.
- Resultado en `.claude/informes/009-timeline-y-fotos/verificacion-manual.md`.

**Residuos aceptados** (detalle en las filas anteriores): validación WebP sin decodificar; zona aproximada del
autor deducible; comentarios de un ex amigo; dos dispositivos completando la misma ocurrencia; límites de
comentarios en memoria; una caída de R2 gasta cuota; volver a ocultar da 204; la oculta vuelve con otro
`post_id` al publicar de nuevo; rastro `photo_uploads` 24 h; partir una recurrente retira publicaciones; avisos
en vuelo al cambiar de sesión; deuda S2 en `sync/*`.

**Despliegue**: la API antes que la app. Migraciones 0008, 0009 y 0010. Variables `R2_*` en el `.env` del VPS.
Revisar `RANKING_LATE_DAYS` (7), `DAILY_CUP_CAP` (20) y `ANDROID_APP_LINK_SHA256`. Ver `deploy/README.md`.
