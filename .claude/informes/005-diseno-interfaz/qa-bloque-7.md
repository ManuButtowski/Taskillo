# QA 005-diseno-interfaz · bloque 7 (revisión de cierre) · 2026-12-11

**Resultado:** PASS (con cinco hallazgos leves y trabajo pendiente de Manuel; T032, T033 y T035 siguen sin marcar a propósito)

Alcance: commits fc0dc05, 2033416, 0f70a62 (arreglos del QA del bloque 6) y T030 a T035 (ecbad8f a 54fcbbf). Docker Desktop estaba parado: lo arranqué yo (y `docker compose up -d postgres mailpit`) para poder pasar la batería de la API, los goldens y actionlint.

## Tests ejecutados

- `flutter analyze` (apps/app): sin avisos.
- `flutter test --exclude-tags golden`: 1228 aprobados, 0 fallidos.
- `scripts/goldens.sh --check` (Linux en Docker, imagen `taskillo-goldens:3.50.1`): 38 de 38 aprobados.
- `pnpm typecheck`: correcto (api y contrato).
- `pnpm test`: 39 ficheros, 917 tests aprobados.
- `pnpm build`: correcto.
- `pnpm contrato`: sin cambios (`git status` limpio salvo `.claude/settings.json`, que ya venía modificado y no se commitea).
- `dart run swagger_parser` (44 ficheros) y `dart run build_runner build` (0 salidas): sin cambios en lo generado.
- actionlint (`rhysd/actionlint:latest` sobre el repo): sin salida, es decir, sin errores.
- FR-026: `git diff origin/main --stat` sobre `packages/contrato`, `apps/api/src/db`, `database.dart`, `domain/occurrences`, `data/generated`, `apps/api/src/sync`, `apps/api/src/occurrences` y `.env.example` está vacío. Sobre `apps/app/lib/sync/` hay cambios en tres ficheros solo de interfaz o solo de lectura (ver hallazgo 2); `sync_engine.dart` y `sync_scheduler.dart` no cambian.
- Atribución: `git log origin/main..HEAD` sin `Co-Authored-By` ni "Generated with"; `.claude/settings.json` en ningún commit; sin secretos en el diff (barrido de patrones clave=valor).

## Pruebas de que los guardias fallan sin la corrección (cada cambio temporal se revirtió con `git checkout`)

| Guardia | Mutación temporal | Resultado |
| :--- | :--- | :--- |
| `hero_tags_test.dart` | Quitar `heroTag: null` de Calendario y Cuadrante | Fallan el barrido estático y el recorrido con la app completa |
| `hero_tags_test.dart` | Poner la misma etiqueta `"x"` en dos FAB | Falla el recorrido dinámico (el barrido estático pasa, como era de esperar) |
| `reglas_de_tests_test.dart` | Añadir `// Stopwatch` a `groups_screen_test.dart` (tiene testWidgets) | Falla; se nombra el fichero |
| `groups_screen_test.dart` | `if (false && _panelConCambios)` en `_elegirEnPanel` | Fallan 2 tests (tocar otro grupo y "Nuevo grupo") |
| `accesibilidad_test.dart` | Fila con `SizedBox(width: 500)` en Social | Falla por `RenderFlex overflowed by 336 pixels` |
| `accesibilidad_test.dart` | Botón `detalle-cerrar` de 24 dp con icono de 14 | Falla (claro y oscuro) |
| `accesibilidad_test.dart` | Quitar el `tooltip` de `detalle-cerrar` | Falla (claro y oscuro) por falta de etiqueta |
| `accesibilidad_test.dart` | `onSurfaceVariant` claro a `0xFFCBD5E1` | Fallan 4 vistas por contraste AA |
| `day_screen_test.dart` | `_ladoTactil` 48 a 30 | Falla "una marca y un +N tienen zona táctil de 48 dp" (ver hallazgo 1: `accesibilidad_test.dart` no lo detecta) |

Falsos positivos y estrechez:
- `Stopwatch`: busca la palabra en todo el fichero con `testWidgets(` o `pruebaDeVista(`, no por test. Un comentario con esa palabra lo dispara (aceptable y se arregla fácil). Es estrecho: no detecta `DateTime.now()` ni `Future.delayed` reales. Es lo que pedía el hallazgo 3 y lo cubre; `session_controller_test.dart` (test de unidad con 2 s de margen) queda fuera y está en la deuda.
- `heroTag`: el barrido mira 8 líneas desde `FloatingActionButton(`; un FAB con más de 8 líneas antes de `heroTag:` daría falso positivo, y un `heroTag:` en un comentario daría falso negativo. El recorrido dinámico con la app completa es el guardia real.

## Criterios de aceptación

- [x] Hallazgo 1 del bloque 6 (Hero): los cinco FAB llevan `heroTag: null`; recorrido por las cinco pestañas y apertura de todos los editores sin aserciones.
- [x] Hallazgo 2 del bloque 6 (descartar en Grupos amplio): 'Seguir editando' conserva lo escrito y 'Descartar' cambia de grupo; también con "Nuevo grupo". Probado con mutación.
- [x] Hallazgo 3 del bloque 6 (test sin reloj real): el test de completar comprueba la casilla tras exactamente dos `pump()`; guardia de `Stopwatch`.
- [x] T030: marcas sin duración y "+N" con `InkWell` (tabulador e Intro, test en `day_screen_test.dart` y `week_timeline_test.dart`); fondo del eje con `excludeFromSemantics`; Escape cierra la columna fija del detalle a 1280 dp (test en `calendar_screen_test.dart`).
- [x] T031 y los pendientes de los QA 3 a 6: tarjetas de la bandeja apiladas con letra grande, siete círculos L-D en una fila a 360 dp (el test comprueba una sola `dy`), "Terminada" solo si la regla acaba, texto "Ninguna pendiente en el próximo año", test del aviso de borrar grupo a los 6 s.
- [x] SC-005 y SC-006: `accesibilidad_test.dart` cubre Calendario (semana, mes, detalle), Cuadrante (día y semana), bandeja, Plantillas, formulario, Grupos y editor, Perfil, Social, acceso y registro a 360 dp con letra al 130 %, claro y oscuro; la parte de desborde, etiqueta y contraste está probada con mutaciones.
- [x] Excepciones 61 y 62: valoradas abajo.
- [x] T034: el diff de `CLAUDE.md` solo toca la sección de golden tests y la de navegación, componentes, marca, iconos, goldens y accesibilidad. No cambia commits, atribución, modelos, secretos ni ahorro. Rutas, ficheros y proveedores citados existen (`router.dart`, `breakpoints.dart`, `lib/shared/ui/*`, `taskillo_logo.dart`, `assets/marca/logo.svg`, `scripts/goldens.sh` y su Dockerfile, `selectedOccurrenceProvider`).
- [x] T035 (lo comprobable): `apps/app/.gitignore` ignora `/test/goldens/failures/` (`git check-ignore` lo confirma); `actions/upload-artifact@v7` existe (última 7.0.2), con `if: failure()`, `path: apps/app/test/goldens/failures/` (donde escribe `matchesGoldenFile`) y `if-no-files-found: ignore`, y está después de `flutter test`. Va por etiqueta mayor, igual que las demás acciones del repositorio. actionlint limpio.
- [x] `comparacion-laminas.md` cubre las 15 láminas con pantalla, golden, diferencias y escenario, y lista 8 decisiones y las evidencias que faltan (con las salvedades del hallazgo 3).
- [ ] SC-004 no está cerrado (ver T032 abajo); no es un fallo del bloque porque T032 sigue sin marcar y el plan lo mide en Android.

## Valoración de las excepciones 61 y 62

- **62** (bloques de 15 y 30 min, 32 dp de alto): ya aceptada en la 004 (PU-25). El guardia la admite solo si la etiqueta da un rango de 30 min o menos, el ancho es de 48 dp o más y el alto, de 32 dp o más. Razonable y acotada.
- **61** (Cuadrante en Semana a menos de 388 dp, columnas de 44 dp): razonable como excepción visible (la lámina 13 es una vista de conjunto; cada tarea se abre desde Día o desde el Calendario) y está marcada para Manuel en la diferencia 61. El guardia solo la admite con la pista "Abre el día" o una etiqueta que acaba en ", día-de-la-semana número" y con alto de 32 dp o más. Es una excepción más ancha que la 62 (no limita el ancho mínimo): un bloque de 10 dp de ancho también pasaría. Aceptable mientras Manuel la apruebe en T033; si no la aprueba, el cambio es de diseño de la semana en móvil, no del guardia.

## T032 · rendimiento (SC-004)

Según la spec, SC-004 es "no se nota lento: mismo objetivo que SC-003 de la 004", y el plan lo concreta como "sin frames por encima de 16 ms en Android de gama media", así que Windows es solo una medida indirecta y **falta Android** (T032 correctamente sin marcar).

En Windows (`--profile`, 50 recurrentes, dos pasadas):
- Cumple: Calendario Semana y Mes (0 o 1 de 48 fotogramas pasa de 16,7 ms, máximo 18,5), Mes ↔ Semana (0 de 32), Cuadrante Día (0 de 1100), completar (32 ms, menos de 100), lista del día (50 ms, menos de 1 s), abrir el detalle (mediana 23-24 ms, 1-2 fotogramas al límite de 19-23 ms).
- No cumple con el criterio de duración total: Cuadrante Semana, saltos de semana (9 y 10 de 52 fotogramas por encima de 16,7 ms, máximo 25,6 y 23,8). Pero `build` y `raster` por separado quedan en 15,3 y 7,5 ms (pasada 2; 17,1 ms de `build` en la pasada 1) y la espera es de 2,4 ms. El total sale de sumar los dos hilos, que en la práctica van en paralelo.
- No cumple: Cuadrante Día ↔ Semana, un fotograma de `build` de 20,4 a 27,5 ms (2 de 36 en cada pasada) al construir el eje entero la primera vez.

Mi valoración: **no bloquea el PASS de este bloque ni es una regresión del código revisado**, y es **deuda aceptable solo si Android lo confirma**. La lectura estricta de SC-004 (ningún fotograma por encima de 16 ms) no se cumple en Windows en la semana ni en el cambio de modo. Decide Manuel/Director: (a) aceptar con estas cifras (un fotograma de 20-27 ms al cambiar de modo es un tirón puntual, no un movimiento lento) o (b) abrir una tarea de optimización de la construcción de la semana. T032 no puede marcarse hasta tener las cifras de Android y esa decisión. Ojo: el informe dice que en el emulador cada fotograma ya va a ~20 ms, así que solo vale un móvil real.

## Hallazgos

1. **[leve]** `accesibilidad_test.dart` no cubre las marcas sin duración ni el "+N" del Cuadrante: sus datos (`laminaTrece` más tres tareas largas) no los generan, así que con `_ladoTactil = 30` el guardia sigue en verde. Los cubre `day_screen_test.dart` ("una marca y un +N tienen zona táctil de 48 dp", que sí falla), pero solo con la letra normal y sin ancho de 360 dp.
   - Pasos: cambiar `_ladoTactil` a 30 en `day_timeline.dart` y ejecutar `accesibilidad_test.dart` (pasa) y `day_screen_test.dart` (falla).
   - Esperado y obtenido: SC-005 dice que ninguna pantalla se rompe a 360 dp y 130 %; ahí no se comprueba el estado con marcas y "+N".
   - Corrige: añadir al `_datos` de `accesibilidad_test.dart` una tarea con hora y sin duración y cuatro solapadas a la misma hora. No es grave y no repetido.
2. **[leve]** Lo que `deuda-cierre.md` llama "FR-026 vacío" lo es solo para su lista de ficheros; `git diff origin/main -- apps/app/lib/sync` no está vacío (`outbox.dart` +41, `sync_indicator.dart` +132 y `offline_notice.dart` +53). Revisé `outbox.dart`: `watchPendingTaskIds` es un `select` de solo lectura sobre la cola y no toca el protocolo ni el ciclo de sincronización, así que FR-026 se cumple en sustancia (contrato, esquema, motor y sincronización sin cambios). La redacción del informe debería decirlo para que no salte en el PR.
3. **[leve]** `comparacion-laminas.md` dice recoger las decisiones de Manuel, pero no incluye la diferencia 1 (desmarcar un completado o deshacer una excepción no marca "Sin subir", límite de FR-026; la lámina 10 la cita solo como número) ni la 40 (la "Próxima: hoy" frente a "mañana" de la lámina 6). Es lo único aceptable que falta por listar.
4. **[leve]** `CLAUDE.md` documenta los goldens dos veces (el párrafo nuevo en "Comandos" y el de "Goldens y accesibilidad"), con la misma información. No es incorrecto; se puede unir en el cierre.
5. **[leve]** Los guardias de `Stopwatch` y `heroTag` son aproximaciones por texto (ver arriba). Su estrechez no ha causado ningún fallo y el recorrido dinámico compensa el de Hero. Anotado para que nadie los dé por exhaustivos.

Ningún hallazgo es grave, medio ni repetido: los errores de los bloques 4 a 6 (desbordes, 48 dp, Hero, reloj real) ya tienen guardia y ese guardia falla cuando se reintroduce el error.

## Lo que queda para Manuel antes de cerrar y abrir el PR

1. **T032:** medir en Android real (`flutter run -d <android> --profile -t benchmark/rendimiento_main.dart`) y decidir sobre Cuadrante Semana y Día ↔ Semana (aceptar o pedir optimización).
2. **T033:** sesión lado a lado con las 15 láminas; decidir las 8 cuestiones de `comparacion-laminas.md` (más las diferencias 1 y 40 del hallazgo 3), entre ellas la excepción 61, "Correo confirmado" (51), "Saltar esta vez" en el detalle del Cuadrante (16), la plantilla con pasada movida al futuro, la alta rápida retirada, la primera hora visible (28) y el logo de los correos (54).
3. **Evidencias:** icono de Windows de 256 px (¿se ve borroso?), capturas del icono en Windows y Android, alarmas exactas en un Android real, los tres correos en Mailpit, la página de nueva contraseña en el navegador (tres estados y CSP) y capturas de cada lámina en Windows y emulador.
4. **T035:** tras T032 y T033, push, CI verde en el PR (incluido el paso `upload-artifact`, que solo se comprueba de verdad cuando un golden falle) y marcar T032, T033 y T035.
5. **Deuda** de `deuda-cierre.md` (siete puntos) para decidir al cerrar; lo que salga de T033 como "a corregir" vuelve al Director.
6. `.claude/settings.json` sigue modificado en local y sin commitear (correcto).

Estado de los comandos largos: todos terminados antes de escribir este informe. Los contenedores `postgres` y `mailpit` y Docker Desktop quedan en marcha.
