# QA 008-social-y-privacidad · bloque 3 (T011 a T016) · 2026-12-16

**Resultado:** PASS (sin hallazgos graves; 1 medio y 6 leves, ninguno impide el cierre del bloque)

Rama `008-social-y-privacidad`, commits `99e9896` a `d058533` (correcciones del QA del bloque 2 y T011 a T016). Modelo: **Sonnet**. Este bloque es la parte de privacidad del cuadrante y los rankings (Fase 4): la auditoría con Opus que pide la constitución queda pendiente si Manuel la quiere; aquí se hizo revisión de código, lectura del cuerpo HTTP en bruto y mutaciones, sin lanzar `security-audit`.

## Tests ejecutados
- `pnpm typecheck`: sin errores (API y contrato).
- `pnpm test` (API, PostgreSQL 16 real): 70 ficheros, 1659 tests aprobados, 0 fallidos.
- `pnpm build`: sin errores. `pnpm contrato`: sin diferencias. `pnpm db:generate`: "No schema changes".
- `dart run swagger_parser` (88 ficheros): `git status` sin diferencias.
- `flutter analyze`: "No issues found". `flutter test --exclude-tags golden`: 1830 aprobados, 0 fallidos.
- `pnpm --filter api bench:ranking` (201 miembros, 366 825 filas): semana 232 ms, mes 229 ms, año 307 ms de mediana (p95 247/244/325 ms; presupuesto 500 ms). Coincide con `rendimiento.md` (238/239/307).
- Árbol al terminar: solo `.claude/settings.json` modificado (no es mío). Todas las mutaciones y el test temporal se revirtieron (`git checkout`, fichero borrado).

## Mutaciones temporales (todas revertidas)
Sobre `src/social/schedule.ts` (suites schedule, schedule-privacy, strict-response):

| Mutación | Resultado |
| :--- | :--- |
| Quitar la exclusión de `HIDDEN` | Detectada (4 fallos) |
| Quitar `g.deleted_at IS NULL` del JOIN | Detectada (4) |
| Enviar título/nombre/color de un grupo no visible (visible = grupo existe) | Detectada (8) |
| Id real (`taskId`) en un OCUPADO / en un visible | Detectada (9 / 7) |
| Reutilizar el id entre peticiones (mapa en módulo) | Detectada (`los id son UUID nuevos en cada petición`) |
| Mismo id para todos los OCUPADOS de una petición | Detectada (2) |
| Grupo no visible en `BUSY` tratado como oculto | Detectada (8) |

Sobre `src/social/ranking.ts` (suites ranking, cups-privacy, ranking-plan, received-on, cups):

| Mutación | Resultado |
| :--- | :--- |
| Sin plazo FR-019 en el total / en el desglose | Detectada (4 / 3) |
| Sin `deleted_at IS NULL` en el total | Detectada (5, incluido el plan) |
| Amigo con lo social apagado entra / bloqueo del amigo a mí ignorado / mi bloqueo ignorado / amistad `pending` cuenta | Detectada las cuatro (1 fallo cada una) |
| Desempate `username DESC` / posiciones sin empate | Detectada |
| Semana desde domingo | Detectada (4) |
| Desglose con grupo no visible o con grupo borrado como nombrado | Detectada (3 cada una) |
| Racha sin ampliar la ventana | Detectada (test de 100 días) |
| Campo de más en el desglose (`groupId`) o en una entrada del ranking (`email`) | Detectada: 500 con cuerpo genérico (`respondStrict`, fallo cerrado) |

Sobre los guardias del bloque 2 (`route-guards.test.ts`): quitar `requireLiveSession` de `guard()`, cambiar la clase de límite del ranking a `write` y la del cuadrante a `lookup`: **detectadas las tres**. Ver hallazgo 1 para el 404 a mano.

Prueba temporal (borrada) de la racha: `currentStreaks` (ventana de 64 días + lectura de los días anteriores solo en el borde) contra `computeStreak` sobre la historia entera, 27 casos: rachas de 1, 61, 62, 63, 64, 65, 66, 127, 128, 129 y 365 días hasta hoy y hasta ayer, hueco justo en el día 63, copas sueltas en los días 63 y 64, y cambios de meta (2 desde hace 10 días, 3 desde hace 80). **27/27 idénticos.**

## Criterios de aceptación
- [x] US3 (cuadrante), todos los casos de `privacidad.json` → `cuadrante` (`schedule.test.ts`, cuerpo igual a `esperado` sin `id`): visible con título, grupo y color; no visible `BUSY` → OCUPADO (`#9CA3AF`, `masked`, sin `group_id`, `task_id`, notas, zona ni "hecha"); `HIDDEN` no sale; sin grupo y grupo borrado → OCUPADO; duración nula; un OCUPADO por tarea; MOVE desde otro día; cruce de medianoche. Revisado en `schedule.ts`: el SQL no selecciona notas ni ids de grupo y el título, nombre y color solo si el grupo vive y es visible; el mapeo es campo a campo con `randomUUID()` por elemento y petición; acceso y datos en una transacción `REPEATABLE READ READ ONLY`.
- [x] US3, tipo de salida estricto: `FriendScheduleVisible/Busy` `.strict()` y `respondStrict` (un campo de más → 500; `strict-response.test.ts` y las mutaciones S1/S2).
- [x] US3-6 y FR-011: grupo visible → no visible, `BUSY` → `HIDDEN`, apagar compartir, apagar lo social, eliminar la amistad, bloquear (en los dos sentidos) y cambiar la hora rigen en la petición siguiente (`schedule-privacy.test.ts`).
- [x] FR-021/SC-001: el oráculo se prueba a sí mismo (literal, `\/`, `\uXXXX`, otras mayúsculas, id real, uuid de otra persona) y se aplica al cuerpo en bruto del cuadrante y del desglose (ver hallazgo 3 sobre su alcance).
- [x] US4 ranking (`ranking.test.ts`): miembros (yo + amigos aceptados con lo social encendido y sin bloqueos; pendiente, eliminado, apagado o cuenta borrada fuera en la siguiente consulta), semana lunes-domingo, mes y año, `cup_date` de cada uno (`Pacific/Kiritimati`), todos los grupos cuentan (FR-015), FR-019 en 7/8 días, también en mi fila y con `RANKING_LATE_DAYS = 3`, SC-006 con push real de hace 10 días, desmarcar quita la copa, orden y posiciones 1, 1, 3 en 10 consultas, `lateDays` en la respuesta, 403 si quien llama tiene lo social apagado.
- [x] Racha (T013/T014): `streaks.test.ts` contra todos los casos de `rachas.json` (y 1100 días); la ventana por tramos da lo mismo que la historia entera (prueba temporal de arriba).
- [x] FR-016/FR-017 desglose (`cups-privacy.test.ts`): solo grupos vivos y visibles con nombre y color; el resto en un único `others` sin id, nombre, color ni `group_id`; grupo o tarea borrados → `others`; por el grupo efectivo actual; `sum(groups) + others = total = cups` del ranking; no exige compartir el cuadrante; yo mismo, no amigo, apagado, inexistente y id mal formado → 404 uniforme.
- [x] SC-005: 307 ms el anual con 201 miembros (presupuesto 500 ms); `ranking-plan.test.ts` aprueba (índice `idx_task_completions_cup_day`, sin `Seq Scan`).
- [x] Matriz T010: `uniform-404.test.ts` incluye `GET /friends/{userId}/schedule` y `GET /friends/{userId}/cups` con los casos de `acceso`; el registro único `social-routes.ts` marca ranking como exenta con motivo.
- [x] Contrato: la unión visible/ocupado sale como `anyOf` sin discriminador; `friend_schedule_model_test.dart` lee las dos variantes y rechaza un campo de más en el ocupado (ver hallazgo 6). `pnpm contrato` y `swagger_parser` sin diferencias.
- [x] Guardias nuevas anotadas en `reglas-de-errores.md` (T010, bloque 2, T011, T012, T015 y T016; T013 y T014 no lo pedían).

## Hallazgos
1. **[medio]** El guardia de "sin 404 a mano" (AST de `route-guards.test.ts`) se burla con variantes obvias. Es el mismo riesgo del hallazgo 1 del bloque 2 (la variante original sí se detecta).
   - Pasos: en `apps/api/src/routes/social.ts`, antes de `return r;`, añadir `r.get('/friends/:userId/probe', …)` con cada uno de estos cuerpos y ejecutar `npx vitest run test/social/route-guards.test.ts -t "sin 404 a mano"`: `c.json(x, 404 as const)`; `const NF = 404; c.json(x, NF as never)`; `c.status(404); return c.body('Ese usuario no existe.')`; `const j = c.json.bind(c); j(x, 404)`; `throw new HTTPException(404)`; y un helper en `src/social/friendships.ts` con `c.json(x, 404)` (fuera de `routes/`). Las seis dan 3 aprobados.
   - Esperado: fallo. Obtenido: pasa. Quedan cubiertas solo si quien programa registra la ruta como `matrix` (la matriz compara bytes); como `exempt` o fuera de `isSocialPath` (p. ej. `/leaderboard`, `/me/...`) no salta nada.
   - Guardia propuesto: (a) en el detector, prohibir además `.status(404)`, `HTTPException`, cualquier argumento que no sea un literal numérico en `.json/.body/.text` (identificadores, `as`), y escanear también `src/social/` y `src/auth/live-session.ts`; (b) un test dinámico que, para **todas** las rutas del registro con un id o nombre, compare el 404 de un destino inexistente con el de la matriz aunque estén marcadas `exempt`.
2. **[leve]** El guardia de FR-017 depende de nombres. `cups-privacy.test.ts` solo mira rutas que casan con `{userId}` o `/friends/ranking`.
   - Pasos: añadir al `openapi.json` `GET /api/v1/friends/leaderboard` y `GET /api/v1/friends/{friendId}/groups` con `groups` en la respuesta 200 y ejecutar `-t FR-017`.
   - Esperado: fallo. Obtenido: pasa.
   - Guardia propuesto: recorrer **todas** las rutas del OpenAPI y exigir que solo `GET /friends/{userId}/cups` y `GET /friends/{userId}/schedule` tengan `groups`/`groupName` fuera de las rutas de grupos propios (`/groups`, `/sync`, `/me`).
3. **[leve]** El oráculo tiene puntos ciegos y se aplica poco. No detecta una fuga con el texto normalizado en NFD, truncada ("SECRETO-TITULO-CI"), con espacios cambiados ni un uuid sin guiones (comprobado con una prueba temporal; el uuid en mayúsculas sí lo detecta). Ninguna ruta actual transforma así los datos, así que es riesgo teórico. Además `expectNoLeak` solo se llama en tres respuestas (cuadrante del caso base, cuadrante tras ocultar un grupo y desglose del caso base); los cambios a "Ocultas", a "visible" o a otra zona no pasan por él (los cubren las aserciones de líneas y `schedule.test.ts`). Propuesta: comparar también contra la versión sin guiones del uuid y contra el texto normalizado NFC/NFD y llamar al oráculo en cada petición de `schedule-privacy.test.ts` y en el desglose tras cada cambio.
4. **[leve]** `ranking-plan.test.ts` vigila el `EXPLAIN` del total (`periodCupsQuery`), pero no el de `dailyTotals` (la consulta de la racha, que según `rendimiento.md` es casi todo el coste). El banco no está en la CI y mide `friendRanking` sin HTTP. Con 366 825 filas se ve dentro del presupuesto (307 ms), pero una regresión del plan de la racha solo la vería quien ejecute el banco. Propuesta: ampliar el test con el `EXPLAIN` de `dailyTotals` (índice, sin `Seq Scan`) o un umbral de tiempo con 20 000 filas.
5. **[leve]** Deriva documental: `research.md` R4 sigue diciendo que la ventana de racha se amplía "duplicando", y `decisiones.md` no recoge el cambio a "64 días de todos + una lectura única de lo anterior para quien llega al borde" (solo está en `rendimiento.md` y en el comentario de `ranking.ts`). Conviene actualizar R4 y anotar la decisión.
6. **[leve]** Dos grupos visibles con el mismo nombre (y color) salen como dos entradas separadas en `groups` (el SQL agrupa por `g.id`, que no sale). No es una fuga: ambos los hizo visibles el dueño. Sí es ambigüedad para la persona que mira; T024 debe decidir si los suma por nombre en pantalla (el total no cambia). Además, el test Dart de "campo desconocido" solo cubre la variante ocupada; una prueba equivalente para la visible cerraría el hueco.
7. **[leve]** `isSocialPath` (cobertura del registro) solo reconoce los prefijos `/social`, `/friends`, `/blocks`, `/invites` y `/groups/{id}/privacy`; una ruta social nueva con otro prefijo no obliga a registrarse. Mismo guardia que el hallazgo 1 (propuesta (b)).

## Notas
- Sin fuga de cabeceras ni de logs: el log de `respondStrict` lleva solo código y ruta; el 404 es siempre `{"error":{"code":"not_found","message":"No encontrado."}}`.
- El ranking devuelve `userId`, `username` y `displayName` de amigos aceptados con lo social encendido (diseño de FR-014). La racha cuenta todas las copas, también las registradas tarde (supuesto declarado en R4).
- No se tocó código de `apps/` ni `packages/`; el único fichero nuevo es este informe.
