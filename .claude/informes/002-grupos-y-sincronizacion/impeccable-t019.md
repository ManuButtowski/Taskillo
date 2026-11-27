# T019 · Crítica de diseño (/impeccable critique, modo Operate, Android + Windows)

Alcance: `groups_screen.dart`, `group_form.dart` (con el borrado de T018), `sync_indicator.dart`, y el aviso de base local fallida del login (`login_screen.dart`, `errores.dart`). Referencias: `android.md`, `audit.native.md`, `craft-floor.md`.

Método: lanzador `scripts/impeccable` no instalado a propósito (vía "Launcher unavailable"); no existen `PRODUCT.md` ni `DESIGN.md` (el contexto de producto sale de `CLAUDE.md` y de la especificación). En plataforma nativa solo corre la evaluación A (revisión de diseño desde el código); no hay detector ni capturas de emulador en esta tarea, así que lo visual se ha medido por cálculo (contrastes) y por widget tests; el recorrido en dispositivo queda para T021.

## Puntuación (rúbrica nativa, 0-4)

| Dimensión | Antes | Después | Hallazgo principal |
| :--- | :-: | :-: | :--- |
| Accesibilidad | 2 | 3 | Contraste de la paleta, foco invisible en muestras, reordenar solo con ratón |
| Rendimiento | 4 | 4 | Lista virtualizada; sin trabajo en el hilo de la interfaz |
| Apariencia y tema | 3 | 3 | Roles de color de Material 3; la paleta es hex fijo por diseño (identidad del grupo) |
| Conformidad con la plataforma | 3 | 3 | Material 3 (FAB, chips, diálogo, snackbar); Atrás del sistema funciona |
| Adaptabilidad | 2 | 3 | Fila de acciones desbordaba con letra grande y 360 dp |

Veredicto de conformidad: se lee como app nativa de Material 3, no como web portada. Los fallos eran de detalle, no estructurales.

## Hallazgos y resolución

### Prioridad alta (P1) · corregidos

1. **Contraste de la paleta (hallazgo medio de QA, bloque 3).** `#F97316` sobre blanco 2,80; `#4F46E5` sobre `#1C1B1F` 2,72; `#7C3AED` (3,01) y `#2563EB` (3,31) justos; además `#D97706`, `#65A30D` y `#16A34A` bajaban de 3:1 sobre la superficie real tintada del tema claro (3,02 / 2,93 / 3,13). El comentario de `catalogo.dart` era inexacto.
   - Corrección: siete colores sustituidos por variantes que cumplen en claro y oscuro a la vez (una sola paleta, sin variantes por tema): naranja `#F97316`→`#EA580C`, ámbar `#D97706`→`#BA7D03`, lima `#65A30D`→`#5A9409`, verde `#16A34A`→`#168F3F`, azul `#2563EB`→`#2F6FEB`, índigo `#4F46E5`→`#6366F1`, violeta `#7C3AED`→`#8B5CF6`. Los otros cinco no cambian. Mínimo resultante: 3,31:1 (ámbar sobre superficie clara del tema); el resto, por encima de 3,4.
   - Comentario de `catalogo.dart` corregido.
   - Test: `catalogo_test.dart` calcula el contraste de los 12 colores contra blanco, `#1C1B1F` y las superficies reales de `temaClaro()` y `temaOscuro()`.
   - Grupos ya guardados: conservan su `colorHex` (el servidor acepta cualquier `#RRGGBB`); se pintan con él. En el formulario de edición de un grupo con color antiguo no se marca ninguna muestra hasta elegir otra, y guardar sin tocar el color lo conserva. No hay migración ni cambio de contrato.

2. **Fila de acciones del formulario desborda** (360 dp con letra al 150 %: "Borrar grupo" + Cancelar + Guardar en una `Row`). Corrección: `Wrap` para Cancelar/Guardar (pasan de línea) y "Borrar grupo" en su propia fila, bajo un separador, lejos de las acciones habituales. Test: 360 dp, letra 150 %, sin excepción de desbordamiento.

### Prioridad media (P2) · corregidos

3. **Foco del teclado invisible en las muestras de color (Windows).** El resalte por defecto de `InkWell` apenas se ve sobre un relleno de color. Corrección: aro primario de 4 dp cuando la muestra tiene el foco. Test: Tab desde el nombre enfoca la primera muestra y aparece el aro. Orden de tabulación revisado: Nombre → 12 muestras → "Sin icono" y 20 iconos → Cancelar → Guardar → Borrar grupo (orden visual y lógico; las flechas mueven el foco entre muestras e iconos por defecto en escritorio). Tras el cambio de la fila de acciones, Borrar queda al final, coherente con su posición en pantalla.
4. **Reordenar solo era posible arrastrando (Windows).** Un usuario de teclado no podía ordenar los grupos. Corrección: Alt + flecha arriba/abajo sobre la fila enfocada, reutilizando `_reordenar` (mismo camino que el arrastre y la misma comprobación de lista obsoleta). El asa de arrastre lleva ayuda: "Arrastra para reordenar (o Alt + flechas)". Test: Alt+abajo y Alt+arriba cambian el orden y llaman a `reorder`.
5. **Confirmación de borrado.** Solo tenía título; ahora explica el alcance ("Se borrará también en tus otros dispositivos.") y el botón "Borrar" usa el color de error (acción destructiva reconocible). Test del texto.
6. **Aviso de base local fallida (login).** "No se han podido abrir los datos guardados en este dispositivo. Inicia sesión de nuevo." asustaba (¿datos guardados perdidos?) y no daba salida si el fallo se repetía. Nuevo texto: "No se han podido preparar los datos de este dispositivo. Tu cuenta no se ha visto afectada: vuelve a iniciar sesión y, si se repite, reinicia la aplicación." Se actualizó el test de `login_screen_test.dart`. No se afirma que no se pierda nada de la cola local (no se puede garantizar desde la interfaz).

### Decisión sobre el disparador de borrado

Se mantiene **solo en el formulario de edición** y no se añade a la fila de la lista: es una acción destructiva poco frecuente, en la fila chocaría con la pulsación larga de reordenar (Android) y con el toque para editar, y añadiría una segunda vía de entrada al diálogo (principio VI). El borrado queda ahora separado de Cancelar/Guardar para evitar toques por error. Alternativa anotada para el cierre (abajo): borrado con "Deshacer" en snackbar en vez de diálogo.

### Revisado sin hallazgo

- **Tamaños táctiles en Android:** muestras de color 48 dp con 8 dp de separación; fila de lista mínimo 56 dp; asa de arrastre 48 dp; botones con mínimo 48 dp de alto (tema); FAB extendido; los `ChoiceChip` de iconos amplían su zona táctil a 48 dp en móvil (`MaterialTapTargetSize.padded` por defecto fuera de escritorio). El indicador de sincronización no es interactivo.
- **Indicador de sincronización:** el estado se distingue por icono y no solo por color, tiene etiqueta semántica y ayuda emergente, `onSurfaceVariant`/`error` cumplen contraste, no bloquea. Sin cambios.
- **Color como única pista:** la fila usa inicial o icono; las muestras llevan nombre en la semántica y marca de selección; ahora también ayuda emergente con el nombre en escritorio.
- **Esc y Intro** ya funcionaban (T017); el diálogo de borrado no los rompe (Esc cierra el diálogo, que es otra ruta).

## Anotado para el cierre (prioridad baja, no corregido)

- **P3 · Descubribilidad de la pulsación larga (Android).** Reordenar no tiene pista visible; TalkBack sí recibe las acciones "mover arriba/abajo". Valorar una pista de primer uso en la spec de pulido.
- **P3 · Borrado con "Deshacer".** El borrado lógico permitiría snackbar con "Deshacer" (patrón Material para transitorio) en lugar del diálogo; hoy lo exige T018/spec (confirmación). Revisar cuando la 003 decida qué pasa con las tareas del grupo.
- **P3 · Salida con cambios sin guardar.** Esc o Atrás en el formulario descartan lo escrito sin aviso. Aceptable por ser un formulario corto; revisar si se añaden campos.
- **P3 · Estados vacío y de error de la lista.** El vacío no explica qué es un grupo; el error de lectura local no ofrece reintento. Bajo impacto (base local).
- **P3 · Duplicado de la conversión hex→Color.** `_color` en `group_form.dart` repite lo que hace `colorDeGrupo` (con otro neutro de respaldo). Unificar en una refactorización.
- **P3 · Iconos del selector solo con icono.** Los 20 iconos no muestran su nombre en escritorio (sí en semántica); valorar ayuda emergente.
- **P3 · Dynamic Color (Material You).** El tema usa semilla fija; valorar color dinámico en Android 12+ (con la paleta de grupos fija, ya que es identidad del dato).
- **P3 · Verificación en dispositivo.** Contraste, aro de foco, 48 dp y letra grande se han comprobado por cálculo y widget tests; falta pasarlos por emulador (`adb` con `font_scale 1.3` y modo oscuro) y por Windows en T021.
- **Nota de datos:** los grupos con colores antiguos de la paleta seguirán mostrando los tonos anteriores (algunos por debajo de 3:1) hasta que se editen; no se migra a propósito.

## Ficheros tocados

- `apps/app/lib/features/groups/catalogo.dart`, `group_form.dart`, `groups_screen.dart`
- `apps/app/lib/core/errores.dart`
- Tests: `catalogo_test.dart`, `group_form_test.dart`, `groups_screen_test.dart`, `auth/login_screen_test.dart`
