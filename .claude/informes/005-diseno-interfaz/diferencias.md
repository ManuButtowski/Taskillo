# Diferencias con las láminas · 005-diseno-interfaz

Registro de los detalles de las láminas que no se han hecho tal cual, o que se han hecho de otra
forma, con el motivo. Lo usa T033 para la comparación lado a lado con Manuel ("igual / diferencia
aceptada / a corregir"). Cada tarea que cambia una pantalla añade aquí lo suyo.

| N.º | Lámina | Detalle | Qué se ha hecho y por qué | Tarea |
| :--- | :--- | :--- | :--- | :--- |
| 1 | 10 | Marca "Sin subir" en la fila tras desmarcar un completado o borrar una excepción | Desmarcar un completado o deshacer una excepción no marca su tarea como "Sin subir": la entrada de la cola de ese borrado no trae `taskId` (solo el id de la fila borrada) y sacarlo exigiría cambiar el esquema o la cola, fuera del alcance (FR-026). El recuento del aviso "Sin conexión · N cambios pendientes" sí lo cuenta. Hallazgo 5 del QA del bloque 2 | T009, T011 |
| 2 | 6, 10, 11 | Fila de tarea sin botón visible de menú; el menú sale sobre la fila | La fila lleva un botón "⋮" a la derecha ("Acciones de «título»") para que el menú se pueda abrir con el teclado y el lector de pantalla (FR-025); mantener pulsada la fila abre el mismo menú, como en la lámina 11 | T011 |
| 3 | 6, 10 | Iconos de repetición y alarma a la derecha de la fila | Con la letra a más del 115 % bajan a la línea del horario, para que el horario y la etiqueta del grupo no se corten a 360 dp | T011 |
| 4 | 6 | Alta rápida en línea de la 004 | Se retira (research R2): no aparece en las láminas. Crear es el botón + con el día elegido y el foco en el título; Intro guarda | T012 |
| 5 | 6 | Periodo en Semana cuando la semana cruza de mes | La lámina solo muestra semanas de un mes ("Diciembre 2026"). Si cruza, "Noviembre – diciembre 2026"; si cruza de año, "Diciembre 2026 – enero 2027" | T012 |
| 6 | 6 | Mes: filas de días del mes siguiente | Como en la lámina, la tira no dibuja la sexta fila si cae entera fuera del mes; los días de otro mes de las filas visibles van atenuados y se pueden elegir (llevan a su mes) | T012 |
| 7 | 6 | Puntos por grupo y tooltip con el resumen del día (004) | Un solo punto por día con tareas, como la lámina; el resumen ("3 tareas: Trabajo, Casa") queda en la etiqueta del lector de pantalla. Sin tooltip en Windows | T012 |
| 8 | 8 | La hoja del detalle tapa también la barra inferior | La hoja y el velo cubren la pantalla del destino; la barra de pestañas queda visible debajo (el detalle es estado del destino, no una ruta ni un `showModalBottomSheet`; research R4). Cambiar de pestaña con el detalle abierto lo conserva al volver | T013 |
| 9 | 8, 12 | Botones del detalle | En compacto la lámina pone lápiz y X arriba; en amplio, lápiz y papelera. Se usan lápiz y X en todos los anchos, con Completar, Editar y Borrar abajo, para que cerrar el panel sea igual en todos | T013 |
| 10 | 12 | Orden de la barra superior en amplio: Mes/Semana, Hoy, indicador | "Hoy" va antes del selector Mes/Semana: `TopBar` pone su botón "Hoy" delante de las acciones en todos los destinos | T014 |
| 11 | 12 | Atajo "Plantillas · 4 tareas que se repiten" | De momento dice "Tareas que se repiten" sin número: el recuento (`recurringTasksProvider`) llega con Plantillas en T022 | T014 (T022) |
| 12 | 12 | Detalle fijo sin tarea elegida | La lámina siempre muestra una. Sin elección, la columna dice "Ninguna tarea elegida · Toca una tarea de la lista para ver su detalle" | T014 |
| 13 | 6 | "Sin fecha": alta rápida en línea de la 004 | Se retira, como en el Calendario: la lámina tiene el botón +, que abre el formulario sin fecha | T015 |
| 14 | 6 | "Sin fecha": filas solo con el botón de calendario | Además del botón de calendario ("Dar fecha a «título»"), cada fila conserva el botón "⋮" con Editar y Borrar (ver la diferencia 2) | T015 |
| 15 | — | Detalle abierto desde "Sin fecha" | "Sin fecha" tiene su propio estado de detalle (`DetailDestination.undated`, además de Calendario y Cuadrante del `data-model.md`) para que, al volver al Calendario, no quede abierta una tarea sin fecha | T015 |
| 16 | 8 | Tocar un bloque del Cuadrante | Abre el detalle (FR-010; hoja en compacto, panel en medio y amplio) en lugar de la hoja de acciones de la 004. El detalle tiene Completar, Editar y Borrar; "Saltar esta vez" ya no se ofrece desde el Cuadrante y queda en el menú "⋮" de la fila del Calendario (FR-011) | T017 |
| 17 | 8 | Marca puntual "Revisión rápida de código · 11:15" sobre la línea | La línea, el punto del grupo y el texto "Título · HH:MM" están, pero el texto va justo debajo de la línea (o encima si debajo taparía el título de un bloque; V2 de la 004) en vez de cortarla por la mitad | T017 |
| 18 | 8 | Bandeja "SIN HORA" con varias tareas | La lámina solo muestra una (ocupa el ancho). Con más de una, las tarjetas van en fila con desplazamiento horizontal (248 dp cada una), para que la bandeja no se coma el eje en el móvil | T017 |
| 19 | 8 | Peso del título de los bloques | Las láminas parecen usar seminegrita (600) y no hay Roboto 600 empaquetada: se usa 500 (Medium), algo más ligera; también en el título de los bloques diminutos | T017 |
| 20 | 8 | Nombre del grupo dentro del bloque | Como en la lámina, el bloque solo lleva título y horario; el grupo se ve en la barra lateral de su color y lo lee el lector de pantalla. La 004 añadía el nombre del grupo si cabía | T017 |
| 21 | 8, 13 | Cuadrante semanal: tocar un día de la cabecera | No sale en las láminas. Tocar "L 7" o "Lunes 7" abre ese día en modo Día (mismo desplazamiento vertical) | T018 |
| 22 | 13 | Bandeja "Sin hora" en Semana | Lista las tareas sin hora del día elegido (el de hoy al pulsar "Hoy"), las mismas que en modo Día, para no repetir siete veces una recurrente sin hora. Soltar una en otro día la cambia de día y le da hora | T018 |
| 23 | — | Soltar una recurrente sin hora en otro día de la semana | Pregunta el alcance como en el día, pero solo ofrece "Solo esta" con el texto "Al cambiarla de día solo se mueve esta…": mover de día las siguientes cambiaría la regla y eso se hace en el formulario | T018 |
| 24 | 13 | Semana en ancho medio (600-1099 dp) | Las láminas solo tienen compacto (iconos) y amplio (títulos). En medio, los bloques llevan ya título y horario cortados con "…" y la cabecera va en letras (L 7) como en compacto | T018 |
| 25 | 8 | Marcas sin duración en la semana | Solo línea y punto del color del grupo en su día (sin texto, no cabe); la franja de 48 dp abre el detalle y el lector lee título y hora | T018 |
| 26 | 13 | Orden de la barra superior del Cuadrante en amplio: periodo, Día/Semana, Hoy, indicador | "Hoy" va delante del periodo, como en el Calendario (diferencia 10: `TopBar` pone su botón "Hoy" antes de las acciones) | T019 |
| 27 | 13 | Botón + en el Cuadrante amplio | La lámina no lo tiene. Se conserva el botón flotante "Nueva tarea" en todos los anchos: pulsar una franja libre también crea, pero sin el botón no se podría crear con el teclado ni con el lector de pantalla (FR-025) | T019 |
