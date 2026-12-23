# Feature Specification: Asistente por texto y voz

**Feature Branch**: `010-asistente`

**Created**: 2026-12-22

**Status**: Draft

**Fase**: 5 (M09) · **Fuente**: `docs/especificacion.md` §3 (M09; botón `+` del widget en M06) y
`.specify/memory/constitution.md` (principios I, II, III, IV y VI).

**Input**: User description: «Asistente con botón, entrada de texto y micrófono que convierte frases
típicas en español en una tarea, con tarjeta de confirmación editable y creación con un toque, sin
conexión. Parser local y voz del sistema, **sin LLM de respaldo** (Manuel, 2026-12-22).»

## Contexto

Crear una tarea con fecha, hora, repetición y grupo exige hoy pasar por varios campos del formulario.
El asistente permite escribir o decir «los lunes y jueves de 9 a 9:30 en Gimnasio pesas» y crearla con un
toque. La interpretación son reglas dentro de la app: es gratis, instantánea y funciona sin red. Nunca
crea nada sin enseñarlo antes y nunca pierde lo que se ha dicho.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Escribir una frase y crear la tarea (Priority: P1)

Abro el asistente desde el Calendario o el Cuadrante, escribo una frase y, mientras escribo, veo una
tarjeta con lo entendido (título, fecha, hora, duración, repetición, grupo y alarma). Con un toque la creo.

**Why this priority**: es el valor de la spec; sin voz ni widget ya es útil en PC y móvil.

**Independent Test**: con el móvil en modo avión, escribir frases de `contracts/gramatica.md` y comprobar
la tarjeta y la tarea creada.

**Acceptance Scenarios**:

1. **Given** hoy es martes 22/12/2026, **When** escribo «mañana de 9 a 9:30 dentista», **Then** la tarjeta
   muestra «Dentista», miércoles 23, 09:00 y 30 minutos, y «Crear tarea» la guarda y cierra el asistente.
2. **Given** el grupo «Gimnasio», **When** escribo «los lunes y jueves a las 18:00 pesas en gimnasio»,
   **Then** la tarea se repite lunes y jueves a las 18:00, empieza el jueves 24 y va en «Gimnasio».
3. **Given** una frase sin nada reconocible, **When** la escribo, **Then** la tarjeta lleva la frase entera
   como título y ningún otro dato, y se puede crear.
4. **Given** el dispositivo sin conexión, **When** creo la tarea, **Then** aparece al momento y se
   sincroniza al volver la red como cualquier otra.
5. **Given** texto escrito, **When** intento salir, **Then** se pregunta antes de descartarlo.

### User Story 2 - Corregir la tarjeta y ver los avisos (Priority: P2)

Si algo no se entendió como quería, lo cambio en la propia tarjeta o paso al formulario completo sin
volver a escribir. La tarjeta me avisa si la fecha ya pasó o si se solapa con otra tarea.

**Why this priority**: las reglas no aciertan siempre; corregir tiene que costar menos que empezar de cero.

**Independent Test**: provocar cada aviso, cambiar cada campo y comprobar la tarea guardada.

**Acceptance Scenarios**:

1. **Given** son las 10:00, **When** escribo «hoy a las 9 llamar», **Then** la tarjeta avisa de que ya ha
   pasado y deja crearla igualmente.
2. **Given** «Reunión» mañana de 9:00 a 10:00, **When** escribo «mañana de 9:30 a 10 dentista», **Then**
   la tarjeta avisa «Se solapa con «Reunión»» antes de crear.
3. **Given** he cambiado a mano la hora de la tarjeta, **When** sigo escribiendo la frase, **Then** mi
   cambio se conserva.
4. **Given** «a las 5 merienda», **When** veo la tarjeta, **Then** propone 17:00 y un toque la cambia a 05:00.
5. **Given** una repetición que Taskillo no tiene («cada 2 semanas»), **When** la escribo, **Then** la
   tarjeta lo dice, propone solo la primera fecha y nunca la convierte en semanal en silencio.
6. **Given** la tarjeta rellena, **When** toco «Más opciones», **Then** el formulario se abre con todo; si
   lo cancelo, vuelvo al asistente con mi texto.

### User Story 3 - Decir la frase (Priority: P2)

En Android toco el micrófono, hablo y el texto aparece en el campo, donde puedo corregirlo. En el PC, el
botón me lleva al campo y me recuerda el atajo del dictado de Windows.

**Why this priority**: es la mitad de M09, pero depende del servicio de cada dispositivo.

**Independent Test**: en un móvil real, dictar tres frases; denegar el permiso y repetir en modo avión.

**Acceptance Scenarios**:

1. **Given** la primera vez que uso el micrófono, **When** lo toco, **Then** se explica antes que el
   reconocimiento lo hace Android y puede enviar el audio a Google, y solo escucha si acepto.
2. **Given** que he aceptado y dado permiso, **When** hablo, **Then** el texto aparece mientras hablo, se
   añade a lo que ya hubiera y nunca se crea la tarea sola.
3. **Given** un fallo (permiso denegado, sin servicio, sin red, no se oye nada), **When** ocurre, **Then**
   veo un mensaje claro, lo ya escrito sigue ahí y puedo seguir escribiendo.
4. **Given** está escuchando, **When** salgo del asistente o la app pasa a segundo plano, **Then** el
   micrófono se apaga.
5. **Given** la app en Windows, **When** pulso el micrófono, **Then** el foco va al campo y se indica
   «Windows + H», con el aviso de que ese dictado envía la voz a Microsoft.

### User Story 4 - Abrir el asistente desde el widget (Priority: P3)

El `+` del widget y «Añadir» de la notificación abren el asistente listo para escribir.

**Why this priority**: M06 lo pide «cuando exista»; reutiliza lo anterior.

**Independent Test**: tocar `+` con la app cerrada y con un formulario a medias.

**Acceptance Scenarios**:

1. **Given** la app cerrada, **When** toco `+`, **Then** se abre el asistente con el teclado y el
   micrófono apagado.
2. **Given** vengo del widget y no digo cuándo, **When** aparece la tarjeta, **Then** propone hoy (como
   hacía el `+`) y puedo quitarlo.
3. **Given** un formulario a medias, **When** toco `+`, **Then** el asistente se abre encima y al volver el
   formulario sigue igual.

### Edge Cases

- Frase con solo una fecha u hora: título vacío, «Crear» desactivado y foco sugerido en el título.
- Fecha inexistente («31 de febrero»): no se inventa otra; se queda en el título con aviso.
- Dos fechas u horas: vale la primera; la otra se queda en el título.
- Día de la semana que no coincide con el número («lunes 27»): manda el número, con aviso.
- Duración o franja («por la tarde») sin hora: se quedan en el título.
- Medianoche, fin de mes, 29 de febrero y fin de año; frase dicha a las 23:59 y revisada a las 00:01.
- Zona del perfil distinta de la del dispositivo: «hoy» y «ahora» son los del perfil.
- Grupo desconocido: su texto se queda en el título. Grupo borrado con la tarjeta abierta: queda sin grupo.
- Texto pegado muy largo o con caracteres raros: no bloquea ni se pierde dentro del límite del campo.
- Dos toques en «Crear»: una sola tarea.

## Requirements *(mandatory)*

### Functional Requirements

**Entrada**

- **FR-001**: Calendario y Cuadrante DEBEN tener un botón flotante del asistente, sin quitar el `+` actual.
- **FR-002**: El campo admite hasta 500 caracteres; la tarjeta se actualiza al escribir, sin botón intermedio.
- **FR-003**: Todo DEBE funcionar sin conexión, salvo el reconocimiento de voz si el servicio del sistema
  la necesita; ese caso se explica y no impide escribir.

**Interpretación**

- **FR-004**: DEBE reconocer lo que fija `contracts/gramatica.md`: fechas relativas y absolutas, días de la
  semana, horas y tramos, duraciones, repeticiones, grupo existente y alarma, con cifras o letras, y con o
  sin tildes y mayúsculas.
- **FR-005**: Con la misma frase, fecha, hora y grupos, el resultado DEBE ser siempre el mismo. «Hoy» y
  «ahora» son los de la zona del perfil.
- **FR-006**: Nada de lo dicho se pierde: lo que no acaba en un campo se queda en el título, y la frase
  original sigue visible hasta crear.
- **FR-007**: No se inventan datos: sin fecha dicha no hay fecha, salvo la que implica una hora (próxima vez
  que sea esa hora) y la de hoy al venir del widget.
- **FR-008**: Una repetición que Taskillo no admite DEBE avisarse y no convertirse en otra.

**Tarjeta**

- **FR-009**: La tarjeta DEBE permitir cambiar o quitar cada dato y abrir el formulario completo con todo.
- **FR-010**: Un dato cambiado a mano DEBE mandar sobre lo que se interprete después.
- **FR-011**: DEBE avisar, sin impedir crear, si la tarea ya ha pasado o se solapa con otra (en una que se
  repite, con su primera vez). Las tareas sin duración no cuentan.
- **FR-012**: La tarea se crea solo con una acción expresa, con las mismas reglas, alarma y sincronización
  que una del formulario.

**Voz y privacidad**

- **FR-013**: El micrófono solo escucha tras pulsarlo, con señal visible y anunciada, y se apaga al acabar,
  al salir, en segundo plano o a los 60 segundos.
- **FR-014**: Antes del primer uso, cada usuario DEBE aceptar en ese dispositivo un aviso de adónde puede ir
  el audio; el recordatorio sigue visible junto al campo.
- **FR-015**: En Android DEBE preferirse el reconocimiento en el propio dispositivo y, si no está para
  español, usar el servicio del sistema, ya cubierto por el aviso.
- **FR-016**: Taskillo NO guarda audio, no envía la frase a ningún sitio y no la escribe en registros; solo
  se guarda la tarea creada.

**Otros**

- **FR-017**: El `+` del widget y «Añadir» de la notificación DEBEN abrir el asistente.
- **FR-018**: Todo DEBE poder usarse con lector de pantalla y teclado, a 360 dp con la letra al 130 %, en
  claro y oscuro.

### Fuera de alcance

LLM de respaldo y su ajuste (`assistant_llm_opt_in`), cambios de API, contrato o esquema, editar, borrar o
consultar tareas por voz, varias tareas en una frase, palabra de activación, otros idiomas y repeticiones
nuevas (cada N semanas, anuales).

### Key Entities

- **Frase**: lo escrito o dictado. No se guarda.
- **Interpretación**: título, fecha, hora, duración, repetición, grupo, alarma y avisos.
- **Borrador**: interpretación más los cambios a mano; al crear se convierte en una tarea normal.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: El 100 % de los casos compartidos de frases (150 o más) da el resultado esperado.
- **SC-002**: Crear «los lunes y jueves de 9 a 9:30 pesas en Gimnasio» lleva menos de 15 segundos
  escribiendo y menos de 10 dictando, desde el Calendario.
- **SC-003**: La tarjeta se actualiza sin retraso perceptible: interpretar 500 caracteres tarda menos de
  16 ms en un móvil de gama media.
- **SC-004**: De 30 frases propias de Manuel, al menos 24 no necesitan corrección y en ninguna se pierde
  una palabra.
- **SC-005**: El 100 % de las historias 1 y 2 se completa en modo avión.
- **SC-006**: Ningún fallo de voz borra texto ni deja el micrófono abierto.

## Assumptions

- Español de España, 24 horas, semana desde el lunes. Dudas y valores por defecto, en
  `.claude/informes/010-asistente/decisiones.md`.
- Una hora de 1 a 6 sin más datos es de la tarde; se cambia con un toque.
- «El lunes» y «el próximo lunes» son el primer lunes después de hoy.
- Solo se reconocen grupos que ya existen; el asistente no crea grupos.
- Se apoya en las specs 002 a 006 ya cerradas (grupos, tareas, vistas y widget).
