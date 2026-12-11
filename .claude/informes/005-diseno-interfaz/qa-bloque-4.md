# QA 005-diseno-interfaz · bloque 4 · 2026-12-11

**Resultado:** PASS

Alcance: T016 a T019 (commits `c03c96d`, `bd3f81a`, `a6fee7c` y `c9bb3b6`), con las diferencias
16 a 27 de `diferencias.md` y las condiciones abiertas del bloque 3 que afectan al Cuadrante.
Tests, análisis y goldens en verde, FR-026 respetado y los cuatro criterios de US3 cubiertos. La
casilla sin marcar (48 dp a 360 dp) es de FR-025, que no es criterio de este bloque (`tasks.md`:
FR-013, FR-014, US3 y SC-004); su guardia es T031 y queda como condición. Seis
hallazgos leves; ninguno grave, medio ni repetido.

## Tests ejecutados

- `flutter analyze` (apps/app): **sin incidencias** ("No issues found!").
- `flutter test --exclude-tags golden` (Windows, batería completa de la app): **1122 aprobados,
  0 fallidos** (1068 al cerrar el bloque 3).
- `scripts/goldens.sh --check` (Docker, Flutter 3.50.1): **22 aprobados, 0 fallidos** (los 18
  anteriores y 4 nuevos: día claro y oscuro, semana compacta y semana amplia). Sin ficheros
  modificados después. Revisadas a ojo las cuatro referencias nuevas frente a las láminas 8 y 13.
- `pnpm typecheck`: **sin errores** (apps/api y packages/contrato).
- Pruebas propias de QA, en `test/qa_tmp/` (sin commitear y borradas después):
  - Cuadrante Día y Semana a 360 y 1280 dp con la letra al 130 %: sin excepciones ni desbordes.
    Se cortan con "…" las tarjetas de la bandeja a 360 dp (hallazgo 4) y, en la semana amplia,
    los títulos y horarios de los bloques (lo pide R11).
  - `textContrastGuideline` en claro y oscuro, Día y Semana, a 360 y 1280 dp: **las 8 pasan**.
  - `androidTapTargetGuideline` y `labeledTapTargetGuideline` en las mismas cuatro vistas:
    **fallan** por la cabecera de días a 360 dp (hallazgo 1, nuevo), por los bloques de 32 dp
    (PU-25, aceptado en la 004) y por el fondo del eje sin etiqueta (hallazgo 5, viene de la 004).
  - Teclado en la semana amplia: el tabulador recorre los bloques de los siete días y llega a la
    tarjeta "Repasar TypeScript" de la bandeja a las 13 pulsaciones; Intro abre "Elige el día" (la
    alternativa sin arrastre).
- CI del PR: **no comprobable** (rama sin subir). Queda como condición.

## FR-026 y alcance

- `git diff main --stat -- packages/contrato apps/api apps/app/lib/data/local apps/app/lib/data/generated apps/app/lib/domain/occurrences apps/app/lib/sync/sync_engine.dart apps/app/lib/sync/sync_scheduler.dart`:
  **vacío**. `main` local coincide con `origin/main`.
- `task_actions.dart` y `edit_scope_dialog.dart` cambian en T018, pero solo se les añade un
  parámetro opcional (`fecha:`/`dia:` y `sinSiguientes`). Los caminos de escritura son los de
  siempre (`repo.moveOnly`, `repo.update` y `repo.splitFrom`), que avisan a la cola con
  `onLocalChange`. No hay escrituras nuevas en el repositorio ni en la sincronización (ver la
  desviación 3).
- Commits: ninguno lleva `Co-Authored-By` ni líneas de atribución; `.claude/settings.json` no está
  en ningún commit del bloque. No hay secretos en el diff.

## Criterios de aceptación

- [x] **T016 / R11 (tests primero)**: `week_layout_test.dart` con 18 casos: semana que cruza mes y
  año empezando en lunes; 23:00 con 120 min el domingo (sale el domingo y no el lunes siguiente) y
  el sábado (sábado y domingo); 31-12 23:00 en la semana que cruza el año; lo que empezó el domingo
  anterior sale el lunes; solapes por día y "+N"; marcas; sin hora fuera del eje; 28-3-2027 (cambio
  de hora) con los mismos minutos de reloj; `dayFromDx` en los bordes, negativo, más allá del 7.º
  día, NaN, infinito y ancho 0. `layoutWeek` reutiliza `sliceForDay` y `layoutColumns` sin cambiar
  su API. Código y test van en el mismo commit, igual que en los bloques anteriores; el orden no se
  puede comprobar con Git.
- [x] **Una sola consulta al motor por semana y reparto fuera de `build`**: `weekDataProvider`
  calcula `layoutWeek` una vez por semana o por cambio de datos. El test con
  `_RepoQueMideRangos` cuenta un único rango semanal (lunes a domingo) al pasar de semana; aparte
  solo se pide el día elegido para la bandeja.
- [x] **US3 escenario 1 / T017 (lámina 8)**: Día por defecto, periodo "Miércoles, 9 de diciembre"
  con flechas, "SIN HORA · N", tarjetas con barra, `GroupChip` y asa, bloques con barra lateral y
  fondo suave, completadas tachadas, solapes lado a lado, marcas con "Título · HH:MM" y línea de
  ahora roja (tests y golden comparado con la lámina).
- [x] **US3 escenario 2 / T018 (láminas 8 y 13)**: siete días de lunes a domingo, hoy resaltado
  con la columna sombreada; en compacto solo el icono del grupo y en amplio título y horario con
  "…"; 23:00-01:00 sale en los dos días. Hay tests y goldens compacto y amplio, que coinciden con
  las láminas salvo las diferencias anotadas y el hallazgo 6.
- [x] **US3 escenario 3 / FR-014 / T019**: a 1280 dp la bandeja "Sin hora" queda a la izquierda,
  con título y ayuda, en Día y en Semana. Arrastrar al jueves a las 16:00 con `TestGesture` cambia
  el día y la hora, con guía de día y hora durante el arrastre. A 400 dp la bandeja va arriba en
  Día y no aparece en Semana. Con el detalle, panel lateral.
- [x] **US3 escenario 4**: las flechas mueven un día o una semana y "Hoy" vuelve al periodo actual
  (tests).
- [x] **FR-013**: el reparto por día es el mismo que en Día (`layoutColumns`) y se cambia de modo
  conservando la hora que se miraba.
- [x] **SC-003 (condición 6 del bloque 3, cerrada)**: hay un test con las pantallas reales en el
  armazón (`ramas`), que cambia el día, pasa a Semana, desplaza el Cuadrante y la lista del
  Calendario, va a Grupos y vuelve. Se conservan el día, el modo y los dos desplazamientos.
- [x] **Condiciones del bloque 3**: Roboto w600 retirado de `day_timeline.dart` (usa w500,
  diferencia 19). Tocar un bloque o una marca abre el detalle (tests). No queda ningún `Icons.*`
  en `day_screen.dart`, `day_timeline.dart`, `week_timeline.dart` ni `untimed_tray.dart`
  (`AppIcons.dragHandle` es nuevo).
- [x] **SC-006 (texto)**: el test de `coloresDeBloque` comprueba los 12 colores y "sin grupo", en
  claro y oscuro, hechas y pendientes, a 4,5:1. `textContrastGuideline` pasa en las 8 vistas. Los
  iconos de la semana compacta, no (hallazgo 2).
- [x] **FR-025 (teclado y alternativa sin arrastre)**: tocar una tarjeta (o tabulador + Intro)
  abre "Elige el día" en Semana y después el selector de hora (test y prueba de QA). Las hechas no
  se pueden arrastrar. Hay botón + en todos los anchos (diferencia 27). Quedan fuera las marcas y
  el "+N" (hallazgo 5).
- [ ] **FR-025 (48 dp) a 360 dp**: la cabecera de días de la semana mide 44 dp de ancho
  (hallazgo 1).
- [x] **SC-005 (130 % a 360 dp)**: no hay desbordes ni texto solapado. Las tarjetas de la bandeja
  cortan títulos cortos con "…" (hallazgo 4).
- [x] **SC-004**: la medida con 50 recurrentes está en T032 ("Cuadrante semana (50
  recurrentes)"), así que el aplazamiento está en el plan.
- [x] **Goldens de pantallas clave**: los cuatro nuevos llevan la etiqueta `golden` y pasan en
  Linux.

## Desviaciones declaradas por Desarrollo

1. **"Saltar esta vez" ya no está en el Cuadrante.** T017 pide expresamente que tocar un bloque
   abra el detalle "en vez de la hoja de acciones", y el detalle de la lámina 8 (una recurrente
   "De lunes a viernes") solo tiene Completar, Editar y Borrar. FR-011 habla del menú de la fila,
   que sigue en el Calendario con "Saltar esta vez" y "Deshacer". No se incumple ningún requisito
   de la 005 y está anotada (diferencia 16), pero el Cuadrante pierde una acción que tenía en la
   004. Para saltar una ocurrencia vista en la semana hay que ir al Calendario, buscar el día y
   abrir el "⋮". **Aceptable**; lo deja anotado el hallazgo 3 para que lo decida Manuel en T033.
   La corrección mínima sería un botón secundario "Saltar esta vez" en `task_detail.dart`, solo en
   recurrentes, que llame a la misma acción de `TaskActions` con su "Deshacer".
2. **Recurrente soltada en otro día: solo "Solo esta".** Es correcto. Con `otroDia`,
   `permiteSiguientes` es falso y el diálogo explica por qué. "Solo esta" llama a
   `repo.moveOnly(taskId, occurrenceDate, date: nuevoDía, startTime: …)`, que escribe una
   excepción `MOVE` con `newDate` y `newStartTime` (spec 003, FR-006) y no toca la fila de la tarea.
   Los tests lo confirman: en `assign_start_time_test` (repositorio real) hay una sola excepción
   `MOVE` de hoy al día +2 a las 16:00 y la ocurrencia de mañana sigue sin hora; en
   `week_timeline_test`, `movidos` lleva la fecha original, el destino y la hora, y `divididos`
   está vacío. La regla, las ocurrencias pasadas y las demás no cambian. "Esta y las siguientes"
   solo se ofrece si se suelta en el mismo día (test).
3. **`assignStartTime(..., fecha:)`.** En una puntual, `repo.update` con `scheduledDate` y
   `startTime` (en una recurrente, `scheduledDate` no se toca). En una recurrente, `moveOnly`. Son
   los mismos caminos que en la 004, con su validación (`TaskValidationException` con aviso) y su
   `onLocalChange` hacia la cola. La conversión de la alarma de hora fija a "0 minutos antes"
   sigue igual. No toca el motor ni la sincronización (FR-026, diff vacío). **Aceptada.**
4. **Bandeja en Semana con las sin hora del día elegido, tocar la cabecera abre Día, parte de T019
   adelantada, `montarVista` con repositorio propio y botón + en amplio.** Las cinco tienen motivo y
   están anotadas (diferencias 21, 22 y 27). Que la bandeja muestre solo el día elegido evita
   repetir siete veces una recurrente sin hora. El parámetro `repositorio` de `montarVista` es
   opcional y no cambia los tests que ya existían. El + es necesario para crear con teclado y con
   lector (FR-025). **Aceptadas.**
5. **Rendimiento de la semana con 50 recurrentes en T032.** El plan lo pone allí (`tasks.md`,
   T032). **Aceptada**, como condición.

## Hallazgos

1. **[leve]** En Semana a 360 dp, cada día de la cabecera mide 44 × 60 dp, por debajo de los
   48 dp de FR-025. Las siete columnas reparten (360 − 52) / 7 = 44 dp. A 400 dp ya llegan
   (49,7 dp). Es un atajo: al mismo día se llega con el selector Día y las flechas.
   - Pasos para reproducir: montar `DayScreen` a 360×760 en modo Semana y evaluar
     `androidTapTargetGuideline`. Falla en "lunes 7 de diciembre": tamaño 44 × 60.
   - Esperado: 48 dp como mínimo. Obtenido: 44 dp.
   - Corrige **T018**: estrechar el eje de horas en compacto (por ejemplo, 40 dp a menos de
     400 dp de ancho) o anotarlo en `diferencias.md` como excepción que tiene que aceptar
     Manuel. El guardia de T031 (360 dp y `androidTapTargetGuideline`) lo detectará.

2. **[leve]** En la semana compacta, el icono del grupo de cada bloque se pinta con el color del
   grupo sobre su propio fondo suave. En tema claro, naranja (`#EA580C`) y ámbar (`#BA7D03`)
   quedan en **2,92:1**, por debajo del 3:1 de WCAG para elementos gráficos (SC-006). Lima y verde
   rozan el límite (3,09:1). En oscuro, el mínimo es 3,53:1. El test de `coloresDeBloque` solo
   comprueba el texto (4,5:1), no el icono. El grupo también se ve en la barra lateral (3,49:1 o
   más contra la superficie) y lo lee el lector de pantalla, así que no se pierde información.
   - Pasos para reproducir: fórmula WCAG con `colorDeGrupo` y `coloresDeBloque` (alfa 0,16 sobre
     `#FFFFFF`): `#EA580C` contra `alphaBlend(#EA580C 16 %, blanco)` da 2,92:1.
   - Esperado: 3:1 o más. Obtenido: 2,92:1.
   - Corrige **T018**: oscurecer el icono en claro (por ejemplo, mezclarlo un 15-20 % con
     `onSurface`) o subir el fondo. Guardia: ampliar el test de `day_screen_test.dart` ("el texto
     de los bloques llega a 4,5:1…") para comprobar `contrasteWcag(base, fondo) >= 3` en los 12
     colores, en claro y oscuro.

3. **[leve]** "Saltar esta vez" ya no se puede hacer desde el Cuadrante (desviación 1). Sigue
   el plan (T017 y lámina 8), pero hace la acción más difícil de alcanzar que en la 004.
   - Decide **Manuel en T033**: aceptarlo así o añadir "Saltar esta vez" al detalle en
     recurrentes (`task_detail.dart`, misma acción y mismo "Deshacer"). No bloquea.

4. **[leve]** A 360 dp con la letra al 130 %, las tarjetas de la bandeja "Sin hora" (248 dp fijos)
   cortan títulos cortos: "Repasar TypeScript" y "Llamar al banco" salen con "…"
   (`didExceedMaxLines`). La tarjeta lleva además el `GroupChip` y el asa en la misma fila. La
   etiqueta semántica sí lleva el título completo. SC-005 pide que no haya texto cortado.
   - Pasos para reproducir: `DayScreen` a 360×760, `textScaleFactorTestValue = 1.3`, datos de
     `laminaTrece`, modo Día. Los `RenderParagraph` de los dos títulos tienen
     `didExceedMaxLines == true`.
   - Esperado: títulos de 15 a 20 caracteres enteros. Obtenido: cortados.
   - Corrige **T017** (o T031): dejar que el título ocupe dos líneas o que la tarjeta use el ancho
     disponible cuando solo hay una. El guardia de T031, con títulos de 80 caracteres, tiene que
     distinguir este caso de los cortes aceptados de los bloques (R11).

5. **[leve, viene de la 004]** En Día y en Semana:
   - El fondo del eje (pulsar una franja libre para crear) tiene acción de toque sin etiqueta:
     falla `labeledTapTargetGuideline`.
   - Las marcas sin duración y el "+N" usan `GestureDetector`, así que no se alcanzan con el
     tabulador. Desde el teclado no se puede abrir el detalle de una tarea sin duración, aunque sí
     desde la fila del Calendario.
   - Los bloques de 15 y 30 min miden 32 dp (PU-25, aceptado en la 004).

   El guardia de T031 fallará con todo esto, así que conviene decidirlo allí: etiqueta "Crear
   tarea a esta hora" en el fondo, `InkWell` o `FocusableActionDetector` en marcas y "+N", y
   excepción documentada de los 32 dp.

6. **[leve]** El desplazamiento inicial (R4 de la 004: una hora antes de "ahora", 09:15 a las
   10:15) hace que los goldens del día y de la semana empiecen cortando la etiqueta "09:00" y sin
   "Reunión de equipo" (la completada de las 08:45 a las 09:00), que sí sale en las láminas 8
   y 13. No está en `diferencias.md`, así que en T033 parecerá que falta.
   - Corrige **T017**: anotarlo como diferencia (o empezar el golden en las 08:00) para la
     comparación de T033.

Ningún hallazgo repite los de los bloques 1 a 3 ni los de `reglas-de-errores.md`. El del icono
(hallazgo 2) es parecido a la regla del 2026-12-10 sobre tokens de icono a 3:1, pero aquí no es un
token del tema sino la mezcla del color del grupo con su fondo, y ningún guardia lo cubría.

## Condiciones abiertas

1. **CI del PR**: en el primer push, comprobar que la app pasa en GitHub Actions con los
   **22 goldens** (heredada de los bloques 1 a 3).
2. **T031**: su guardia de accesibilidad debe incluir Cuadrante Día y Semana a 360 dp y resolver
   (corregir o documentar) los hallazgos 1, 4 y 5. Si se hace en T018, también el 2.
3. **T032**: medir la semana del Cuadrante con 50 recurrentes (desviación 5).
4. **T033**: decisión de Manuel sobre "Saltar esta vez" en el detalle (hallazgo 3) y diferencia
   del desplazamiento inicial (hallazgo 6).
5. Heredadas del bloque 3, sin cambios: "Plantillas · N" con T022, pregunta 1 de R2 a Manuel
   (alta rápida en línea) y capturas del icono de la app para T033.
