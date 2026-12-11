# Revisión de diseño · 005-diseno-interfaz · T030 · 2026-12-11

Revisión con `/impeccable` en modo *Operate* por la vía "Launcher unavailable" (sin lanzador ni
hooks): auditoría técnica desde el código Flutter con `reference/audit.native.md`, puntuada contra
`reference/android.md`, con `reference/adapt.native.md` para los anchos y `reference/craft-floor.md`
como suelo. Pantallas: armazón, Calendario (semana y mes), detalle, Cuadrante (día y semana),
formulario, Plantillas, Grupos, Perfil y acceso, en compacto (360-599 dp), medio (600-1099 dp) y
amplio (≥ 1100 dp). La crítica visual lado a lado con las láminas es T033 (con Manuel).

Método: lectura del código de `lib/features/`, `lib/shared/ui/` y `lib/core/theme.dart`, barridos
(`Colors.`/`Color(0x` fuera del tema, `fontSize:` fijos, `GestureDetector` con acción, `IconButton`
sin `tooltip`, atajos de teclado) y los tests y goldens existentes. Lo que se comprueba pantalla por
pantalla a 360 dp con la letra al 130 % es el guardia de T031 (`accesibilidad_test.dart`).

## Puntuación (audit.native.md)

| # | Dimensión | Nota | Hallazgo principal |
|---|-----------|------|--------------------|
| 1 | Accesibilidad | 3 | Marcas sin duración y "+N" del Cuadrante no se alcanzaban con el tabulador; el fondo del eje era un control sin etiqueta (corregidos aquí) |
| 2 | Rendimiento | 3 | Listas con `ListView`, motor en proveedores (una consulta por rango); la semana con 50 recurrentes y el arranque se miden en T032 |
| 3 | Apariencia y tema | 4 | Sin colores a mano fuera del tema y del catálogo de grupos; claro y oscuro con guardia de contraste (`theme_contrast_test.dart`) |
| 4 | Conformidad con la plataforma | 3 | Material 3, barra inferior < 600 dp y raíl desde ahí, un FAB por destino, Material Symbols en toda la app; Atrás del sistema respetado (`ConfirmarSalida`) |
| 5 | Adaptabilidad | 3 | Tres anchos con estructura propia (lista + detalle en amplio, editor junto a la lista en Grupos); Escape no cerraba la columna fija del detalle (corregido) |
| **Total** | | **16/20** | **Bueno** |

**Veredicto de plataforma:** se lee como una app nativa de Material 3, no como una web portada. Sin
controles de aspecto web ni iconos mezclados (`Icons.*` no aparece en `lib/`).

## Hallazgos y qué se ha hecho

| Prioridad | Hallazgo | Dónde | Estado |
| :--- | :--- | :--- | :--- |
| P1 | Las marcas sin duración y el "+N" del Cuadrante (día y semana) usaban `GestureDetector`: no se alcanzaban con el tabulador ni se abrían con Intro; desde el teclado no había forma de abrir una tarea sin duración desde el Cuadrante (QA del bloque 4, leve 5) | `day_timeline.dart` (`ZonaTactil`), `week_timeline.dart` (marca) | **Corregido:** `ZonaTactil` y la marca de la semana son `InkWell` (foco visible, Intro y espacio). Tests "se enfocan y se abren con Intro" en día y semana |
| P1 | El fondo del eje (pulsar una franja libre para crear) exponía al lector una acción de toque sin etiqueta y sin posición: activarla creaba a las 00:00 (falla `labeledTapTargetGuideline`; QA del bloque 4, leve 5) | `day_timeline.dart` (`eje-fondo`), `week_timeline.dart` (`semana-fondo`) | **Corregido:** `excludeFromSemantics`; para el lector y el teclado, crear es el botón "Nueva tarea" (diferencia 27). Tests con `labeledTapTargetGuideline` en día y semana |
| P2 | Escape cerraba el detalle en la hoja (compacto) y en el panel (medio), pero no en la columna fija de amplio (QA del bloque 3, leve 1) | `task_detail.dart` (`TaskDetailPanel`) | **Corregido:** Escape vacía la columna en todos los anchos. Test a 1280 dp |
| P2 | Al abrir un editor tras visitar dos pestañas con FAB saltaba la aserción de Hero (QA del bloque 6, hallazgo 1) | cinco FAB | **Corregido** antes de T030 (commit del hallazgo 1) |
| P2 | Zonas de 48 dp, texto cortado y contraste a 360 dp con la letra al 130 % en todas las pantallas, claro y oscuro | todas | **T031** (guardia permanente). Los casos ya conocidos (cabecera de la semana, tarjetas de la bandeja, círculo D, bloques de 15/30 min) se resuelven o se documentan allí |
| P3 | No se respeta "quitar animaciones" del sistema | `task_form.dart` (`AnimatedContainer` de 150 ms) | **Deuda (bajo):** es la única animación propia de la app y dura 150 ms; el resto son transiciones de Material, que ya siguen el ajuste del sistema |
| P3 | Al cerrar el detalle de la columna fija con Escape, el foco no vuelve a la fila | `task_detail.dart` | **Deuda (bajo):** en la hoja y el panel sí vuelve; en la columna fija la fila sigue resaltada y Tab entra de nuevo en la lista |

## Comprobado sin cambios

- **Flechas:** Calendario (`week_strip.dart`: izquierda y derecha un día, arriba y abajo una semana)
  y Cuadrante (`day_screen.dart`: un día o una semana según el modo), con tests.
- **Tabulación en Windows:** todos los `IconButton` llevan `tooltip` (13 de 13); la hoja del detalle
  atrapa el foco y Escape lo devuelve a la fila (bloque 3); el reordenar de Grupos tiene Alt + flechas.
- **48 dp:** `materialTapTargetSize: padded` y `VisualDensity.standard` en el tema; las marcas y
  el "+N" tienen zona de 48 dp (`ZonaTactil`).
- **Contraste:** guardia de tokens en claro y oscuro (`theme_contrast_test.dart`) y del color de los
  bloques y de los iconos de grupo (`day_screen_test.dart`, `week_timeline_test.dart`).
- **Textos:** español en toda la interfaz; los controles dicen su acción ("Nueva tarea", "Dar fecha
  a «…»", "Acciones de «…»") y los errores dicen qué pasa y qué hacer.
- **Tamaños de letra:** solo `_tituloDiminuto` de los bloques muy cortos usa un tamaño calculado sin
  escalar (R11, aceptado en la 004 y en la 005); el resto sale de la escala de tipos del tema.

## Para el cierre

Los P3 quedan en la lista de deuda de T035. Lo visual (aspecto frente a las láminas) es T033.
