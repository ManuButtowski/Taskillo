# Feature Specification: Diseño de interfaz del MVP

**Feature Branch**: `005-diseno-interfaz`

**Created**: 2026-12-10

**Status**: Draft

**Fase**: 1 (MVP) · **Módulos**: transversal (M01–M05) · **Fuente**: mockups del MVP
(`mockups/lamina-01` a `mockups/lamina-15`, en JPG o WebP, exportados de
`taskillo-mockups-mvp.pdf`; las láminas 1, 6, 8 y 12 a 2000 px) y marca original en `marca/`

**Input**: Implementar el diseño de interfaz de los mockups del MVP (15 láminas): acceso y
registro, correos, página de nueva contraseña, perfil, calendario, crear y editar tarea,
detalle y cuadrante, grupos, social, alarmas y sincronización, diálogos y deshacer, y las
versiones de escritorio de calendario, cuadrante, grupos y perfil.

## Contexto

Las specs 001 a 004 dejaron la funcionalidad del MVP hecha, con una interfaz Material por
defecto. Esta spec no añade reglas de negocio nuevas: cambia **cómo se ven y se recorren**
las pantallas para que coincidan con los mockups. Los mockups son la referencia visual; si
un texto de esta spec y una lámina no coinciden, manda esta spec y se anota la diferencia.

Lo que ya existe y solo cambia de aspecto se marca como **(rediseño)**. Lo que no existe
todavía se marca como **(nuevo)**.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Navegar por cinco pestañas con el calendario como inicio (Priority: P1)

El usuario abre la app y llega a **Calendario**, que muestra la semana actual con hoy
elegido y, debajo, las tareas de ese día. Cambia entre las pestañas Calendario, Cuadrante,
Grupos, Social y Perfil desde la barra inferior (móvil) o el raíl lateral (ventana ancha).

**Why this priority**: es el esqueleto de toda la app; las demás historias cuelgan de él.

**Independent Test**: abrir la app con tareas de hoy, comprobar que aparece Calendario en
modo semana con hoy elegido y su lista, y recorrer las cinco pestañas conservando el estado
de cada una.

**Acceptance Scenarios**:

1. **Given** una sesión iniciada, **When** se abre la app, **Then** aparece Calendario en
   modo Semana con hoy elegido y la lista "HOY · MIÉRCOLES 9 DE DICIEMBRE" debajo (lámina 6).
2. **Given** la pestaña Calendario, **When** el usuario toca otro día de la tira o del mes,
   **Then** la lista de debajo pasa a ese día; con un día sin tareas sale el estado "Día
   libre" (lámina 6).
3. **Given** el modo Mes, **When** el usuario toca "Semana" o "Hoy", **Then** cambia de modo
   o vuelve al día de hoy sin perder la pestaña.
4. **Given** el calendario, **When** el usuario toca los atajos "Plantillas" o "Sin fecha ·
   N", **Then** se abren esas pantallas con flecha atrás (lámina 6).
5. **Given** una ventana de menos de 600 dp de ancho, **Then** se ve la barra inferior de
   cinco destinos; **Given** una ventana ancha, **Then** se ve el raíl lateral con el logo
   arriba (láminas 12–15).
6. **Given** la pestaña Social, **When** se abre, **Then** muestra solo el aviso
   "Próximamente · Social llegará pronto" sin ninguna función (lámina 9).

---

### User Story 2 - Ver y actuar sobre una tarea desde la lista (Priority: P1)

Desde la lista del día el usuario completa una tarea con su casilla, abre su detalle con un
toque y, con el menú, la edita, salta esta repetición o la borra, con opción de deshacer.

**Why this priority**: es la acción más frecuente de la app.

**Independent Test**: con una tarea recurrente con alarma, tocarla, ver la hoja de detalle,
completarla; luego saltar otra ocurrencia desde el menú y deshacerlo.

**Acceptance Scenarios**:

1. **Given** una fila de tarea, **Then** muestra casilla, título, horario ("09:00 – 11:00",
   "11:15" o "Sin hora"), etiqueta del grupo con su icono y color, e iconos de repetición y
   alarma si los tiene; completada, aparece tachada y atenuada (lámina 6).
2. **Given** una tarea, **When** el usuario la toca, **Then** se abre **(nuevo)** su detalle:
   grupo, título, fecha y horario con duración, regla de repetición, alarma, notas, y los
   botones Completar, Editar y Borrar. En móvil es una hoja inferior (lámina 8); en ventana
   ancha, un panel a la derecha de la lista (lámina 12).
3. **Given** el menú de una tarea recurrente, **When** elige "Saltar esta vez", **Then** la
   ocurrencia desaparece y sale el aviso "Ocurrencia saltada." con "Deshacer" durante 6 s
   (lámina 11).
4. **Given** una tarea recurrente, **When** el usuario la edita y guarda un cambio de fecha,
   hora o duración, **Then** se pregunta "¿Qué quieres editar?" con "Solo esta" y "Esta y las
   siguientes" (lámina 11) **(rediseño)**.

---

### User Story 3 - Cuadrante por día y por semana (Priority: P1)

El usuario ve sus tareas con hora como bloques en un eje horario, por día o por semana, con
la bandeja "Sin hora" para darles hora arrastrando.

**Why this priority**: es la vista de planificación; la semana no existe todavía.

**Independent Test**: con tareas solapadas y una sin hora, ver el día con los bloques lado a
lado, pasar a Semana y arrastrar la tarea sin hora a una franja.

**Acceptance Scenarios**:

1. **Given** el modo Día, **Then** se ve la bandeja "SIN HORA · N" arriba, el eje horario,
   la línea de la hora actual y los bloques con el color de su grupo; los solapados van lado
   a lado y las tareas sin duración son una línea con su hora (lámina 8) **(rediseño)**.
2. **Given** el modo Semana **(nuevo)**, **Then** se ven los siete días de lunes a domingo
   con el día de hoy resaltado y cada bloque con el icono y el color de su grupo; en ventana
   ancha los bloques muestran también título y horario (láminas 8 y 13).
3. **Given** una ventana ancha en Cuadrante, **Then** la bandeja "Sin hora" está a la
   izquierda del eje y se puede arrastrar desde ella a cualquier día de la semana (lámina 13).
4. **Given** el selector de periodo, **When** el usuario pulsa las flechas o "Hoy", **Then**
   se mueve un día o una semana, o vuelve al periodo actual.

---

### User Story 4 - Crear y editar una tarea con el formulario nuevo (Priority: P2)

El usuario crea una tarea escribiendo solo el título o rellenando grupo, fecha, hora de
inicio, duración, repetición, alarma y notas, con selectores en español y hora de 24 h.

**Why this priority**: ya funciona; el rediseño mejora la rapidez de uso.

**Independent Test**: crear "Revisar API del backend" para hoy a las 09:00, 2 h, de lunes a
viernes, con aviso 15 minutos antes, y comprobar que aparece igual que en la lámina 7.

**Acceptance Scenarios**:

1. **Given** el formulario nuevo, **Then** la fecha se elige con los atajos "Hoy",
   "Mañana", "Otro día" y "Sin fecha", y debajo se lee la fecha elegida completa (lámina 7).
2. **Given** "Hora de inicio" activada, **When** se elige hora y duración, **Then** se lee
   "Termina a las 11:00"; sin duración, "es un aviso a esa hora" (lámina 7).
3. **Given** la regla "Días de la semana", **Then** se eligen los días con siete círculos
   L–D y se lee el resumen ("De lunes a viernes"), con "Desde" y "Hasta (opcional)".
4. **Given** el selector de fecha, **Then** la semana empieza en lunes; **Given** el de hora,
   **Then** es un reloj de 24 h (lámina 7).

---

### User Story 5 - Acceso, registro y recuperación con el diseño nuevo (Priority: P2)

El usuario entra, se registra en tres pasos con indicador de progreso o recupera la
contraseña con pantallas que siguen el diseño, y recibe correos y una página web de nueva
contraseña con la misma marca.

**Why this priority**: ya funciona; es la primera impresión de la app.

**Independent Test**: recorrer registro (correo, código, datos), cerrar sesión, fallar el
login, recuperar la contraseña y abrir el enlace del correo en el navegador.

**Acceptance Scenarios**:

1. **Given** el arranque, **Then** se ve el logo, "Taskillo" y "Cargando…" mientras se
   comprueba la sesión (lámina 1).
2. **Given** el registro, **Then** cada paso muestra "Paso N de 3 · …" con una barra de tres
   tramos; el código se escribe en ocho casillas con o sin guion (lámina 1).
3. **Given** un error de acceso, **Then** sale en un aviso rojo "Correo o contraseña
   incorrectos." sin decir cuál falla; una sesión caducada sale en un aviso ámbar (láminas
   1 y 2).
4. **Given** los tres correos (código, ya tienes cuenta, recuperar), **Then** llevan el logo
   y el diseño de la lámina 3, y siguen teniendo versión de texto plano.
5. **Given** la página de nueva contraseña, **Then** sus tres estados (elegir, cambiada,
   enlace no válido) siguen la lámina 4.

---

### User Story 6 - Grupos, Perfil y estado de la sincronización (Priority: P2)

El usuario gestiona grupos con color e icono, su perfil y sus sesiones, y ve siempre si
sus cambios están subidos.

**Why this priority**: ya funciona; el rediseño los pasa a pestañas y a vista de escritorio.

**Independent Test**: crear un grupo con color e icono, reordenar, borrar uno con tareas
eligiendo qué hacer con ellas; cambiar el nombre visible; desconectar la red y completar
una tarea.

**Acceptance Scenarios**:

1. **Given** Grupos, **Then** cada fila muestra icono en un cuadrado de su color, nombre y
   número de tareas, con asa para arrastrar, y "Sin grupo" al final con color neutro; en
   ventana ancha, lista y editor van en la misma vista (láminas 9 y 14).
2. **Given** el editor de grupo, **Then** hay vista previa, nombre, 12 colores con su
   nombre y 20 iconos del catálogo más "sin icono" (láminas 9 y 14).
3. **Given** borrar un grupo con tareas, **Then** se pregunta "¿Qué hacemos con sus N
   tareas?" con "Dejarlas sin grupo" y "Borrarlas también" (lámina 11).
4. **Given** Perfil, **Then** se ven avatar con iniciales, nombre visible, zona horaria
   (con el botón de usar la del dispositivo solo si difiere), cambiar contraseña, cuenta y
   dispositivos con "Este dispositivo"; en ventana ancha, en dos columnas (láminas 5 y 15).
5. **Given** cualquier pestaña, **Then** el icono de nube de la barra superior indica
   sincronizado, sin conexión o fallo; al tocarlo explica el estado y los cambios pendientes
   (lámina 10).
6. **Given** sin conexión, **Then** sale el aviso "Sin conexión · N cambios pendientes" y las
   tareas cambiadas sin subir llevan la marca "Sin subir" (lámina 10).
7. **Given** la primera alarma en Android sin permiso de alarmas exactas, **Then** se
   explica con el diálogo "Alarmas a la hora exacta" antes de llevar a los ajustes
   (lámina 10).

---

### User Story 7 - Plantillas: ver y cambiar las tareas que se repiten (Priority: P3)

El usuario abre **Plantillas** **(nuevo)** desde el calendario y ve sus tareas recurrentes
con su grupo, su regla en palabras y la próxima ocurrencia; toca una para cambiar su regla.

**Why this priority**: es útil pero no bloquea el uso diario.

**Independent Test**: con cuatro recurrentes de reglas distintas, abrir Plantillas y
comprobar textos y "Próxima"; tocar una y llegar a su edición.

**Acceptance Scenarios**:

1. **Given** tareas recurrentes, **Then** cada tarjeta muestra grupo, título, regla y
   horario ("Lunes, miércoles y viernes · 14:00 – 15:30") y "Próxima: hoy / mañana, jueves
   10 / sábado 12" (lámina 6).
2. **Given** una regla mensual del día 31, **Then** la tarjeta añade "En meses más cortos,
   el último día".
3. **Given** una tarjeta, **When** se toca, **Then** se abre la edición de esa tarea.
4. **Given** el calendario, **Then** el atajo de Plantillas indica cuántas hay ("4 tareas
   que se repiten" en escritorio).

### Edge Cases

- Ventana que cruza 600 dp con una hoja de detalle abierta: la tarea elegida se conserva y
  pasa a mostrarse en el panel lateral (o al revés).
- Títulos largos en bloques estrechos del cuadrante semanal: se cortan con puntos
  suspensivos ("Revisar API del…"); los muy cortos muestran solo el icono del grupo.
- Tarea sin grupo o con un grupo sin icono: etiqueta y bloque con color neutro y sin icono.
- Tarea de 23:00 a 01:00 en la semana: se ve en los dos días, como en el modo Día.
- Plantillas vacía: estado vacío que explica que aquí salen las tareas que se repiten.
- Recurrente que ya terminó (fecha "Hasta" pasada): sigue en Plantillas sin "Próxima" o
  con "Terminada".
- Tema oscuro: todas las pantallas se leen con contraste suficiente (los mockups solo
  muestran el claro).
- Textos con escala de fuente grande: ninguna fila corta el horario ni la etiqueta.

## Requirements *(mandatory)*

### Functional Requirements

**Marca y estilo**

- **FR-001**: La app MUST usar el logo de Taskillo (T con marca de verificación) en el
  arranque, el acceso, la barra superior de Calendario, el raíl lateral y el icono de la
  aplicación en Windows y Android.
- **FR-002**: La app MUST usar la paleta, tipografía, radios y estilo de controles de los
  mockups (azul como color principal, botones de pastilla, tarjetas con borde suave, campos
  con etiqueta flotante), en tema claro y oscuro.
- **FR-003**: Las etiquetas de grupo MUST mostrar icono y nombre sobre un fondo suave de su
  color, con contraste legible.

**Navegación**

- **FR-004**: La app con sesión MUST tener cinco destinos: Calendario (inicio), Cuadrante,
  Grupos, Social y Perfil, con barra inferior por debajo de 600 dp y raíl lateral desde ahí;
  cada destino conserva su estado.
- **FR-005**: La pantalla "Hoy" actual MUST integrarse en Calendario (modo Semana con hoy
  elegido); "Sin fecha" y "Plantillas" MUST abrirse desde atajos del calendario y no desde
  un menú.
- **FR-006**: La barra superior de cada destino MUST mostrar el título, el botón "Hoy" donde
  aplique y el indicador de sincronización; en ventana ancha, el indicador lleva texto
  ("Sincronizado").

**Calendario**

- **FR-007**: Calendario MUST ofrecer los modos Mes y Semana, con flechas de periodo, días
  con punto si tienen tareas, hoy con anillo y el día elegido relleno, y la lista del día
  elegido debajo (móvil) o al lado (ventana ancha, con el detalle a la derecha).
- **FR-008**: Un día sin tareas MUST mostrar el estado "Día libre" con la invitación a
  crear con +.

**Tareas**

- **FR-009**: Las filas de tarea MUST mostrar casilla, título, horario, etiqueta del grupo
  e iconos de repetición y alarma, y las completadas tachadas y atenuadas (User Story 2,
  escenario 1).
- **FR-010**: Tocar una tarea MUST abrir su detalle (hoja inferior en móvil, panel lateral
  en ventana ancha) con Completar, Editar y Borrar.
- **FR-011**: El menú de una tarea MUST ofrecer Editar, "Saltar esta vez" (solo
  recurrentes) y Borrar; saltar y borrar MUST poder deshacerse durante 6 s.
- **FR-012**: El formulario de tarea MUST seguir la lámina 7: atajos de fecha, interruptor
  de hora de inicio, duración con texto de fin, regla con selector de días L–D y resumen,
  "Desde"/"Hasta", alarma con la hora resultante y notas; selectores en español, semana
  desde el lunes y reloj de 24 h.

**Cuadrante**

- **FR-013**: Cuadrante MUST ofrecer los modos Día y Semana; la semana MUST mostrar lunes a
  domingo con los mismos datos y reglas de solape que el día.
- **FR-014**: En ventana ancha la bandeja "Sin hora" MUST ir a la izquierda y permitir
  arrastrar a cualquier día visible; en móvil sigue arriba en el modo Día.

**Plantillas y Social**

- **FR-015**: Plantillas MUST listar todas las tareas recurrentes del usuario con grupo,
  título, regla en palabras, horario y próxima ocurrencia, y abrir su edición al tocarlas.
- **FR-016**: Social MUST ser solo una pantalla de aviso ("Próximamente") sin datos, red ni
  ajustes. Es una excepción deliberada al principio VI de la constitución, decidida por
  Manuel el 2026-12-10; la funcionalidad llega con la Fase 4.

**Grupos y Perfil**

- **FR-017**: Grupos MUST seguir las láminas 9 y 14 (lista ordenable con conteo, editor con
  vista previa, colores con nombre e iconos), con lista y editor juntos en ventana ancha.
- **FR-018**: Perfil MUST seguir las láminas 5 y 15, con el diálogo de confirmación de
  "Cerrar sesión en todos".

**Acceso**

- **FR-019**: Carga, inicio de sesión, registro en tres pasos, código de ocho casillas,
  recuperación y "Revisa tu correo" MUST seguir las láminas 1 y 2, con los mismos textos de
  privacidad que hoy (no revelar si un correo existe).

**Sincronización y alarmas**

- **FR-020**: El indicador de sincronización MUST distinguir sincronizado, sincronizando,
  sin conexión y fallo, y explicar el estado al tocarlo (lámina 10).
- **FR-021**: Sin conexión MUST verse el aviso con el número de cambios pendientes y la
  marca "Sin subir" en las tareas afectadas.
- **FR-022**: Antes de pedir el permiso de alarmas exactas en Android MUST mostrarse el
  diálogo explicativo de la lámina 10.

**API (correos y página web)**

- **FR-023**: Los tres correos MUST seguir la lámina 3 (logo, tarjeta, código destacado o
  botón), manteniendo asunto, versión de texto plano y la cabecera de privacidad actuales.
- **FR-024**: La página de nueva contraseña MUST seguir la lámina 4 en sus tres estados, sin
  cargar recursos externos (la política de seguridad de contenido actual no cambia).

**Calidad**

- **FR-025**: Todos los controles MUST mantener zona táctil de 48 dp, etiquetas accesibles y
  navegación con teclado en Windows; ningún texto nuevo queda sin traducir al español.
- **FR-026**: El rediseño MUST NOT cambiar el contrato de la API, el esquema de datos ni el
  motor de ocurrencias.

### Key Entities

No hay entidades nuevas. Se usan las existentes: tarea, ocurrencia, excepción, grupo (con
color e icono), usuario, sesión y estado de sincronización.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Cada una de las 15 láminas tiene su pantalla o estado equivalente en la app o
  la API, comprobado lado a lado en móvil Android y en Windows, con las diferencias anotadas
  y aceptadas por Manuel.
- **SC-002**: Desde la apertura de la app, completar una tarea de hoy cuesta 1 toque y ver
  su detalle cuesta 1 toque.
- **SC-003**: Pasar de una pestaña a otra y volver conserva el día, modo y desplazamiento.
- **SC-004**: Cambiar de modo o periodo en Calendario y Cuadrante (incluida la semana con
  50 recurrentes) no se nota lento: mismo objetivo que SC-003 de la 004.
- **SC-005**: Ninguna pantalla presenta texto cortado ni solapado con la escala de fuente al
  130 % en un móvil de 360 dp de ancho.
- **SC-006**: Todos los textos y controles cumplen contraste WCAG AA en tema claro y oscuro.
- **SC-007**: Las baterías de tests de la app y la API siguen en verde y el contrato no
  cambia.

## Assumptions

- Los mockups son de móvil Android y de Windows; no hay diseño de tablet: una ventana ancha
  usa el diseño de escritorio.
- El tema oscuro se deriva de la misma paleta; no hay mockups de él.
- El logo original (SVG y PNG) está en `marca/`; no se redibuja.
- La tipografía es una sans de sistema o una libre empaquetada con la app (coste 0 € y sin
  descarga en tiempo de ejecución).
- Las notificaciones del sistema (alarma en Android y en Windows) mantienen el formato del
  sistema operativo; solo cambian texto e icono si hace falta.
- Los datos de los mockups (nombres, fechas, correos) son de ejemplo.
- Esta spec va antes del primer despliegue real; las tareas pendientes de seguridad y
  despliegue (T020, T033, correo de IONOS) siguen su curso aparte.
