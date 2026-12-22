# QA 009-timeline-y-fotos · cierre (auditoría de privacidad de la Fase 4) · 2026-12-22

**Resultado:** PASS (sin hallazgos graves ni repetidos; un hallazgo medio de guardia y tres leves)

Revisión con Opus, como pide la Fase 4. Rama `009-timeline-y-fotos` en `4747104`. Al terminar, el árbol está limpio
salvo `.claude/settings.json`, que no es mío. Todas las mutaciones se han revertido con `git checkout` y los ficheros
temporales se han borrado.

## Entorno

- **API de Docker.** La imagen es del 2026-12-18 05:25 y el último cambio de `apps/api/src` es del 18 a las 03:56,
  así que lleva el código actual. Lo he comprobado dentro del contenedor (`dist/posts/post-gone.js` y el
  `LEFT JOIN … g.deleted_at IS NULL` de T029). No la he reconstruido.
- **Fotos desactivadas.** Las cuatro `R2_*` están vacías dentro del contenedor. Lo he comprobado sin leer valores ni
  el `.env`.
- **Límites de frecuencia.** He reiniciado la API dos veces (`docker compose restart api`, que conserva el entorno)
  para vaciar los límites de inicio de sesión. Al terminar queda como estaba: en marcha, sana y con las `R2_*` vacías.
- **Fotos con el almacenamiento simulado.** Las fotos de extremo a extremo se han probado con el almacenamiento en
  memoria y las rutas reales, en un test temporal de Vitest. Nunca contra R2.
- **Base de desarrollo.**
  - Mis cuentas `@qacierre.test` (12) y las 26 `@verif.test` de la verificación de Desarrollo se han borrado:
    `DELETE 38`.
  - Después de borrarlas: 0 filas en `photo_objects` y `photo_uploads`, y ningún comentario colgado de una
    publicación inexistente.
- **Base aparte de migraciones.** `qa_mig009_test` se ha creado y borrado después.

## Tests ejecutados (en serie; nunca Flutter y Vitest a la vez)

| Comando | Resultado |
| :--- | :--- |
| `pnpm typecheck` | OK (api y contrato) |
| `pnpm test` | 94 ficheros, **2075 aprobados**, 1 omitido (`SmtpMailer contra Mailpit`, `skipIf`, anterior a la 009), 0 fallidos, 500 s |
| `pnpm build` | OK |
| `pnpm contrato` | sin diferencias en `packages/contrato/openapi.json` |
| `pnpm db:generate` | "No schema changes, nothing to migrate" |
| `flutter pub get`; `dart run swagger_parser`; `dart run build_runner build` | sin diferencias en `lib/data/generated/` ni en `*.g.dart` (0 ficheros escritos) |
| `flutter analyze` | No issues found |
| `flutter test --exclude-tags golden` | **2325 aprobados**, 0 fallidos |
| `scripts/goldens.sh --check` (Linux, Docker) | goldens **67/67**; `accesibilidad_test.dart` en Linux **64/64** |
| `pnpm --filter api timing:404` (200 por caso) | peor diferencia entre casos **0,6 %** (objetivo ±10 %); publicaciones: detalle 0,6 %, me gusta 0,3 %, ver comentarios 0,4 %, comentar 0,3 %, borrar comentario 0,5 %, ocultar 0,2 % |
| Tiempos contra la API de Docker (red real, mío, 96 por caso, 6 cuentas atacantes alternando) | 404 de `GET /posts/{id}`: inexistente 52,0 ms, retirada 51,8, grupo no visible 51,7, de un no amigo 51,8, id del completado 51,6, mal formado 51,4; **diferencia 1,0 %**. Una visible da 200 en 9,4 ms: el estado ya es distinto |
| `pnpm --filter api bench:timeline` (200 amigos, 1000 publicaciones, 51 000 completados) | página 1: mediana **16,1 ms** (p95 21,1); páginas 2 a 4: unos 12 ms; presupuesto 300 ms: OK |
| Escenario H adversarial contra la API de Docker (script mío, fuera del repositorio) | 120 comprobaciones. 3 fallaron **por errores del script**, no de la API (ver abajo). Corregidas y repetidas con cuentas nuevas: 10/10 |
| Test temporal de fotos de extremo a extremo (Vitest, almacenamiento en memoria, rutas reales) | 9/9 |
| Migraciones 0008 a 0010 sobre una base en la 0007 con datos de la 007 y la 008 | OK (detalle en "Guardias") |
| Mutaciones de las guardias | API: 30 válidas, 29 detectadas. App: 12 de 12. Ver "Guardias" |

Los tres fallos del script principal fueron:

- leí `photosEnabled` en `json` en lugar de `json.user`;
- esperaba una sola publicación viva de V cuando eran dos (la del grupo que se oculta seguía publicada);
- tras la carrera H.6 usé un `postId` que ya no existía para borrar la cuenta del comentarista.

Las tres comprobaciones se han repetido bien (`h2.mjs`): 10/10.

## Criterios de aceptación

Las evidencias **E2E** son contra la API de Docker, leyendo el cuerpo HTTP en bruto, con datos centinela `SECRETO-…`
en títulos, notas, comentarios y nombres de grupo que A no debe ver. Las evidencias **Fotos** son del test temporal
con el almacenamiento en memoria.

### Historias

| Criterio | Evidencia | Estado |
| :--- | :--- | :--- |
| US1-1 Sin casilla no publica (con comentario, solo en mi historial) | E2E A.1: `postId` y `publishedAt` nulos; el comentario solo sale en el `pull` de V. `task_detail_completion_test.dart` ("sin tocar nada se completa como antes") | ✅ |
| US1-2 Grupo no visible: sin casilla | E2E A.2: `publish:true` en un grupo no visible o sin grupo no publica. Un grupo visible de **otra** cuenta en la tarea pasa a "sin grupo" y no publica. 409 `group_not_visible` desde el historial. `task_detail_completion_test.dart` y `history_and_sheet_test.dart` ("sin grupo visible no se ofrece publicar") | ✅ |
| US1-3 Un toque, widget o notificación nunca publican | `tasks_repository_test.dart` y `widget_actions_test.dart` (claves exactas del `push`). Mutación A01 (publicar desde la lista) detectada (7). En el móvil real: T024 | ✅ (Android real: T024) |
| US1-4 Publicar y retirar desde el historial | E2E A.7: retirar da 200 y deja 0 filas de me gusta, comentarios y ocultaciones; publicar de nuevo da otro `postId`; el antiguo da el 404 uniforme. `history_and_sheet_test.dart` | ✅ |
| US1-5 Icono de publicado en la lista, el historial y la ficha | `task_tile_test.dart`, `history_and_sheet_test.dart`, `task_detail_completion_test.dart`; goldens de las filas, la ficha y el historial | ✅ |
| US1-6 Desmarcar borra publicación, me gusta, comentarios y foto | E2E A.6 y T030: `[delete, upsert publish]` en un `push` da `postId` nuevo y deja 0 me gusta y 0 comentarios del anterior. Fotos: desmarcar por `push` borra el objeto tras la pasada inmediata | ✅ |
| US2-1 Orden, campos y foto | E2E B.1: campos exactos (14; `author` con 3), orden `publishedAt DESC`, `completedOn` = `cup_date` del autor. Fotos: `photo.url` sirve y caduca a los 300 s | ✅ |
| US2-2 Paginación sin repetir ni saltar | E2E B.2: 45 publicaciones más una nueva entre páginas, 47 vistas, ninguna repetida ni perdida; la nueva sale arriba en la consulta siguiente. H.6 | ✅ |
| US2-3 Lo social apagado, bloqueo en cada sentido o amistad eliminada | E2E H.5: fuera del timeline y el mismo 404 en detalle, comentarios, me gusta, comentar y ocultar | ✅ |
| US2-4 Grupo no visible: desaparece y la foto deja de servirse | E2E H.5 y B.4: desaparece y al volver a ser visible reaparece con el mismo `postId`. Fotos: la URL deja de **emitirse**; la ya emitida sirve hasta 300 s y después da 403 (residuo aceptado, §5.5 precisado) | ✅ |
| US2-5 Estado vacío | `timeline_view_test.dart` ("vacío: cómo publicar y Añadir amigos"); golden | ✅ |
| US2-6 Sin conexión: aviso y ningún dato | `timeline_view_test.dart` ("sin conexión: aviso y ningún dato") y `timeline_providers_test.dart`. Mutación A07 (enseñar datos viejos tras un error) detectada | ✅ |
| US3-1 Me gusta idempotente | E2E C.1: dos `PUT` dan 1; `DELETE` da 0 | ✅ |
| US3-2 Comentario al final, con nombre y hora | E2E C.2: `<b>hola</b>\nadiós 👍` se guarda tal cual; el mismo `clientId` da 200 sin duplicar; el `clientId` no sale en la respuesta. `post_detail_screen_test.dart` | ✅ |
| US3-3 Borrar el mío o, como dueño, cualquiera; si no, sin opción | E2E C.4: `canDelete` correcto; C (tercera) borra y recibe 204 sin efecto; V (dueño) borra. Mutación M25 detectada | ✅ |
| US3-4 Sin acceso: no ver, ni me gusta, ni comentar; igual que si no existiera | E2E H.1 y H.5: 12 casos × 7 rutas con el mismo 404 en bytes y cabeceras; `timing:404` 0,6 % | ✅ |
| US3-5 Vacío o demasiado largo: mensaje claro | E2E C.3: 501 caracteres, `"   "`, U+200B, U+202E, BEL y `\r` dan 422 con el texto de §6; 500 exactos dan 201 | ✅ |
| US4-1 Ocultar: deja de salirme y no afecta a los demás | E2E D.1: 204; V la sigue viendo | ✅ |
| US4-2 Bloquear al autor: reglas de la 008 | E2E H.5 en los dos sentidos y H.9: los comentarios del bloqueador dejan de verse para el dueño y para terceros. `timeline_view_test.dart` ("bloquear pide confirmación") | ✅ |

### Requisitos funcionales

| Criterio | Evidencia | Estado |
| :--- | :--- | :--- |
| FR-001 Decisión explícita, desmarcada, solo desde la ficha | El mismo que US1-1 a US1-3, más el 409 del historial. `task_detail_completion_test.dart` | ✅ |
| FR-002 Comentario y foto opcionales, con o sin publicar | E2E A.1. Fotos: una foto privada en un completado sin publicar no sale en ninguna respuesta ajena y se borra con la cuenta | ✅ |
| FR-003 Retirar oculta también me gusta, comentarios y foto | E2E (0 filas tras retirar). Fotos: el objeto da 404 tras la pasada inmediata | ✅ |
| FR-004 Indicador en la lista, el historial y la ficha | El mismo que US1-5 | ✅ |
| FR-005 Desmarcar, borrar o borrar la cuenta lo elimina todo | E2E: desmarcar y borrar la tarea. `h2`: borrar la cuenta del comentarista baja el conteo y la lista de A (2/2 → 1/1). Borrar la cuenta del autor da el 404 uniforme en detalle, comentarios y me gusta, y deja 0 filas de él o colgadas de su publicación (también `photo_uploads` y `photo_objects`) | ✅ |
| FR-006 WebP de menos de 300 KB validado en el servidor | Fotos: los inválidos de `fotos.json` dan 413 o 422; 300 001 bytes dan 413; el WebP con EXIF y GPS se guarda sin `Exif`, `GPS` ni `XMP`. Mutaciones M05 y M06 detectadas | ✅ |
| FR-007 Foto solo tras el filtro, URL corta, deja de servirse | Fotos: 5 cambios de visibilidad × URL deja de emitirse; caduca a los 300 s (403). A no obtiene la URL por `/me/completions/{id}/photo` | ✅ (guardia: hallazgo 1) |
| FR-008 Borrado del almacenamiento al retirar, borrar o sustituir | Fotos: retirar, desmarcar, borrar la tarea, sustituir, quitar y borrar la cuenta dejan 0 objetos. Mutación M07 detectada | ✅ |
| FR-009 Tope de fotos por día | Fotos: 17 aceptadas más 3 fallidas (503) y la 21.ª da 429 `photo_quota` con `Retry-After`; quitar y volver a subir sigue en 429; las inválidas y la ajena no cuentan. Mutación M08 detectada | ✅ |
| FR-010 Filtro del timeline y campos | E2E B.1 y H.3. Mutaciones M09 y M10 detectadas | ✅ |
| FR-011 Paginación estable | E2E B.2 y H.6 (54 vueltas de 1 en 1, 12 ciclos de retirar y publicar, 0 malas). Mutación M31 detectada | ✅ |
| FR-012 Los cambios rigen en la siguiente consulta | E2E H.5 con 7 condiciones (grupo, social, amistad, bloqueo en cada sentido, retirar, desmarcar, borrar la tarea) y su vuelta atrás | ✅ |
| FR-013 Sin disco; sin red, aviso | `timeline_providers_test.dart` ("nada se escribe en SharedPreferences ni en drift"); revisión de imports (`lib/features/timeline` no importa drift, `shared_preferences` ni `path_provider`); A07 detectada. G.3 en disco real: T024 | ✅ |
| FR-014 Me gusta, comentarios y verlos con el mismo filtro | E2E H.1 y H.5. Mutación M12 detectada | ✅ |
| FR-015 Texto plano limitado, orden cronológico y borrado | E2E C.2 a C.4. Mutación M20 detectada | ✅ |
| FR-016 Me gusta y comentarios desaparecen con la publicación | E2E tras retirar y desmarcar. Mutación M01 (disparador) detectada | ✅ |
| FR-017 Topes por minuto y por día | E2E: el 11.º comentario del minuto da 429 con el texto y `Retry-After`. El tope de 200 al día está en `comments.test.ts`. El 429 no distingue un `postId` inexistente de uno visible | ✅ |
| FR-018 Ocultar y bloquear | El mismo que US4 | ✅ |
| FR-019 Misma respuesta sin permiso o inexistente | E2E H.1: 84 combinaciones sin diferencias; tiempos 0,6 % (en proceso) y 1,0 % (Docker) | ✅ |
| FR-020 Nada de lo que no pasa el filtro en ninguna respuesta | Oráculo propio sobre cada cuerpo de A: sin `SECRETO`, sin `p/…webp`, sin correo, sin zona (V en `Pacific/Chatham`) y 0 UUID que existan como tarea, grupo o completado. Lo mismo en comentarios, `pull` y cursores fabricados | ✅ |
| FR-021 Las pruebas miran el cuerpo HTTP en bruto, también fotos y URLs | `post-oracle.ts`, `timeline-privacy.test.ts` y los míos (`res.text()`) | ✅ |
| FR-022 Español, 005, 360 dp al 130 %, y explicar antes de publicar | `accesibilidad_test.dart` (Windows y Linux, 64/64), goldens 67/67 en compacto y amplio, claro y oscuro, y `textoQueVeranTusAmigos` en el compositor. TalkBack: T024 | ✅ (TalkBack: T024) |

### Criterios de éxito

| Criterio | Evidencia | Estado |
| :--- | :--- | :--- |
| SC-001 100 % de las pruebas de privacidad sin fuga | Todo lo de arriba: 0 fugas en 127 comprobaciones E2E y 9 de fotos | ✅ |
| SC-002 Indistinguibles | El mismo que FR-019 | ✅ |
| SC-003 Cambio de visibilidad en la siguiente consulta; la foto deja de servirse al instante | Rige en la siguiente consulta en el 100 % de los casos. La foto: al retirar o desmarcar, al instante (tras la pasada inmediata); con los demás cambios deja de emitirse, pero la URL ya emitida sirve hasta 300 s (residuo aceptado y documentado en §5.5) | ✅ (con el residuo documentado) |
| SC-004 Menos de 45 s para completar con comentario, foto y publicar | `task_detail_completion_test.dart` cuenta 7 gestos o menos. Cronómetro en el móvil real: T024 | ⏳ T024 |
| SC-005 Primera página en menos de 2 s con 200 amigos y 1000 publicaciones | Servidor: 16,1 ms (presupuesto 300). La app con esos datos: T024 | ⏳ T024 (servidor ✅) |
| SC-006 Ninguna foto inválida se guarda | El mismo que FR-006, más `upload.test.ts` (2 MB troceados sin `Content-Length`). Las inválidas no crean filas en `photo_uploads` ni en `photo_objects` | ✅ (con almacenamiento simulado; R2 real: T024) |
| SC-007 Ninguna foto queda en el almacenamiento | El mismo que FR-008 | ✅ (con almacenamiento simulado; R2 real: T024) |

### Casos límite de la spec

Todos con test o E2E salvo los de dispositivo real:

- sin conexión al completar: `pending_photos_test.dart` y `completion_wiring_test.dart`;
- foto descartada a los 7 días: `pending_photos_test.dart` con reloj inyectado;
- doble envío: E2E C.2 y `post_detail_screen_test.dart` ("doble toque");
- cuota: Fotos y FR-017;
- borrar la cuenta: `h2`;
- un enlace de foto copiado: Fotos (caducada de una que existe y de una retirada dan los dos 403);
- cambiar de cuenta en el mismo dispositivo: `timeline_providers_test.dart`, más las mutaciones A03 y A12;
- grupo que vuelve a ser visible: E2E;
- texto con emoji, saltos de línea o HTML: E2E C.2 y `timeline_view_test.dart`;
- zona horaria: E2E B.1 y `timeline_view_test.dart` ("la publicación de otro día lleva el día del autor");
- miles de publicaciones: banco.

## Auditoría de privacidad (H y más)

Cuentas: V víctima (zona `Pacific/Chatham`), A atacante, C amiga común, X desconocida para A, W amiga de V y no de A.

1. **Enumeración (H.1).**
   - Casos sobre las 7 rutas con `{postId}` (detalle, `PUT`/`DELETE` me gusta, ver y escribir comentarios, borrar
     comentario y ocultar): inexistente, retirada, grupo no visible, desmarcada, tarea borrada, de X, oculta por A,
     el **id del completado**, el **id de una tarea**, dos mal formados y uno de 300 caracteres.
   - Resultado: el mismo 404 en estado, cabeceras (salvo `Date`) y bytes. El cuerpo es exactamente
     `{"error":{"code":"not_found","message":"No encontrado."}}`.
   - El `postId` en mayúsculas es la misma publicación (200): no es una fuga.
2. **IDOR (H.2).**
   - A sobre el completado de V (`PUT`/`DELETE …/publication`, `PUT …/comment`, `PUT`/`DELETE`/`GET …/photo`), con el
     `postId` en su lugar y mal formado: la misma firma que un completado inexistente. La fila de V no cambia
     (`version`, `server_seq`, `post_id`, comentario y foto comparados por SQL).
   - 300 001 bytes a un completado ajeno y a uno inexistente: el mismo 413, que no revela nada.
   - C borra el comentario de A en la publicación de V: 204 y el comentario sigue. Borrar con un `postId` que no ve:
     el 404 uniforme.
3. **Fotos fuera del filtro (H.3).**
   - La clave solo aparece dentro de `photo.url` de una publicación visible.
   - No aparece en el `pull` de V, en `/me/completions/*`, en comentarios ni en me gusta, ni en el log de la app de
     test (sin clave, `sig=`, `X-Amz-Signature` ni el texto del comentario).
4. **URL copiada (H.4, almacenamiento simulado).**
   - Al retirar: 404 tras la pasada inmediata, sin esperar a la caducidad.
   - Sin retirar: 403 a los 301 s.
   - Caducada de una que existe y caducada de una retirada: la misma respuesta (403).
   - Al quitar la visibilidad sin borrar la foto (grupo, social, amistad, bloqueo en los dos sentidos), la URL ya
     emitida sirve hasta caducar. Es el **residuo aceptado** (portador, 300 s) y está documentado en §5.5,
     `CLAUDE.md` y `deploy/README.md`.
   - Contra R2 real: T024.
5. **Cambios en caliente (H.5).** Las 7 condiciones y su vuelta atrás; ver FR-012. Además:
   - A con lo social apagado recibe 403 `social_disabled` en el timeline y en un id inexistente por igual (solo
     depende de A).
   - W con lo social apagado: su comentario y su me gusta dejan de verse y de contar para A, y el conteo coincide
     con la lista.
6. **Carrera retirar-ver (H.6).** 25 s paginando de 1 en 1 mientras V retira y publica: 0 páginas con repetidas o
   perdidas.
7. **Dispositivo atrasado (H.7).** Tras retirar, un `push` con la versión vieja, `publish:true` y otro comentario da
   `unchanged`. La publicación no vuelve y el comentario no cambia. Mutación M02 detectada.
8. **Manipulación de la foto (H.8, almacenamiento simulado).**
   - Todos los inválidos de `fotos.json` (RIFF falso, animado, trozos que se salen…) y 300 001 bytes: rechazados, sin
     filas.
   - `Content-Type: text/html` con un WebP válido: se guarda como `image/webp` (el tipo declarado no decide).
   - EXIF y GPS se quitan.
   - Campos del servidor en el `push` (`postId`, `publishedAt`, `photoKey`, `hasPhoto`): se ignoran.
9. **Conteos (H.9).** `commentCount` igual a la lista para V, A, C y W. También tras el bloqueo de A a V: el
   comentario de A deja de verse para V y para C (bloqueo con el dueño).
10. **Logs (H.10).** El log de la app de test está limpio. Las mutaciones M04 (URL y `Authorization` en el log de
    S3) y A04 (foto sin `errorBuilder`) se detectan.
11. **Más allá de H.**
    - 422 de `limit` y `cursor`: sin datos.
    - Un cursor fabricado hacia el futuro no salta el filtro.
    - El 429 de comentarios es idéntico con un `postId` inexistente y con uno visible (el límite va antes del
      acceso).
    - El `pull` de A no tiene nada de V.

## Guardias (mutaciones temporales, revertidas)

**API** (Vitest sobre el fichero que nombra cada fila de `reglas-de-errores.md`):

| Id | Mutación (fila) | Resultado |
| :--- | :--- | :--- |
| M01 | El disparador no borra los comentarios al retirar (83) | Detectada (6) |
| M02 | `sameContent` compara el comentario: dispositivo atrasado (84) | Detectada (1) |
| M03 | La clave de la foto sale en `TaskCompletionRow` (85) | Detectada (1) |
| M04 | `S3PhotoStorage` registra la URL y `Authorization` (86) | Detectada (1) |
| M05, M06 | Se guarda sin sanear / sin validar (87) | Detectadas (1 y 3) |
| M07 | La recolección solo borra las fallidas (88) | Detectada (7) |
| M08 | La cuota se cuenta en `photo_objects` (89) | Detectada (9) |
| M09, M10 | Timeline sin grupo visible / sin el bloqueo del autor (90) | Detectadas (4 y 4) |
| M11 | Conteos sin el bloqueo con el dueño (regla `comentarios`) | Detectada (4) |
| M12, M13 | `decidePost` sin la ocultación / el autor ve su publicación retirada | Detectadas (7 y 1) |
| M29 | `PostAuthor` sin `strictObject` (91) | Detectada (2) |
| M15 | Un 404 a mano en `posts.ts` (92) | Detectada (2) |
| M28 | Sin `requireLiveSession` en `/me/completions` (92) | Detectada (1) |
| M30 | El timeline no puede usar el índice parcial (93) | Detectada (2) |
| M31 | Desempate del orden por el id del completado | Detectada (1) con `timeline`, `timeline-privacy` y `race` (con solo `timeline-plan` sobrevive, como es de esperar: es un test de plan) |
| M17 | El 409 `id_conflict` vuelve (94) | Detectada (1) |
| M18 | Me gusta sin `unlessPostGone` (95) | Detectada (2) |
| M19 | Comentarios sin `REPEATABLE READ` (96) | Detectada (2) |
| M20 | Comentario con controles bidireccionales (97) | Detectada (5) |
| M21 | Detalle de mi publicación con el grupo borrado (98) | Detectada (1) |
| M22 | Borrar la tarea no retira sus publicaciones | Detectada (1) |
| M23, M24 | Publicar sin la regla del grupo (`push` / ruta) | Detectadas (9 y 1) |
| M25 | Un tercero borra comentarios ajenos | Detectada (1) |
| M26 | Ocultar la propia publicación | Detectada (1) |
| **M27** | **`myCompletionPhotoKey` sin comprobar el dueño** (`GET /me/completions/{id}/photo` de otra cuenta) | **Sobrevive** (39 aprobados): hallazgo 1 |

M14, la primera versión de la mutación de la fila 91, quitó por error el `.strict()` de `CommentRequest` (entrada) y
no cuenta. La corregí como M29.

**App** (Flutter; todas detectadas):

| Id | Mutación (fila) | Resultado |
| :--- | :--- | :--- |
| A01 | Completar desde la lista publica (100) | Detectada (7) |
| A02 | Escribir la fila del completado social sin mirar la época (104) | Detectada (2) |
| A03 | La caché de imágenes no se vacía al cambiar de cuenta (108) | Detectada (4) |
| A04 | Foto sin `errorBuilder` (116) | Detectada (2) |
| A05 | La foto se pide con `Authorization` (108) | Detectada (1) |
| A06 | `http` admitido en release (108) | Detectada (1) |
| A07 | El timeline enseña datos viejos tras un error (FR-013) | Detectada (1) |
| A08 | Comentario saliente sin normalizar `\r` (106) | Detectada (1) |
| A09 | Reintento de la foto topado en 5 min (111) | Detectada (3) |
| A10 | `session_sinks`: `Notifier` que vigila `userTimeZoneProvider` (115; era G3 del leve de la segunda revisión del bloque 4) | Detectada (1) |
| A11 | `session_sinks`: `build` que delega en un privado (115; era G4) | Detectada (1) |
| A12 | La publicación elegida no vuelve a `null` al cambiar de sesión | Detectada (1) |

El leve 1 de la segunda revisión del bloque 4 (G3 y G4 sobrevivían) está **corregido**.

**Registro de rutas y documentación.**

- `social-routes.ts` cubre las 13 rutas nuevas, con su clase de límite y su matriz, y
  `isSocialPath`/`SOCIAL_ROUTE_FILES` incluyen `/timeline`, `/posts`, `/me/completions`, `posts.ts` y `completions.ts`.
  Lo vigila `route-guards.test.ts` (M15, M17 y M28 detectadas).
- `docs.test.ts` no mira rutas: solo comprueba que cada `docs/*.md` no repite encabezados y cierra sus bloques de
  código. Cubre por construcción lo que añadió T022 (pasa).

**Contrato.**

- Los esquemas de salida de §3 y §4 (`TimelinePost`, `PostAuthor`, `PhotoUrl`, `TimelineResponse`, `PostResponse`,
  `PostComment`, `CommentsResponse`, `CommentResponse` y `LikeState`) llevan `additionalProperties: false` y
  exactamente los campos de `contracts/api.md`.
- `CommentRequest` es `{clientId, body}` estricto.
- Ni `photoKey` ni `clientId` aparecen en ninguna respuesta.
- Las 9 rutas nuevas están en `paths`.

**Migraciones 0008 a 0010 sobre datos de la 007 y la 008.**

- Preparación: base aparte `qa_mig009_test` migrada hasta la `0007_social` con `setupTestDbUpTo`, con 6 usuarios
  (lo social a medias), amistades aceptada y pendiente, un bloqueo, 18 tareas (una borrada) y 90 completados con
  `cup_date` y `received_on` (18 desmarcados).
- Resultado: `version`, `server_seq`, `updated_at` y `points_awarded` de todas las filas de completados, tareas y
  grupos sin cambios, los recuentos iguales, 11 migraciones registradas, la parte social nula y `photo_uploads`
  vacía.
- Después: publicar, dar me gusta y comentar (el `id` del comentario sale de su valor por defecto) funciona, y
  desmarcar deja 0 me gusta y 0 comentarios.
- La base se borró al acabar.

## Documentación y secretos

- **Coherente con el código.**
  - `CLAUDE.md` ("Timeline y fotos (spec 009)"), `docs/especificacion.md` (§4.3 subida por la API; §5.2 tablas y
    `client_id`; §5.5 con la URL de 300 s que deja de emitirse y la ya emitida, que sirve hasta caducar salvo al
    retirar o desmarcar), `deploy/README.md` (0008 a 0010, `R2_*`, `r2:check`, API antes que la app),
    `.env.example` (las cuatro `R2_*` vacías) y `docker-compose.yml` (`${R2_*:-}`).
  - Límites (20 fotos en 24 h, 300 000 bytes, 10 comentarios por minuto y 200 al día, 500 y 200 caracteres) y
    `photosEnabled`: coinciden con el código.
- **Secretos.** Búsqueda en todo el repositorio (`git grep`) de `AKIA…`, `-----BEGIN … PRIVATE KEY`,
  `<32 hex>.r2.cloudflarestorage`, `R2_…=<valor>` y `X-Amz-Signature=<64 hex>`.
  - Solo salen los valores de ejemplo de la documentación de AWS en `sigv4.test.ts` (`AKIAIOSFODNN7EXAMPLE`) y las
    claves falsas de FCM de los tests.
  - Ningún informe tiene valores de `R2_*`.
  - No he leído el `.env`.

## Hallazgos

1. **[medio]** **Nadie vigila que `GET /me/completions/{id}/photo` compruebe el dueño.**
   - **El código de hoy es correcto.** En el test temporal, A pide la URL de la foto del completado de V (con una foto
     enlazada) y recibe la misma firma que un id inexistente.
   - **Pero ningún test lo vigila.** Si se quita la comprobación de dueño en `myCompletionPhotoKey`
     (`apps/api/src/posts/publication.ts`), todos los tests siguen en verde. Esa mutación devolvería a cualquiera
     una URL firmada de la foto **privada** de otra cuenta, aunque no esté publicada.
   - **Por qué pasan.** Las matrices de 404 de "mi completado" (`uniform-404.test.ts`, "cada ruta de
     /me/completions", y `publication.test.ts`, "404 uniforme") usan un completado ajeno **sin foto**. La ruta da 404
     por "sin foto" y la del dueño nunca se pone a prueba. La fila 92 de `reglas-de-errores.md` presenta esa matriz
     como guardia de esta ruta.
   - No lo marco como repetido: el error no ha ocurrido. Es de la misma familia que el medio 1 del bloque 2 (una
     guardia anotada que no vigila lo que dice).
   - **Pasos:**
     1. En `myCompletionPhotoKey`, cambiar `.where(mine(userId, completionId))` por
        `.where(eq(taskCompletions.id, completionId))`.
     2. Ejecutar `npx vitest run test/posts/publication.test.ts test/social/uniform-404.test.ts`.
   - **Esperado:** falla. **Obtenido:** 39 aprobados.
   - **Guardia propuesto:**
     - En las dos matrices, dar al completado ajeno una foto enlazada (`insertPhoto` y `photo_key`) con el
       almacenamiento en memoria configurado (en `uniform-404.test.ts` hoy no lo está).
     - Exigir el 404 uniforme en `GET`, `PUT` y `DELETE …/photo`, sin `http` en el cuerpo y con el objeto intacto.
     - Ver fallar la mutación de arriba.
     - Ampliar la fila 92 de `reglas-de-errores.md` con "el completado ajeno de la matriz tiene foto".
2. **[leve]** **Ocultar otra vez una publicación ya oculta da 204, y el resto de rutas dan 404.** Es el contrato (§4,
   idempotente) y Desarrollo lo anotó en H.1.
   - Consecuencia: quien la ocultó puede seguir sondeando con `POST /hide` si esa publicación sigue viva y visible
     para él (204) o no (404). Es lo mismo que vería sin haberla ocultado.
   - No distingue la causa: bloqueo, amistad rota, retirada o grupo oculto dan todos 404.
   - No es una fuga nueva, pero falta en "Residuos aceptados" de `decisiones.md`. Propuesta: anotarlo allí.
3. **[leve]** **Una publicación oculta vuelve a salir si su autor la retira y la publica de nuevo.** La ocultación
   cuelga del `post_id`, y el disparador la borra al cambiar.
   - Es coherente con "cada publicación es nueva" (R1). El grupo que se oculta y vuelve a ser visible conserva la
     ocultación.
   - Puede sorprender al usuario y no está escrito en ningún sitio. Propuesta: anotarlo en "Residuos aceptados" o en
     la ayuda de "Ocultar publicación".
4. **[leve]** **`CLAUDE.md` no menciona la migración `0010_comment_client_id` ni que la idempotencia de los
   comentarios va por `clientId` con ámbito `(publicación, autor, clave)`.**
   - `docs/especificacion.md` y `deploy/README.md` sí lo dicen.
   - Quien lea solo `CLAUDE.md` no sabe que una clave de idempotencia nueva sobre datos compartidos necesita el test
     del oráculo de la fila 94.
   - Propuesta: una frase en la sección de la 009.

**Notas (no son hallazgos).**

- Una publicación visible responde en unos 9 ms y un 404 en unos 52 ms por el suelo de tiempo. No revela nada que
  el estado no diga ya.
- Los comentarios de un comentarista desaparecen para todos si bloquea al dueño, y para quien mira si hay bloqueo
  entre los dos. Quien mira no distingue entre "me ha bloqueado" y "tiene lo social apagado". Es la regla R8 de
  siempre.

## Lo que queda abierto para Manuel (T024) y su riesgo

1. **R2 real y `pnpm --filter api r2:check`.**
   - Lo no comprobado: la firma SigV4 contra R2 (solo con los vectores oficiales de AWS y un R2 simulado), que
     `DELETE` borre de verdad, que una URL firmada caduque a los 300 s en R2 y que R2 dé 403 o 404 como el simulado.
   - Riesgo: **medio para el funcionamiento** (las fotos podrían no subir o no leerse) y **bajo para la privacidad**.
     La clave es aleatoria, el bucket es privado, la firma solo se emite tras el filtro y el saneado ocurre antes de
     subir.
   - Si falla la firma, el síntoma es un 503 `photos_unavailable`, que consume cuota (residuo aceptado).
   - Revisar también los límites gratuitos: 10 GB y operaciones de clase A y B.
2. **Móvil real.**
   - Escenarios A (widget y notificación sin publicar) y G (disco y cambio de cuenta).
   - Modo avión con foto pendiente.
   - SC-004 con cronómetro y SC-005 en la app.
   - Riesgo bajo: lo cubren tests de widget, de repositorio y de cableado, con mutaciones vistas fallar. Lo no
     probado es el `workmanager` real del widget y el comportamiento de `image_picker` en el dispositivo.
3. **TalkBack.** Riesgo bajo o medio de usabilidad (etiquetas de la foto, del me gusta y del menú). La guardia de
   360 dp al 130 % no lo cubre.
4. **`/security-audit` antes de desplegar.** Recomendado sobre la subida (`limitBody` y el `PUT` troceado),
   `sigv4.ts`/`s3-storage.ts` y la cadena de middleware de `posts.ts` y `completions.ts`.
   - Esta auditoría no encontró fugas de frontera.
   - Una pasada independiente, sobre todo de la firma y del despliegue (`R2_*` en el VPS, sin URL firmada en los logs
     de Nginx), sigue siendo prudente antes del primer despliegue real.

Con el hallazgo 1 corregido (solo un test, sin cambiar el código), los leves anotados y la T024 como condición
abierta, la spec se puede cerrar.
