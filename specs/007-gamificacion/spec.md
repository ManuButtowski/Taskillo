# Feature Specification: Gamificación personal (copas, rachas, gráficos y ranking de mis grupos)

**Feature Branch**: `007-gamificacion`

**Created**: 2026-12-15

**Status**: Draft

**Fase**: 3 · **Módulo**: M07 (solo la parte personal) · **Fuente**:
`docs/especificacion.md` §3 (M07 y «Estadísticas en el perfil» de M01) y §5.2 (completados)

**Input**: User description: "Copas (1 por ocurrencia completada, decididas en el servidor,
tope diario de 20 configurable, desmarcar la quita), rachas (meta diaria, actual y máxima,
según la zona horaria), gráficos de copas por día, semana y mes en vista mensual y anual
(globales o por grupo) y ranking de mis grupos por copas (histórico y por periodo). Fuera:
rankings entre amigos y todo lo social (spec 008), Google, foto de perfil, «Recomendar
Taskillo» y el asistente. El widget y la notificación de la spec 006 completan tareas sin
abrir la app."

## Contexto

Hasta ahora, completar una tarea solo la marca como hecha. Esta spec convierte cada
completado en una **copa** y construye encima la motivación personal: rachas, gráficos y un
ranking entre los propios grupos del usuario. Es la primera spec de la Fase 3 y **no incluye
nada social**: los rankings entre amigos llegan con la spec 008 y necesitan las copas de esta.

Los completados ya existen y se sincronizan desde las specs 002 y 003; el esquema de la
especificación prevé el campo de puntos concedidos y esta spec crea su columna. La regla de oro de la especificación: **la copa la decide el
servidor** (para que no se pueda inflar a mano) y por eso, sin conexión, la app solo puede
mostrarla como provisional hasta sincronizar.

La Fase 1 y la 2 aún no están desplegadas: esta spec se puede planificar e implementar en
local, y se prueba mejor cuando ya hay uso real.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Ganar copas al completar tareas (Priority: P1)

Cada ocurrencia que completo me da 1 copa. Hay un tope de 20 copas al día; pasado el tope
sigo completando y cuenta para mis estadísticas de cumplimiento, pero no suma copas.
Desmarcar una tarea me quita la copa. Lo veo en la propia lista (la tarea completada muestra
su copa) y en el total del día.

**Why this priority**: es la base de todo lo demás (rachas, gráficos y ranking salen de las
copas) y la única regla anti-abuso del producto.

**Independent Test**: completar 22 tareas en un día con una sola cuenta: el día suma 20
copas y las 2 últimas no dan copa; desmarcar una de las primeras deja 20 copas (la 21.ª pasa
a dar copa) y desmarcar de nuevo baja a 19.

**Acceptance Scenarios**:

1. **Given** un día sin copas, **When** completo una ocurrencia, **Then** el día tiene 1
   copa y la tarea la muestra.
2. **Given** un día con 20 copas, **When** completo otra ocurrencia, **Then** queda
   completada, no suma copa y se sigue contando como cumplida en las estadísticas.
3. **Given** una ocurrencia completada que dio copa, **When** la desmarco, **Then** pierde la
   copa y el total del día baja en 1 en todos mis dispositivos tras sincronizar.
4. **Given** que desmarco una ocurrencia de un día en el tope, **When** hay otra completada
   ese día sin copa por el tope, **Then** el total del día sigue siendo el menor entre
   «completadas ese día» y 20, sin depender del orden en que se hicieron.
5. **Given** que completo tareas desde el widget o la notificación (spec 006) o con la app
   cerrada, **When** se sincronizan, **Then** reciben copa con las mismas reglas que desde
   la app.
6. **Given** que completo una tarea sin conexión, **When** aún no he sincronizado, **Then** la
   app la muestra con la copa como provisional («pendiente de confirmar») y, al sincronizar,
   se corrige al valor que decide el servidor.
7. **Given** que completo la misma ocurrencia en dos dispositivos, **Then** solo hay una
   copa.

---

### User Story 2 - Rachas (Priority: P1)

Un día mantiene la racha si consigo al menos mi meta diaria de copas (por defecto 1). Veo mi
racha actual y mi máxima, y puedo cambiar mi meta diaria. Si un día termina sin llegar a la
meta, la racha vuelve a 0.

**Why this priority**: es el incentivo diario más fuerte y es lógica crítica (zonas horarias,
medianoche y desmarcados), así que conviene fijarla pronto.

**Independent Test**: con meta 1, completar al menos una tarea tres días seguidos da racha
actual 3 y máxima 3; saltar un día la deja en 0 y la máxima sigue en 3.

**Acceptance Scenarios**:

1. **Given** racha actual 3 y hoy sin copas, **When** abro la app, **Then** sigue en 3 (el día
   no ha terminado) y se rompe solo si el día termina sin llegar a la meta.
2. **Given** racha actual 3, **When** consigo la meta de hoy, **Then** pasa a 4 y la máxima
   se actualiza si la supera.
3. **Given** que hoy llegué a la meta, **When** desmarco tareas y bajo de la meta, **Then**
   hoy deja de contar para la racha.
4. **Given** una meta diaria de 3 copas, **When** consigo 2 en un día, **Then** ese día
   rompe la racha.
5. **Given** que cambio mi meta diaria, **Then** el cambio rige desde el día siguiente y los
   días ya cerrados no se reevalúan.
6. **Given** que mi zona horaria es Europe/Madrid, **When** completo a las 23:59 y a las
   00:01, **Then** cada completado cuenta para su día local, también en el cambio de hora.

---

### User Story 3 - Gráficos de copas (Priority: P2)

En mi perfil veo mis copas totales y por grupo, mi racha actual y máxima, y gráficos de
copas por día (vista mensual) y por mes (vista anual), con semanas y meses como agrupación
intermedia. Puedo verlos de todas mis tareas o de un grupo concreto.

**Why this priority**: da sentido a la acumulación, pero no hace falta para ganar copas ni
mantener la racha.

**Independent Test**: con copas repartidas en tres grupos durante varios meses, el gráfico
mensual muestra las copas de cada día, el anual las de cada mes, y filtrar por un grupo deja
solo sus copas; la suma de los grupos más «sin grupo» coincide con el total global.

**Acceptance Scenarios**:

1. **Given** copas en varios días, **When** abro la vista mensual, **Then** veo las copas de
   cada día de ese mes y puedo cambiar de mes.
2. **Given** copas en varios meses, **When** abro la vista anual, **Then** veo las copas de
   cada mes y puedo cambiar de año.
3. **Given** que elijo un grupo, **Then** los gráficos y totales solo cuentan sus copas.
4. **Given** que una tarea cambia de grupo, **Then** sus copas pasadas pasan al grupo nuevo.
5. **Given** que no tengo conexión, **Then** veo las estadísticas con los datos ya
   sincronizados, con las copas provisionales marcadas como tales.
6. **Given** un usuario sin ninguna copa, **Then** ve un estado vacío que explica cómo
   conseguirlas, no gráficos en blanco.

---

### User Story 4 - Ranking de mis grupos (Priority: P3)

Veo mis grupos ordenados por las copas que han dado, en histórico y por periodo (semana,
mes y año), para saber en qué área estoy poniendo más esfuerzo. Es un ranking solo personal:
no hay ranking de grupos entre amigos.

**Why this priority**: es la capa más prescindible; las copas y las rachas ya aportan valor
sin ella.

**Independent Test**: con copas repartidas entre cuatro grupos, el ranking los ordena de más
a menos copas y cambia al elegir otro periodo.

**Acceptance Scenarios**:

1. **Given** copas en varios grupos, **When** abro el ranking histórico, **Then** los grupos
   salen ordenados por copas, con su nombre y color.
2. **Given** que elijo semana, mes o año, **Then** solo cuentan las copas de ese periodo y
   los grupos sin copas salen al final o no salen.
3. **Given** copas de tareas sin grupo, **Then** aparecen como «Sin grupo».

---

### Edge Cases

- Completar una ocurrencia de un día pasado (olvidé marcarla ayer): la copa cuenta para el
  **día en que se completa**, no para el de la ocurrencia, y no repara una racha rota.
- Completar sin conexión y sincronizar días después: la copa cuenta para el día local en que
  se completó, no para el de la sincronización.
- Completar el mismo día en dos dispositivos que alcanzan el tope a la vez: el total del día
  nunca supera 20.
- Desmarcar y volver a marcar la misma ocurrencia: una sola copa, sin duplicar ni perderla.
- Un día en el tope con una tarea desmarcada: se recalcula el día, no hay orden «de llegada»
  que dependa de qué dispositivo sincronizó antes.
- Borrar una tarea ya completada: sus copas ya ganadas se conservan en el total, en los
  gráficos globales y en «Sin grupo».
- Borrar un grupo: sus copas pasan a «Sin grupo» (las tareas quedan sin grupo).
- Cambio de zona horaria del perfil: los días ya cerrados no se reasignan; los nuevos
  completados usan la zona vigente.
- Cambio de hora (primavera/otoño): un día de 23 o 25 horas sigue siendo un solo día.
- Completar una tarea con hora futura o fecha futura: cuenta como cualquier otra, con
  `completed_at` nunca posterior al momento actual del servidor.
- Sesión caducada en el móvil: las copas provisionales se conservan y se confirman al
  volver a iniciar sesión.
- Datos de uso previos a esta spec (completados anteriores): reciben copas con las mismas
  reglas, sin que nadie tenga que repetir nada.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Cada ocurrencia completada MUST dar 1 copa, incluidas las tareas creadas ese
  mismo día.
- **FR-002**: El número de copas de un día MUST ser el menor entre las ocurrencias
  completadas ese día y el tope diario (20 por defecto, configurable en el servidor),
  independientemente del orden y del dispositivo.
- **FR-003**: La copa MUST decidirla el servidor al completar; el cliente no puede fijarla
  ni aumentarla. Sin conexión, la app MUST mostrarla como provisional y corregirla al
  sincronizar.
- **FR-004**: Desmarcar una ocurrencia MUST quitar su copa; volver a marcarla, devolverla
  respetando el tope.
- **FR-005**: Las ocurrencias completadas por encima del tope MUST seguir contando en las
  estadísticas de cumplimiento, sin sumar copas.
- **FR-006**: Completar desde la app, el widget, la notificación o el trabajo en segundo
  plano MUST aplicar exactamente las mismas reglas.
- **FR-007**: Un día MUST fijarse en la zona horaria del perfil del usuario vigente al
  completar y no reasignarse después.
- **FR-008**: Un día MUST mantener la racha si suma al menos la meta diaria (1 por defecto).
  Un día cerrado sin llegar a la meta MUST poner la racha en 0; el día en curso no la rompe.
- **FR-009**: La app MUST mostrar la racha actual y la máxima, y la máxima MUST ser
  coherente con el historial de copas tras cualquier desmarcado.
- **FR-010**: El usuario MUST poder cambiar su meta diaria (de 1 hasta el tope); el cambio
  MUST regir desde el día siguiente y no reevaluar los días cerrados.
- **FR-011**: El perfil MUST mostrar copas totales, copas por grupo, racha actual y máxima.
- **FR-012**: La app MUST ofrecer gráficos de copas por día en vista mensual y por mes en
  vista anual, con totales por semana y por mes, globales o filtrados por un grupo.
- **FR-013**: La app MUST mostrar el ranking de los grupos del usuario por copas, en
  histórico y por semana, mes y año, incluyendo «Sin grupo» cuando proceda.
- **FR-014**: Las copas de una tarea MUST ir con su grupo actual: si cambia de grupo, sus
  copas pasadas pasan al nuevo.
- **FR-015**: Las estadísticas MUST poder verse sin conexión con los datos ya
  sincronizados, y las copas provisionales MUST distinguirse de las confirmadas.
- **FR-016**: Toda esta información MUST ser privada del usuario: ningún dato de copas o
  rachas sale de su cuenta en esta spec.
- **FR-017**: Los completados anteriores a esta spec MUST recibir copas con las mismas
  reglas al desplegarla, sin acción del usuario.
- **FR-018**: Todo texto nuevo MUST estar en español y las pantallas MUST seguir los
  componentes, colores y accesibilidad de la spec 005 (sin romper a 360 dp con la letra al
  130 %).

### Key Entities

- **Copa**: reconocimiento por una ocurrencia completada; vale 1 y pertenece al día local
  en que se completó. La concede el servidor y puede ser provisional hasta sincronizar.
- **Día de copas**: total de copas de un día local del usuario (entre 0 y el tope).
- **Racha**: número de días consecutivos que alcanzan la meta; el usuario tiene la actual y
  la máxima.
- **Meta diaria**: copas mínimas para mantener la racha; ajuste del usuario (1 por
  defecto).
- **Estadísticas**: vistas de totales, por grupo y por periodo derivadas de las copas; el
  ranking de grupos es una de ellas.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: En el 100 % de los escenarios de prueba (varios dispositivos, sin conexión,
  desmarcados y tope), el total de copas de un día es el menor entre las completadas ese día
  y el tope.
- **SC-002**: Tras completar o desmarcar, el total del día y la racha se corrigen en todos
  los dispositivos del usuario en cuanto sincronizan, sin acción manual.
- **SC-003**: La racha actual y la máxima coinciden con el recuento manual de días en el
  100 % de los casos de zona horaria, medianoche y cambio de hora de las pruebas.
- **SC-004**: La pantalla de estadísticas se muestra en menos de 1 segundo con tres años de
  uso intensivo (20 copas al día) y sin conexión.
- **SC-005**: Un usuario puede ver sus copas del mes y cambiar entre global y un grupo en
  menos de 3 toques desde el perfil.
- **SC-006**: Con la meta y el tope por defecto, intentar inflar las copas (completar más
  de 20 el mismo día, o marcar y desmarcar en bucle) nunca produce más de 20 copas en un
  día.

## Assumptions

- La copa pertenece al **día de completar**, no al de la ocurrencia; así completar tareas
  atrasadas suma copas hoy pero no repara rachas pasadas.
- El tope (20) y la meta por defecto (1) son los de la especificación (decididos el
  2026-11-24); el tope lo configura el servidor, no el usuario.
- La semana empieza en lunes, como el calendario de la app.
- «Por periodo» del ranking significa semana, mes y año en curso, además del histórico.
- Las copas de tareas borradas se conservan; las de grupos borrados pasan a «Sin grupo».
- El Director comprobará cómo interactúan las copas con la purga de completados y con el
  borrado de tareas en la sincronización, para que no se pierdan copas válidas.
- Las estadísticas viven en el perfil, junto al resto del perfil, y no añaden una pestaña.
- Fuera de alcance: rankings entre amigos, timeline y todo lo social (spec 008), notificar
  copas o rachas, logros o insignias, y el asistente.
- Los mockups del MVP no cubren esta pantalla: sigue el estilo de la spec 005.
- **Decisiones de Manuel (2026-12-16)**: la zona de un completado hecho sin conexión es la vigente
  cuando el servidor lo recibe (FR-007); «Completadas» se muestra junto a las copas como estadística
  de cumplimiento (FR-005); en la vista mensual las semanas de los bordes son parciales (solo suman
  los días del mes); cambiar la meta diaria exige conexión; «N copas» en la cabecera de la lista del
  día son las ganadas ese día (por día de completar); se acepta que `completed_at` lo ponga el reloj
  del dispositivo (quien lo manipule puede llevar copas a días pasados; el único freno es el tope
  diario), a revisar en la 008 cuando haya rankings entre amigos.
- **Implementación (T014)**: el ranking de grupos (`statsRankingProvider`) no aplica el filtro de
  grupo de la pantalla de estadísticas, porque un ranking con un solo grupo no tiene sentido.
