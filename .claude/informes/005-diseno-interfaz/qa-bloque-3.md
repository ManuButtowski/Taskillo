# QA 005-diseno-interfaz · bloque 3 · 2026-12-10

**Resultado:** FAIL

Alcance: T010 a T015 (commits 775f6bc, 09a9cf0, 314050a, 1dc788a, 2365af1 y 4fa1d68 en la rama
`005-diseno-interfaz`, sin subir). Criterios: los de cada tarea en `tasks.md`; US1, US2 (escenarios
1 a 3), FR-005, FR-007 a FR-011, FR-025, FR-026, SC-002, SC-003, SC-005 y SC-006; research R2, R4,
R8, R12, R13 y R16; `data-model.md`; tabla de rutas de `contracts/README.md`; láminas 6, 8, 10, 11
y 12.

Motivo del FAIL: US2 escenario 3 / FR-011. Los avisos "Ocurrencia saltada." y "Tarea borrada." con
"Deshacer" no se cierran a los 6 s: se quedan en pantalla hasta que otro aviso los sustituye, y en el
borrado el botón "Deshacer" sigue visible cuando ya no sirve (hallazgo 1). Lo demás del bloque está
bien: tests, análisis y goldens en verde, FR-026 respetado y las condiciones abiertas del bloque 2
cerradas o encaminadas.

## Tests ejecutados

- `flutter analyze` (apps/app): **sin incidencias** ("No issues found!").
- `flutter test --exclude-tags golden` (Windows, batería completa de la app): **1054 aprobados,
  0 fallidos** (1005 al cerrar el bloque 2).
- `scripts/goldens.sh --check` (Docker, Flutter 3.50.1): **18 aprobados, 0 fallidos** (los 8
  anteriores y los 10 nuevos: filas claro y oscuro, semana y mes claro y oscuro, hoja de detalle
  claro y oscuro, amplio y Sin fecha). Sin ficheros modificados después.
- `pnpm typecheck`: **sin errores** (apps/api y packages/contrato).
- Pruebas propias de QA, sin commitear y borradas después:
  - Duración de los avisos con "Deshacer" (hallazgo 1): a los 10 s los dos avisos siguen visibles.
  - `androidTapTargetGuideline`, `labeledTapTargetGuideline` y `textContrastGuideline` en
    Calendario y con el detalle abierto, a 360 y 1280 dp, en claro y oscuro: **las 24 pasan**.
  - Letra al 130 % a 360 dp con la hoja de detalle abierta y en Sin fecha: sin desbordes; tocar una
    fila de Sin fecha abre su detalle.
  - Orden de tabulación con el detalle abierto a 400, 800 y 1280 dp (hallazgo 2).
- CI del PR: **no comprobable** (rama sin subir). Queda como condición.

## FR-026 y alcance

- `git diff main --stat -- packages/contrato apps/api apps/app/lib/data/local apps/app/lib/data/generated apps/app/lib/domain/occurrences apps/app/lib/sync/sync_engine.dart apps/app/lib/sync/sync_scheduler.dart`:
  **vacío**. `main` local coincide con `origin/main` (`6d9952f`).
- `nextOccurrence` llama a `occurrences(...)` del motor con `RangeMode.belongs` y un rango
  `[hoy, hoy + 400]`, sin tocarlo. Comprobado en el motor: las `MOVE` se buscan por la fecha original
  aunque quede fuera del rango (una ocurrencia pasada movida al futuro sí sale) y el resultado va
  ordenado por fecha efectiva, así que `first` es la próxima.
- `task_actions.dart` y `pending_deletions.dart` sin cambios (`git diff main`, vacío).
- Commits: ninguno lleva `Co-Authored-By` ni líneas de atribución; `.claude/settings.json` no está
  en ningún commit del bloque. Sin secretos en el diff.

## Criterios de aceptación

- [x] **T010 / R12** (tests primero): `rule_text.dart` es puro (sin Flutter). Los tests cubren todo
  lo que pide la tarea: diaria, L-V, L-X-V, solo sábado, fin de semana, días desordenados, los siete
  días, mensual 31 con nota y 15 sin ella, notas de 29 y 30, próxima hoy, mañana, en el mes y en otro
  mes, mañana en otro mes y año (31-12 a 1-1), `SKIP` hoy, `MOVE`, "Hasta" pasado, regla que empieza
  en el futuro, día 31 en febrero (28 y 29 en bisiesto) y puntual con fecha futura, pasada y sin
  fecha. Faltan algunos casos límite (hallazgo 4).
- [x] **T011 / FR-009 / US2 escenario 1**: casilla, título, horario en los formatos "09:00 – 11:00",
  "11:15", "Sin hora" y cruce de medianoche, `GroupChip`, "Sin grupo", iconos de repetición y alarma
  con etiqueta, completada tachada y atenuada. Golden de filas comparado con las láminas 6 y 10:
  coincide.
- [x] **T011 / FR-021 ("Sin subir")**: lee `pendingTaskIdsProvider` y pinta el texto en
  `warningText`, con `meetsGuideline(textContrastGuideline)` en claro y oscuro (condición 4 del
  bloque 2, **cerrada**). Sobre la fila elegida (`primaryContainer`) se calculó el contraste:
  5,22:1 en claro y 6,65:1 en oscuro.
- [x] **T011 / FR-011 (menú)**: Editar, "Saltar esta vez" solo en recurrentes y Borrar en rojo;
  mantener pulsada la fila abre el mismo menú. Borrar no escribe hasta los 6 s y "Deshacer" dentro de
  ese plazo no borra nada (tests).
- [ ] **US2 escenario 3 / FR-011 ("durante 6 s")**: los avisos no se cierran a los 6 s. Ver
  hallazgo 1.
- [x] **T011 / SC-005**: letra al 130 % a 360 dp sin cortar el horario, la etiqueta ni "Sin subir"
  (test con `didExceedMaxLines` y límites del rectángulo). Los iconos bajan de línea (diferencia 3).
- [x] **T012 / US1 escenario 1 / FR-005 / R2**: abre en Semana con hoy elegido y su lista
  (`calendarModeProvider` empieza en `week`; `calendarSelectedDayProvider` con `null` sigue a hoy).
  Cabecera "HOY · MIÉRCOLES 9 DE DICIEMBRE" en el golden.
- [x] **US1 escenario 2 / FR-008**: tocar otro día cambia la lista; un día vacío muestra "Día libre"
  con el texto de la lámina.
- [x] **US1 escenario 3**: Mes, Semana y Hoy (test). Las flechas mueven semana o mes; el periodo
  cuando la semana cruza de mes o de año sigue la diferencia 5.
- [x] **US1 escenario 4 / condición 3 del bloque 2**: los atajos "Plantillas" y "Sin fecha · N"
  abren sus pantallas con flecha atrás. Hay un caso con el **router real** en
  `router_rutas_test.dart` (pestaña 0 marcada, flecha atrás vuelve a Calendario). **Cerrada.**
- [x] **FR-007**: tira de semana o mes con un punto si hay tareas, hoy con anillo y el día elegido
  relleno (goldens de semana y mes, claro y oscuro, comparados con la lámina 6). La tira es un solo
  grupo de foco y se maneja con las flechas.
- [x] **SC-002**: completar con un toque (y en menos de 100 ms en el test) y abrir el detalle con un
  toque en la fila.
- [x] **SC-003 (Calendario)**: test con el armazón real (`montarVista` con `ramas`): modo, periodo y
  día se conservan al ir a Grupos y volver. El desplazamiento no se prueba, y Cuadrante queda para el
  bloque 4 (hallazgo 4 del bloque 2, **cerrado a medias**).
- [x] **T012**: lo que cubrían `today_screen_test`, `calendar_week_test` y `calendar_to_day_test`
  sigue cubierto en `calendar_screen_test.dart`: orden por hora con las "sin hora" al final,
  completadas en su sitio, completar con un toque sin red y desmarcar, medianoche con la app
  abierta, "empezó ayer" y "termina al día siguiente", recurrentes (saltar con "Deshacer", movida con
  su hora nueva, Editar con "¿Qué quieres editar?", cancelar el diálogo, borrar una recurrente),
  actualizarse cuando llegan cambios y "+" con el día elegido.
- [x] **T013 / FR-010 / US2 escenario 2 / R4**: hoja en compacto, panel a 800 dp, columna fija a
  1280 dp; contenido con grupo, título, fecha completa, "09:00 – 11:00 (2 h)", regla, "Desde el
  01/03/2027, sin fin", "15 minutos antes (08:45)" y notas; Completar o Desmarcar, Editar (que pasa
  por "¿Qué quieres editar?" en recurrentes) y Borrar con "Deshacer". El velo, el arrastre largo, la
  X y el botón atrás cierran la hoja; un arrastre corto no. Una tarea borrada por sincronización
  limpia la selección. Golden de la hoja comparado con la lámina 8: coincide (salvo las diferencias
  8 y 9).
- [x] **Caso límite: cruzar 600 dp con el detalle abierto**: test que pasa de 400 a 800, a 1280 y
  vuelve a 400 dp con la misma tarea en hoja, panel, columna y otra vez hoja.
- [x] **T014 / FR-007 (amplio)**: tres columnas a 1280 dp, recuento "N tareas · N hechas", "Nueva
  tarea", fila elegida resaltada y detalle fijo; a 900 dp, una columna con raíl y panel lateral; a
  400 dp, compacto con hoja. Golden amplio comparado con la lámina 12. El atajo de Plantillas sale
  sin número (diferencia 11, condición 3).
- [x] **T015 / FR-005**: Sin fecha en la rama de Calendario con flecha atrás, texto de ayuda,
  `GroupChip` o "Sin grupo", botón "Dar fecha a «título»" por fila, y tocar la fila abre el detalle
  (estado propio `DetailDestination.undated`). Golden comparado con la lámina 6: coincide, con el
  "⋮" de más (diferencia 14).
- [x] **FR-025 (48 dp, etiquetas, contraste)**: con las guías de Flutter en claro y oscuro, a 360 y
  1280 dp, con y sin detalle (pruebas de QA): todo pasa. Tema con `MaterialTapTargetSize.padded` y
  `VisualDensity.standard`, también en Windows.
- [x] **FR-025 (teclado)**: todo se alcanza con el tabulador, la tira se maneja con las flechas y
  el "⋮" de cada fila abre el menú. En compacto, la hoja no recibe el foco al abrirse (hallazgo 2).
- [x] **Sin `Icons.*` en lo rediseñado**: `calendar_screen.dart`, `week_strip.dart`,
  `undated_screen.dart`, `task_tile.dart`, `task_detail.dart` y `rule_text.dart` usan `AppIcons` o
  `Symbols.*_rounded`. Siguen en `day_screen.dart`, `day_timeline.dart`, `task_form.dart` y
  `shared/widgets.dart`, que se rediseñan en los bloques 4 a 6.

## Desviaciones declaradas por Desarrollo

1. **`diferencias.md` en `.claude/informes/005-diseno-interfaz/`.** Es la ruta que fija `tasks.md`
   ("Reglas de cada tarea que cambia una pantalla"), así que no es una desviación. Revisadas las 15
   entradas: todas son decisiones de diseño con motivo, no fallos disfrazados. La 1 cierra el
   hallazgo 5 del bloque 2. La 11 (Plantillas sin número) es la única que deja a medias un criterio
   de T014, y queda como condición para T022. La 4 y la 13 dependen de la pregunta 1 de R2 a Manuel.
   **Aceptada.**
2. **Clave del detalle con `date` y `DetailDestination.undated`.** Justificadas: `date` evita
   recorrer meses para encontrar una ocurrencia movida, y el destino propio impide que al volver a
   Calendario quede abierta una tarea sin fecha. **Aceptada**, con la condición de que el Director
   actualice `data-model.md` (tipo de `OccurrenceKey` y los tres destinos).
3. **Alta rápida retirada también de Sin fecha.** Es coherente con R2 y con la lámina 6 (solo hay
   "+"). **Aceptada**, pendiente de la pregunta 1 de R2, que se aplica a las dos pantallas.
4. **Botón "⋮" visible en cada fila.** Necesario para FR-025: sin él, el menú solo se abriría
   manteniendo pulsado, lo que no se puede hacer con teclado ni con lector de pantalla. Lleva tooltip
   con el título de la tarea y está anotado (diferencia 2). **Aceptada.**
5. **`calendar_month_test.dart` reescrito.** Comparado caso a caso con la versión anterior. Se
   quitan los casos que ya no existen en el diseño (varios puntos por grupo, "+N", tooltip en
   Windows, "Intro abre el día") y lo útil se conserva o se mueve: puntos por regla y por `SKIP`, hoy
   con anillo y otros meses atenuados, puntos a 3:1 en oscuro, diciembre a enero, 31 de enero más un
   mes cae en el 28 de febrero, "Hoy". El teclado y la etiqueta semántica pasan a
   `calendar_screen_test`. Se añade el cruce de medianoche con punto en los dos días. Hueco menor:
   el paso de mes con las flechas del teclado en modo Mes ya no se prueba (en Semana, sí). **Aceptada.**
6. **Goldens con sombras reales y con "Sin conexión".** Las sombras están bien: son las de la
   pantalla real. El aviso no: las láminas 6, 8 y 12 muestran el estado sincronizado, y el aviso ya
   tiene su golden (`sin_conexion_compacto`). Así los goldens no reflejan el estado normal y la
   comparación de T033 tiene ruido (franja ámbar e indicador ámbar). Ver hallazgo 3.
7. **Retirada de `today_screen.dart` y `calendar_week.dart`.** La cobertura se mantiene (ver T012 en
   los criterios). `rendimiento_main.dart` se ajustó a `CalendarScreen`. **Aceptada.**

## Hallazgos

1. **[medio]** Los avisos con "Deshacer" de saltar y borrar no se cierran a los 6 s. Con
   `material_ui` 1.11.1, un `SnackBar` con `action` tiene `persist = true` por defecto, y no se pasa
   `persist: false`:
   - `TaskActions.aviso` (`apps/app/lib/features/tasks/task_actions.dart`), usado por "Ocurrencia
     saltada.": sin `duration` ni `persist`. El aviso no se cierra nunca y "Deshacer" sigue
     funcionando a los 10 s.
   - `avisarBorradoConDeshacer` (`pending_deletions.dart`): `duration: kVentanaDeshacer` no sirve de
     nada con `persist`. El borrado se escribe a los 6 s, pero el aviso sigue con "Deshacer", que
     entonces responde "Ya no se puede deshacer.".

   Incumple US2 escenario 3, FR-011 y la lámina 11 ("Saltar y borrar se pueden deshacer durante
   6 s"). En móvil, además, el aviso se queda tapando la parte de abajo de la lista. No es un fallo
   nuevo (ya estaba en `main` con la misma versión de `material_ui`), pero este bloque es el que
   tiene que cumplir FR-011 y sus tests no lo detectan: comprueban el repositorio, no el aviso.
   - Pasos para reproducir: Calendario con una recurrente diaria; "⋮" > "Saltar esta vez"; esperar
     10 s: "Ocurrencia saltada." sigue en pantalla. Con una puntual: "⋮" > Borrar; esperar 10 s:
     "Tarea borrada." y "Deshacer" siguen en pantalla y la tarea ya está borrada. QA lo comprobó con
     un `pruebaDeVista` temporal (`pump(10 s)`: los dos avisos siguen visibles).
   - Esperado: los dos avisos se cierran solos a los 6 s. Obtenido: no se cierran.
   - Corrige **T011**: `persist: false` y `duration: kVentanaDeshacer` en el aviso de saltar, y
     `persist: false` en `avisarBorradoConDeshacer`. Toca `task_actions.dart` y
     `pending_deletions.dart`, que T011 pide no cambiar: el Director debe autorizar esta excepción
     (no cambia la lógica, solo cuánto dura el aviso).
   - Guardia propuesto: en `task_tile_test.dart` (o `calendar_screen_test.dart`), dos tests que
     saltan y borran, hacen `pump(const Duration(seconds: 7))` y `pumpAndSettle`, y comprueban que
     `find.text('Ocurrencia saltada.')` y `find.text('Tarea borrada.')` ya no están. Anotarlo en
     `reglas-de-errores.md` ("un aviso con acción no se cierra solo por `persist`").

2. **[medio]** En compacto, la hoja de detalle no se comporta como modal para el teclado ni para el
   lector de pantalla. Al abrirla, el foco no entra en ella: a 400 dp hacen falta **12 pulsaciones de
   Tab** por los controles tapados por el velo (selector de modo, flechas, tira, atajos, filas)
   antes de llegar a la hoja, y después el foco vuelve a salir hacia ellos. Escape no la cierra. Por
   el código, el velo no lleva `BlockSemantics`, así que TalkBack también puede recorrer lo de debajo.
   A 800 dp (panel no modal) el foco entra al primer Tab, y a 1280 dp (columna fija) el orden es
   natural. Afecta a FR-025 y a la lista de `audit.native.md` ("focus lost on navigation").
   - Pasos para reproducir: Calendario a 400 dp; tocar (o Tab hasta la fila e Intro) "Vitaminas";
     pulsar Tab: el foco va a los controles de detrás del velo y no a la X ni a Completar. QA lo
     comprobó con un test temporal que registra el foco tras cada Tab.
   - Esperado: al abrirse, el foco pasa a la hoja (por ejemplo, a la X o al título); Tab no sale de
     ella mientras está abierta; Escape la cierra; el contenido de detrás no se lee con TalkBack.
     Obtenido: nada de eso.
   - Corrige **T013** (o T031): en `TaskDetailHost`, cuando la clase es compacta, envolver
     `widget.child` en `ExcludeFocus` y `ExcludeSemantics` (o poner `BlockSemantics` en el velo),
     poner la hoja en un `FocusScope` con `autofocus`, y añadir `Shortcuts`/`CallbackShortcuts` con
     Escape para cerrar, también en el panel de medio. Test de widget: abrir, Tab cae dentro de la
     hoja y Escape la cierra.

3. **[leve]** Los goldens del Calendario (semana, mes, hoja y amplio) y de Sin fecha salen con el
   aviso "Sin conexión" y el indicador ámbar, porque el arnés no tiene red (desviación 6). Las
   láminas 6, 8 y 12 muestran el estado sincronizado. Se distinguen los cambios igual, pero no son el
   estado de referencia y le meten ruido a la comparación de T033.
   - Corrige T012/T014/T015 (o T031): en `calendario_golden_test.dart`, fijar
     `syncStatusProvider` (o el que use `SyncIndicator`) en sincronizado y regenerar con
     `scripts/goldens.sh`.

4. **[leve]** Casos límite que faltan en `rule_text_test.dart` (el código ya los resuelve bien por el
   motor; falta el test que lo fije):
   - Mensual del día 31 en un mes de 30 días (por ejemplo, con hoy 1-4-2027, la próxima es el
     30-4-2027). Solo se prueba febrero.
   - `MOVE` de una ocurrencia **pasada** a una fecha futura (debe salir como próxima) y `MOVE` de la
     de hoy a una fecha pasada (debe salir la siguiente).
   - `describeNext` con una fecha del mismo mes del año siguiente: hoy da "miércoles 8 de diciembre",
     sin año, y se confunde con el mes actual. Con horizonte de 400 días puede pasar (regla que
     empieza dentro de un año). Propuesta: añadir el año cuando no es el de hoy, como ya hace la
     cabecera del Calendario.
   - `nextOccurrence` no tiene en cuenta los completados (`completions: const []`): con la de hoy
     hecha, Plantillas dirá "Próxima: hoy". La spec no lo aclara. Que lo decida el Director antes de
     T022.
   - Corrige T010 (tests) o T022.

5. **[leve]** SC-003: el test con pantallas reales cubre modo, periodo y día del Calendario, pero no
   el desplazamiento de la lista ni Cuadrante (que es del bloque 4). Hallazgo 4 del bloque 2 cerrado a
   medias: queda para T016/T031.

Ningún hallazgo coincide con los de los bloques 1 y 2 ni con `reglas-de-errores.md`. El guardia de
contraste del bloque 2 sí ha funcionado: "Sin subir" usa `warningText` y tiene su prueba.

## Condiciones abiertas

1. **CI del PR**: en el primer push, comprobar que el trabajo de la app pasa en GitHub Actions con
   los 18 goldens (heredada de los bloques 1 y 2).
2. **Revisión de la corrección**: QA vuelve a revisar el hallazgo 1 (y su guardia), y el 2 si se
   corrige en T013.
3. **Plantillas · N** (diferencia 11): el número del atajo en amplio debe llegar con T022.
4. **`data-model.md`**: el Director debe recoger `OccurrenceKey` con `date` y
   `DetailDestination.undated` (desviación 2).
5. **Pregunta 1 de R2 a Manuel** (alta rápida en línea): afecta a Calendario y a Sin fecha.
6. SC-003 con desplazamiento y Cuadrante (hallazgo 5), en el bloque 4 o en T031.
7. Evidencias del bloque 1 (capturas del icono de la app) siguen pendientes para T033.

## Revisión de correcciones (2026-12-10)

**Resultado:** PASS

Alcance: solo las correcciones de los hallazgos 1 a 4 (commits `ed7ad57`, `d2fada5`, `1e04cdb` y
`8c24613`) y las tres decisiones de `decisiones.md` que las acompañan (`5102252`). El hallazgo 5 queda
para el bloque 4 / T031, como pidió el Director.

### Tests ejecutados

- `flutter analyze` (apps/app): **sin incidencias**.
- `flutter test --exclude-tags golden` (Windows, batería completa de la app): **1068 aprobados,
  0 fallidos** (1054 antes; +2 avisos, +4 hoja modal, +8 casos de `rule_text`).
- `scripts/goldens.sh --check` (Docker): **18 aprobados, 0 fallidos**; sin ficheros modificados
  después. Revisadas a ojo las referencias nuevas de semana, Sin fecha, amplio y hoja oscura: ya no
  salen "Sin conexión" ni el indicador ámbar; el indicador es el verde de sincronizado.
- **Los guardias fallan sin la corrección** (probado quitando el cambio en local y restaurado con
  `git checkout`):
  - Sin `persist: false` en `task_actions.dart` y `pending_deletions.dart`: los dos tests nuevos de
    `task_tile_test.dart` fallan ("Ocurrencia saltada." y "Tarea borrada." siguen en pantalla).
  - Con `task_detail.dart` anterior a `d2fada5`: fallan los 4 tests del grupo "hoja modal en
    compacto".
  - Con `rule_text.dart` anterior a `8c24613`: `rule_text_test.dart` no compila (falta
    `completions`) y los tests del año cambiarían de resultado.
- Pruebas propias de QA sobre el cambio de estructura de `TaskDetailHost` (`GlobalKey` de la pantalla
  de detrás), en un fichero temporal ya borrado. Las 3 pasan:
  - Compacto con 25 tareas y la lista desplazada: abrir el detalle y cerrarlo con Escape conserva el
    mismo `ScaffoldState` y el desplazamiento.
  - Con el detalle abierto, de 400 a 800 y otra vez a 400 dp: misma `ScaffoldState`, mismo
    desplazamiento; a 800 dp (panel no modal) Tab llega a lo de detrás; al volver a 400 dp el foco
    entra otra vez en la hoja y 15 Tab no la sacan de ella. Sin excepciones.
  - Abrir y cerrar cuatro veces seguidas (Escape y velo): el foco entra en la hoja cada vez (el
    `FocusScopeNode` se reutiliza bien).
  - Calendario (en el armazón real) y Sin fecha encima, cada una con su `TaskDetailHost` montado a
    la vez: abrir y cerrar el detalle en las dos y volver; sin "Duplicate GlobalKey" ni otras
    excepciones.

### Comprobaciones

- **FR-026**: `git diff main --stat -- packages/contrato apps/api apps/app/lib/data/local apps/app/lib/data/generated apps/app/lib/domain/occurrences apps/app/lib/sync/sync_engine.dart apps/app/lib/sync/sync_scheduler.dart`: **vacío**.
- **Excepción de T011**: `git diff main` de `task_actions.dart` y `pending_deletions.dart` solo
  cambia el `SnackBar` (`persist: false` en los dos, y `duration` en `aviso`: 6 s con acción, los
  4 s de siempre sin ella). La lógica de saltar, borrar y deshacer no cambia. `TaskActions.aviso` solo
  recibe acción en "Ocurrencia saltada."; los otros `SnackBar` de la app (`groups_screen.dart`,
  `task_form.dart`) no llevan acción, así que no les afecta `persist`. El borrado de grupo usa
  `avisarBorradoConDeshacer` y queda cubierto por el mismo cambio (sin test propio; ver leve 2).
- **`GlobalKey` en `TaskDetailHost`**: es una clave por `State`, así que cada anfitrión (Calendario,
  Sin fecha) tiene la suya y no hay duplicados; se libera con el `State`. El Calendario devuelve un
  `TaskDetailHost` en la misma posición en compacto y en amplio, así que el `State` (y la clave) se
  reutiliza al cruzar 1200 dp. El coste son dos envoltorios (`ExcludeFocus`, `ExcludeSemantics`) y un
  `KeyedSubtree`: despreciable. Además arregla un fallo que había antes sin que nadie lo viera: al
  abrir la hoja, `widget.child` pasaba de raíz a hijo del `Stack` y la pantalla perdía su estado
  (desplazamiento incluido).
- **`data-model.md`**: recoge `OccurrenceKey` con `date` y `DetailDestination.undated`. Condición 4
  **cerrada**.
- **Commits**: sin `Co-Authored-By` ni líneas de atribución; `.claude/settings.json` fuera de todos;
  sin secretos en el diff.

### Hallazgos del informe anterior

1. **Resuelto.** Los dos avisos con "Deshacer" se cierran a los 6 s. Guardia en
   `task_tile_test.dart` (falla sin la corrección) y regla nueva en `reglas-de-errores.md`.
   US2 escenario 3 / FR-011: **cumplido**.
2. **Resuelto.** En compacto el foco entra en la hoja al abrirse, Tab y Mayús+Tab no salen, Escape
   la cierra y devuelve el foco a la fila, y lo de detrás queda fuera de la semántica (el velo
   conserva su etiqueta "Cerrar el detalle"). Escape también cierra el panel a 800 dp. FR-025
   (teclado): **cumplido**.
3. **Resuelto.** Los 8 goldens del Calendario y de Sin fecha se generan con `syncStatusProvider`
   fijado en sincronizado.
4. **Resuelto.** Casos nuevos: día 31 en abril, `MOVE` del pasado al futuro, `MOVE` de hoy al
   pasado, completadas (decisión del Director), puntual futura completada y año a 12 meses o más.
   **Sobre la regla del año**: es aceptable y no es ambigua. "Próxima" siempre es hoy o después, así
   que, a menos de 12 meses, cada nombre de mes solo puede ser el siguiente con ese nombre
   ("lunes 15 de noviembre" en diciembre de 2026 solo puede ser 2027), y a 12 meses o más (el único
   caso en que el mes coincidiría con el actual) sale el año. Mantiene "lunes 4 de enero" en el paso
   de diciembre a enero, que con mi propuesta habría llevado un año innecesario. La única pega es de
   coherencia: la cabecera del Calendario añade el año cuando no es el de hoy. Si `describeNext` se
   usara alguna vez con fechas pasadas, la regla sí sería ambigua (sin año para meses anteriores);
   hoy no tiene ningún uso fuera de los tests (llegará con T022).

### Hallazgos nuevos

1. **[leve]** A 1280 dp (columna fija, `TaskDetailPanel`) Escape no cierra el detalle: `_conEscape`
   solo envuelve el contenido de la hoja y del panel de 800 dp. Es defendible (la columna es fija y
   la X sigue ahí), pero el comportamiento de Escape cambia según el ancho. Que lo decida T031.
2. **[leve]** El borrado de grupo usa el mismo `avisarBorradoConDeshacer`, pero ningún test comprueba
   que su aviso se cierra a los 6 s. Hoy está cubierto por el código compartido; si algún día el
   grupo tiene su propio aviso, el guardia no lo detectaría. Propuesta: un caso en
   `groups_screen_test.dart` (T031 o el bloque de Grupos).
3. **[leve]** `_cambioModal` se llama desde `build` y guarda `primaryFocus` y programa callbacks
   (efecto secundario en `build`). Funciona y está probado (incluso cruzando 600 dp), pero es frágil
   si algún día el `build` se ejecuta sin cambio real. No pide cambio ahora.

Ninguno es repetido.

### Condiciones abiertas

1. **CI del PR**: en el primer push, comprobar que el trabajo de la app pasa en GitHub Actions con
   los 18 goldens (heredada).
2. **Plantillas · N** (diferencia 11) y uso de `describeNext`/`nextOccurrence` con `completions`
   reales: llegan con T022.
3. **Pregunta 1 de R2 a Manuel** (alta rápida en línea): afecta a Calendario y a Sin fecha.
4. SC-003 con desplazamiento y Cuadrante (hallazgo 5): bloque 4 o T031.
5. Evidencias del bloque 1 (capturas del icono de la app): T033.
6. Leves nuevos 1 y 2: en T031.
