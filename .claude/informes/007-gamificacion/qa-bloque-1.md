# QA 007-gamificacion · bloque 1 (T001 a T005) · 2026-12-15

**Resultado:** PASS

## Tests ejecutados
- `pnpm typecheck`: sin errores (api y contrato).
- `pnpm test`: 51 ficheros, 1157 tests aprobados, 0 fallidos (PostgreSQL 16 real).
- `pnpm build`: correcto.
- `pnpm contrato`: sin diferencias en `packages/contrato/openapi.json`.
- `pnpm db:generate`: "No schema changes, nothing to migrate".
- Pruebas adversarias propias (ficheros temporales, ya borrados, no se suben):
  - Fuzz de 4 x 150 pasos (topes 3, 20, 4 y 3; zonas Europe/Madrid, Pacific/Kiritimati, America/Los_Angeles, Asia/Kolkata; días de cambio de hora 2026-03-29 y 2026-10-25, lotes de 1 y 2, altas, desmarcados y revivir con otra hora). Tras cada paso: total del día = min(vivos, tope), los borrados a 0, las copas son las primeras por `(completed_at, id)`, y toda fila cuya copa o día cambia recibe un `server_seq` mayor que el máximo anterior (llega por `pull` con cursor intermedio). Sin fallos.
  - Tres push simultáneos (15 + 15 + 15 repetidos) del mismo día: exactamente 20 copas.
  - Intentos de inflar: `pointsAwarded: 1` y `cupDate: '2020-01-01'` en la entrada (descartados), `completedAt` a 5 días vista (queda en `now()` y su día), 30 vueltas de desmarcar/revivir con otra hora con tope 2: nunca más de 2.
  - Cambio de zona del perfil (Madrid a Tokio) con completados previos: los días ya fijados no se reasignan; medianoche exacta (22:59:59.999Z y 23:00:00.000Z en Madrid dan días distintos).
  - Migración: base migrada hasta la 0005 con 25 completados vivos y 3 borrados el mismo día, una tarea borrada hace 100 días con completados, y usuarios en Madrid y Kiritimati; tras aplicar la 0006 no hay `cup_date` nulo, 20 copas el día lleno y 3 el otro, una segunda `cups_recompute_all(20)` no cambia `version` ni `server_seq`, y `cups_recompute_all` más `cups_recompute_day` lanzadas en paralelo 4 veces no se interbloquean. Índice parcial `idx_task_completions_cup_day (user_id, cup_date) WHERE deleted_at IS NULL` correcto.
  - Meta diaria: `"3"`, `3.5`, `true`, `[3]`, `null`, campo de más, `0`, `21`, `-1`, `1e2` dan 422; JSON mal formado 400; `text/plain` 415; `3.0`, `1` y `20` dan 200; el historial de otra cuenta nunca sale.

## Guardias (mutaciones temporales, revertidas con `git checkout`)
| Mutación | Resultado |
| :--- | :--- |
| Desactivar `afterWrite` en `push.ts` | Fallan los casos de `copas.json` por push y el de la 21.ª que llega por `pull` |
| Quitar `purgeGuard` de `tasks` | Fallan 3 tests de `maintenance.test.ts` |
| `ORDER BY id` en vez de `completed_at, id` en `cups_recompute_day` | Fallan los tests de la función y del relleno |
| `cup_date` calculado en UTC en vez de `users.timezone` | Fallan los casos de zona de `copas.json` |
| Tope fijo 1000 en `afterWrite` | Falla el reparto por tope |
| Meta con `effectiveFrom` = hoy en lugar de mañana | Fallan 3 tests de `gamification.test.ts` |
| Quitar `lockUserSync` del push | **Nada falla** (ver hallazgo 2, leve) |

Los guardias de `reglas-de-errores.md` de T003 y T004 (cliente no fija copa ni día, no pasar del tope con dos dispositivos, purga sin copas) existen y los de la tabla anterior los rompen.

## Criterios de aceptación
- [x] US1, reparto y tope (FR-002): total del día = min(vivos, tope) en cualquier orden; comprobado con `copas.json`, el fuzz y los tests de T003.
- [x] US1, el cliente no fija copa ni día (FR-003): comprobado con entrada manipulada y con `completedAt` futuro.
- [x] US1, dos dispositivos y misma ocurrencia: una copa; 15 + 15 simultáneos dan 20.
- [x] Sincronización: la copa que cambia de otra fila recibe nueva `version` y `server_seq` (fuzz con cursor intermedio). No genera `conflict` espurio: desmarcar no comprueba versión y un completado vivo es `unchanged`.
- [x] Migración 0006: atómica (una transacción de drizzle), repetible, sin `cup_date` nulo, con relleno correcto; sin interbloqueo con el cerrojo del push.
- [x] Purga (T004): no borra tareas con completados; sí purga lo demás.
- [x] Meta diaria (T005): validaciones, `effectiveFrom` = mañana en la zona del usuario, solo el propio usuario, 401 sin Bearer; rutas nuevas con Bearer y nada de copas sale de la cuenta (FR-016).

## Hallazgos
1. **[leve]** El `PushResult` de un completado puede llevar una copa que el mismo lote retira después. Con tope 3 y un lote de 4 completados en orden de hora descendente, el primero vuelve con `pointsAwarded: 1, version: 2` y en la base queda `0, version 3`. El contrato (§1) dice que el resultado lleva la fila "después de recalcular el día", cierto solo para el momento de ese cambio.
   - Pasos: `pushChanges` con tope 3 y 4 altas del mismo día con `completedAt` descendentes.
   - Esperado/obtenido: fila final del lote frente a la fila de ese instante. No hay corrupción: la fila final llega por `pull` con `server_seq` mayor.
   - Guardia propuesto (T006, app): test de que aplicar un resultado de `push` no avanza el cursor y que el `pull` posterior con mayor `version` sobrescribe la copa.
2. **[leve]** Quitar `lockUserSync` de `pushChanges` no rompe ningún test: el disparador `sync_touch` y `cups_recompute_day` toman el mismo cerrojo y el resultado sigue siendo correcto. Es defensa en profundidad, no un fallo; solo se anota para no pensar que el test de dos push simultáneos vigila el cerrojo del push.
3. **[leve]** Si se baja `DAILY_CUP_CAP` después de guardar una meta mayor que el nuevo tope, la meta queda inalcanzable (la API solo valida al guardar). `deploy/README.md` (T020) debería avisarlo junto con `cups_recompute_all`. El relleno de la 0006 usa 20 fijo (documentado en la migración).
4. **[leve]** `cups_recompute_all` dentro de la migración toma el cerrojo de cada usuario hasta el final de la transacción. A la escala actual no importa; con muchos usuarios habría que repartirlo en lotes.

## Notas
- No hay hallazgos repetidos ni graves. Sin cambios en `.claude/settings.json` (su modificación previa no es mía).
