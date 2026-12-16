# Research · 007 Gamificación personal

Decisiones técnicas de la spec, con su porqué y las alternativas descartadas. Lo marcado
**(supuesto)** es una interpretación de la spec que Manuel puede cambiar; si lo cambia, el
Director ajusta las tareas afectadas. Resumen en `.claude/informes/007-gamificacion/decisiones.md`.

Punto de partida (comprobado en el código, 2026-12-15):

- `task_completions` **no** tiene `points_awarded` ni ninguna columna de la Fase 3: la 003 las
  dejó fuera a propósito (FR-014 de la 003; `apps/api/test/db/tasks-schema.test.ts` comprueba que
  no existen). Tampoco existen `users.daily_streak_goal`, `current_streak`, `longest_streak` ni
  `last_streak_date`. El "ya prevé el campo" de la spec se refiere al esquema de
  `docs/especificacion.md` §5.2, no a la base real: esta spec trae su migración.
- Las escrituras de un usuario se serializan con `sync_lock_user` (cerrojo de transacción) y cada
  `INSERT`/`UPDATE` de una tabla sincronizable pasa por `sync_touch()` (nueva `version` y
  `server_seq`). El `push` aplica cada cambio en su `SAVEPOINT` con los ganchos `normalize`,
  `validate` y `onDeleted` del registro (`apps/api/src/sync/entities.ts`).
- Completar es idempotente: id derivado (UUIDv5 de tarea y fecha) y `UNIQUE (task_id,
  occurrence_date)`. Desmarcar es borrado lógico; volver a marcar **revive** la fila (política
  `revive`) y reescribe `completed_at`. El servidor guarda `min(completedAt, now())`.
- Borrar una tarea no toca sus completados (decisión de la 003, "el historial servirá a la
  Fase 3"). En la app, las filas borradas se eliminan de la base local; los completados de una
  tarea borrada se quedan (no hay claves foráneas locales).
- La purga diaria corre dentro de la API (`apps/api/src/sync/maintenance.ts`) y borra en cascada
  (FK `task_completions → tasks ON DELETE CASCADE`) los completados de una tarea purgada.

---

## R1. Dónde y cómo se concede la copa (FR-001 a FR-004, FR-006, SC-001, SC-006)

**Decisión.** La copa vive en el propio completado: `task_completions.points_awarded SMALLINT
NOT NULL DEFAULT 0 CHECK (points_awarded IN (0, 1))`. El servidor la decide con una **regla de
reparto por día**, no "al llegar":

> Para un usuario y un día de copas `D`, se ordenan los completados **vivos** de `D` por
> `(completed_at, id)`; los `tope` primeros valen 1 y el resto 0. Los borrados valen 0.

La regla vive en **una sola función SQL** de la migración, `cups_recompute_day(user, day, cap)`,
que reescribe `points_awarded` solo en las filas cuyo valor cambia (`IS DISTINCT FROM`). La
llama el `push` tras cada escritura de un completado, en el mismo `SAVEPOINT` y bajo el cerrojo
del usuario:

- **Alta o revivir** (`upsert` aplicado): recalcula el día nuevo de la fila.
- **Desmarcar** (`delete` aplicado): recalcula el día de la fila.
- `unchanged`, `duplicate`, `gone` y `rejected` no escriben, así que no recalculan.

Tras recalcular, el servicio vuelve a leer la fila principal para que el `PushResult` lleve sus
`pointsAwarded` finales.

**Por qué.**

- Cumple FR-002 por construcción: el total del día es siempre `min(vivos, tope)` y el reparto
  solo depende de los datos (`completed_at`, `id`), no del orden de llegada ni del dispositivo.
  El escenario independiente de US1 sale tal cual: 22 completados → las 20 primeras por hora
  tienen copa; desmarcar una de ellas → la 21.ª pasa a 1 (total 20); desmarcar otra → 19 si ya
  no quedan sin copa.
- El cerrojo por usuario ya serializa todas las escrituras: dos dispositivos que llegan al tope
  a la vez no pueden superar 20 (SC-006), sin cerrojos nuevos.
- El cliente no puede fijar la copa (FR-003): `points_awarded` no está en `TaskCompletionInput`
  (Zod descarta campos desconocidos) ni en `toValues`. Un test lo vigila.
- Marcar y desmarcar en bucle no infla nada: el recálculo es una función del estado, no un
  contador.
- Una función SQL (PL/pgSQL o `LANGUAGE sql`) es PostgreSQL estándar (principio V; ya existen
  `sync_touch` y `sync_lock_user`). Es **la misma** que usa la migración de datos antiguos (R7):
  una sola fuente de la regla en el servidor.

**Propagación a los demás dispositivos.** Cuando el recálculo cambia la copa de **otro**
completado del día (un desmarcado hace que la 21.ª pase a dar copa, o un completado offline con
hora anterior desplaza a otro), ese `UPDATE` pasa por `sync_touch()`: la otra fila sube de
`version` y de `server_seq` y llega a todos los dispositivos por el `pull` normal (también al que
hizo el `push`, que siempre hace `pull` después). No hace falta un mecanismo nuevo: es una
escritura más del servidor, igual que `onDeleted` del grupo deja tareas sin grupo. El aviso FCM de
la 006 ya se dispara por el `applied` del cambio principal.

Efecto en conflictos: si un dispositivo tenía en cola un cambio sobre esa otra fila (p. ej.
desmarcarla), su `baseVersion` ya no coincide y el resultado es `conflict`, pero se aplica igual
(gana el último, como siempre). Si el `pull` trae esa fila mientras tiene cambios en cola, el
motor de la app la salta (ya lo hace con `pendingIds`) y gana el cambio local.

**Desempate y orden.** `id` se compara como en PostgreSQL (`uuid`, byte a byte), que equivale a
comparar el texto en minúsculas. La app usa la misma regla para la estimación (R5) y los casos
compartidos lo fijan (R11).

**Consecuencia aceptada.** Un completado offline que llega tarde con una hora anterior puede
"quitar" la copa a otro ya confirmado del mismo día si el día está en el tope. El total del día no
cambia; solo qué completado la lleva. Se documenta en el quickstart.

**Alternativas descartadas.**

- *Contador al llegar* (`points = 1` si el total del día < 20 al recibir): depende del orden de
  llegada y del dispositivo (contradice FR-002 y el caso límite de la spec) y un desmarcado no
  devuelve la copa a la 21.ª.
- *Solo un total por día* (tabla `cup_days` sin copa por completado): no permite que "la tarea
  completada muestre su copa" (US1) ni las copas por grupo, y la especificación pide guardarla
  en el completado.
- *Disparador de base de datos que recalcula*: escondería la regla del código de la API, haría
  que cualquier `UPDATE` (también la propia recalculación) se dispare en cascada y complicaría los
  tests. Llamarla explícitamente desde el gancho es más simple y visible.
- *Recalcular al final del lote en vez de por cambio*: ahorra consultas, pero el resultado de cada
  cambio tendría que esperar al final y rompe la regla actual de "un cambio, su SAVEPOINT". Un
  día tiene como mucho decenas de filas: el coste es despreciable.

## R2. El día de la copa y la zona horaria (FR-007, US2-6, casos límite de zona y cambio de hora)

**Decisión.** Columna nueva `task_completions.cup_date DATE NOT NULL`: el **día de copas**, fijado
por el servidor al escribir `completed_at`, como
`(completed_at AT TIME ZONE users.timezone)::date` con la zona del perfil **en el momento de
aplicar el cambio**. Se calcula en el `normalize` del completado (ya ajusta `completed_at` con el
reloj del servidor) y se escribe con `toValues`. Solo se escribe al dar de alta o revivir; un
completado vivo nunca reescribe `completed_at` (`sameContent` lo trata como `unchanged`), así que
su día no cambia nunca después.

**Por qué.**

- Fijar el día en una columna cumple "no reasignarse después" aunque luego cambie la zona del
  perfil (caso límite "días ya cerrados no se reasignan").
- `AT TIME ZONE` con un nombre IANA resuelve solo el cambio de hora: un día de 23 o 25 horas
  sigue siendo una sola fecha. 23:59 y 00:01 en Europe/Madrid caen en días distintos.
- El completado offline sincronizado días después cuenta para el día de su `completed_at`, no el
  de la sincronización.

**(supuesto) "Zona vigente al completar".** El servidor solo conoce la zona del perfil cuando
recibe el cambio. Si el usuario cambia la zona del perfil **mientras** tiene completados sin
sincronizar, esos completados usan la zona nueva. Es un caso muy raro (cambiar de zona sin red
y con completados pendientes) y la alternativa exacta pide un historial de zonas (ver abajo). Se
propone a Manuel aceptar esta lectura (decisiones.md).

**Alternativas descartadas.**

- *Día de la ocurrencia* (`occurrence_date`): la spec dice que cuenta el día de completar.
- *Calcularlo al leer* desde `completed_at` y la zona actual: un cambio de zona reasignaría días
  cerrados (contradice FR-007).
- *Que el cliente mande su día*: el cliente podría elegir el día (manipulación de rachas).
- *Historial de zonas del perfil* (`timezone_history`) para usar la zona exacta de `completed_at`:
  exacto, pero añade una tabla y lógica para un caso marginal. Si Manuel lo prefiere, es un
  cambio local a `normalize`.

## R3. Racha actual y máxima: derivada, sin caché ni proceso diario (FR-008, FR-009, SC-002, SC-003)

**Decisión.** La racha **no se guarda**: es una función pura de tres entradas

1. el total de copas de cada día (`Σ points_awarded` por `cup_date`),
2. el historial de metas diarias (R4),
3. la fecha de hoy en la zona del perfil.

Reglas:

- Un día `d` **cumple** si `total(d) ≥ meta(d)`.
- **Racha actual:** si hoy cumple, días seguidos que cumplen contando hacia atrás desde hoy; si
  no, contando desde ayer (el día en curso no rompe la racha, US2-1). Un hueco la corta.
- **Racha máxima:** la serie más larga de días seguidos que cumplen, de cualquier época, hasta hoy
  incluido. Siempre ≥ actual.
- Los días con `cup_date` posterior a hoy (posible justo tras cambiar a una zona más al oeste) no
  cuentan hasta que llegan.

La calcula **la app** con sus datos locales (funciona sin conexión, FR-015). Ningún endpoint la
devuelve en esta spec.

**Por qué.**

- Un desmarcado de cualquier día, o un completado offline que llega tarde, corrige la racha sola
  en cuanto el dispositivo sincroniza: la máxima es siempre coherente con el historial (FR-009,
  SC-002). Con una caché habría que mantenerla en cada escritura y repararla.
- **No hace falta "proceso diario":** el cierre de un día es implícito (hoy avanza en la zona del
  perfil). La purga sigue siendo el único trabajo periódico.
- Coste: tres años son ≈ 1100 días; recorrerlos es instantáneo.
- Principio VI: nadie en esta spec necesita la racha en el servidor. La 008 (rankings de amigos
  "mostrando su racha") la necesitará en TS: los casos compartidos de rachas (R11) se escriben ya
  para que la implementación TS de la 008 se pruebe contra los mismos.

**Alternativas descartadas.**

- *Caché en `users` (`current_streak`, `longest_streak`, `last_streak_date`) que actualiza el
  servidor al completar o desmarcar y corrige un proceso diario* (lo que sugiere §5.2 de la
  especificación): duplica el estado, exige un trabajo programado nuevo, la máxima es difícil de
  corregir tras un desmarcado de hace semanas, y la app la necesita sin conexión de todas formas.
  Se propone actualizar la nota de §5.2 (decisiones.md).
- *Calcularla en el servidor y bajarla*: sin conexión la racha estaría vieja justo cuando el
  usuario completa offline.

## R4. Meta diaria: historial con fecha de efecto (FR-010, US2-4, US2-5)

**Decisión.** Tabla nueva `streak_goals (user_id, effective_from DATE, goal SMALLINT)`, clave
primaria `(user_id, effective_from)`, `goal` entre 1 y 1000 en la base (el tope real lo valida la
API). La meta de un día `d` es la de la fila con mayor `effective_from ≤ d`; sin filas, 1.

- `PUT /me/gamification/streak-goal {goal}` guarda `effective_from = hoy + 1` en la zona del
  perfil (fecha del servidor), con `INSERT … ON CONFLICT (user_id, effective_from) DO UPDATE`:
  varios cambios el mismo día dejan solo el último. `goal` entre 1 y el tope (`422` si no).
- `GET /me/gamification` devuelve el tope y el historial completo. La app lo guarda en una copia
  local (como el perfil) y lo refresca al iniciar sesión, al volver a primer plano y al abrir las
  estadísticas.
- Cambiar la meta exige conexión, como cambiar el nombre o la zona (`PATCH /me`). Sin red, la app
  lo dice y no cambia nada.

**Por qué.** "Rige desde el día siguiente y los días cerrados no se reevalúan" con una racha
**derivada** (R3) exige saber qué meta tenía cada día pasado: un desmarcado de hace un mes se
evalúa con la meta de hace un mes. Un historial pequeño (una fila por día de cambio, como mucho)
lo da sin estado derivado. Hoy no cambia: el día en curso sigue con la meta con la que empezó.

**Alternativas descartadas.**

- *`users.daily_streak_goal` solo* (§5.2): o reevalúa todo el historial con la meta nueva
  (contradice FR-010) o exige congelar el resultado de cada día cerrado (otra caché).
- *Meta como entidad sincronizable*: permitiría cambiarla sin red, pero la fecha de efecto
  dependería del reloj del dispositivo y añade una entidad al protocolo para un ajuste que se
  cambia muy de vez en cuando.
- *Guardar la meta en el perfil (`User`)*: `User` viaja en login, registro y `/me`; meter el
  historial ahí lo hincha y mezcla cuenta con gamificación.

## R5. Estadísticas sin conexión y copas provisionales (FR-003, FR-015, US1-6, US3-5)

**Decisión.** Todas las estadísticas las calcula **la app** sobre su base local (drift), que ya
tiene todos los completados vivos del usuario (el `pull` los baja todos; solo se purgan los
borrados). El servidor solo decide copas y días.

- Base local versión 5: `task_completions.points_awarded INTEGER NULL` y `cup_date TEXT NULL`, con
  índice por `cup_date`. `points_awarded = NULL` significa **provisional** (el servidor aún no la
  ha visto).
- Al completar en local (app, widget, notificación o segundo plano: todos usan
  `TasksRepository.complete`), la fila se guarda con `points_awarded = NULL` y un `cup_date`
  **provisional** calculado en la app con la zona del perfil en caché. Al sincronizar, el
  resultado del `push` y el `pull` lo sustituyen por los valores del servidor.
- **Estimación**: en un día con alguna fila provisional, la app reparte con la **misma regla**
  que el servidor (R1) sobre sus filas vivas de ese día (`allocateCups`, Dart puro) y marca el día
  y esas filas como "pendiente de confirmar". Un día sin provisionales usa tal cual los
  `points_awarded` del servidor.
- La racha se calcula dos veces: solo con lo confirmado y con la estimación. Si difieren, se
  muestra la de la estimación marcada como provisional.
- **Rendimiento (SC-004):** tres años a 20 copas al día son ≈ 21 900 filas. Las agregaciones son
  `GROUP BY cup_date` (y por tarea para los grupos) sobre un índice en SQLite: milisegundos. Un
  test con 21 900 filas en una base drift en memoria fija un presupuesto (≤ 300 ms para cargar
  resumen, mes, año y ranking; el criterio es 1 s en el dispositivo) y la comprobación en el
  móvil real va en el quickstart.

**Por qué.** Es la única forma de cumplir FR-015 sin conexión y "la interfaz no espera al
servidor" (principio I). La regla de reparto en Dart solo estima: nunca se sube y el servidor la
sustituye (FR-003).

**Alternativas descartadas.**

- *Endpoint de estadísticas en el servidor*: no funciona sin conexión y duplicaría la lógica de
  grupos. La 008 tendrá su propio endpoint para amigos, con el filtro de privacidad.
- *Tabla local de totales por día mantenida a mano*: estado derivado que hay que mantener en cada
  `pull`; las consultas directas ya son rápidas.
- *Copa provisional siempre 1*: un día pasado del tope mostraría más de 20 hasta sincronizar.

## R6. Grupo de una copa (FR-014, US3-3, US3-4, US4-3, casos de borrado)

**Decisión.** El grupo **no** se copia en el completado. Se resuelve al leer:

> grupo efectivo = `tasks.group_id` si la tarea existe y no está borrada **y** el grupo existe y
> no está borrado; si no, **"Sin grupo"**.

En la app eso es un `LEFT JOIN` de `task_completions` con `tasks` y `task_groups` locales (las
borradas ya no están en la base local). Así:

- Una tarea que cambia de grupo se lleva sus copas pasadas al grupo nuevo (FR-014).
- Un grupo borrado deja sus tareas sin grupo (`onDeleted` de la 002) y sus copas en "Sin grupo".
- Una tarea borrada conserva sus copas en el total y en "Sin grupo" (caso límite de la spec),
  también si su grupo sigue vivo.
- Suma de grupos + "Sin grupo" = total global, siempre (escenario independiente de US3).

## R7. Completados anteriores a la spec (FR-017)

**Decisión.** En la **misma migración** (una transacción con el resto de migraciones pendientes):

1. `ADD COLUMN cup_date DATE` (nula), rellenarla con la zona **actual** del perfil de cada usuario
   (la única que se conoce), y `SET NOT NULL`.
2. `ADD COLUMN points_awarded SMALLINT NOT NULL DEFAULT 0` con su `CHECK`.
3. `SELECT cups_recompute_all(20)`: recorre cada `(user_id, cup_date)` y llama a
   `cups_recompute_day`. 20 es el tope por defecto; si `DAILY_CUP_CAP` es otro, el runbook dice
   cómo repetirlo.

**Repetible:** `cups_recompute_all(cap)` es idempotente (solo escribe filas cuyo valor cambia y
nunca toca `cup_date` ya fijado), así que se puede volver a ejecutar a mano
(`deploy/README.md`) sin efectos si no hay nada que cambiar. **Atómico:** todo va en la
transacción de la migración; si falla, la base queda como estaba.

Rellenar `cup_date` pasa por `sync_touch()` y sube el `server_seq` de todos los completados: los
dispositivos los vuelven a bajar con sus copas. Además la app sube `kSyncSchemaVersion` (R9), así
que cada dispositivo descarga todo de nuevo al actualizarse.

**Alternativas descartadas.**

- *Script TS aparte que se lanza tras desplegar*: no es atómico con la migración y alguien tiene
  que acordarse de lanzarlo ("sin acción del usuario").
- *Recalcular al arrancar la API*: repite trabajo en cada arranque y compite con los `push`.

## R8. Purga, borrado de tareas y borrado de grupos

**Problema encontrado.** Hoy la purga borra a los 90 días las tareas borradas y la FK
`ON DELETE CASCADE` se lleva **todos** sus completados, también los vivos. Con copas, eso borra
copas ya ganadas de tareas borradas (contradice el caso límite de la spec). Además, la cascada
puede borrar un completado **desmarcado** más reciente que la marca de purga, y un dispositivo con
el cursor entre ambos nunca se enteraría del desmarcado: se quedaría con una copa fantasma.

**Decisión.** La purga de una tarea exige que **no tenga ningún completado** (vivo o borrado):
`AND NOT EXISTS (SELECT 1 FROM task_completions c WHERE c.task_id = tasks.id)`. Se implementa como
un predicado opcional por entidad en el registro (`purgeGuard`), para no romper el recorrido
genérico. Consecuencias:

- Los completados vivos de una tarea borrada no se purgan nunca (son copas) y su tarea queda como
  fila borrada (unos cientos de bytes por tarea).
- Los completados desmarcados se purgan por su cuenta a los 90 días (valen 0 copas) y suben la
  marca de purga como cualquier otra fila; la tarea se purga en una pasada posterior, cuando ya no
  le queda ninguno. La cascada ya no borra nunca un completado.
- Borrar un grupo no cambia nada nuevo: sus tareas quedan sin grupo y sus copas en "Sin grupo".

**Alternativas descartadas.** *Archivar las copas en una tabla de totales al purgar la tarea*:
más código y otra fuente de verdad. *Quitar la cascada de la FK*: deja filas huérfanas.

## R9. Contrato, esquemas y versión del esquema de sincronización

**Sí cambian** (decisión del Director, principio VIII):

- `TaskCompletionRow` gana `pointsAwarded` (entero 0 o 1) y `cupDate` (fecha), obligatorios.
  `TaskCompletionInput` **no** cambia.
- Rutas nuevas `GET /me/gamification` y `PUT /me/gamification/streak-goal` (`contracts/api.md`).
- `pnpm contrato` regenera `packages/contrato/openapi.json` y `dart run swagger_parser` los
  modelos de `apps/app/lib/data/generated/`.
- Servidor: migración `0006_*` (columnas, índice, tabla `streak_goals`, funciones y relleno).
- App: base drift versión 5 y `kSyncSchemaVersion` de 3 a 4 (borra las filas sin cambios
  pendientes y descarga todo con los campos nuevos, el mecanismo de siempre).
- Configuración: `DAILY_CUP_CAP` (entero 1..1000, por defecto 20), en `.env.example` y
  `deploy/README.md`. Cambiarlo no recalcula días ya escritos; solo los días que se vuelvan a
  tocar o un `cups_recompute_all` manual.

**Orden de despliegue:** API antes que la app (como en la 006): una app nueva contra una API vieja
no encontraría `pointsAwarded` en el `pull`.

## R10. Widget y notificación (spec 006)

**Decisión: sin cambios** en la instantánea, el widget ni la notificación. Completar desde ellos
termina en `TasksRepository.complete` en el aislado de `workmanager` (`widget_actions.dart`), que
guarda el completado provisional como desde la app y lo sube con el mismo `push` (FR-006). El
widget no muestra copas (no lo pide la spec). Un test comprueba que la acción del widget deja un
completado provisional con `cup_date`.

## R11. Tests primero y casos compartidos (principios VII, VIII y IX)

- **`packages/contrato/casos/copas.json`**: reparto y día de copas. Cada caso: `zona`, `tope`,
  lista de completados (`id`, `completedAt` en UTC, `deleted`) y `esperado` (`cupDate` y
  `pointsAwarded` de cada id). Categorías: tope (22 → 20), desmarcar en el tope, volver a marcar,
  empate de hora (desempate por id), medianoche en Europe/Madrid (23:59 y 00:01), día de 23 h y de
  25 h, zona con media hora (Asia/Kolkata), completados de varios días. Lo leen: la API
  (`apps/api/test/cups/`, contra `cups_recompute_day` en PostgreSQL y contra el `push`) y la app
  (`apps/app/test/domain/cups/`, contra `localCupDate` y `allocateCups`).
- **`packages/contrato/casos/rachas.json`**: totales por día, historial de metas, hoy y `esperado`
  (`current`, `longest`). Categorías: tres días seguidos, hueco, hoy sin copas (no rompe), hoy
  alcanza la meta, meta 3 con 2, cambio de meta con efecto al día siguiente, desmarcado que rompe
  un día cerrado, días futuros ignorados, cruce de año y de mes, febrero bisiesto. Lo lee la app
  ahora y la API en la 008.
- Cada fichero lleva su test de forma en la API (como `casos.test.ts` de ocurrencias).
- **Guardias** (se anotan en `.claude/informes/reglas-de-errores.md`): el cliente no puede fijar
  la copa (test del `push` con `pointsAwarded` en la entrada); el total de un día nunca supera el
  tope (test de concurrencia con dos `push` simultáneos); la purga no borra copas (test de
  mantenimiento); `tasks-schema.test.ts` deja de exigir que no exista `points_awarded` y pasa a
  exigir su `CHECK`.

## R12. Pantallas (FR-011 a FR-013, FR-018, SC-005)

**Decisión.**

- **Perfil** (`/perfil`): tarjeta nueva "Tus copas" justo debajo de la cabecera, en compacto y
  medio (una columna) y en amplio (columna izquierda, tras la cabecera): copas totales, racha
  actual, racha máxima y completadas, y el botón "Ver estadísticas". Si hay algo provisional,
  aviso discreto "Pendiente de confirmar".
- **Estadísticas** (`/perfil/estadisticas`, ruta hija con flecha atrás, dentro de la pestaña
  Perfil): abre en **vista mensual del mes en curso y global**. Arriba, filtro de grupo (fila de
  chips: Todos, cada grupo con su color y "Sin grupo") y selector Mes / Año
  (`SegmentedButton`). Debajo, el gráfico de barras con navegación de periodo (anterior y
  siguiente), los totales por semana (vista mensual) y del periodo, y la sección "Ranking de mis
  grupos" con selector Semana / Mes / Año / Siempre. La meta diaria se cambia desde la tarjeta de
  racha de esta pantalla (diálogo con valores de 1 al tope y el texto "Se aplica desde mañana").
  SC-005: Perfil → "Ver estadísticas" (1 toque) → chip del grupo (2 toques).
- **Diseño adaptable:** compacto, una columna con tarjetas; medio, una columna de ancho máximo
  720 dp; amplio (≥ 1100 dp), dos columnas: gráfico y semanas a la izquierda; racha, meta y
  ranking a la derecha.
- **Lista del día**: la fila de una tarea completada muestra su copa (icono de trofeo relleno si
  está confirmada; contorno y texto "pendiente" si es provisional; nada si quedó por encima del
  tope, con "Sin copa: tope diario" en la ficha). La cabecera de la lista del día del Calendario
  muestra "N copas" ganadas ese día (las de su `cup_date`).
- **Gráficos sin dependencias:** barras hechas con widgets (`Row` de `FractionallySizedBox` dentro
  de `Semantics`), sin paquete de gráficos. Las barras provisionales se pintan con el color del
  grupo o el primario al 50 % y una leyenda. Coste 0 € y nada que mantener.
- **Componentes de la 005:** `TopBar`, `SectionHeader`, `EmptyState` (usuario sin copas: "Completa
  tareas para ganar copas. Cada tarea completada vale una copa, hasta 20 al día."), `GroupChip`,
  `AppNotice` (aviso de provisional y de error al cambiar la meta sin red) y `AppIcons` (añadir
  `trophy` y `streak`, Material Symbols Rounded `emoji_events` y `local_fire_department`).
- **Semanas:** de lunes a domingo. En la vista mensual, cada semana suma solo sus días **dentro del
  mes** (la primera y la última pueden ser parciales, con su rango "1–7 dic"), para que la suma de
  semanas sea el total del mes **(supuesto)**.
- **"Estadísticas de cumplimiento" (FR-005)** **(supuesto):** hoy no existen. Se muestran como
  "Completadas" (número de completados vivos) en la tarjeta del Perfil y en el detalle de cada
  periodo, junto a las copas; así las completadas por encima del tope cuentan aunque no den copa.

**Alternativas descartadas.** *`fl_chart`* (MIT, gratis): suma una dependencia para barras
simples y complica los golden tests con animaciones. *Pestaña nueva*: la spec la descarta.

## R13. Riesgos aceptados

- **Reloj del cliente:** `completed_at` lo pone el cliente (acotado a `now()` por arriba). Un
  usuario que adelanta y atrasa el reloj puede repartir completados en días pasados y reparar una
  racha. La única regla antiabuso de la especificación es el tope por día, que se mantiene. No se
  añade otra (principio VI); la 008 puede revisarlo cuando haya rankings entre amigos.
- **Tope configurable:** cambiar `DAILY_CUP_CAP` no reescribe días pasados salvo con
  `cups_recompute_all`.
