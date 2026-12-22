# Feature Specification: Timeline, me gusta, comentarios y fotos

**Feature Branch**: `009-timeline-y-fotos`

**Created**: 2026-12-17

**Status**: Draft

**Fase**: 4 (resto de M08) · **Fuente**: `docs/especificacion.md` §3 (M08: «Completar con foto y
comentario», «Publicar en el timeline», «Timeline», «Me gusta y comentarios»), §5.2
(`task_completions`: `comment`, `photo_key`, `published_at`) y §5.5 (puntos 3 y 4), y
`.specify/memory/constitution.md` («Reglas de privacidad»).

**Input**: User description: «Publicar un completado en el timeline (casilla al completar desde
la ficha, solo si el grupo es visible), comentario y foto opcionales al completar, timeline de
amigos con avatar, nombre, tarea, grupo, hora, comentario y foto, me gusta y comentarios, todo
con el mismo filtro de privacidad. Retirar publicaciones, moderación básica, paginación y
funcionamiento sin conexión. Fotos WebP de menos de 300 KB en Cloudflare R2 con URLs de corta
duración. Fuera: foto de perfil, login con Google, Recomendar Taskillo y el asistente.»

## Contexto

La spec 008 dejó listos los amigos, la privacidad y los rankings. Esta spec añade la parte
«social» que se ve: compartir lo que he completado, ver lo que completan mis amigos y reaccionar.
Es la primera vez que **contenido escrito por una persona (comentarios) y fotos** llega a otras,
así que la privacidad vuelve a ser el requisito principal: nada se publica sin que el usuario lo
decida en cada completado, y todo lo publicado desaparece para los demás en cuanto deja de
cumplir el filtro (grupo no visible, amistad eliminada, bloqueo, lo social apagado, publicación
retirada o completado borrado).

Reutiliza de la 008 las amistades, los bloqueos, la privacidad de los grupos, el acceso uniforme
(el mismo 404 para quien no existe y quien no tiene permiso), los límites de intentos y las
guardias.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Publicar lo que he completado (Priority: P1)

Al completar una tarea desde su ficha veo una casilla «Publicar en el timeline» (desmarcada por
defecto y solo disponible si el grupo es visible) y puedo añadir un comentario y una foto. Si
completo con un toque desde la lista, el widget o la notificación, nunca se publica nada. Más
tarde puedo publicar un completado o retirar una publicación desde el historial. Un icono me
indica de un vistazo qué completados están publicados.

**Why this priority**: sin publicaciones no hay timeline ni reacciones; es la base de las demás
historias y la decisión de privacidad más importante (publicar es un acto explícito).

**Independent Test**: completar una tarea de un grupo visible desde la ficha con la casilla
marcada, un comentario y una foto; comprobar que el icono de publicado aparece en la lista, el
historial y la ficha; retirarla y comprobar que el icono desaparece.

**Acceptance Scenarios**:

1. **Given** una tarea de un grupo visible, **When** la completo desde la ficha sin tocar la
   casilla, **Then** no se publica nada (aunque añada comentario o foto, que quedan solo en mi
   historial).
2. **Given** una tarea de un grupo no visible, **Then** la casilla no está disponible.
3. **Given** que completo con un toque desde la lista, el widget o la notificación, **Then**
   nunca se publica.
4. **Given** un completado ya hecho, **When** lo publico desde el historial, **Then** aparece en
   el timeline de mis amigos; **When** lo retiro, **Then** desaparece de él junto con sus me gusta
   y comentarios.
5. **Given** una publicación, **Then** en la lista, el historial y la ficha se ve el icono de
   publicado.
6. **Given** que desmarco un completado (lo deshago), **Then** su publicación, me gusta,
   comentarios y foto desaparecen para los demás.

---

### User Story 2 - Ver el timeline de mis amigos (Priority: P1)

En la pestaña Social veo las publicaciones de mis amigos, de la más reciente a la más antigua,
cada una con avatar (inicial), nombre, tarea, grupo, hora, comentario y foto. Cargo más al llegar
al final.

**Why this priority**: es la razón de publicar; sin él la historia 1 no tiene destino.

**Independent Test**: con dos amigos que publican, el timeline muestra solo sus publicaciones en
orden inverso; la de un amigo con un grupo ya no visible, o la de alguien bloqueado, no aparece.

**Acceptance Scenarios**:

1. **Given** amigos con publicaciones, **Then** las veo ordenadas de más nueva a más antigua,
   con todos los campos y la foto.
2. **Given** más publicaciones de las que caben en una página, **Then** se cargan más al llegar
   al final, sin repetir ni saltarse ninguna.
3. **Given** un amigo con lo social apagado, o bloqueado por mí o por él, o eliminado, **Then**
   sus publicaciones no aparecen.
4. **Given** que un amigo hace no visible el grupo de una publicación, **Then** desaparece del
   timeline en mi siguiente consulta, y su foto deja de servirse.
5. **Given** que no tengo amigos o nadie ha publicado, **Then** veo un estado vacío que explica
   cómo publicar y añadir amigos.
6. **Given** que no tengo conexión, **Then** veo el aviso «Sin conexión» y no datos antiguos:
   el timeline no se guarda en el dispositivo.

---

### User Story 3 - Me gusta y comentarios (Priority: P2)

En cada publicación puedo dar o quitar un me gusta (uno por persona) y escribir comentarios de
texto. Veo el número de me gusta y los comentarios en orden cronológico. Puedo borrar mis
comentarios; el dueño de la publicación puede borrar cualquiera de los de su publicación.

**Why this priority**: da vida al timeline, pero se puede usar sin ello.

**Independent Test**: A publica, B da me gusta y comenta; A ve ambos y borra el comentario de B;
B deja de ser amigo de A y ya no puede ver ni reaccionar.

**Acceptance Scenarios**:

1. **Given** una publicación visible, **When** doy me gusta dos veces, **Then** cuenta uno y
   al tercer toque se quita.
2. **Given** un comentario válido, **Then** aparece al final de la lista con mi nombre y hora.
3. **Given** un comentario mío, **Then** puedo borrarlo; **Given** una publicación mía,
   **Then** puedo borrar cualquier comentario de ella; en otro caso no hay opción de borrar.
4. **Given** que la publicación deja de ser visible para mí (grupo no visible, amistad eliminada,
   bloqueo, lo social apagado, retirada), **Then** no puedo ver, dar me gusta ni comentar y la
   respuesta es la misma que si no existiera.
5. **Given** un comentario demasiado largo o vacío, **Then** se rechaza con un mensaje claro.

---

### User Story 4 - Controlar lo que veo y lo que publico (Priority: P3)

Desde una publicación puedo ocultarla de mi timeline o bloquear a su autor. Puedo retirar mis
propias publicaciones y comentarios en cualquier momento.

**Why this priority**: seguridad y control básicos, sin moderación centralizada.

**Independent Test**: ocultar una publicación ajena y comprobar que no vuelve a salir; bloquear
al autor y comprobar que desaparece todo lo suyo (ya cubierto por la 008).

**Acceptance Scenarios**:

1. **Given** una publicación ajena, **When** la oculto, **Then** deja de salirme y no afecta a
   los demás.
2. **Given** una publicación ajena, **When** bloqueo a su autor, **Then** se aplican las reglas
   de bloqueo de la spec 008.

---

### Edge Cases

- **Sin conexión al completar:** el completado, su comentario y la intención de publicar se
  guardan y se sincronizan al volver la red; la foto se sube cuando hay conexión. Hasta que la
  foto llega, la publicación se ve sin foto y la foto aparece después.
- **Foto que no llega a subirse:** tras 7 días sin poder subirla se descarta y el completado
  queda publicado sin foto (se avisa al usuario).
- **Doble envío** del mismo comentario o me gusta: no duplica.
- **Fotos inválidas:** formato distinto de WebP, más de 300 KB, vacías o corruptas se rechazan
  en el servidor, aunque el cliente las haya comprimido.
- **Cuota:** un máximo de fotos por usuario y día y de comentarios por minuto; al excederlo, un
  mensaje claro sin perder lo escrito.
- **Borrar la cuenta:** desaparecen sus publicaciones, comentarios, me gusta y fotos de los demás
  y del almacenamiento.
- **Borrar un completado, retirar la publicación o desmarcar:** la foto se borra del
  almacenamiento y deja de servirse al instante.
- **Un enlace de foto copiado** (URL prefirmada) caduca en minutos y no sirve a quien no pase el
  filtro; una URL vieja no revela si la publicación existe.
- **Cambiar de cuenta en el mismo dispositivo:** nada del timeline de la anterior queda visible
  (mismo patrón que en la 008).
- **Publicación de un grupo que vuelve a ser visible:** la publicación reaparece (el usuario
  la había publicado); lo que no ocurre es publicar de nuevo por sí solo.
- **Texto con emoji, saltos de línea o HTML:** se muestra como texto plano, sin interpretar.
- **Zona horaria:** la hora de la publicación se muestra en la zona del que mira, con el día
  del completado del autor.
- **Miles de publicaciones:** la paginación mantiene la pantalla fluida.

## Requirements *(mandatory)*

### Functional Requirements

**Publicar**

- **FR-001**: Publicar MUST ser una decisión explícita en cada completado: la casilla «Publicar
  en el timeline» viene desmarcada, solo se ofrece si el grupo es visible y solo desde la ficha de
  la tarea. Completar desde la lista, el widget o la notificación MUST NOT publicar.
- **FR-002**: Un completado MUST poder llevar un comentario opcional y una foto opcional, con o
  sin publicación; sin publicación solo los ve su dueño.
- **FR-003**: El usuario MUST poder publicar un completado propio o retirar una publicación
  desde el historial en cualquier momento; retirar MUST ocultar también sus me gusta, comentarios
  y foto.
- **FR-004**: Los completados publicados MUST mostrar un indicador en la lista, el historial y la
  ficha.
- **FR-005**: Desmarcar un completado, borrarlo o borrar la cuenta MUST eliminar su publicación,
  me gusta, comentarios y foto.

**Fotos**

- **FR-006**: La foto MUST ser WebP de menos de 300 KB; el servidor MUST validar tipo, tamaño y
  contenido y MUST rechazar lo que no cumpla, sin fiarse del cliente.
- **FR-007**: La foto MUST servirse solo tras pasar el filtro de privacidad de la publicación,
  con enlaces de corta duración, y MUST dejar de servirse en cuanto la publicación deje de ser
  visible para quien la pide.
- **FR-008**: Las fotos MUST eliminarse del almacenamiento al retirar la publicación, borrar el
  completado o la cuenta, o al sustituirlas.
- **FR-009**: Cada usuario MUST tener un tope de fotos por día; al excederlo se rechaza con un
  mensaje claro.

**Timeline**

- **FR-010**: El timeline MUST mostrar solo completados publicados, no borrados, de grupos
  visibles en ese momento, de amigos aceptados con lo social encendido y sin bloqueos en ningún
  sentido, de más reciente a más antiguo, con avatar (inicial), nombre, tarea, grupo, hora,
  comentario y foto.
- **FR-011**: El timeline MUST paginarse sin repetir ni omitir publicaciones aunque lleguen
  nuevas mientras se pagina.
- **FR-012**: Cualquier cambio que quite la visibilidad (grupo no visible, amistad eliminada,
  bloqueo, lo social apagado, retirada) MUST regir en la siguiente consulta.
- **FR-013**: El timeline MUST NOT guardarse en el dispositivo; sin conexión se avisa y no se
  muestran datos antiguos.

**Me gusta y comentarios**

- **FR-014**: Dar o quitar me gusta (uno por persona y publicación) y comentar MUST exigir pasar
  el mismo filtro que ver la publicación; ver los comentarios también.
- **FR-015**: Los comentarios MUST ser texto plano de longitud limitada, no vacío, mostrados en
  orden cronológico; el autor puede borrar el suyo y el dueño de la publicación cualquiera de ella.
- **FR-016**: Los me gusta y comentarios de una publicación MUST dejar de verse con ella.
- **FR-017**: Debe existir un tope de comentarios por minuto y por día por usuario.

**Control**

- **FR-018**: El usuario MUST poder ocultar una publicación ajena de su timeline y bloquear a su
  autor (reglas de la spec 008).

**Privacidad y red**

- **FR-019**: Toda petición sobre una publicación, foto, comentario o me gusta sin permiso, o que
  no exista, MUST dar la misma respuesta (mismo contenido, cabeceras, tamaño y tiempos
  similares), como en la spec 008.
- **FR-020**: Ningún dato de una publicación que no pase el filtro (ni su existencia, ni el nombre
  de su grupo, ni la clave de la foto) MUST aparecer en ninguna respuesta.
- **FR-021**: Las pruebas de privacidad MUST comprobar el cuerpo HTTP en bruto, incluidas las
  respuestas de fotos y las URLs de acceso.
- **FR-022**: Las pantallas MUST estar en español, seguir la spec 005 (360 dp con letra al 130 %,
  claro y oscuro, compacto, medio y amplio) y explicar claramente qué verán los amigos antes de
  publicar.

### Key Entities

- **Publicación**: un completado con `publicado` (momento), comentario opcional y foto
  opcional, visible solo para quien pase el filtro.
- **Foto**: archivo único por completado, WebP de menos de 300 KB, accesible solo mediante
  enlaces de corta duración.
- **Me gusta**: relación única persona–publicación.
- **Comentario**: texto de una persona en una publicación.
- **Publicación oculta**: marca privada de «no quiero ver esta publicación» de quien la oculta.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: En el 100 % de las pruebas de privacidad, ninguna publicación, foto, comentario o
  me gusta de un grupo no visible, un amigo sin permiso, bloqueado, eliminado o con lo social
  apagado, o retirado, aparece en ninguna respuesta ni se sirve.
- **SC-002**: Una petición sobre una publicación inexistente y otra sobre una sin permiso son
  indistinguibles (mismo contenido y tamaño y tiempos similares).
- **SC-003**: Cualquier cambio de visibilidad rige para los demás en la siguiente consulta, en el
  100 % de los casos probados, y la foto deja de servirse al instante.
- **SC-004**: Un usuario puede completar una tarea con comentario, foto y publicación en menos de
  45 segundos.
- **SC-005**: La primera página del timeline con 200 amigos y 1000 publicaciones se muestra en
  menos de 2 segundos con conexión normal, y cargar más es continuo.
- **SC-006**: Ninguna foto de más de 300 KB ni de un tipo distinto de WebP llega a guardarse,
  aunque el cliente la envíe manipulada.
- **SC-007**: Tras retirar una publicación, borrar el completado o la cuenta, ninguna foto
  asociada queda en el almacenamiento.

## Assumptions

- Las fotos se guardan en Cloudflare R2 (bucket `taskillo-assets`, acceso público desactivado)
  con enlaces de subida y de lectura de corta duración. Las credenciales van en variables de
  entorno que se añaden a `.env.example` (`R2_ACCOUNT_ID`, `R2_ACCESS_KEY_ID`,
  `R2_SECRET_ACCESS_KEY`, `R2_BUCKET`); sin ellas la función de fotos queda desactivada y el
  resto sigue funcionando. Los tests usan un almacenamiento simulado.
- Publicar, el comentario y la foto del propio completado forman parte del completado y se
  sincronizan con él; el timeline, los me gusta y los comentarios de los demás van por red directa
  como en la spec 008. La foto se sube aparte cuando hay conexión.
- Tope de una foto por completado; fotos por usuario y día, comentarios por minuto y por día y
  longitud máxima del comentario (el plan los concreta; por defecto 20 fotos al día, 500
  caracteres por comentario y 200 en el del completado).
- La moderación básica es ocultar una publicación y bloquear al autor. Denunciar a un moderador
  queda fuera: no hay moderación centralizada y se plantea cuando exista una cuenta de
  administración.
- Sin notificaciones push por me gusta, comentarios o publicaciones: se ven al abrir la app.
- La foto no se recorta ni se edita; se comprime en el cliente antes de subirla. Se ve en
  la publicación en tamaño de pantalla y no hay galería ni descarga.
- Reutiliza de la 008: amistades, bloqueos, privacidad de grupos, acceso uniforme, límites de
  intentos y guardias (registro de rutas sociales, 404 a mano, sesión viva, residuo entre
  cuentas).
- Fuera de alcance: foto de perfil, login con Google, Recomendar Taskillo y el asistente
  (spec 010).
- Sigue el estilo de la spec 005; los mockups del MVP no cubren esta parte.
