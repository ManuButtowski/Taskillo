# Revisión /impeccable · pantallas 001–004 · pasada de pulido (T007, PU-18)

Skill `impeccable`, modo *Operate*, con `android.md`, `audit.native.md` y `craft-floor.md`. Sin lanzador
(vía "Launcher unavailable"), sin subagentes y sin la auditoría completa. No existen `PRODUCT.md` ni
`DESIGN.md`: se ha trabajado con el código existente. **Revisión desde el código Flutter**: no se ha visto la
app renderizada (eso es T037). Leídos: `shared/widgets.dart`, `core/theme.dart`, auth (login, registro,
olvidé), shell, Hoy, grupos (pantalla y alta), perfil (campos y secciones de cuenta) y los informes de diseño
de la 001, 002 y 004. Tareas, calendario y cuadrante se apoyan en `diseno-2026-11-30.md` (ya revisado) y en la
lista de la spec; no se ha repetido esa lectura línea a línea.

## Veredicto de plataforma

Pasa. Material 3 con `NavigationBar`/`NavigationRail` según ancho, `AppBar`, un solo FAB extendido, `SnackBar`,
`SegmentedButton`, tema claro y oscuro desde la misma semilla, controles de 48 dp (`MaterialTapTargetSize.padded`),
`Semantics` en avisos (`liveRegion`). Sin controles de iOS ni colores sueltos (solo `catalogo` y `colorSinGrupo`,
que son datos del grupo). El tamaño de letra sigue el sistema (no hay `fontSize` fijos salvo el cálculo de
líneas del cuadrante, que usa `TextScaler`).

## Puntuación (orientativa, por código)

| Dimensión | Nota | Hallazgo principal |
| :--- | :--- | :--- |
| Accesibilidad | 3 | Tabulación del botón de contraseña y del mes; foco tras pulsar un hueco |
| Rendimiento | 3 | Sin hallazgos nuevos (medido en la 004) |
| Apariencia y temas | 3 | Colores de grupo sin tono por tema; Dynamic Color no |
| Conformidad con la plataforma | 3 | Salir de un formulario con cambios sin avisar (sin `PopScope`) |
| Adaptividad | 3 | Cuadrante y mes bien con raíl; formularios sin tope de ancho comprobado |
| **Total** | **15/20** | Bueno: pulir, sin fallos de fondo |

## Hallazgos y destino

Prioridad: P1 alta, P2 media, P3 baja. "Destino" es la tarea de esta pasada que lo corrige; "Cierre" va a
`cierre.md` como deuda.

| # | Prio | Dónde | Hallazgo | Destino |
| :--- | :--- | :--- | :--- | :--- |
| 1 | P2 | Registro / olvidé | Tras equivocarse en el correo no hay forma de corregirlo sin volver a empezar | T008 (hecho) |
| 2 | P2 | Login, registro, olvidé, perfil | Los campos siguen editables mientras se envía: lo escrito puede no coincidir con lo enviado | T008 (hecho, `readOnly`) |
| 3 | P2 | `CampoClave` | El botón de mostrar contraseña es parada de tabulación (Windows) | T008 (hecho, `skipTraversal`) |
| 4 | P3 | Botones | Indicador de espera duplicado en dos sitios | T008 (hecho, `IndicadorDeEnvio`) |
| 5 | P2 | Grupos | La reordenación por pulsación larga no se descubre en móvil; Esc/Atrás con cambios descarta sin avisar; vacío sin explicar qué es un grupo; error de lectura sin "Reintentar"; iconos del selector sin nombre | T026 |
| 6 | P2 | Tareas | Plural al borrar grupo; ayuda repetida en "Solo esta"; salir con cambios; diálogo de rechazos sin acción útil; foco de alta rápida; "a las 01:00"; icono de notificación | T027 |
| 7 | P2 | Cuadrante | Marca de las 16:00 tapa el título de las 16:15 | T009 |
| 8 | P2 | Calendario | Mes a Semana no respeta la fecha elegida | T010 |
| 9 | P2 | Calendario / color | Puntos de otro mes en oscuro, "+N", tono de color de grupo por tema | T011 |
| 10 | P2 | Cuadrante y mes | Bloques < 32 dp, 42 paradas de tabulación, foco tras pulsar un hueco, dos botones en Hoy vacío | T012 |
| 11 | P3 | Hoy | Icono de grupo de 14 dp (el color no es la única pista) | Cierre |
| 12 | P3 | Armazón | Menú "Más opciones" (PopupMenu) esconde Sin fecha, Grupos y Perfil; en móvil solo hay 3 destinos y cabrían en el menú, es correcto, pero Grupos y Perfil no se descubren | Cierre |
| 13 | P3 | Formularios de cuenta | Sin tope de ancho comprobado en pantallas grandes (el marco limita a 420 dp: correcto); falta probar letra al 130 % | T037 |
| 14 | P3 | Todas | Foco visible del teclado salvo en las muestras (ya con aro) no revisado en pantalla | T037 |

## Decisión sobre Dynamic Color

**No.** Exige una dependencia nueva (principio IV/VI), solo beneficia a Android 12+ y el tema actual tiene
esquema claro y oscuro estáticos de primera clase. Se revisa en la spec 005 si Manuel lo pide.

## Positivo

Estados de espera, error y vacío presentes en todas las pantallas; avisos anunciados a lectores de pantalla;
zonas táctiles de 48 dp; contraste de bloques calculado; raíl/barra por ancho; atajos de teclado en grupos,
cuadrante y calendario; texto de errores con recuperación ("Reintentar").

## Deuda para el cierre

Los #11, #12, #13 y #14 (los dos últimos se resuelven con la pasada visual T037, no con código).
