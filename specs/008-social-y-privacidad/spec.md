# Feature Specification: Social y privacidad (amigos, cuadrante compartido y rankings)

**Feature Branch**: `008-social-y-privacidad`

**Created**: 2026-12-16

**Status**: Cerrada con condiciones (2026-12-17; ver `.claude/informes/008-social-y-privacidad/cierre.md`)

**Fase**: 4 (núcleo) · **Módulos**: M08 sin timeline ni fotos, y los rankings entre amigos de M07 ·
**Fuente**: `docs/especificacion.md` §3 (M08, M07), §5.2 (usuarios y amistades) y §5.5 (reglas de
privacidad, contrato crítico) y `.specify/memory/constitution.md` («Reglas de privacidad»).

**Input**: User description: «Amigos (buscar por nombre de usuario o enlace de invitación,
enviar, aceptar, rechazar, eliminar y bloquear), interruptor social, compartir horario, cuadrante
de un amigo filtrado en el backend y rankings entre amigos semanal, mensual y anual por copas
con su racha. Fuera: timeline, publicar completados, me gusta, comentarios y fotos (spec 009),
login con Google, foto de perfil, Recomendar Taskillo y el asistente.»

## Contexto

Hasta ahora Taskillo es completamente personal: ningún dato sale de la cuenta del usuario. Esta
spec abre por primera vez una puerta a otras personas, así que **la privacidad es el requisito
principal, no un añadido**: todo lo que un amigo puede ver se decide en el servidor, la respuesta
es la misma para quien no existe que para quien no tiene permiso, y por defecto nadie ve nada.

Reutiliza las copas, las rachas y los grupos de la spec 007. Deja fuera el timeline, los me
gusta, los comentarios y las fotos (spec 009), que necesitan además el almacenamiento de fotos
que aún no está configurado.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Tener amigos (Priority: P1)

Busco a otra persona por su nombre de usuario exacto, o le paso un enlace de invitación, y le
envío una solicitud. Ella la acepta o la rechaza. Puedo eliminar a un amigo y bloquear a alguien
para que no pueda volver a buscarme ni a escribirme. Veo mi lista de amigos, las solicitudes
recibidas y las enviadas.

**Why this priority**: sin amigos no hay nada social; es la base de las otras tres historias.

**Independent Test**: con dos cuentas, A busca a B por su nombre de usuario, le envía solicitud;
B la acepta y ambos se ven en su lista de amigos; A elimina a B y desaparecen de las dos
listas.

**Acceptance Scenarios**:

1. **Given** que B tiene la parte social activa, **When** A busca su nombre de usuario exacto,
   **Then** aparece B y A puede enviarle una solicitud.
2. **Given** una solicitud pendiente, **When** B la acepta, **Then** son amigos y aparecen en la
   lista de los dos; si la rechaza, A no recibe ningún aviso de rechazo explícito y puede ver la
   solicitud como «sin respuesta».
3. **Given** que A y B se han enviado solicitudes a la vez, **Then** quedan como amigos con una
   sola relación.
4. **Given** una invitación por enlace, **When** B lo abre con la sesión iniciada, **Then** se
   crea la solicitud (o la amistad si el enlace es de A hacia B y B lo acepta).
5. **Given** que A bloquea a B, **Then** B no puede buscarlo, enviarle solicitudes ni ver nada
   suyo, y la amistad previa, si la había, desaparece.
6. **Given** que busco un nombre que no existe o de alguien con lo social apagado, **Then** la
   respuesta es idéntica: no revela cuál de los dos casos es.

---

### User Story 2 - Controlar mi privacidad (Priority: P1)

Tengo un interruptor social, apagado por defecto. Apagado, no aparezco en búsquedas, nadie me
ve y no salgo en ningún ranking; mis amigos siguen en la lista pero sin acceso. Aparte decido si
comparto mi cuadrante. En cada grupo ya decido si es visible y, si no lo es, si mis tareas
aparecen como «OCUPADO» o se ocultan del todo.

**Why this priority**: sin estos controles no es seguro activar nada de lo social; va junto con
la historia 1.

**Independent Test**: con lo social apagado, otra cuenta (incluso amiga) no puede buscarme, ver
mi cuadrante ni verme en el ranking; al encenderlo, vuelve a poder según lo que haya activado.

**Acceptance Scenarios**:

1. **Given** una cuenta nueva, **Then** el interruptor social y compartir el cuadrante están
   apagados.
2. **Given** que apago el interruptor social, **Then** al instante dejo de aparecer en
   búsquedas, en los rankings de mis amigos y en cualquier vista que ellos tengan, sin borrar
   mis amistades.
3. **Given** que lo social está encendido pero compartir el cuadrante apagado, **Then** mis
   amigos me ven en el ranking pero no mi cuadrante.
4. **Given** que activo compartir el cuadrante con lo social apagado, **Then** no se comparte
   nada hasta que se encienda lo social.
5. **Given** que cambio un grupo de visible a no visible, **Then** el cambio rige para mis
   amigos desde la siguiente consulta, sin esperar a sincronizar nada.

---

### User Story 3 - Ver el cuadrante de un amigo (Priority: P2)

Para quedar con alguien, veo el cuadrante de un amigo en un día: sus tareas de grupos visibles
con título, grupo y color; las de grupos no visibles como un bloque gris «OCUPADO» sin título ni
grupo; y no veo las de grupos que ha marcado como ocultos.

**Why this priority**: es el uso práctico del horario compartido, pero no hace falta para tener
amigos ni rankings.

**Independent Test**: con un amigo que tiene un grupo visible, uno no visible en «OCUPADO» y
otro oculto, su cuadrante muestra exactamente las tareas del primero con detalle, las del
segundo como bloques grises y nada del tercero; ningún dato del grupo no visible aparece en
ningún campo de la respuesta.

**Acceptance Scenarios**:

1. **Given** una tarea de grupo visible, **Then** veo título, hora, duración, nombre y color del
   grupo.
2. **Given** una tarea de grupo no visible en modo «OCUPADO», **Then** veo un bloque gris con
   «OCUPADO», su hora y duración (o solo la marca a esa hora si no tiene duración), sin
   título, grupo ni notas.
3. **Given** una tarea de grupo no visible en modo «OCULTO», **Then** no aparece.
4. **Given** una tarea sin grupo, **Then** se trata como no visible y «OCUPADO».
5. **Given** que no somos amigos, o que él tiene apagado lo social o compartir el cuadrante,
   **Then** la respuesta es la misma que si no existiera.
6. **Given** que cambio la hora de una de mis tareas, **Then** mi amigo ve el cambio al
   consultarlo de nuevo.

---

### User Story 4 - Rankings entre amigos (Priority: P2)

Veo un ranking semanal, mensual y anual entre yo y mis amigos por copas, con la racha de cada
uno. Al abrir a un amigo veo de dónde vienen sus copas solo por grupos visibles; el resto, como
«Otros».

**Why this priority**: es la motivación social de la gamificación; depende de amigos y de
privacidad, pero no del cuadrante.

**Independent Test**: con tres amigos con copas en grupos visibles y no visibles, el ranking
los ordena por el total de todas sus copas y el detalle de cada uno solo nombra los grupos
visibles, con el resto como «Otros» sin nombre ni color.

**Acceptance Scenarios**:

1. **Given** amigos con lo social encendido, **Then** el ranking semanal, mensual y anual
   muestra a mí y a ellos ordenados por copas, con la racha actual de cada uno.
2. **Given** un amigo con lo social apagado, **Then** no aparece.
3. **Given** que abro el detalle de un amigo, **Then** veo sus copas por grupo visible y el
   resto agrupado como «Otros», sin nombre ni color de grupo.
4. **Given** copas de grupos no visibles, **Then** cuentan en su total del ranking pero no se
   nombran.
5. **Given** empates, **Then** se ordenan de forma estable y reproducible (el mismo orden en
   cada consulta).
6. **Given** que no tengo ningún amigo, **Then** veo un estado vacío que me invita a añadirlos.

---

### Edge Cases

- Enumeración: buscar nombres no devuelve listas ni coincidencias parciales; solo el nombre
  exacto, con límite de intentos por minuto para evitar rastrear usuarios.
- Solicitud a uno mismo, o a quien ya es amigo o está bloqueado: se rechaza con un mensaje
  claro, sin revelar nada nuevo.
- Enlace de invitación: caduca y se puede revocar; abrirlo con la sesión cerrada lleva primero
  al inicio de sesión.
- Bloquear a quien me había bloqueado, o ser bloqueado: no se distingue de que no exista.
- Eliminar a un amigo: desaparece de los rankings y del cuadrante al instante; no se avisa.
- Cambiar mi nombre de usuario: los amigos siguen siéndolo; los enlaces antiguos siguen
  válidos hasta su caducidad.
- Borrar mi cuenta: desaparezco de todas las listas y rankings de los demás.
- Varios dispositivos: cambiar el interruptor o la visibilidad de un grupo en uno rige en
  todos y para los amigos de inmediato.
- Ranking con zonas horarias distintas: cada amigo cuenta con el día local en que ganó sus
  copas; la semana empieza en lunes.
- Copas de un periodo ya cerrado que se desmarcan después: el ranking las corrige.
- Un usuario con muchos amigos (cientos): el ranking sigue siendo instantáneo.
- Sin conexión: la lista de amigos y la última versión del ranking vista se muestran como
  caducadas con un aviso; no se puede enviar ni aceptar solicitudes.
- Un amigo cambia un grupo de «visible» a «no visible» mientras miro su cuadrante: al
  refrescar desaparece el detalle.

## Requirements *(mandatory)*

### Functional Requirements

**Amigos**

- **FR-001**: Un usuario MUST poder buscar a otro por su nombre de usuario exacto y enviarle una
  solicitud de amistad; la búsqueda MUST devolver el mismo resultado para un nombre inexistente
  que para uno con lo social apagado.
- **FR-002**: Un usuario MUST poder generar y revocar un enlace de invitación que caduca, y
  abrirlo MUST crear la solicitud correspondiente.
- **FR-003**: El destinatario MUST poder aceptar o rechazar una solicitud; rechazar no se
  notifica de forma explícita al emisor.
- **FR-004**: Dos solicitudes cruzadas entre las mismas personas MUST resolverse en una única
  amistad.
- **FR-005**: Un usuario MUST poder eliminar a un amigo y bloquear a otro usuario; bloquear
  MUST eliminar la amistad y MUST impedir buscar, solicitar y ver cualquier dato del
  bloqueador.
- **FR-006**: La app MUST mostrar la lista de amigos, las solicitudes recibidas y las enviadas.

**Privacidad**

- **FR-007**: El interruptor social MUST estar apagado por defecto. Apagado, el usuario MUST
  quedar invisible: sin búsquedas, sin rankings ajenos, sin vistas de amigos, conservando sus
  amistades.
- **FR-008**: Compartir el cuadrante MUST ser un ajuste independiente, apagado por defecto, y
  MUST surtir efecto solo si lo social está encendido.
- **FR-009**: Todo filtro de visibilidad MUST aplicarse en el servidor; ningún dato de un
  grupo no visible, ni su existencia, MUST salir en ningún campo de la respuesta.
- **FR-010**: Cualquier petición sobre un usuario sin amistad aceptada, o con lo social o
  compartir apagados, MUST responder igual que si el usuario no existiera (no se revela su
  existencia ni el motivo).
- **FR-011**: Un cambio de visibilidad de un grupo, del modo de un grupo no visible, del
  interruptor social o de compartir el cuadrante MUST regir para los demás en la siguiente
  consulta.

**Cuadrante de un amigo**

- **FR-012**: El cuadrante de un amigo para un día MUST mostrar, por cada ocurrencia con hora:
  grupo visible → título, hora, duración, nombre y color del grupo; grupo no visible en
  «OCUPADO» → bloque gris «OCUPADO» con hora y duración, sin título, grupo, notas ni
  identificadores reales; grupo no visible en «OCULTO» → nada; tarea sin grupo → «OCUPADO».
- **FR-013**: Los identificadores de los bloques «OCUPADO» MUST ser distintos en cada petición
  y no relacionables con ninguna tarea real.

**Rankings**

- **FR-014**: La app MUST mostrar un ranking semanal, mensual y anual entre el propio usuario y
  sus amigos aceptados con lo social encendido, ordenado por copas y mostrando la racha actual
  de cada uno; la semana empieza en lunes.
- **FR-015**: El total de cada persona en el ranking MUST incluir todas sus copas, también las
  de grupos no visibles.
- **FR-016**: El detalle de un amigo MUST desglosar solo las copas de sus grupos visibles y
  agrupar el resto como «Otros», sin nombre, color ni identificador de grupo.
- **FR-017**: No MUST existir ranking de grupos entre amigos; el ranking de grupos sigue siendo
  solo personal.
- **FR-018**: Los empates MUST resolverse de forma estable.
- **FR-019**: Contra el reloj manipulado: una copa MUST sumar en los rankings entre amigos solo
  si el servidor recibe el completado en un máximo de 7 días (configurable en el servidor)
  desde el día en que se completó. Pasado ese plazo sigue contando en las estadísticas
  personales, pero no en los rankings de los demás.

**General**

- **FR-020**: Las pantallas MUST estar en español, seguir los componentes y la accesibilidad de
  la spec 005 (360 dp con letra al 130 %, claro y oscuro, compacto, medio y amplio) y indicar
  claramente qué ve el amigo de mí.
- **FR-021**: Las pruebas de privacidad MUST comprobar el cuerpo de la respuesta HTTP, no la
  pantalla: ningún campo de la respuesta puede contener un dato oculto.

### Key Entities

- **Amistad**: relación entre dos usuarios con estado (pendiente, aceptada, rechazada sin que
  se note) y quién la inició; el bloqueo es una relación aparte y unilateral (research R1).
- **Invitación**: enlace de un usuario que caduca y puede revocarse.
- **Ajustes de privacidad**: interruptor social y compartir cuadrante (por usuario), más
  visibilidad y modo «OCUPADO»/«OCULTO» de cada grupo. *(Corregido al cerrar: no existían en
  la spec 002, como se suponía; las crea esta spec en la migración 0007, research R0.)*
- **Cuadrante de un amigo**: vista de solo lectura de las ocurrencias de un día, ya filtradas.
- **Ranking de amigos**: clasificación por periodo con total de copas y racha de cada persona,
  y desglose por grupo visible más «Otros».

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: En el 100 % de las pruebas de privacidad, ningún dato de un grupo no visible,
  oculto o de una cuenta sin permiso aparece en ningún campo de ninguna respuesta.
- **SC-002**: Una petición sobre un usuario inexistente y otra sobre uno sin permiso son
  indistinguibles (mismo contenido y mismo tamaño de respuesta, y tiempos similares).
- **SC-003**: Apagar el interruptor social hace invisible al usuario para todos sus amigos en
  la siguiente consulta, en el 100 % de los casos probados.
- **SC-004**: Un usuario puede enviar una solicitud a un amigo en menos de 30 segundos desde
  la lista de amigos.
- **SC-005**: El ranking de un usuario con 200 amigos se muestra en menos de 2 segundos con
  conexión normal.
- **SC-006**: Un usuario que completa tareas con la fecha del dispositivo retrasada más de 7
  días no gana posiciones en el ranking de sus amigos.

## Assumptions

- Lo social usa el nombre de usuario que ya existe en las cuentas (único e insensible a
  mayúsculas); la búsqueda es solo por nombre exacto, sin listados.
- Bloquear es unilateral y silencioso; para el bloqueado equivale a que el otro no existe.
- «Compartir el cuadrante» exige además lo social encendido: son dos ajustes independientes,
  pero el segundo solo actúa con el primero (§5.5).
- El plazo de 7 días de FR-019 (a revisar con uso real) deja intactas las copas atrasadas del
  propio usuario; solo las excluye de los rankings de los demás. No impide completar por
  adelantado dentro del plazo: el tope de 20 copas al día se mantiene como límite.
- Sin notificaciones push por solicitudes o rankings: el usuario ve los avisos en la app; las
  notificaciones quedan para más adelante.
- El enlace de invitación se comparte por los medios del sistema; no hay directorio de
  usuarios ni sugerencias.
- Todo lo que necesita red (buscar, solicitudes, cuadrante, ranking) no funciona sin
  conexión; la lista de amigos y el último ranking se guardan para mostrarlos como caducados.
- Fuera de alcance: timeline, publicar completados, me gusta, comentarios y fotos al
  completar (spec 009), login con Google, foto de perfil, «Recomendar Taskillo» y el asistente.
- Los mockups del MVP no cubren esta parte: sigue el estilo de la spec 005.
