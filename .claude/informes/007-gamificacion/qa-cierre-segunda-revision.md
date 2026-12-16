# QA 007-gamificacion · cierre, segunda revisión · 2026-12-16

**Resultado:** PASS (sin hallazgos medios ni graves; un hallazgo leve nuevo y condiciones abiertas de Manuel)

Rama `007-gamificacion`, HEAD `8ec4a1d`. Se revisa solo la corrección de los hallazgos de `qa-cierre.md`
(commits `3249b7d`, `b6cc163`, `8ffccb8`, `76765f7`, `077131c`, `80a3faa`, `8ec4a1d`). No se ha modificado código:
las sondas y mutaciones usaron ficheros temporales y `git checkout`; `git status` queda solo con `.claude/settings.json`.

## Tests ejecutados
| Comando | Resultado |
| :--- | :--- |
| `flutter analyze` | No issues found |
| `flutter test --exclude-tags golden` | 1821 aprobados, 0 fallidos |
| `scripts/goldens.sh --check` (Docker) | 50 en `estadisticas_golden_test.dart`, todos coinciden |
| `stats_rendimiento_test` (SC-004, PC) | 97 ms (presupuesto 300 ms) |

## H1 (estimación honesta sin conexión): corregido
- Sonda de la primera revisión (23 completados, 20 con copa, desmarcar 4 con copa): `StatsQueries` da 19 copas, 16 confirmadas,
  `provisional = true`; `total()` y `monthlyTotals` coinciden. `CupMarks.from` da 19 y pendiente; la fila sin copa que la regla
  premia pasa a provisional (test de `cup_display_test`).
- Aleatorios contra oráculo (400 semillas, tope 1 a 8, 0 a 3·tope+1 completados, dos grupos, borrados y altas provisionales sin
  conexión): copas = `min(restantes, tope)` en `dailyTotals`, `total()` y `CupMarks.dayTotal`; provisional = (alguna fila sin
  copa del servidor) o `SUM(points) < min(COUNT, tope)` en las dos; **0 fallos**. Estado ya sincronizado (rellenado por la
  regla del servidor): **0 días marcados pendientes** (sin falso positivo); suma de grupo + «Sin grupo» = global; tarjeta,
  estadísticas y lista dan el mismo número. Tope, desmarcado, revivir y filtro por grupo: sin regresión (suite completa en verde).
- Rendimiento (peor caso, mi banco temporal con 21 900 completados en 3 años):
  | Caso | Antes | Ahora |
  | :--- | :--- | :--- |
  | Normal (banco del repositorio) | n/d | 97 ms |
  | Todos los días incompletos (artificial, imposible con datos sincronizados) | 82 ms | 248 ms |
  | Todas las filas sin `cup_date` ni copa (base anterior a la v5, transitorio) | 349 ms | 419 ms |
  Todo en PC y la medida real de SC-004 (móvil, 1 s) sigue en T022. Ver hallazgo leve 1.
- Mutaciones (revertidas): anular el `HAVING` rompe `stats_queries_test`; anular `confirmadas < min(...)` rompe `cup_display_test`.

## H2 a H5
- [x] H2 totales del mes y del año con «· pendiente» y etiqueta semántica: visible en los goldens (mes compacto y amplio: «Total del mes · 63 copas · 65 completadas · pendiente»; 51 + 12 = 63). Mutación (quitar la marca) rompe la batería de `stats`.
- [x] H3 estado vacío con tarjeta de racha y meta: golden `estadisticas_vacio_compacto_claro` (trofeo, texto y tarjeta «Racha» con «Cambiar la meta»). Mutación (quitar la tarjeta) rompe 6 tests de `stats_screen_test`; el estado vacío sigue en `accesibilidad_test` (360 dp, letra al 130 %, claro y oscuro) en verde.
- [x] H4 `/perfil/estadisticas` sin sesión redirige al login: test en `router_rutas_test.dart` (línea 224), en verde.
- [x] H5 `docs/especificacion.md` §5.2: el bloque `users` ya no lista columnas de racha y explica `streak_goals`; la nota coincide. Guardia anotada en `reglas-de-errores.md` (`80a3faa`).

## Goldens (revisión visual)
Vistos: vacío compacto claro, mes compacto claro, meta compacto oscuro (diálogo «Meta diaria», «De 1 a 20 copas. Se aplica desde mañana.») y mes amplio oscuro (dos columnas). Cambios esperados (marca de pendiente en totales, tarjeta en el vacío); sin regresiones visuales, textos que no se cortan, contraste correcto en oscuro, sin desbordes. Los otros seis cambios (año compacto claro, año amplio oscuro, mes compacto oscuro, mes medio claro y oscuro, mes amplio claro) pesan entre 0,7 y 1 KB más, coherente con la línea añadida; el `--check` pasa y la accesibilidad a 360 dp con letra al 130 % la cubre `accesibilidad_test`.

## Hallazgos
1. **[leve]** La consulta nueva añade coste en el peor caso artificial (82 a 248 ms en el banco de 21 900 filas) y el caso de filas sin `cup_date` (anterior, 349 ms) supera ya los 300 ms del banco en PC (419 ms), aunque es un estado transitorio de bases anteriores a la v5 y no se da en uso normal. El presupuesto real (móvil, < 1 s) se comprueba en T022. Guardia opcional: un caso de este peor caso en `stats_rendimiento_test` con presupuesto propio.
2. **[leve]** `_cap` local sale de la copia de `GET /me/gamification` (20 por defecto). Si el servidor usara otro `DAILY_CUP_CAP` y la app aún no hubiera descargado la copia, un día confirmado podría mostrarse pendiente hasta bajarla. Solo ocurre si el tope del VPS no es 20; ya está en las condiciones de despliegue.

No hay hallazgos repetidos ni graves.

## Condiciones abiertas de Manuel
- **T022**: escenario C en el móvil real (incluido el widget) y **SC-004** (estadísticas sin red con tres años de datos en < 1 s en el dispositivo); resultado en `verificacion-manual.md`.
- TalkBack real en Perfil y Estadísticas, ancho medio en Android y letra al 130 % en escritorio (no probados en dispositivo).
- Notificación en Android 12 a 14 (T031 de la 006, no es de esta spec).
- Al desplegar: API antes que la app; revisar `DAILY_CUP_CAP` del VPS y, si no es 20, repetir `SELECT cups_recompute_all(<tope>)`.
- Deuda anterior a la 007 (no bloquea): «Dispositivos» mantiene «No hay conexión» tras reconectar hasta pulsar «Reintentar».
