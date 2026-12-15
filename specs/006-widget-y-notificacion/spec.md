# Feature Specification: Widget y notificación persistente (Android)

**Feature Branch**: `006-widget-y-notificacion`

**Created**: 2026-12-14

**Status**: Implemented (cerrada con condiciones, 2026-12-15)

**Fase**: 2 · **Módulos**: M06 (y el atributo de widget de M02) · **Fuente**:
`docs/especificacion.md` §3 (M06, M02) y §5.4

**Input**: User description: "Widget de pantalla de inicio con las tareas pendientes de hoy y
notificación persistente «Tareas de hoy», solo Android, con push de datos para refrescarlos
cuando cambian en otro dispositivo. Fuera: login con Google, foto de perfil, «Recomendar
Taskillo» y el asistente."

## Contexto

En el móvil, Taskillo hoy solo se ve abriendo la app. Esta spec añade la visibilidad pasiva:
ver y completar las tareas de hoy desde la pantalla de inicio y desde el panel de
notificaciones, y que ambos estén al día aunque el cambio se haya hecho en el PC.

Es la primera spec de la Fase 2. La Fase 1 aún no está desplegada (quedan T020, el correo de
IONOS y T033): se puede planificar e implementar en local, pero la prueba de extremo a
extremo del refresco desde el PC en el móvil real conviene hacerla con el servidor
desplegado.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Ver las tareas de hoy en la pantalla de inicio (Priority: P1)

El usuario coloca el widget de Taskillo y ve, sin abrir la app, las tareas pendientes de hoy:
primero las que tienen hora, ordenadas, y después las que no, cada una con el color de su
grupo. Tocar el título abre esa tarea en la app y el botón `+` abre el formulario de crear.

**Why this priority**: es la razón de la spec y aporta valor por sí solo.

**Independent Test**: con tareas de hoy creadas en el móvil, añadir el widget y compararlo
con la lista de hoy de la app.

**Acceptance Scenarios**:

1. **Given** tareas de hoy con y sin hora, puntuales y recurrentes, **When** se mira el
   widget, **Then** aparecen las pendientes (no las completadas, saltadas ni borradas), las
   de hora primero por hora y después las sin hora, con el color de su grupo.
2. **Given** el widget visible, **When** se crea, edita, completa o borra una tarea de hoy en
   la app, **Then** el widget lo refleja sin que el usuario haga nada.
3. **Given** el widget, **When** se toca el título de una tarea, **Then** se abre la app con
   el detalle de esa ocurrencia; **When** se toca `+`, **Then** se abre crear tarea con la
   fecha de hoy.
4. **Given** no quedan pendientes, **Then** el widget muestra un estado vacío; **Given** no
   hay sesión iniciada, **Then** muestra «Inicia sesión» y ninguna tarea.
5. **Given** más tareas de las que caben, **Then** la lista se puede desplazar.
6. **Given** la app cerrada, **When** pasa la medianoche, **Then** el widget muestra las
   tareas del día nuevo.

---

### User Story 2 - Completar desde el widget sin abrir la app (Priority: P1)

El usuario toca la casilla de una tarea en el widget y queda completada, con o sin red.

**Why this priority**: completar en un toque es el principio de fricción cero.

**Independent Test**: con la app cerrada y en modo avión, completar desde el widget, abrir la
app y comprobar; reconectar y comprobar en el PC.

**Acceptance Scenarios**:

1. **Given** la app cerrada, **When** se toca la casilla, **Then** la tarea desaparece del
   widget y queda completada en la app, sin que la app se abra.
2. **Given** sin conexión, **When** se completa, **Then** el cambio se conserva y se envía al
   volver la red.
3. **Given** una ocurrencia recurrente, **When** se completa desde el widget, **Then** solo
   se completa la de hoy.
4. **Given** una tarea con alarma pendiente hoy, **When** se completa desde el widget,
   **Then** la alarma no suena.

---

### User Story 3 - Notificación «Tareas de hoy» (Priority: P2)

El usuario activa en ajustes una notificación permanente con el número de pendientes; al
desplegarla ve la lista y puede `Completar siguiente` o `Añadir`.

**Why this priority**: da la misma visibilidad a quien no quiere widget; depende del mismo
contenido.

**Independent Test**: activarla, comprobar número y lista, usar las dos acciones y
desactivarla.

**Acceptance Scenarios**:

1. **Given** la opción desactivada (valor inicial), **When** se activa, **Then** se pide el
   permiso de notificaciones si falta y aparece la notificación; si se deniega, la opción
   queda desactivada y se explica cómo concederlo.
2. **Given** la notificación, **Then** muestra el número de pendientes y, desplegada, la
   lista en el mismo orden que el widget.
3. **When** se toca `Completar siguiente`, **Then** se completa la primera de la lista y se
   actualizan notificación y widget, sin abrir la app.
4. **When** se toca `Añadir`, **Then** se abre crear tarea.
5. **Given** la notificación activada, **When** se reinicia el móvil, **Then** vuelve a
   aparecer.
6. **Given** el móvil bloqueado, **Then** no se leen los títulos de las tareas.

---

### User Story 4 - Al día con los cambios del PC (Priority: P2)

El usuario crea o completa una tarea en el PC y, sin tocar el móvil, el widget y la
notificación lo reflejan.

**Why this priority**: sin esto el widget miente hasta que se abre la app.

**Independent Test**: con la app del móvil cerrada, cambiar una tarea de hoy en el PC y medir
cuánto tarda en verse en el widget.

**Acceptance Scenarios**:

1. **Given** la app del móvil cerrada y con red, **When** se cambia algo de hoy en otro
   dispositivo, **Then** widget y notificación se actualizan en menos de un minuto.
2. **Given** el móvil sin red, **When** la recupera, **Then** se ponen al día.
3. **Given** un cambio llegado así, **Then** las alarmas del móvil quedan reprogramadas.
4. **Given** una sesión cerrada en el móvil, **Then** ese móvil deja de recibir avisos.

---

### User Story 5 - Elegir qué grupos se muestran (Priority: P3)

El usuario oculta grupos sensibles del widget y de la notificación.

**Why this priority**: útil, pero lo anterior funciona sin ello.

**Independent Test**: ocultar un grupo y comprobar widget, notificación, contador y
`Completar siguiente`.

**Acceptance Scenarios**:

1. **Given** un grupo oculto, **Then** sus tareas no aparecen en el widget ni en la
   notificación, no cuentan en el número y `Completar siguiente` no las toca; en la app se
   ven igual que antes.
2. **Given** la elección hecha en un dispositivo, **Then** se respeta en todos los móviles
   del usuario.

### Edge Cases

- Doble toque rápido en la casilla o en `Completar siguiente`: un solo completado; el
  segundo toque de `Completar siguiente` no puede completar otra tarea sin que la lista se
  haya actualizado.
- La misma tarea se completa en el PC y en el widget sin conexión: queda un solo completado.
- El trabajo en segundo plano coincide con la app abierta: no se pierden cambios ni se
  cierra la sesión por renovar dos veces.
- La sesión ha caducado cuando llega un aviso: widget y notificación muestran que hay que
  iniciar sesión y no enseñan tareas.
- El usuario cierra sesión o entra con otra cuenta: no queda ninguna tarea de la anterior.
- El sistema retrasa los avisos (ahorro de batería) o el usuario fuerza la detención de la
  app: se ponen al día al abrirla.
- El usuario descarta la notificación (Android reciente lo permite): reaparece con el
  siguiente cambio mientras siga activada.
- Móvil sin los servicios de Google: todo funciona salvo el refresco inmediato.
- Cambio de zona horaria o de hora: «hoy» es el día local del móvil.
- Tarea de ayer que termina hoy (cruza la medianoche): no aparece; el widget es por fecha de
  inicio, como la lista del día.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: En Android MUST existir un widget de pantalla de inicio con las ocurrencias
  pendientes de hoy de todos los tipos de tarea: con hora (por hora) y después sin hora, con
  el color del grupo (neutro sin grupo), desplazable, redimensionable y legible en tema claro
  y oscuro.
- **FR-002**: El widget MUST permitir completar con un toque sin abrir la app y sin red.
- **FR-003**: Tocar un título MUST abrir el detalle de esa ocurrencia; `+` MUST abrir crear
  tarea con la fecha de hoy.
- **FR-004**: Widget y notificación MUST actualizarse tras cualquier cambio local, tras cada
  sincronización y al cambiar de día, también con la app cerrada.
- **FR-005**: MUST existir una notificación permanente «Tareas de hoy», desactivada de
  inicio y activable en ajustes por dispositivo, silenciosa, con número de pendientes, lista
  y las acciones `Completar siguiente` y `Añadir`.
- **FR-006**: La notificación MUST ocultar los títulos en la pantalla de bloqueo.
- **FR-007**: Cada grupo MUST poder ocultarse del widget y de la notificación (visible por
  defecto); la elección se sincroniza entre dispositivos y no cambia lo que se ve en la app.
  Las tareas sin grupo siempre se muestran.
- **FR-008**: Cuando hay cambios del usuario hechos en otro dispositivo, el servidor MUST
  avisar a sus móviles con sesión para que sincronicen en segundo plano.
- **FR-009**: El aviso MUST NOT llevar títulos, notas, grupos ni ningún contenido del
  usuario: solo que hay cambios.
- **FR-010**: El aviso MUST enviarse solo a los dispositivos del mismo usuario y MUST dejar
  de enviarse al cerrar sesión, al cerrar todas las sesiones o si el dispositivo deja de ser
  válido.
- **FR-011**: Si el envío de avisos falla o no está configurado, la sincronización MUST
  seguir funcionando igual que hoy.
- **FR-012**: Cerrar sesión o perderla MUST vaciar widget y notificación.
- **FR-013**: La app de Windows MUST NOT cambiar, salvo el ajuste de visibilidad por grupo.

### Key Entities

- **Grupo**: se le añade «visible en widget y notificación» (sí por defecto), sincronizado.
- **Dispositivo**: se le añade el destino de avisos del móvil, propio de su sesión.
- **Ajuste de notificación**: activada o no, local de cada móvil.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Completar una tarea de hoy desde la pantalla de inicio cuesta un toque y la
  tarea desaparece del widget en menos de 2 segundos.
- **SC-002**: Un cambio hecho en el PC se ve en el móvil, con la app cerrada y red, en menos
  de 1 minuto en al menos 9 de cada 10 intentos.
- **SC-003**: En una prueba de 20 completados desde widget y notificación, alternando con y
  sin red, los 20 llegan al PC y ninguno se duplica.
- **SC-004**: Tras un día de uso normal, el widget coincide con la lista de hoy de la app
  (salvo los grupos ocultos).
- **SC-005**: Un día con widget y notificación activos no hace aparecer Taskillo entre los
  grandes consumidores de batería del móvil.
- **SC-006**: Todo sigue dentro del coste 0 €.

## Assumptions

- Solo Android, desde la versión mínima que ya admite la app.
- El servicio de avisos es Firebase Cloud Messaging, ya fijado en la constitución. Crear el
  proyecto de Firebase y guardar su credencial es una tarea manual de Manuel.
- El widget muestra solo hoy: ni atrasadas, ni «Sin fecha», ni otros días.
- Un completado accidental se deshace desde la app; el widget no ofrece «Deshacer».
- Un solo diseño de widget; sin ajustes propios por cada widget colocado.
- El botón del asistente llegará con la Fase 5.
- Los mockups del MVP no cubren widget ni notificación: siguen el estilo de la spec 005.
