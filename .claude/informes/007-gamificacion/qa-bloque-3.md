# QA 007-gamificacion · bloque 3 (T010 a T014) · 2026-12-15

**Resultado:** FAIL

Motivo: dos hallazgos **repetidos** (cableado de providers sin test, la misma clase que el hallazgo 1 del QA del bloque 2) sin guardia que los detecte. La lógica de rachas, las consultas y los ajustes están correctos; los fallos son de cobertura de cableado.

Commits revisados: `527a11b`, `f661c3a`, `0034c5b`, `1422681`, `24e10a5`, `85af1a6`.

## Tests ejecutados
- `flutter analyze` (apps/app): sin problemas.
- `flutter test --exclude-tags golden` (Windows): 1730 aprobados, 0 fallidos.
- `scripts/goldens.sh --check` (Docker, Linux): 40 aprobados.
- `pnpm typecheck`: correcto. `pnpm test` (PostgreSQL en marcha): 51 ficheros, 1251 aprobados (incluye `apps/api/test/cups/casos.test.ts` con `rachas.json`).
- Linux (contenedor `taskillo-goldens:3.50.1`, repositorio copiado): `test/features/stats`, `test/domain/cups` y `session_controller_test` pasan, y `json_each` funciona igual que en Windows. `stats_rendimiento_test`: 84 ms (Linux) y 91, 94 y 98 ms en tres ejecuciones en Windows (presupuesto 300 ms). El script `goldens.sh` solo ejecuta `--tags golden`, así que los tests de estadísticas no pasan por Linux en la CI de goldens; la CI general sí corre en Linux.
- Comprobaciones propias (ficheros temporales en `apps/app/test/_qa_tmp` y en el directorio temporal de la sesión, ya borrados):
  - Referencia independiente de la racha en JavaScript (recorrido día a día con fechas ISO, sin compartir código con Dart): coincide con los 31 `esperado` de `rachas.json` y con `computeStreak` en 5000 casos aleatorios (huecos, totales 0, días futuros, metas desordenadas, 0 a 3 días futuros, historiales de 0 a 4 metas). 0 discrepancias.
  - Oráculo aleatorio de `StatsQueries` (150 bases con 60 completados, tope 1 a 4, grupos vivos, tareas sin grupo, grupo borrado, tarea borrada, filas provisionales y sin `cup_date`; filtros todos, "Sin grupo" y dos grupos; rangos abiertos y cerrados): `dailyTotals`, `groupTotals`, `total` y `monthlyTotals` coinciden con el cálculo de referencia, y grupos + "Sin grupo" = total global. Pasa en Windows y en Linux.
  - Peor caso de rendimiento: 21 900 filas sin `cup_date` ni puntos (base migrada sin `pull`), `total` + `dailyTotals` + `monthlyTotals` + `groupTotals`: 271 ms.
  - Pausa de Riverpod 3 (`ProviderSubscription.pause()`/`resume()` y cierre del oyente con un cambio en medio): `cupMarksProvider` y `statsSummaryProvider` no pierden cambios (ver "Sobre la advertencia de Desarrollo").

## Criterios de aceptación
- [x] FR-008 (racha actual: hoy en curso no rompe, hueco la corta): `rachas.json` (31 casos) y referencia independiente.
- [x] FR-009 (máxima coherente): casos `desmarcado` y 5000 aleatorios; la máxima baja al desmarcar un día cerrado.
- [x] FR-010 (meta nueva rige desde mañana, no reevalúa días cerrados; cambiarla exige conexión): casos `cambio-meta` revisados a mano; `updateStreakGoal` sin red lanza `network` y no toca la copia (test existente); la fecha de efecto la fija el servidor.
- [x] FR-011 a FR-015 (parte de datos: totales por día, semana, mes y año; por grupo y "Sin grupo"; ranking; sin conexión): oráculo y tests de `stats_queries_test` y `stats_providers_test`. Las pantallas son T015 en adelante.
- [x] SC-004 (21 900 completados): 84 a 98 ms medidos; el dispositivo real va en el quickstart.
- [ ] T012 "refresco ... al volver a primer plano": existe `gamificationRefreshWatcherProvider`, pero ningún test lo vigila (hallazgo 2).

### Revisión a mano de `rachas.json`
Revisados los 31 casos contra la regla de R3 y R4. Todos correctos. Verificación explícita de los pedidos:
- "tres metas seguidas": 30-nov y 1-dic cumplen meta 2; 2 y 3-dic meta 1; 4-dic 4 con meta 4; 5-dic 3 < 4 rompe; 6-dic 4 cumple. Serie de 5 y actual 1: correcto.
- "bajar la meta no repara días cerrados": 10 a 12 con meta 3 cumplen; el 13 con 1 copa (meta 3) rompe aunque hoy la meta sea 1; 14 y 15 cumplen con meta 1. Actual 2, máxima 3: correcto.
- "subir la meta rige desde el día siguiente": 5 y 2/3 con la meta vieja o nueva según el día; hoy con 2 de 3 no rompe. 5/5 correcto.
- Medianoche (23:59 con día en curso sin copas no rompe; 00:01 del día siguiente lo cierra y rompe): correcto. Hoy por debajo de la meta no rompe: correcto.
- 29 de febrero bisiesto (4/4), sin copas el 29 (1/2), 28-feb a 1-mar en año no bisiesto (3/3), cruces de mes y año: correctos.
- Desmarcados (total 0 y por debajo de meta 2): la máxima baja y la actual se corta en el día cerrado: correcto.
- Días futuros pegados a la racha no la alargan: correcto.
- Limitación (no es fallo): los casos "cambio de hora de marzo/octubre" y "medianoche" son aritmética de fechas sin zona; el cambio de hora real y la medianoche en `Europe/Madrid` los cubre `copas.json` (`cupDate`). Coherente con el diseño de R3.

### Dominio y conversión
- `streaks.dart` solo importa `local_date.dart`: Dart puro, sin Flutter ni base de datos. Verificado.
- `GamificationSettings.fromApi` convierte `StreakGoalPeriod` a `StreakGoal` con `LocalDate.parse(effectiveFrom)` y `goal`, sin perder campos; una fecha inválida lanza `FormatException`, que `_guardar` convierte en error y no escribe la copia. `goalFor` y `computeStreak` no dependen del orden de la lista (comprobado con 50 % de listas invertidas).
- Servidor y app coinciden en el día: el servidor fija `cup_date` con la zona del perfil al escribir; la app usa ese `cup_date` en lo confirmado y `localCupDate` con la zona del perfil en lo provisional (casos de `copas.json` de los dos lados); "hoy" sale de `currentDayProvider` (zona del perfil y reloj del dispositivo, como el Calendario). La meta nueva usa "mañana" del reloj del servidor. La única discrepancia posible es un reloj del dispositivo desviado, ya aceptada en R2.

## Hallazgos
1. **[medio]** (**repetido**: cableado de providers sin test, hallazgo 1 del QA del bloque 2 y entradas de la 006) El tope diario que usa la estimación de estadísticas no tiene test. La zona también.
   - Pasos: en `apps/app/lib/features/stats/stats_providers.dart` (`statsQueriesProvider`) cambiar `cap: ref.watch(dailyCupCapProvider),` por `cap: 20,` y ejecutar `flutter test test/features/stats`.
   - Esperado: falla algún test (la estimación de un día provisional debe respetar el tope de `GET /me/gamification`). Obtenido: 28 aprobados, 0 fallidos. Lo mismo con `timeZone: 'UTC',` en lugar de `ref.watch(userTimeZoneProvider)`. Si el servidor cambia `DAILY_CUP_CAP`, el resumen, el mes y el ranking estiman con 20 mientras `cupMarksProvider` usa el tope bueno (sí vigilado en `session_controller_test`).
   - Guardia propuesto: en `stats_providers_test.dart`, con los providers reales, guardar en `SharedPreferences` una copia con `dailyCupCap: 2`, crear 3 completados provisionales el mismo día y exigir `statsSummaryProvider` con `cups == 2` y `streakProvisional`; otro con una sesión de zona `Pacific/Pago_Pago` y una fila con `cup_date` nulo a las 01:00 UTC que cae en el día anterior. Anotarlo en `reglas-de-errores.md`.
2. **[medio]** (**repetido**, misma clase) El refresco de ajustes al volver a primer plano (`gamificationRefreshWatcherProvider`, requisito de T012) no tiene ningún test, ni del observador ni de su cableado en `TaskilloApp`.
   - Pasos: en `apps/app/lib/app.dart` quitar `ref.watch(gamificationRefreshWatcherProvider);` y ejecutar `flutter test test/core test/alarms test/features/stats test/features/auth` (o la batería completa).
   - Esperado: falla algún test. Obtenido: 380 aprobados, 0 fallidos. Sin el cableado, el tope y la meta de la copia solo se refrescan al iniciar sesión; un cambio hecho en otro dispositivo no llega hasta la siguiente sesión.
   - Guardia propuesto: test en `apps/app/test/core/wiring_test.dart` (ya monta `TaskilloApp`) con sesión activa que llama a `tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed)` y exige una petición `GET /me/gamification` en el adaptador falso; sin sesión no debe haberla. Anotarlo en `reglas-de-errores.md` (la entrada de T012 dice que cubre "iniciar sesión", no el primer plano).
3. **[leve]** Un refresco que empieza mientras un `PUT` de la meta está en vuelo y termina después de él pisa la copia con datos viejos. `refresh()` guarda `_epoca` al empezar y `updateStreakGoal` solo la incrementa al empezar; si el `PUT` termina antes que el `GET`, las épocas coinciden y se escribe la respuesta anterior a la meta nueva.
   - Pasos (test temporal con `FakeAdapter` y dos `Completer`): `final p = repo.updateStreakGoal(5)`; `final g = repo.refresh()`; completar el `PUT` con la meta nueva y esperar; completar el `GET` con `streakGoals: []` y esperar.
   - Esperado: `readLocal().streakGoals` conserva la meta nueva. Obtenido: queda vacío y el controlador muestra la meta antigua hasta el siguiente refresco. Efecto acotado (la meta rige desde mañana, así que la racha de hoy no cambia) y ventana estrecha (volver a primer plano justo durante el guardado).
   - Guardia propuesto (opcional): incrementar `_epoca` también al terminar un `PUT` correcto, y un test con ese orden.
4. **[leve]** En los tests de `session_controller_test.dart` aparece `gamificación: no se pudo refrescar (_TypeError)` en el registro: algún adaptador falso responde algo que no es un `Map` al `GET /me/gamification`. No falla nada, pero el refresco no se está ejerciendo con un cuerpo válido en esos tests; conviene que los falsos devuelvan un cuerpo válido para que el ruido no oculte un error real.
5. **[leve]** `json_each` (consultas de estadísticas) se ha comprobado en Windows y en Linux (contenedor) con `sqlite3` 3.9.2; no se ha ejecutado en un Android real. Añadirlo a la comprobación del dispositivo del quickstart (escenario D, junto a los tiempos).

### Sobre la advertencia de Desarrollo (flujos pausados de Riverpod 3)
No se reproduce en los providers que sí existen en `main`. `cupMarksProvider` (`StreamProvider.autoDispose` con `select().watch().map(...)`, sin generador `async*`) conserva los cambios hechos con la escucha en pausa (`pause()` y `resume()`) y con el oyente cerrado y vuelto a abrir; tampoco los pierde `statsSummaryProvider`. El fallo que anota `reglas-de-errores.md` era específico del flujo `async*` (el generador no llegaba a suscribirse a drift mientras estaba pausado) y los providers de `main` no lo usan. No hay hallazgo para `cupMarksProvider`; `_rawRangeProvider` (Calendario) tampoco usa `async*`.

## Guardias de `reglas-de-errores.md` comprobadas con mutaciones (revertidas con `git checkout`)
Falla (guardia efectiva):
- `streaks.dart`: meta nueva se aplica a todos los días (reevalúa), hoy sin llegar rompe la racha, `hoy - 1` por `hoy - 2`: fallan 5, 7 y 10 tests.
- `stats_queries.dart`: grupo borrado conserva su id (`t.group_id` en lugar de `g.id`), tope repartido por grupo en lugar de por día, provisional sin marca, sin exclusión de días provisionales (duplica), semana de domingo a lunes, inicio de semana desplazado, filtro "Sin grupo" desactivado.
- `stats_providers.dart`: sin `invalidateSelf` al cambiar la base, `streakProvisional` siempre falso, metas fijas vacías, "hoy" fijo.
- `gamification_repository.dart`: refresco sin comprobar la época, `clear()` sin incrementar la época, `clear()` sin borrar la clave.
- `auth_providers.dart`: sin refresco al iniciar sesión, sin borrado de la copia al terminar la sesión.
- `cup_marks.dart`: `dailyCupCapProvider` fijo en 20 (falla en `session_controller_test`).
- `background_services.dart`: sin borrar la copia en el borrado de sesión de segundo plano.

No falla (equivalente o sin guardia):
- `streaks.dart`: contar días futuros: equivalente (el recorrido se corta en hoy y con solo días futuros el resultado es 0/0 igual).
- `statsQueriesProvider`: `cap: 20` y `timeZone: 'UTC'` (hallazgo 1); `app.dart` sin el observador de primer plano (hallazgo 2).

## Estado del repositorio
Sin cambios en código ni en `.claude/settings.json`. Los ficheros temporales de QA se han borrado. No quedan procesos de `flutter_tester` arrancados por QA.
