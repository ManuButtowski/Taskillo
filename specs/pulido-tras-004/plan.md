# Plan: Pasada de pulido tras la 004

**Spec**: `specs/pulido-tras-004/spec.md` · **Rama**: `pulido-tras-004` · **Fecha**: 2026-11-30

## Resumen

Veintiocho puntos de deuda de las specs 001 a 004, sin funcionalidad nueva. Se ejecutan en seis
bloques, con las tareas que cambian el contrato (PU-08), tocan la sincronización (PU-11, PU-15,
PU-16) o la privacidad (PU-09) bien delimitadas. No hay `data-model.md`, `research.md` ni
`contracts/`: el esquema de datos no cambia y el único cambio de contrato (límites de fecha en Zod)
se describe aquí. Las decisiones están en `.claude/informes/pulido-tras-004/decisiones.md`.

## Contexto técnico

Igual que la 004: Dart/Flutter (drift, Riverpod, go_router) en `apps/app`; TypeScript, Hono, Zod y
Drizzle en `apps/api`; C++ de Win32 en `apps/app/windows/runner`. Tests con Vitest y `flutter test`.
Sin dependencias nuevas (principio IV): el mutex es Win32 puro; el icono de notificación es un
recurso Android; Dynamic Color no se añade.

## Constitution Check

| Principio | Cumple | Nota |
| :--- | :--- | :--- |
| I Fricción cero | Sí | Todo es corrección; PU-21 mejora el foco de la alta rápida |
| II Privacidad soberana | Sí | PU-09 cancela alarmas con títulos al caducar la sesión; PU-15 y PU-17 no exponen datos; los logs de la purga siguen sin datos de filas (PU-14) |
| III Local-first | Sí | Nada obliga a tener red; PU-16 solo adelanta el ciclo al recuperarla |
| IV Coste 0 € | Sí | Sin dependencias nuevas ni servicios |
| V Portabilidad | Sí | PU-03 y PU-07 son de Windows; PU-09, PU-10 y PU-21 (icono) de Android; PU-05 vale en ambos |
| VI Alcance mínimo | Sí | Solo la lista de `specs/README.md`; Dynamic Color queda fuera |
| VII Tests primero | Sí | Cada tarea con lógica escribe antes el test y lo ve fallar (PU-01, 02, 04, 05, 07, 08, 09, 10, 11, 12, 13, 14, 15, 16, 22, 23, 27). Las de diseño (PU-18 a PU-21, PU-24, PU-25) llevan widget tests de lo comprobable |
| VIII Un contrato, dos lenguajes | Sí | PU-08 cambia Zod, `pnpm contrato` y `dart run swagger_parser` en la misma tarea; se suben `openapi.json` y los modelos |

## Orden y razón

1. **Bloque 1, cimientos:** D1 va primero (decisión del cierre de la 002). Después el test de rutas
   con el router real, que protege las pantallas que se tocan en los bloques 2 y 5. Luego la
   instancia única (PRE), S3, S4 (PRE) y S6.
2. **Bloque 2, revisión de diseño y deuda baja de la 004:** la revisión `/impeccable` de las
   pantallas 001 a 004 se hace una sola vez y alimenta los bloques 2, 5 y la lista de `cierre.md`.
3. **Bloque 3, antes del despliegue:** mover la base de Windows, límites de fecha (contrato) y las
   dos alarmas de Android. Van juntas para repetir una sola vez las pruebas manuales de alarmas.
4. **Bloque 4, API y sincronización (002):** D2, D7, D8, D11 a D15 y D3. Es el bloque con mayor
   riesgo para D4: PU-15 y PU-16 [OPUS] no pueden alargar el sondeo ni añadir pasos al ciclo.
5. **Bloque 5, 003 y diseño restante:** `HH:MM` mal formada [OPUS], zona al volver a primer plano,
   D17 y los puntos 17 y 19 (c) a (g) de la 003.
6. **Bloque 6, cierre:** guiones manuales, batería completa y documentación.

## Detalles técnicos que condicionan las tareas

- **PU-01.** En `_renovar` se lee el refresh token antes del `await`. Arreglo: tras el `await`, antes
  de `tokens.clear()` y `onSesionCaducada()`, releer el refresh token y borrar solo si sigue siendo el
  usado. El test de la carrera usa `Completer` para controlar el orden.
- **PU-03.** `CreateMutexW(nullptr, TRUE, L"Local\\com.devkomp.taskillo.instancia")` al principio de
  `wWinMain`, antes de crear la ventana. Si `GetLastError() == ERROR_ALREADY_EXISTS`: `FindWindowW`
  por la clase de la ventana del runner (`FLUTTER_RUNNER_WIN32_WINDOW`) y el título, `ShowWindow(SW_RESTORE)` si
  está minimizada, `SetForegroundWindow` y salir con `0`. El nombre del mutex va con `Local\` (por sesión de usuario).
- **PU-05.** Función pura `validarApiBaseUrl(String, {required bool release})` en `core/config.dart`;
  se llama al construir el cliente. Hosts permitidos con `http` solo en release: `localhost` y `127.0.0.1`.
  `10.0.2.2` solo se admite en debug.
- **PU-07.** `drift_flutter` abre en `getApplicationDocumentsDirectory()`. Se pasa
  `native: DriftNativeOptions(databasePath: ...)` con `getApplicationSupportDirectory()` y, antes de
  abrir en Windows, si existe `Documents\taskillo.sqlite` y no existe la nueva, se mueve
  el fichero con sus `-wal` y `-shm`. Android no cambia (ya usa la carpeta privada de la app). Hay que mantener
  la apertura desde segundo plano (`enSegundoPlano`) con la misma ruta.
- **PU-08.** `DATE_PATTERN` ya valida el formato en `apps/api/src/sync/schemas.ts`. Se añade un
  refinamiento común `DateOnly` que exige `2000-01-01 <= fecha <= 2100-12-31` y se aplica a
  `scheduledDate`, `recurrenceStart`, `recurrenceEnd`, fechas de excepciones y completados y a los parámetros
  de rango de las rutas. En OpenAPI se refleja como `minimum`/`maximum` de la cadena de fecha con
  `description`; `pnpm contrato` regenera y el test de actualidad de la CI lo comprueba. No cambia el
  esquema de PostgreSQL. Antes de nada, una consulta (local) para confirmar que no hay filas fuera de rango.
- **PU-09.** `sesionCaducada` (`auth_providers.dart`) llama ya al servicio de alarmas en Windows (T022 de
  la 003). En Android: cancelar las notificaciones programadas, vaciar `scheduled_alarms` y cancelar
  la tarea periódica de `workmanager`. Se reutiliza el camino del cierre de sesión explícito.
- **PU-10.** En el arranque del servicio de alarmas y en `AppLifecycleState.resumed`, recorrer las
  filas futuras de `scheduled_alarms` y reprogramarlas con el mismo id. El coste es acotado (14 días).
- **PU-11 / PU-15 / PU-16.** Se tocan `apps/app/lib/sync/`. Cada tarea declara en su commit que el
  sondeo (25 s) y el número de pasos del ciclo no cambian, y QA lo comprueba con `git diff` de ese
  directorio. Si PU-16 exige tocar el planificador, se vuelve a medir SC-001 de la 002 (PU-M8).

## Qué no se toca

`apps/api/src/db/schema.ts` y las migraciones; el esquema local de drift; el motor de ocurrencias;
`.claude/settings.json`.

## Verificación

Batería por tarea (solo lo afectado) y completa al cerrar el bloque 6: `pnpm test`, `pnpm typecheck`,
`pnpm build`, `pnpm contrato` (sin diff), `flutter analyze`, `flutter test`, `dart run swagger_parser` y
`dart run build_runner build` (sin diff), `actionlint` si se toca un workflow. Pruebas manuales: tareas `[MANUEL]`.
