# QA 006-widget-y-notificacion · Bloque 6 · segunda revisión · 2026-12-15

**Resultado:** FAIL

Solo las correcciones de los hallazgos 1 y 2 de `qa-2026-12-15-bloque-6.md`: commits `c6327b7` y
`4e72c02`. **Los dos fallos están corregidos** (comprobado en emulador). El `FAIL` es únicamente
porque el guardia del doble toque no vigila que el receptor use la ventana (hallazgo 1 de abajo).

## Tests ejecutados

| Comando | Resultado |
| :--- | :--- |
| `./gradlew :app:testDebugUnitTest --rerun` | 21 aprobados (15 `TodayModelTest`, 6 `TodayTextsTest`) |
| `flutter test --exclude-tags golden test/features/today_widget` | 68 aprobados, 0 fallidos |
| `flutter analyze` | Sin incidencias |
| `flutter build apk --debug` | Correcto |

`pnpm typecheck` no se repitió: los dos commits no tocan `apps/api` ni `packages/`.

### Guardias, rompiendo lo que vigilan (cambios temporales, ya restaurados)

| Rotura | Resultado |
| :--- | :--- |
| `acceptsTap` devuelve siempre `true` | Falla 1 JUnit (bien) |
| Se quitan `acceptsTap` y los dos `markTap` de `TodayActionReceiver` | **Todo en verde** (mal) |
| `setWindow` vuelve a `setAndAllowWhileIdle` | Falla `kotlin_contract_test` (bien) |
| Ventana de 1 h en vez de 10 min | Falla `kotlin_contract_test` (bien) |

### Emulador

`Taskillo_Pixel` (API 36) en `-read-only`, con `adb root`; cerrado al acabar. Widget colocado en el
inicio, instantánea de prueba con cinco tareas por día y sin registro del `callbackDispatcher`, como
en la primera revisión.

**Doble toque en la primera casilla** (ocurrencias ocultas tras cada caso):

| Pausa entre toques | Proceso caliente | Proceso frío |
| :--- | :--- | :--- |
| 0 ms | 1 | 1 |
| 50 ms | 1 | 1 |
| 200 ms | 1 | 1 |
| 800 ms | 2 | 1 |
| 1500 ms | 2 | 2 |

Con 800 ms y 1500 ms el segundo toque es intencionado y completa la siguiente, como debe. En frío a
800 ms sale 1 porque la marca se renueva al soltar el proceso.

**Cambio de día:** `dumpsys alarm` da `NEW_DAY`, `origWhen=2026-12-16 00:01`, `window=+10m0s0ms`.

**Doze** (reloj a las 23:59:30, batería desconectada, pantalla apagada, `deviceidle force-idle`):

- 00:08:41: `IDLE`, la alarma seguía pendiente, aplazada por `device_idle` (+50 min).
- 00:08:46: pantalla encendida y `deviceidle unforce`. La captura inmediata aún enseñaba "mar 15 dic".
- 00:08:53: `ACTIVE`, alarma ya entregada y reprogramada para el 17, widget en "mié 16 dic" con las
  tareas del 16.

## Juicio sobre Doze y US1-6

**US1-6 se cumple en la práctica.** El widget solo se puede mirar con la pantalla encendida, y
encenderla saca el móvil del reposo y entrega la alarma en segundos (7 s o menos en la prueba). Puede
verse un instante el día anterior justo al encender; es aceptable. Además, la alarma es de tipo `RTC`
(sin despertar), así que con la versión anterior tampoco repintaba con el móvil dormido: el cambio a
`setWindow` no empeora nada apreciable. Con el móvil en uso a medianoche el retraso es como mucho de
10 min, ya anotado en R10.

Límites de la prueba: el reposo fue forzado (no natural), solo API 36, y sin las restricciones de
ahorro de batería de fabricante; conviene mirarlo en el móvil de Manuel en T031.

## Criterios de aceptación

- [x] Caso límite "doble toque en la casilla: un solo completado" (quickstart 6): emulador y JUnit.
  `Completar siguiente` se revisará con T023.
- [x] US1-6 (medianoche): `dumpsys alarm` y prueba con Doze.

## Hallazgos

1. **[medio]** (**repetido**: cableado sin test, QA de los bloques 2, 4 y 5 de la 006) El JUnit
   prueba la función pura `acceptsTap`, pero nada falla si `TodayActionReceiver` deja de llamarla:
   el hallazgo grave del doble toque podría volver con la CI en verde. El guardia propuesto en la
   primera revisión se implementó tal cual y se quedaba corto en esto.
   - Pasos: borrar de `TodayActionReceiver.kt` la línea `if (!TodayStore.acceptsTap(context)) return`
     y las dos de `TodayStore.markTap(context)`; ejecutar los JUnit y `kotlin_contract_test.dart`.
   - Esperado: algún test falla. Obtenido: todo aprobado.
   - Guardia propuesto: en `apps/app/test/features/today_widget/kotlin_contract_test.dart`, como el de
     la ventana, leer `TodayActionReceiver.kt` y exigir que `TodayStore.acceptsTap(context)` aparezca
     antes de `TodayStore.hide(` y que `TodayStore.markTap(context)` aparezca dos veces. Actualizar la
     fila de `reglas-de-errores.md`.

2. **[leve]** `tasks.md`, T020, sigue diciendo que la medianoche usa `setAndAllowWhileIdle`; R10 y el
   código usan `setWindow`. Que lo ajuste quien corrija, o el Director.

3. **[leve]** `TodayModel.kt`: `fun key(...) ="..."` perdió el espacio tras el `=` en `c6327b7`.

Los hallazgos 3, 4 y 5 de la primera revisión (API 26/31/34, 2×2 recortado y contrato Dart ↔ Kotlin)
no entraban aquí y siguen abiertos.

## Para volver a revisar

Solo el hallazgo 1: el test nuevo y que falle al quitar la llamada. No hace falta emulador.
