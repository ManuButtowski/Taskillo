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
| 2026-12-17 | Compresión: códec de Flutter para decodificar y reducir + codificador WebP del paquete `image` 4.13.1 (MIT, ya en `pubspec.lock`) en un aislado; `image_picker` (BSD-3, flutter.dev) para elegir la foto | Funciona igual en Android y Windows sin binarios nuevos; `flutter_image_compress` no tiene Windows (R9) | Opus |

## Dependencias nuevas

| Paquete | Lado | Licencia | Coste | Motivo |
| :--- | :--- | :--- | :--- | :--- |
| `image_picker` | app | BSD-3 (flutter.dev) | 0 € | Galería en Android y Windows, cámara en Android, conversión de HEIC en Android |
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
  (constitución, punto 5).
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
- **Rastro de subidas**: `photo_uploads` guarda quién subió y cuándo durante 24 h (sin clave ni contenido);
  se borra con la cuenta.
- La deuda S2 sigue en `sync/*` (las rutas nuevas llevan `requireLiveSession`).
