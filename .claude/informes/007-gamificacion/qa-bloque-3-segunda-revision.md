# QA 007-gamificacion · bloque 3, segunda revisión · 2026-12-15

**Resultado:** PASS

Alcance: solo la corrección de los hallazgos de `qa-bloque-3.md` (commits `e85be5f`, `f4f821c`, `417bb70`, `c21c5dc`, `583ca1a`, `09dfcb6`). Los dos hallazgos repetidos (cableado sin test) tienen ahora test y guardia automática; quedan hallazgos medios y leves sobre la fortaleza de esa guardia, ninguno bloqueante.

## Tests ejecutados
- `flutter analyze` (apps/app): sin problemas.
- `flutter test --exclude-tags golden` (Windows): 1742 aprobados, 0 fallidos (antes 1730).
- `scripts/goldens.sh --check` (Docker, Linux): 40 aprobados.
- Linux (contenedor `taskillo-goldens:3.50.1`, copia del repositorio): `cableado_test`, `test/features/stats`, `wiring_test`, `tasks_providers_zone_test`, `cup_marks_wiring_test` y `session_controller_test`: 124 aprobados, 0 fallidos. `cableado_test` pasa en Linux (`readAsLinesSync` y la normalización de `\` no dan problemas; en Windows las rutas salen con `\`, solo se usan en el mensaje).
- Todas las mutaciones se revirtieron con `git checkout`; los ficheros temporales (`lib/_qa_tmp.dart`, `test/_qa_tmp_test.dart`) se borraron. Sin procesos arrancados por QA que sigan vivos.

## Criterios de aceptación
- [x] T012 "refresco ... al volver a primer plano": `wiring_test.dart` recorre el ciclo de vida hasta `resumed` con la app montada; con sesión pide `GET /me/gamification` y el tope pasa a 12; sin sesión no pide nada.
- [x] El resto de criterios (FR-008 a FR-015, SC-004) ya estaban en PASS en la primera revisión y el código de dominio no ha cambiado.

## Comprobación de los hallazgos
### H1 y H2 (mutaciones repetidas)
| Mutación | Tests | Resultado |
| :--- | :--- | :--- |
| `statsQueriesProvider`: `cap: 20` | `test/features/stats` | falla (44 ok, 1 fallido) |
| `statsQueriesProvider`: `timeZone: 'UTC'` | `test/features/stats` | falla (1 fallido) |
| `app.dart`: quitar `ref.watch(gamificationRefreshWatcherProvider)` | `test/core/wiring_test.dart` | falla (1 fallido) |

Los tres pasaban antes (45/45 y 11/11 sin el cambio de tests, comprobado en el estado actual con las mutaciones antes de corregir mi script de reemplazo: el primer intento no aplicó la mutación y daba verde, el segundo con `node` sí).

### H3 (carrera refresco / `PUT`)
Revisado `updateStreakGoal` (`++_epoca` al empezar y `_epoca++` al terminar bien) y `refresh()` (descarta si la época cambió):
- Refresco empezado antes del `PUT`, acabado después: descartado por la subida inicial. Correcto.
- Refresco empezado durante el `PUT`, acabado después: descartado por la subida final (el caso nuevo). Correcto; sin ese `_epoca++` el test nuevo falla (lo comprobé quitándolo).
- Refresco empezado durante el `PUT` y acabado antes de que termine: escribe lo viejo, pero el `PUT` escribe después la meta nueva (su época no ha cambiado). Correcto.
- `PUT` que falla: solo se subió la época al empezar; el refresco legítimo que empiece después usa la época actual y escribe. Un refresco empezado antes del fallo se descarta (devuelve la copia local): pérdida inocua, el siguiente lo recupera.
- Dos `PUT` solapados: solo escribe el último en empezar; el otro devuelve la copia local. Es el comportamiento previo, sin regresión.
- Refresco legítimo posterior a un `PUT` terminado: empieza con la época ya subida, no se descarta.
- Si la respuesta del `PUT` no valida, la época queda subida y no se escribe nada: inocuo.
No hay casos no previstos que dejen datos viejos escritos ni descarten un refresco posterior.

### H4 (`_TypeError`)
`_TypeError` ya no aparece en ninguna salida de la batería completa. El atajo `ajustesPorDefecto` solo responde a `GET .../me/gamification` y los cuatro tests que prueban esa ruta usan `ajustesPorDefecto: false` y responden ellos; el resto no depende del valor. No oculta fallos reales de ajustes. (Ver hallazgo 4 por ruido residual en otros ficheros.)

### Revisión de cableado de Desarrollo
| Mutación | Tests | Resultado |
| :--- | :--- | :--- |
| `alarmServiceProvider`: `zone: () => 'UTC'` | `test/core test/alarms` | falla (`wiring_test`: "alarmServiceProvider programa con la zona del perfil...") |
| `tasksRepositoryProvider`: `today` fijo 2027-01-01 | `test/features/tasks test/core` | falla (`tasks_providers_zone_test`) |
| `statsTodayProvider` fijo (2026-12-15) | `test/features/stats` | fallan 2 (incluido "siguen el reloj de la app") |
| `statsTodayProvider` con `DateTime.now()` (reloj del dispositivo) | `test/features/stats` | fallan los mismos 2 |

## Guardia `cableado_test.dart`: pruebas con providers temporales en `lib/`
| Caso | Esperado | Obtenido |
| :--- | :--- | :--- |
| A. Provider de función nuevo con `ref.watch(clockProvider)` sin test | falla | falla, lo nombra |
| B. `NotifierProvider` + clase `Notifier` nueva que lee `clockProvider` | falla | falla (detecta la clase vía `Clase.new`) |
| E. Lectura multilínea `ref.watch(\n clockProvider,\n)` | falla | falla |
| C. Lectura en función auxiliar `_ayuda(Ref ref)` llamada desde el provider | debería fallar | **pasa (no detectado)** |
| D. Provider cuyo nombre no termina en `Provider` | debería fallar | **pasa (no detectado)** |
| F. Mención solo en un comentario dentro del provider | no debería fallar | falla (falso positivo, ruidoso pero inofensivo) |
| G. Marca `cableado: x` en un test que solo menciona `x` en un comentario | debería fallar | **pasa (burlable)** |

## Hallazgos
1. **[medio]** La guardia se burla con texto: exige la marca y que el nombre aparezca al menos dos veces en el fichero de test (`allMatches(t).length >= 2`), y la propia marca ya cuenta una; basta otro comentario. La cabecera de `cableado_test.dart` y `reglas-de-errores.md` dicen "en un test que además lo use", lo que no es exacto: no comprueba uso.
   - Pasos: caso G (provider nuevo que lee `clockProvider`; test `_qa_tmp_test.dart` con dos comentarios que nombran el provider).
   - Esperado: falla. Obtenido: pasa.
   - Guardia propuesto: quitar los comentarios (`//...`) antes de contar y exigir al menos una mención de código (por ejemplo `ref.read(`/`ref.watch(`/`.overrideWith`/`.overrideWithValue` o `read(nombre`) en el mismo fichero; así una marca no basta. Alternativa más estricta: que el nombre aparezca dentro de un `test(`/`testWidgets(`.
2. **[leve]** Límites de detección no documentados: no ve lecturas hechas en una función auxiliar que recibe `Ref` (caso C), ni providers declarados sin el sufijo `Provider` o con tipo explícito (`final Provider<X> foo`) (caso D), ni `ConsumerWidget` que lee estos parámetros directamente. Conviene escribirlo en la cabecera del test. Además `sessionProvider` queda fuera por diseño (ya anotado en la regla).
3. **[leve]** Falso positivo con comentarios (caso F): un comentario con `ref.watch(clockProvider)` dentro de un provider exige test de cableado. Es ruidoso, no peligroso (se arregla borrando el comentario o marcando). Se evita quitando las líneas `//` antes de buscar.
4. **[leve]** Quedan 12 líneas `gamificación: no se pudo refrescar (AuthException)` en la batería (`estados_de_red_test`, `login_screen_test`, `register_screen_test`, `router_rutas_test`, `push_app_test`): los adaptadores de esos tests no responden un cuerpo válido a `GET /me/gamification`. No falla nada y no es el `_TypeError` del hallazgo 4 original; es el mismo ruido de fondo en otros ficheros. Si se quiere silenciar, centralizar la respuesta válida en `FakeAdapter` de `support/fakes.dart` en vez de en cada test.
5. **[leve]** `cableado_test` solo corre en la CI general (`flutter test` en Linux), no en `scripts/goldens.sh` (solo etiqueta `golden`). Está bien: la CI lo cubre y aquí pasa en el contenedor.

## ¿La regla general de `reglas-de-errores.md` es exacta y suficiente?
- **Exacta en lo principal**: "todo provider que cablee un parámetro lleva un test con el provider real que falla al cambiar el valor por uno fijo, visto fallar, y marcado con `cableado:`". Las mutaciones de esta revisión lo confirman para las cuatro nuevas.
- **Inexacta en una frase**: dice que la guardia falla si no hay marca "en un test que además lo use"; en realidad solo cuenta menciones de texto (hallazgo 1).
- **Insuficiente en alcance, pero declarado**: la guardia solo asegura que alguien escribió una marca, no que el test falle con el valor fijo (la regla lo reconoce y deja esa parte a quien escribe y a QA). Cubre la lista de siete parámetros y los providers con sufijo `Provider` leídos en su declaración o en la clase del `Notifier`. Propongo cerrar el hallazgo 1 y documentar los límites del hallazgo 2; con eso la regla es suficiente para esta clase de error.

## Estado del repositorio
Sin cambios en código. No se ha tocado `.claude/settings.json`. Solo se añade este informe.
