# QA 007-gamificacion · bloque 2 (T006 a T009) · 2026-12-15

**Resultado:** FAIL

Motivo: un hallazgo **repetido** sin guardia (hallazgo 1, el cableado de la zona del perfil en la app no lo vigila ningún test, la misma clase de error que ya figura en `reglas-de-errores.md` para la 006) y un hallazgo medio (hallazgo 2) que conviene resolver antes de cerrar la spec. Lo demás pasa.

## Tests ejecutados
- `flutter analyze`: sin problemas.
- `flutter test --exclude-tags golden`: 1633 aprobados, 0 fallidos.
- `scripts/goldens.sh --check` (Docker, Linux): 40 aprobados, exit 0 (incluye los goldens nuevos `detalle_copa_*` y los regenerados de filas y Calendario; el de Social no cambia aunque `AppIcons.trophy` pasa a `emoji_events`).
- `dart run swagger_parser` y `dart run build_runner build`: sin diferencias en git.
- `cd apps/app/android && ./gradlew :app:testDebugUnitTest` (y otra vez con `--rerun`): BUILD SUCCESSFUL. El bloque no toca Kotlin.
- Pruebas adversarias propias (ficheros temporales, ya borrados, no se suben):
  - **Migración:** bases v1, v2, v3 y v4 (ficheros reales) migradas a v5 frente a una base nueva: mismas columnas (tipo, nulabilidad, valor por defecto, clave) e índices, incluido `idx_task_completions_cup_date`; las únicas diferencias son dos índices (`idx_sync_outbox_row`, `idx_task_groups_order`) que las propias fixtures v1/v2 del test existente no crean (anterior a este bloque). La cola de la v4 se conserva. Reabrir tras migrar no hace nada. Tres conexiones a la vez sobre un fichero v4, 15 rondas: ninguna falla, versión 5, dos completados. Migración v2 cortada a mitad (índice con el nombre nuevo): queda en v2 sin tablas nuevas y el segundo intento abre en v5 con el grupo intacto.
  - **Día de copas Dart frente a PostgreSQL 16 real:** 110 020 pares (zona, instante) comparados con `(ts AT TIME ZONE zona)::date`: barrido cada 7 minutos en los cambios de hora de marzo y octubre de 2026 en Europe/Madrid, America/New_York, Australia/Lord_Howe (30 min), Pacific/Chatham, Asia/Kolkata, Pacific/Kiritimati y America/Sao_Paulo, barrido cada 5 minutos en el cambio de año en las 404 zonas que PostgreSQL y `Intl` conocen, y 40 instantes aleatorios 2026-2031 por zona. **0 diferencias** donde Dart conoce la zona (ver hallazgo 2 para las que no).
  - `allocateCups`: ids en mayúsculas y minúsculas con la misma hora (gana la minúscula `a...` sobre `B...`, igual que el `uuid` de PostgreSQL), tope 0, tope 1, lista vacía y solo borrados. Los 11 casos de `copas.json` pasan en Dart; los de TypeScript los cubrió el bloque 1.
  - **Rendimiento de `cupMarksProvider` con 21 900 completados** (3 años a 20 por día, JIT de depuración en Windows): leer la tabla entera 56 ms; `CupMarks.from` 5-17 ms con copas confirmadas, 16 ms con todo provisional y 53 ms si ninguna fila tiene `cupDate` (hay que calcular el día de cada una). Cada cambio de completados rehace esto: sin problema.

## Guardias (mutaciones temporales, revertidas con `git checkout`)
| Mutación | Resultado |
| :--- | :--- |
| Desempate por id invertido / sin pasar a minúsculas en `allocateCups` | Fallan 2 y 1 tests de `cups_test.dart` |
| `localCupDate` siempre en UTC | Fallan 10 tests (casos de zona de `copas.json` y repositorio) |
| `_writeCompletion` con `pointsAwarded = 1` | Fallan 4 tests (repositorio y widget) |
| `_writeCompletion` con día de copas en Asia/Tokyo en lugar de la zona del perfil | Fallan 3 tests |
| Adaptador sin `cupDate` / sin `pointsAwarded` del servidor | Fallan 2 y 3 tests de `sync_engine_test.dart` |
| `kSyncSchemaVersion = 3` | Falla `local_session_test.dart` |
| Migración sin crear el índice / sin la condición `from >= 3` | Fallan 2 y 5 tests de `database_migration_test.dart` |
| Estimación de `CupMarks` sin tope (999) | Fallan 5 tests de `cup_display_test.dart` |
| `background_services.dart` con otra zona (Asia/Tokyo) | Falla 1 test de `widget_actions_test.dart` |
| **`tasks_providers.dart` con otra zona (Asia/Tokyo), suite entera** | **Nada falla** (hallazgo 1). Con `'UTC'` sí falla un test, pero solo porque `'UTC'` es una de las zonas que Dart no conoce (hallazgo 2), no porque alguien vigile el cableado |

Las guardias de la migración 4 a 5 (atómica, repetible, dos conexiones) y de `ensureOwner` (borra los completados sin cola, conserva los que tienen cola) existen y las rompen las mutaciones anteriores. No hay entradas nuevas en `reglas-de-errores.md` para este bloque (hallazgo 4).

## Criterios de aceptación
- [x] US1, copa provisional y sin conexión (FR-006, principio I): completar deja una fila con `pointsAwarded = null` y el día de copas de la zona del perfil (23:59 y 00:01 en Madrid, zona UTC-11 desde el widget); comprobado por los tests del repositorio y del widget y por las mutaciones M3, M4 y M11.
- [x] FR-003 desde el cliente: el payload del `push` de un completado solo lleva `taskId`, `occurrenceDate` y `completedAt` (test de `tasks_repository_test.dart` y de `widget_actions_test.dart`); `completedAt` solo sale de `_now()` o de la copia de `splitFrom`, ninguna pantalla lo recibe.
- [x] Desmarcar y volver a marcar deja una sola fila provisional; `splitFrom` copia los completados con el día recalculado; el resultado del `push` o el `pull` convierten la fila en confirmada y una copa que el mismo lote retira se corrige (guardia propuesta en el bloque 1, hallazgo 1).
- [x] Migración y `kSyncSchemaVersion` 4: ver pruebas y guardias anteriores.
- [x] Estados de copa en la fila, la ficha y el total del día: confirmada, sin copa por tope, provisional y provisional fuera del tope ("Sin copa: tope diario alcanzado" más "Pendiente de confirmar"); etiquetas semánticas "Copa conseguida" y "Copa pendiente de confirmar"; textos en español; iconos por `AppIcons`; la bandeja "Sin fecha" pasa su copa y sus tests siguen en verde. Accesibilidad a 360 dp con letra al 130 % en claro y oscuro (caso nuevo de `accesibilidad_test.dart`). Contraste del trofeo: `warning` claro `#B26A00` sobre blanco 4,2:1 (icono, mínimo 3:1) y `#FFB74D` en oscuro; el texto "pendiente" y "N copas" usa `onSurfaceVariant`.
- [ ] Cableado de la zona del perfil en la app real (`tasksRepositoryProvider`): sin test (hallazgo 1).

## Hallazgos
1. **[medio]** (**repetido**: es la clase "cableado sin test" que ya anotan las entradas de la 006 T024 y T026 de `reglas-de-errores.md`, y la mutación no la detecta) Nada vigila que `tasksRepositoryProvider` pase la zona del perfil a `TasksRepository`.
   - Pasos: en `apps/app/lib/features/tasks/tasks_providers.dart` cambiar `timeZone: () => zona,` por `timeZone: () => 'Asia/Tokyo',` y ejecutar `flutter test --exclude-tags golden`.
   - Esperado: falla algún test. Obtenido: 1633 aprobados (solo el `timeZone` del segundo plano y el del repositorio con zona inyectada están vigilados). Con esa mutación, un usuario de Madrid que completa a las 00:30 queda con el día de copas del día anterior o siguiente y ve el total del día equivocado hasta que llega el `pull`.
   - Guardia propuesto: test de widget o de proveedor con el `tasksRepositoryProvider` real y una sesión activa con `timezone: 'Pacific/Pago_Pago'`: completar con el reloj en 08:00 UTC y comprobar `cupDate` del día anterior; y que sin sesión use la zona del dispositivo. Anotarlo en `reglas-de-errores.md`.
2. **[medio]** Una zona que el servidor acepta y que Dart no conoce hace que completar lance `LocationNotFoundException` y revierta la transacción. El servidor valida con `Intl` (`canonicalTimezone`); la base de zonas del paquete `timezone` (`latest.dart`) no trae unas 100 zonas válidas: `Europe/Amsterdam`, `Europe/Oslo`, `Europe/Stockholm`, `Europe/Copenhagen`, `Europe/Luxembourg`, `Europe/Monaco`, `Atlantic/Reykjavik`, `Asia/Kuala_Lumpur`, `Africa/Accra`, `Pacific/Midway`, `UTC`, etc. (lista completa al reproducir).
   - Pasos: en un test, `localCupDate(DateTime.utc(2026), 'Europe/Amsterdam')` (o `localDateIn` de `alarms/time_zones.dart`) lanza `LocationNotFoundException`. Con un perfil con esa zona, `TasksRepository.complete` de una tarea con fecha lanza y no escribe nada; `runWidgetAction` lo deja pasar (solo captura `ArgumentError`) y `workmanager` reintenta.
   - Esperado: completar funciona con cualquier zona que el servidor acepte, o al menos el cliente cae a la zona por defecto sin perder el completado. Obtenido: no se puede completar. La parte de `localDateIn` ya fallaba antes de este bloque (el Calendario usa `todayProvider`), pero T008 lo extiende a la ruta de escritura, que antes no necesitaba la zona para una tarea con fecha, y el widget la ejecuta sin interfaz.
   - Guardia propuesto: test que lee `Intl.supportedValuesOf('timeZone')` (lista generada una vez en un JSON del contrato) y comprueba que `localCupDate` resuelve todas; o inicializar con `latest_all.dart`; o que el servidor solo acepte zonas que la app conozca; y en `_writeCompletion` un `try` que caiga a la zona del dispositivo con un aviso en el log. Decisión para el Director/Manuel porque toca el contrato de zonas.
3. **[leve]** `kSyncSchemaVersion` 4 borra los completados sin cola y reinicia el cursor: tras actualizar la app sin conexión, las tareas completadas aparecen como pendientes hasta el primer `pull`. Es el mismo mecanismo que la 006 con los grupos; solo se anota.
4. **[leve]** `reglas-de-errores.md` no tiene entradas para las guardias de T006 a T009 (cliente sin `pointsAwarded` ni `cupDate` en el `push`, migración 4 a 5 cortada, zona del perfil en el completado). Los tests existen; falta apuntarlos con el formato de las entradas "Preventivo" del bloque 1.
5. **[leve]** `dailyCupCapProvider` es 20 fijo hasta T012; si el servidor cambia `DAILY_CUP_CAP`, la estimación provisional del día y su total ("N copas · pendiente") se desvían hasta que llega el `pull`. Acotado a lo provisional.
6. **[leve]** `database_migration_test.dart` tiene `AppDatabase _abrir(List<String> sql) =>AppDatabase(` sin espacio (`dart format` lo cambiaría). La CI no comprueba el formato (84 ficheros del repositorio ya lo incumplen); solo cosmético.
7. **[leve]** Las fixtures v1 y v2 del test de migración no crean `idx_sync_outbox_row` ni `idx_task_groups_order`, así que no representan fielmente esas versiones; no afecta a esta migración (los índices que importan coinciden).

## Notas
- No hay hallazgos graves. Sin cambios en `.claude/settings.json` (su modificación previa no es mía). No se tocó el contenedor `api`; el contenedor de PostgreSQL solo recibió consultas de lectura (`pg_timezone_names`, `AT TIME ZONE`).
- El nombre de la zona en las pruebas de mutación: `'UTC'` no vale para mutar (lanza por el hallazgo 2); se usó `Asia/Tokyo`.
