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
