# QA 007-gamificacion · cierre de la spec · 2026-12-16

**Resultado:** PASS (con un hallazgo medio que recomiendo corregir y condiciones abiertas de Manuel)

Rama `007-gamificacion`, HEAD `bedc5ff`. Revisión de cierre: batería completa, criterios de la spec,
bloque 4 (pantallas) y bloque 5 (documentación y verificación). Los bloques 1 a 3 ya tenían QA en PASS.
No se ha modificado código; las mutaciones y sondas se hicieron con ficheros temporales y se revirtieron
(`git status` limpio salvo `.claude/settings.json`, que no es nuestro).

## Tests ejecutados (todo en primer plano o en segundo plano esperado hasta el final)

| Comando | Resultado |
| :--- | :--- |
| `pnpm typecheck` | OK (api y contrato) |
| `pnpm test` (API, PostgreSQL real) | 51 ficheros, **1251 aprobados, 0 fallidos** |
| `pnpm build` | OK |
| `pnpm contrato` | sin diferencias en git |
| `pnpm db:generate` | "No schema changes, nothing to migrate" |
| `flutter analyze` | No issues found |
| `flutter test --exclude-tags golden` | **1818 aprobados, 0 fallidos** |
| `scripts/goldens.sh --check` (Docker, Linux) | todos los goldens coinciden (50 en `estadisticas_golden_test.dart`, el resto de ficheros también) |
| `flutter build apk --debug` | OK |
| `dart run swagger_parser` | sin diferencias en git |
| `dart run build_runner build` | sin diferencias en git |
| `cd apps/app/android && ./gradlew :app:testDebugUnitTest` | BUILD SUCCESSFUL |
| Secretos en `git diff main` (claves PEM, contraseñas, `sk-`, `AKIA`, `api_key`) | ninguno |

Sondas y mutaciones temporales (revertidas con `git checkout`; todas con el guardia en rojo):

| Mutación | Guardia que falla |
| :--- | :--- |
| semanas del mes sin recortar al mes (`weeksOfMonth`) | `stats_queries_test` / `stats_providers_test` |
| quitar la etiqueta `Semantics` de la barra | `cup_bar_chart_test` |
| ocultar "Pendiente de confirmar" de la tarjeta | `cups_card_test` |
| barra provisional sin el 50 % | `cup_bar_chart_test` |
| quitar "Se aplica desde mañana" del diálogo | `streak_goal_test` |
| el ranking aplica un filtro de grupo | `group_ranking_test` / `stats_providers_test` |
| "mes siguiente" pasa del mes actual | `stats_providers_test` |

Sonda sin conexión a la ruta: sin sesión, `/perfil/estadisticas` redirige al login (no hay test propio de
esa ruta, solo el genérico de `/perfil`; ver hallazgo 4).

## Criterios de aceptación y requisitos

Cobertura: servidor `apps/api/test/cups/{casos,push-cups}.test.ts`, `test/db/gamification-schema.test.ts`,
`test/routes/gamification.test.ts`, `test/sync/{maintenance,concurrency}`; app `test/domain/cups/`,
`test/features/stats/`, `test/features/accesibilidad_test.dart`, `test/goldens/estadisticas_golden_test.dart`;
verificación manual en `verificacion.md`.

Requisitos:

- [x] FR-001 (1 copa por ocurrencia, también tareas del mismo día): `push-cups.test.ts` y casos de `copas.json`; verificado en Windows y Android.
- [x] FR-002 (min(completadas, tope), sin depender de orden ni dispositivo): casos compartidos en TS y Dart, concurrencia de dos `push` de 15 completados = 20; verificado a mano (22 completados = 20).
- [x] FR-003 (la decide el servidor; provisional sin conexión): el `push` ignora `pointsAwarded`/`cupDate` de la entrada (guardia); app con `points_awarded` NULL. **Parcial** en un caso: ver hallazgo 1.
- [x] FR-004 (desmarcar quita y revivir devuelve): `push-cups.test.ts` (bucle de 30 veces) y verificación C2.
- [x] FR-005 (por encima del tope cuenta como completada): `stats_queries_test` y verificación (69 completadas, 68 copas).
- [x] FR-006 (widget, notificación y segundo plano con las mismas reglas): mismo `push`; test del widget en `today_widget`; verificación C3 en Android.
- [x] FR-007 (día en la zona del perfil, sin reasignar): casos 23:59/00:01, 23 y 25 h, Asia/Kolkata, cambio de zona entre completados.
- [x] FR-008 (racha por meta; el día en curso no rompe): `streaks_test` con todos los casos de `rachas.json`.
- [x] FR-009 (racha actual y máxima coherentes tras desmarcar): derivada al leer, `stats_providers_test`.
- [x] FR-010 (meta de 1 al tope, rige desde mañana, exige conexión): `gamification.test.ts`, `streak_goal_test`, `gamification_repository_test`; verificación B5.
- [x] FR-011 (perfil: copas totales, por grupo, racha actual y máxima): tarjeta del Perfil y ranking por grupo.
- [x] FR-012 (gráficos mes y año, totales por semana y mes, global o por grupo): `cup_bar_chart_test`, `stats_queries_test`.
- [x] FR-013 (ranking por semana, mes, año y siempre, con "Sin grupo"): `group_ranking_test`; coherente con el cambio de Desarrollo (ver más abajo).
- [x] FR-014 (copas con el grupo actual de la tarea): `stats_queries_test` (mover grupo, tarea y grupo borrados).
- [x] FR-015 (sin conexión y provisionales distinguibles): consultas sobre drift; verificación sin red en Android. **Parcial**: hallazgo 1.
- [x] FR-016 (privado): ver sección de seguridad.
- [x] FR-017 (relleno de datos previos): `gamification-schema.test.ts` aplica la 0006 sobre una base migrada hasta la 0005 con completados vivos y borrados; `deploy/README.md` lo documenta.
- [x] FR-018 (español y spec 005, 360 dp con letra al 130 %): casos de estadísticas en `accesibilidad_test` (claro y oscuro, pautas de 48 dp, etiqueta y contraste de texto) y goldens; revisión de textos sin restos ("delAnio" ya corregido; no hay más).

Historias (escenarios):

- [x] Historia 1, escenarios 1 a 7: tests de servidor y de lista de la app (estados de copa confirmada, sin copa por tope y provisional) más verificación A/B/C. El escenario 6 (provisional y corrección al sincronizar) se vio en Android sin red y al reconectar.
- [x] Historia 2, escenarios 1 a 6: `streaks_test` y `gamification.test.ts` (meta con `Pacific/Kiritimati` y `Pacific/Pago_Pago`).
- [x] Historia 3, escenarios 1 a 6: `cup_bar_chart_test`, `stats_screen_test` (estado vacío), `stats_queries_test`; el 5 con la reserva del hallazgo 1.
- [x] Historia 4, escenarios 1 a 3: `group_ranking_test`; verificación "Siempre": Casa 43 + Trabajo 25 = 68 = total del Perfil.

Criterios de éxito:

- [x] SC-001: casos compartidos en servidor y app; cobertura real, con la excepción del hallazgo 1 (cifra transitoria sin conexión).
- [x] SC-002: verificación C2 (desmarcar en un dispositivo y corrección en el otro tras sincronizar) y `sync-two-clients`.
- [x] SC-003: `rachas.json` en Dart (y forma validada en TS).
- [ ] SC-004: **condición abierta (T022, Manuel)**. `stats_rendimiento_test` (21 900 completados en 3 años, 300 ms en total) está en verde en el PC; el SC pide medirlo en el móvil real. Sin comprobar en dispositivo.
- [x] SC-005: `stats_screen_test` cuenta 2 toques del Perfil al mes de un grupo.
- [x] SC-006: bucle de 30 desmarcar/marcar y 22 completados nunca pasan de 20 (servidor).

## Bloque 4 con lupa

- **Totales frente a datos**: semanas parciales (1–6 / 7–13 / ... / 28–31) suman exactamente el total del mes (mutación detectada y captura: 9 + 7 + 23 + 0 + 0 = 39); año suma los 12 meses; filtro por grupo y "Sin grupo" (`g.id IS NULL` cubre sin grupo, tarea borrada y grupo borrado); suma de grupos + "Sin grupo" = global (test y verificación 68). Provisionales: los días con alguno se reparten en Dart con el tope del día entero y se marcan, y la racha provisional se avisa por separado.
- **Textos**: sin restos de reemplazos erróneos. Todo en español y con tildes. Ver hallazgos leves 2 y 3.
- **`statsRankingProvider` sin filtro de grupo**: coherente con FR-013 ("ranking de los grupos del usuario") y con la historia 3, escenario 3, que habla de "gráficos y totales" y no de ranking; un ranking filtrado a un grupo sería una fila. Está documentado en `spec.md` y `CLAUDE.md` y un test lo guarda (la mutación en rojo). Aceptable.
- **Accesibilidad**: cada barra, fila de semana, fila de ranking, dato de la tarjeta y chip de filtro tienen etiqueta semántica en español (con "pendiente de confirmar"); botones de periodo, meta y chips con alto mínimo de 48 dp; pautas de 48 dp, etiqueta y contraste de texto comprobadas en 360 dp con letra al 130 % en claro y oscuro. El contraste no textual de las barras (color primario sobre superficie y 50 % con borde) no se mide con número; a ojo en las capturas es suficiente. TalkBack en dispositivo no se ha probado (condición abierta).
- **Adaptabilidad**: compacto/medio (una columna de 720 dp) y amplio (dos columnas) con goldens en claro y oscuro y capturas en Windows (los tres anchos) y Android (compacto). Ancho medio en Android no probado a mano; lo cubren el golden de medio y el test de anchos (sin dispositivo).
- **Ruta con sesión**: `/perfil/estadisticas` cuelga del `StatefulShellRoute` y el `redirect` global manda a `/entrar` sin sesión (sondado). La copia de gamificación se borra al cerrar sesión, al caducar la sesión (también desde segundo plano) y al cambiar de usuario.
- **Diseño frente a la spec 005** (capturas en `capturas/`): componentes compartidos (`TopBar`, `GroupChip`, `AppNotice`, `EmptyState`), colores por tema, jerarquía clara (filtro, selector, gráfico, racha, ranking). Sin hallazgos de diseño relevantes más allá de los leves 2 y 3.

## Observaciones de `verificacion.md`

(a) **Cifra tras desmarcar sin conexión**: reproducido con una sonda (día con 23 completados: 20 copas y 3 a 0; se borran 4 de las que tienen copa): `dailyTotals` devuelve `16 copas, 16 confirmadas, 19 completadas`, sin marca de provisional, cuando la regla da 19. Es el hallazgo 1: no cumple del todo FR-003/FR-015 ni SC-001 en la vista sin conexión; recomiendo **corregirlo** (el arreglo es pequeño) antes de T022 en lugar de solo documentarlo.
(b) **"Dispositivos" con "No hay conexión" tras reconectar**: anterior a la 007 (pantalla de Perfil de la spec 001); se anota como **deuda**, no como fallo de esta spec.
(c) **429 de `POST /auth/login`**: la app solo llama a `/auth/login` en el inicio de sesión que pide el usuario (`auth_repository.dart`, con un único reintento por el dispositivo); ni el segundo plano, ni la sincronización, ni la gamificación lo usan (esos usan el refresh token). Los límites son 10 por IP cada 15 min y 5 fallos por correo+IP. No se provoca en uso normal; los guiones de prueba sí lo agotan.
Lo no probado a mano: B1 lo cubren el test de estado vacío y el golden "sin copas"; B6 lo cubren las pruebas de consultas (grupo movido, tarea borrada, grupo borrado) y de la API; ancho medio en Android lo cubre el golden de medio.

## Documentación

- `CLAUDE.md` (sección "Gamificación (spec 007)"), `deploy/README.md`, `specs/README.md`, `docs/especificacion.md` §5.2 (nota "Racha" actualizada), `spec.md` (decisiones de Manuel e implementación T014) y `tasks.md` (T001 a T021 marcadas, T022 abierta) coinciden con el código: función SQL, `DAILY_CUP_CAP` (1 a 1000, 20 por defecto, en `.env.example`), `purgeGuard`, `statsRankingProvider`, ruta, casos compartidos.
- Despliegue bien explicado: la API antes que la app (base local v5, sincronización v4); migración 0006 con el relleno en la misma transacción a tope 20 fijo y la forma de repetirlo con `SELECT cups_recompute_all(<tope>)`; aviso de bajar el tope con metas ya guardadas.
- Ver hallazgo 5 (leve): el bloque `-- Fase 3` de `users` en §5.2 sigue listando las columnas de racha que ya no existen, y solo la nota inferior lo explica.

## Seguridad y privacidad (principio II)

- `GET/PUT /me/gamification` exigen Bearer (`requireAuth`, 401 en test) y leen o escriben por `user_id` del token; `streak_goals` tiene cascada con el usuario; las metas de otro usuario no salen (test).
- Las copas viajan solo por el `push`/`pull` de la propia cuenta; `cups_recompute_day` trabaja por `user_id` y día bajo el cerrojo del usuario; el cliente no puede fijar `pointsAwarded` ni `cupDate` (guardia).
- Nada de copas ni rachas en logs ni en rutas públicas; no hay secretos nuevos en el diff.
- Copia local: la clave `gamificacion` de `SharedPreferences` se borra al cerrar sesión, al caducar (UI y segundo plano) y con `ensureOwner`; los completados de otra cuenta se borran por la versión nueva (`kSyncSchemaVersion` 4). No hay mezcla de cuentas.
- Riesgo ya aceptado por Manuel y a revisar en la 008: `completed_at` lo pone el reloj del dispositivo.

## Hallazgos

1. **[medio]** Sin conexión, tras desmarcar en un día en el tope, la app muestra una cifra de copas menor que la regla y **sin marca de provisional**.
   - Pasos: en `apps/app/test/features/stats/`, base en memoria con 23 completados del mismo día (20 con `points_awarded` 1 y 3 con 0); borrar 4 de los que tienen copa; llamar a `StatsQueries.dailyTotals()`. En el móvil: con un día de 23 hechas y 20 copas, apagar la red y desmarcar 4 con trofeo; mirar la cabecera del día, el Perfil y las estadísticas.
   - Esperado: 19 copas marcadas como pendientes (min(19, 20)), como hace al añadir un completado provisional.
   - Obtenido: `CupStats(16 copas, 16 confirmadas, 19 completadas)`, sin pendiente; Perfil, gráfico, racha y ranking usan esa cifra hasta sincronizar. Se corrige solo al sincronizar, pero la cifra es incoherente con la regla y no se distingue de una confirmada.
   - Guardia propuesto: en `StatsQueries._porDiaYGrupo`, tratar como día provisional todo día cuyo `SUM(points_awarded)` sea menor que `min(COUNT(*), cap)` (en estado sincronizado no ocurre nunca) y repartirlo con `allocateCups`; test en `stats_queries_test.dart` con este escenario y otro para la cabecera de la lista del día (`cup_marks`). Si Manuel prefiere no tocarlo, documentarlo en `spec.md` como limitación conocida.
2. **[leve]** La cifra "Total del mes" y "Total del año" no lleva la marca de pendiente aunque haya días provisionales; solo la llevan las filas de semana y la leyenda del gráfico (`cup_bar_chart.dart`, `_totales`). Visible en `and-compacto-claro-estadisticas-offline-provisional.png`.
3. **[leve]** Con cero completados el estado vacío ocupa toda la pantalla y no se puede cambiar la meta diaria hasta la primera copa (`stats_screen.dart`, `vacio`). Un usuario nuevo no puede fijar su meta antes de empezar; no incumple FR-010, que no exige el acceso en ese estado.
4. **[leve]** La ruta `/perfil/estadisticas` no tiene test propio sin sesión (cubierto por el `redirect` global y por el test de `/perfil`); sondado y correcto. Guardia opcional: un caso en `apps/app/test/core/router_test.dart`.
5. **[leve]** `docs/especificacion.md` §5.2: el bloque `-- Fase 3` de `users` (líneas 318 a 322) sigue con las columnas de racha; la nota de debajo dice que quedan sustituidas, pero convendría comentarlas en el propio SQL para que no se creen.
6. **[leve, anterior a la 007]** Perfil > Dispositivos mantiene "No hay conexión a internet" tras reconectar hasta pulsar "Reintentar". Deuda de la spec 001, fuera de la 007.

Ningún hallazgo es repetido de informes anteriores (los de `reglas-de-errores.md` de las specs 004 a 006 no reaparecen); no hay hallazgos graves.

## Condiciones abiertas (Manuel)

- **T022**: escenario C en el móvil real, incluido el widget, y **SC-004** (estadísticas sin red con tres años de datos en menos de 1 s en el dispositivo). Resultado en `.claude/informes/007-gamificacion/verificacion-manual.md`.
- TalkBack real en Perfil y Estadísticas, ancho medio en Android y letra al 130 % en escritorio (no probados en dispositivo).
- Decidir el hallazgo 1: corregirlo (recomendado) o documentarlo como limitación.
- Notificación en Android 12 a 14 (T031 de la 006, no es de esta spec).
- Al desplegar: API antes que la app; revisar `DAILY_CUP_CAP` del VPS y, si no es 20, repetir `SELECT cups_recompute_all(<tope>)`.
