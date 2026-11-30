# Decisiones técnicas · 004-lista-calendario-cuadrante

| Fecha | Decisión | Por qué | Modelo |
| :--- | :--- | :--- | :--- |
| 2026-11-30 | La 004 es solo de app: sin cambios de API, contrato, esquema, sincronización ni privacidad; ninguna tarea `[OPUS]` | La spec dice "no añade tablas" y FR-011 prohíbe lógica de recurrencia propia; el motor y los métodos del repositorio de la 003 bastan | Sonnet |
| 2026-11-30 | Sin dependencias nuevas: `Draggable`/`DragTarget` del SDK y calendario dibujado a mano | Principios IV y VI; un paquete de calendario añade peso y no resuelve el cuadrante | Sonnet |
| 2026-11-30 | Armazón con `StatefulShellRoute` y tres destinos (Hoy, Cuadrante, Calendario); barra inferior < 600 dp y raíl >= 600 dp; Sin fecha, Grupos y Perfil desde un menú; `/tareas` y `HomeScreen` desaparecen | FR-001 (Hoy es la pantalla de inicio), FR-002 y adaptación a Android y Windows (spec, casos límite) | Sonnet |
| 2026-11-30 | `selectedDayProvider` con `null` = "hoy" | La vista sigue sola la medianoche (caso límite de la spec) sin reiniciar nada | Sonnet |
| 2026-11-30 | Lógica de dibujo en funciones puras (`day_layout.dart`, `calendar_grid.dart`) con tests primero | Cruce de medianoche, columnas y marcas son lo que más se rompe; SC-004 y §6.3 se comprueban sin widgets | Sonnet |
| 2026-11-30 | Modo `touches` en todas las vistas; el recorte por día se hace en la vista, no en el motor | La 003 ya lo usa en la lista; no se toca el motor (FR-011) | Sonnet |
| 2026-11-30 | Columnas por agrupación de intervalos con máximo de columnas según el ancho y chip "+N" | Edge case de la spec ("más de 4 solapadas") sin ilegibilidad | Sonnet |
| 2026-11-30 | Arrastre con `LongPressDraggable` (Android) y `Draggable` (Windows), minuto redondeado a 15, autodesplazamiento propio y alternativa de tocar para elegir hora | El eje de 24 h no cabe en pantalla; accesibilidad y teclado | Sonnet |
| 2026-11-30 | Asignar hora reutiliza `update` (puntual), `moveOnly` ("solo esta") y `splitFrom` ("esta y las siguientes", solo desde hoy); una hora fija de aviso pasa a "0 minutos antes" con un mensaje; sin "Deshacer" | El esquema prohíbe hora fija con hora de inicio; "Deshacer" de `splitFrom` no tiene inverso simple. Alcance mínimo | Sonnet |
| 2026-11-30 | Aviso de solapamiento solo al guardar desde el formulario (tarea con hora y duración) | La bandeja "Sin hora" no tiene duración, por lo que soltar nunca solapa; la función pura queda lista | Sonnet |
| 2026-11-30 | Semana = lista de 7 filas con puntos y hasta 3 tareas; mes = cuadrícula de 42 días con hasta 4 puntos; semana empieza en lunes | Legible en móvil, cumple FR-003 sin un segundo cuadrante (alcance mínimo) | Sonnet |
| 2026-11-30 | Alta rápida de Hoy crea la tarea con fecha de hoy (la de "Sin fecha", sin fecha). Confirmado por Manuel el 2026-11-30 | Cambia el comportamiento de la 003; en la lista del día lo que se escribe es para hoy | Sonnet |
| 2026-11-30 | Orden de "Sin fecha" (punto 9 de la 003): se mantiene el orden por `taskId`, que ya es orden de creación porque los ids son UUIDv7; solo se fija con un test | No hace falta columna nueva ni cambio de esquema | Sonnet |
| 2026-11-30 | Deuda de la 003 que entra: F1/punto 18 (Windows, T001), 9, 19 a y b, H4 (en T006) y 19 h (en T017). El resto queda en la pasada de pulido (1, 3, 11, 15, 16, 17 salvo H4, 19 c-g) | Entra lo que toca las pantallas que se reescriben; lo demás sigue como decidió el cierre de la 003 (1, 11 y 16 son de `alarms/` y de contrato) | Sonnet |
| 2026-11-30 | T001 (Windows) es manual y no bloquea el resto; debe estar hecha antes de T017 | Necesita ver y oír la notificación; la lógica ya tiene tests | Sonnet |
| 2026-11-30 | Manuel acepta lo propuesto: semana como lista de 7 días, hora fija de aviso convertida a "0 minutos antes" con mensaje, y mover o redimensionar bloques existentes fuera de la 004 | Confirmación de las preguntas abiertas de la planificación | Sonnet |
| 2026-11-30 | D20 de la 002 (SC-004 en Android) se mide en T015 junto a SC-003 | Cierre de la 002; misma sesión de medidas | Sonnet |
