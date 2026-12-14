# QA 005 · cabecera del Cuadrante (la fecha del periodo nunca se recorta) · 2026-12-14

**Resultado:** FAIL

Revisado el commit 72313da (rama `fix-cabecera-cuadrante`, desde `main` c99345c).

**El arreglo pedido funciona:** la fecha del periodo no se recorta en ningún ancho ni tamaño de
letra probado. El FAIL es por otra fecha de la misma pantalla, la cabecera de días de la semana, que
sí corta números con la letra al 150 % o más (hallazgo 1). Es anterior a este commit, pero es la
misma clase de error, la regla "nunca se recorta" es de Manuel y el guardia nuevo no la detecta.

## Tests ejecutados

- Windows: `flutter pub get`, `flutter analyze` (sin avisos), `flutter test --exclude-tags golden`
  (1238 aprobados, 0 fallidos).
- Linux (`taskillo-goldens:3.50.1`, con `apps/app/android`): `flutter analyze` (sin avisos) y
  `flutter test --exclude-tags golden` (1238 aprobados, 0 fallidos).
- `scripts/goldens.sh --check`: 38 aprobados. La ruta larga del worktree no dio problemas.
- `pnpm typecheck`: sin errores (el commit no toca TypeScript).
- Pruebas temporales, borradas después (no quedan en el repositorio):
  - Cuadrante Semana y Día a 361, 480, 599, 600, 700, 899, 1099, 1100, 1150, 1200, 1280 y 1600 dp,
    letra 100, 130 y 200 %, con "Error al sincronizar" y "Sincronizado"; semanas 28 dic 2026 - 3 ene
    2027, 30 nov - 6 dic y 7 - 13 dic; días 29 dic 2027 y 30 dic 2026.
  - Calendario (mes y semana), Plantillas, detalle y formulario a varios anchos, letra hasta 200 %.

## Criterios de aceptación

- [x] La fecha del periodo no se recorta: sin excepciones, sin elipsis y dentro de su botón en todas
  las combinaciones. En compacto y medio pasa a las líneas que necesite (hasta 3 a 361 dp y 200 %,
  la fila crece). En amplio va en una línea dentro de la barra.
- [x] Barra a 1100-1600 dp: sin solapes entre "Hoy", periodo, Día/Semana e indicador, ni con "Error
  al sincronizar". Texto efectivo mínimo del periodo: 12,8 px (nunca por debajo de 11).
- [x] Área táctil de 48 dp en las flechas y el botón de fecha; etiquetas "Semana anterior", etc., sin
  cambios en el código; tocar la fecha abre el selector a 360, 800 y 1280 dp.
- [x] Los dos cambios de formato de `day_screen.dart` (`_mover` y el `Column` del cuerpo) no cambian
  el comportamiento.
- [x] `git diff c99345c..HEAD --stat`: seis ficheros, solo lo anunciado. Sin líneas de atribución y
  sin `.claude/settings.json`.
- [x] Golden `cuadrante_semana_amplio_claro.png` (mirado): fecha en una línea, legible, separada de
  los demás elementos.
- [x] Calendario (título del periodo y "Hoy · miércoles, 9 de diciembre"), Cuadrante en Día,
  Plantillas, detalle y fecha completa del formulario: no se ha visto ninguna fecha cortada.
- [ ] Ninguna fecha cortada en el Cuadrante en Semana: falla la cabecera de días (hallazgo 1).

## Hallazgos

1. **[medio]** (**repetido**: fecha cortada; el guardia de este commit no lo detecta) La cabecera de
   días de la semana (`WeekHeader`, `apps/app/lib/features/schedule/week_timeline.dart`) corta
   fechas. No la toca este commit.
   - 1a, compacto y medio, letra 200 %, de 320 a 700 dp: en la semana del 28 dic los números 28, 29,
     30 y 31 no caben en su celda (32 dp frente a 36,9 necesarios), se parten y solo se ve la primera
     cifra: "28" se lee "2" y "31" se lee "3". Comprobado en captura a 360 dp. Hasta 175 % no pasa.
   - 1b, amplio, puntos suspensivos por `maxLines: 1`:

     | Letra | Ancho | Se cortan (semana 7 - 13 dic) |
     | :--- | :--- | :--- |
     | 150 % | 1100 dp | "Miércoles 9", "Domingo 13" |
     | 150 % | 1150 dp | "Domingo 13" |
     | 175 % | 1100 dp | de "Miércoles 9" a "Domingo 13" |
     | 175 % | 1280 dp | "Domingo 13" |
     | 200 % | 1100 dp | de "Martes 8" a "Domingo 13" (en captura, también "Lunes 28") |
     | 200 % | 1280 dp | "Miércoles 9", "Viernes 11", "Sábado 12", "Domingo 13" |

     A 100 y 130 % no se corta, ni a 1600 dp con 200 %.
   - Pasos: Cuadrante, Semana, subir el tamaño de letra del sistema.
   - Esperado: cada día se lee entero. Obtenido: número cortado o sustituido por "...".
   - Nota: SC-005 solo promete 130 % a 360 dp; queda fuera de la spec, pero no de la exigencia de
     Manuel ("ningún número ni palabra de una fecha puede verse cortado").
   - Guardia propuesto: en `cuadrante_periodo_test.dart`, para cada `RenderParagraph` dentro de
     `semana-cabecera`, exigir `!didExceedMaxLines` y ancho >= `getMaxIntrinsicWidth`, a 360 dp con
     200 % y a 1100 dp con 150 y 200 %. Corrección posible: `FittedBox(scaleDown)` en cada celda, o
     "Lun 28" cuando no quepa el nombre largo.
2. **[leve]** En amplio con letra 200 % y "Error al sincronizar", el título "Cuadrante" se corta:
   31 de 135 dp a 1100, 81 a 1150 y 131 a 1200. No es una fecha y el raíl ya dice dónde se está. La
   caja de 340 a 400 dp lo agrava: con 340 habría cabido a 1150 y 1200 (cálculo, no medido).
3. **[leve]** En la barra, la fecha no crece con la letra: la semana que cruza de año se ve a 12,8 px
   al 100 % y a 13,3 px al 200 %, mientras el resto de la barra se duplica. No se corta.
4. **[leve]** `diferencias.md`: hay una línea en blanco antes de la fila 68, que queda fuera de la
   tabla.
5. **[leve]** El test nuevo solo prueba amplio a 1280 dp con letra 100 %, no 1100 dp ni 130 o 200 %.
   La caja es fija (400 dp), así que el riesgo es bajo. Tampoco hay test de que tocar la fecha abra
   el selector (ya faltaba antes).

## Observaciones (no son fechas o no hay corte visible)

- Con letra 200 %, las horas del eje se parten ("09:0" / "0"). Anterior a este commit.
- Con letra 200 %, los números de la tira y del mes del Calendario miden 48 de línea en celdas de 40.
  En la vista Semana no se ven cortados, pero quedan casi pegados ("10111213" en la columna de 300 dp
  a 1280). La vista Mes no se ha mirado en captura.

## Segunda revisión (commit e2fc49a) · 2026-12-14

**Resultado:** FAIL

El Cuadrante queda bien: en Semana y Día no se corta ni se parte ningún número ni palabra de una
fecha. El FAIL es por el Calendario en amplio, que parte la fecha del día elegido (hallazgo 1). Es
anterior a esta rama (igual en `main` c99345c) y la primera revisión no lo vio: dio el Calendario
por bueno sin probar 1100-1200 dp con letra grande.

### Tests ejecutados

- Windows: `flutter analyze` (sin avisos) y `flutter test --exclude-tags golden` (1281 aprobados,
  0 fallidos).
- Linux (`taskillo-goldens:3.50.1`, con `apps/app/android`): `flutter analyze` (sin avisos) y la
  batería no golden (1281 aprobados, 0 fallidos).
- `scripts/goldens.sh --check`: 38 aprobados. `pnpm typecheck`: sin errores.
- Pruebas temporales en una copia de la app fuera del repositorio (no queda nada en el worktree),
  comparadas con la misma batería sobre `main`:
  - Cuadrante Semana y Día y Calendario semana y mes a 320, 360, 480, 600, 700, 900, 1099, 1100,
    1150, 1200, 1280, 1430 y 1600 dp, letra 100, 130, 150, 175 y 200 %, con "Error al sincronizar";
    días 31 dic 2026 (semana 28 dic - 3 ene), 29 sep 2027 y 29 feb 2028.
  - Capturas de los casos límite, arrastre real de una tarea sin hora, semántica y tamaños, y una
    escala de letra no lineal como la de Android 14.

### Criterios de aceptación

- [x] Cuadrante Semana y Día: ninguna fecha, número de día ni hora del eje cortada o partida en
  ninguna combinación. Mínimo real: 11 sp.
- [x] Calendario, tira de días (semana y mes) y título del periodo: enteros en todas.
- [ ] Calendario en amplio, fecha del día elegido: se parte (hallazgo 1).
- [x] Letra 100 %: desde 1100 dp el periodo sigue en la barra como en la lámina 13; a 1099 dp es el
  diseño medio. Sin solapes en la barra en ninguna combinación.
- [x] Goldens (1787b99 frente a e2fc49a, los cuatro): solo cambia la columna de horas (cuatro en
  total: día claro y oscuro 0,48 %, semana compacta 0,51 %, amplia 0,17 %; diferencia máxima 56 de
  255). Es suavizado.
- [x] Accesibilidad: las etiquetas de cabecera ("Hoy, miércoles 9 de diciembre", "Abre el día"), de
  las flechas y de la fecha no cambian. Cabecera de 48 dp o más de alto y flechas de 48x48. A 360 dp
  cada día mide 44 dp de ancho, como en `main` (siete columnas no caben a 48).
- [x] Arrastre de una tarea sin hora (360, 900 y 1280 dp; 100 y 200 %): la guía aparece, su hora
  se lee entera y al soltar se asigna.
- [x] `git diff c99345c..HEAD --stat`: solo app e informes. Sin atribuciones ni
  `.claude/settings.json`.
- [x] Hallazgos anteriores: 1 (cabecera de días) corregido; 4 (línea en blanco) corregido; 5
  (tests) corregido para el Cuadrante; 2 (título cortado) corregido con escala lineal (ver
  hallazgo 2); 3 (la fecha no crece en la barra) sigue.

### Hallazgos

1. **[medio]** (**repetido**: fecha cortada; el guardia no mira el Calendario) La fecha del día
   elegido (`_CabeceraAmplia`, `apps/app/lib/features/schedule/calendar_screen.dart`) comparte fila
   con "Nueva tarea" en una columna estrecha y se parte por mitad de palabra o de año.
   - Pasos: Calendario, ventana de 1100 a 1200 dp, letra al 130 % o más.
   - Obtenido: a 1100 dp y 130 %, "Miércoles, 29 de se / ptiembre"; a 1100 y 150 %, "Hoy · miérco /
     les, 9 de dici / embre"; a 175-200 % se parte también "2027" y a 200 % la fecha baja letra a
     letra, desborda la columna (124 a 348 px) y parte queda oculta. También "3 tareas · 0 hechas".
   - Combinaciones: 1100 (130-200 %), 1150 (150-200 %), 1200 (175-200 %). Desde 1280 y a 100 %, no.
   - Esperado: la fecha se lee con las palabras y números enteros.
   - Guardia propuesto: en `cuadrante_periodo_test.dart`, `_seLeeEntero` (con `unaLinea: false`)
     para `calendario-titulo-dia` y `calendario-recuento` a 1100, 1150 y 1200 dp con 130, 150 y
     200 %, sin excepciones. Corrección posible: que "Nueva tarea" baje de línea (`Wrap` o
     `LayoutBuilder`) y el título use todo el ancho.
2. **[leve]** (**repetido**: título cortado) La regla "1100 dp por cada 100 % de letra" usa
   `textScalerOf(context).scale(1100)`. En Android 14 o posterior la escala no es lineal y a partir
   de 100 sp es 1:1, así que devuelve 1100 con cualquier tamaño de letra: en una tableta apaisada el
   periodo se queda en la barra y "Cuadrante" se corta (31 de 135 dp a 1100 con la curva de 200 %).
   La fecha no se corta. Windows usa escala lineal y no le afecta. La fila 70 de `diferencias.md`
   promete que el título cabe entero.
   - Guardia propuesto: calcular el factor con un tamaño de texto real
     (`scale(16) / 16 * 1100`) y probar `DayScreen` con un `TextScaler` no lineal a 1100 dp.
3. **[medio, fuera de este cambio]** Las etiquetas de la barra inferior se parten ("Calendari / o",
   "Cuadrant / e") a 360 dp **ya con el 130 %**, no solo al 200 %. Es igual en `main`. No son fechas,
   pero incumple SC-005 de la spec 005 y `accesibilidad_test.dart` no lo detecta. Guardia propuesto:
   en ese test, ninguna palabra partida en `nav-bar` a 360 dp y 130 %. Para tarea aparte.
4. **[leve]** (ya salió: hallazgo 3 anterior) En la barra la fecha no crece con la letra. Al cruzar
   el umbral (p. ej. 1429 a 1430 dp al 130 %) pasa de unos 21 px en fila propia a unos 13 px en la
   barra. No se corta.

### Sobre la desviación de la lámina 13

Es razonable: con letra al 100 % no cambia nada desde 1100 dp, está anotada (fila 70) y evita el
desbordamiento de la barra. No bloquea ni exige decisión previa; basta con que Manuel la vea junto
con las demás diferencias.

### Observaciones

- Cada día de la cabecera se reduce por separado: con letra grande "Miércoles 30" se ve bastante más
  pequeño que "Lunes 28". Se lee.
- Los bloques de la semana acortan con puntos suspensivos el título y el rango horario
  ("09:00–1…"), también al 100 % cuando se solapan. Es anterior y no son fechas.
- A 320 dp con 130 % o más, el título "Calendario" sale como "Calen…" (igual en `main`).
- A 320 dp con 200 % el periodo del Cuadrante ocupa cinco líneas; entero, pero deja poco eje.

## Tercera revisión (commit 78a902b) · 2026-12-14

**Resultado:** PASS

Los tres hallazgos de la segunda revisión están resueltos. Solo quedan leves. El resultado de la
cabecera de este informe (FAIL) es el de la primera revisión; vale este.

### Tests ejecutados

- Windows: `flutter analyze` (sin avisos) y `flutter test --exclude-tags golden` (1352 aprobados,
  0 fallidos).
- Linux (`taskillo-goldens:3.50.1`, con `apps/app/android`): `flutter analyze` (sin avisos) y la
  batería no golden (1352 aprobados, 0 fallidos).
- `scripts/goldens.sh --check`: 38 aprobados. 78a902b no cambia ninguna referencia.
- `pnpm typecheck`: sin errores.
- En una copia de la app fuera del repositorio (no queda nada en el worktree):
  - Guardias sin el arreglo, devolviendo a ab2ce65 un fichero de producción cada vez: los cuatro
    fallan. `calendar_screen.dart` (fecha partida a 1100-1200 dp), `app_shell.dart` (320 y 360 dp
    desde 130 %), `top_bar.dart` (320 dp desde 130 %) y `day_screen.dart` (escala no lineal).
  - Capturas del Calendario a 1100 dp (100, 130, 150 y 200 %; también a 500 dp de alto), 1200 dp
    (175 %) y 1600 dp (200 %); barra inferior a 320 y 360 dp (100, 130 y 200 %); pestañas, Sin
    fecha, Plantillas, formulario y grupo nuevo; barra con texto en negrita y márgenes laterales.

### Criterios de aceptación

- [x] Fecha del Calendario amplio: entera a 1100-1600 dp con 100-200 %. «Nueva tarea» baja cuando
  no cabe; con poca altura la cabecera se desplaza con la lista y el botón recibe foco y abre el
  formulario. La columna de detalle no cambia. A 100 % sigue como la lámina 12.
- [x] Barra inferior: cinco etiquetas enteras, en una línea, a 320-599 dp con 100-200 %.
- [x] Escala no lineal a 1100 dp: periodo en su fila y «Cuadrante» entero.
- [x] Títulos de `TopBar` (pestañas, Sin fecha, Plantillas): enteros; mínimo real 22 sp.
- [x] Cuadrante, regresión: cubierto por sus tests y los goldens; captura a 320 dp sin cortes.
- [x] `git log c99345c..HEAD` sin atribuciones; `git diff c99345c..HEAD --stat` solo app e
  informes, sin `.claude/settings.json`.

### Sobre el límite de escala de la barra inferior

Aceptable y no necesita decisión previa de Manuel. Material ya limita estas etiquetas a 1,3; aquí
el tope baja a lo que cabe (13,6 px a 360 dp; 12 px a 320 dp; 11,05 px a 320 dp con negrita y
12 dp de margen a cada lado). SC-005 pide que nada se corte ni se solape a 130 % y 360 dp, y se
cumple; el lector de pantalla recibe la etiqueta completa y el resto de la pantalla sí crece. La
contrapartida es que quien sube la letra casi no ve crecer las pestañas: está anotada en la fila
72 de `diferencias.md` para que Manuel la acepte o no con las demás. A 320 dp «Calendario» y
«Cuadrante» quedan a unos 2,5 px: se leen, pero justas (con 100 % de letra ya era así).

### Hallazgos

1. **[leve]** (ya salió: título cortado) Los títulos «Nueva tarea» (320 dp desde 130 %, 360 dp al
   200 %) y «Nuevo grupo» (320 dp al 200 %) acaban en puntos suspensivos. `task_form.dart` y
   `group_form.dart` usan su propia `AppBar`, no `TopBar`, y esta rama no los toca. A 360 dp y
   130 % (SC-005) se leen enteros. Para tarea aparte.
   - Guardia propuesto: en `_pestanasEnteras` (`accesibilidad_test.dart`), abrir `/tareas/nueva`
     y `/grupos/nuevo` y aplicar `seLeeEntero` al título; corrección, el mismo `FittedBox` de
     `TopBar`.
2. **[leve]** (nuevo en 78a902b) Con la ventana compacta por debajo de 5 dp de ancho (también
   0x0), `_escalaDeEtiquetas` devuelve un valor negativo y salta el `assert`
   `maxScaleFactor >= minScaleFactor` de `withClampedTextScaling`. Visto solo forzando el tamaño
   en un test; con 280 dp no hay error. En uso normal no se alcanza ese ancho.
   - Guardia propuesto: `math.max(0.0, ...)` al devolver la escala y un test que ponga la vista a
     tamaño cero sin excepciones.
3. **[leve]** Con «Nueva tarea» debajo, la cabecera va dentro de la lista y conserva el
   desplazamiento: al elegir otro día con la lista bajada, la fecha queda arriba, fuera de la
   vista, hasta subir (por lectura del código). Solo con letra grande.
4. **[leve]** (sigue) En la barra superior la fecha del periodo no crece con la letra.

### Condiciones abiertas

- Manuel: ver las filas 68-72 de `diferencias.md`.
