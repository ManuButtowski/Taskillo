# QA 005-diseno-interfaz · bloque 6 · 2026-12-11

**Resultado:** PASS

Revisados T024 a T029 (acceso, registro en tres pasos, Grupos, Perfil, correos y página de nueva
contraseña) y los dos arreglos del QA del bloque 5 (0321d65, hallazgo 1; 838c466, hallazgo 3).
Commits 0321d65, 838c466, 8179a94, 71be3a0, 66c40e4, d1639a0, db85ce1 y 0aaf713, en la rama
`005-diseno-interfaz`. No hay fallos graves ni repetidos. Quedan tres hallazgos medios y tres leves.
Ninguno impide el PASS, pero dos de los medios deberían corregirse antes del cierre (ver
"Condiciones abiertas").

## Tests ejecutados

- `flutter test --exclude-tags golden` (apps/app): **1198 aprobados, 0 fallidos**. El test
  "completar se ve en menos de 100 ms (SC-002)" pasó esta vez (ver hallazgo 3).
- `scripts/goldens.sh --check` (Docker, Flutter 3.50.1): **38 aprobados, 0 fallidos**. Incluye los
  nuevos goldens: login con error, "Revisa tu correo", paso 2 del registro, Grupos compacto (lista
  y editor) y amplio, y Perfil compacto y amplio.
- `flutter analyze`: **No issues found**.
- `pnpm typecheck`: correcto (`apps/api` y `packages/contrato`).
- `pnpm test` (API, PostgreSQL 16 de Docker): **39 ficheros, 917 tests aprobados, 0 fallidos**.
- `pnpm contrato`: `packages/contrato/openapi.json` sin cambios (no hizo falta revertir nada).
- Sonda temporal de QA en la app (borrada al acabar, no se sube): 13 casos, a 360 × 800 dp con la
  letra al 130 %, en claro y oscuro, con `androidTapTargetGuideline`,
  `labeledTapTargetGuideline` y `textContrastGuideline`, en estas pantallas: login con error,
  "He olvidado mi contraseña" (formulario y "Revisa tu correo"), registro en sus tres pasos (con
  la vuelta al paso 2 por un código rechazado), lista y editor de Grupos, y Perfil (arriba, abajo
  y el diálogo de cerrar en todos). Además, Perfil a 1099 y a 1100 dp y Grupos en amplio a
  1100 dp con la letra al 130 %. **Todo en verde**: sin desbordes, 48 dp, controles etiquetados
  y contraste AA. Dos salvedades: la excepción de Hero del hallazgo 1 y el comportamiento de la
  diferencia 57 (hallazgo 2).
- Mailpit: comprobador HTML (`/html-check`) sobre el correo de código de la batería. Compatibilidad
  del 87,3 % y parcial del 11,3 %, lo normal en un correo de tablas con estilos en línea; solo es
  parcial `background-image`, que cae al azul liso de respaldo. `link-check`: 0 enlaces.
  Cabeceras: `multipart/alternative` con texto plano. Revisados también como datos los HTML de
  evidencia de `scratchpad/evidencia/`.

## Criterios de aceptación

- [x] **US5-1 / T024**: `LoadingScreen` con logo, "Taskillo", "Cargando…" y la etiqueta
  "Abriendo Taskillo" (`acceso_diseno_test.dart`).
- [x] **US5-2 / T025 / R15**: "Paso N de 3 · …" con barra de tres tramos; un único `TextField`
  invisible y accesible ("Código de 8 caracteres") con ocho casillas dibujadas encima y guion
  visual. `CodeInputFormatter` pasa a mayúsculas, quita lo que no es `A-Z0-9` y corta en 8. Hay
  tests de pegar `K7QM-2XPA` y `k7qm2xpa`, borrar hacia atrás, la semántica y el progreso. Un
  `invalid_code` del servidor vuelve al paso 2 con el error bajo las casillas y conserva usuario,
  nombre y contraseña (hay test; también lo comprobé en la sonda).
- [x] **US5-3 / FR-019**: "Correo o contraseña incorrectos." en `AppNotice` rojo sin acción y sin
  decir qué campo falla; la sesión caducada sale en ámbar. `errores.dart`, `auth_repository.dart`
  y `auth_providers.dart` no cambian respecto a `main`.
- [x] **FR-019 (privacidad)**: "Mira tu bandeja de entrada" dice "Si hay una cuenta con …, te
  llegará…", el mismo texto que en `main`, exista o no la cuenta. El paso 2 del registro dice "Si
  … es correcto, recibirás…", también igual que en `main`. "Pedir otro código" y "Volver a enviar"
  muestran el mismo aviso en los dos casos. El correo "Ya tienes una cuenta" solo llega al buzón:
  la app no puede distinguirlo, porque con cualquier código el servidor responde `invalid_code`.
  En la API solo cambian `src/mail/templates.ts` y `src/routes/reset-pages.ts`, así que las
  respuestas y los códigos de error son los mismos que en `main`.
- [x] **US5-4 / T028 / FR-023 / R9 plan A**: test de asuntos y texto plano idénticos. `mailer.ts`
  no cambia, así que las cabeceras tampoco. El HTML no tiene `<img`, `<svg`, `src=`, `url(`,
  `<link` ni `<style`. La única URL es la de recuperación, en `href` y visible debajo del botón.
  El código y el enlace pasan por `escapeHtml`, que escapa `& < > " '` (test con
  `"><script>`). La marca está dibujada en HTML (`data-marca`) y no hay CID.
- [x] **US5-5 / T029 / FR-024 / R10**: `PAGE_HEADERS` no cambia y el test fija la CSP literal
  (`default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; base-uri 'none'`) en las
  tres respuestas HTTP. Sin `src=`, `<link`, `<script`, `<img`, `@import` ni `http`. Los únicos
  `url(` son `url(#tk-g)` y `url(#tk-m)`, referencias del propio documento que no se descargan;
  el test solo admite `^#tk-[a-z]+$` (diferencia 55, aceptable). El token va escapado en
  `value="…"` y no aparece en ningún otro sitio. Hay tests de los tres estados. El texto
  «He olvidado mi contraseña» coincide con el botón de la app.
- [x] **US6-1 / T026 / FR-017**: cuadro de color con icono, "N tareas" (`groupTaskCountsProvider`
  sobre `watchTaskGroups()`, un `select` de solo lectura que no cuenta los borrados pendientes),
  asa, "Sin grupo" al final y lista y editor juntos en amplio sin cambiar de ruta (tests). Las
  pruebas de reordenar con asa, Alt+flechas y pulsación larga, de crear, de editar y del borrado
  con "Deshacer" siguen en verde.
- [x] **US6-2**: vista previa, 12 colores con nombre y 20 iconos más "Sin icono" (tests y goldens).
- [x] **US6-3**: diálogo de borrado de grupo de T023, sin cambios en este bloque.
- [x] **US6-4 / T027 / FR-018**: avatar con iniciales, nombre, `@usuario` y correo. El botón "Usar
  la de este dispositivo (…)" solo sale si la zona difiere; si coincide, dice "la misma que este
  dispositivo" (tests). Avisos de éxito en verde. En la sonda, 1099 dp da una columna y 1100 dp
  dos (`perfil-columna-dispositivos`). El diálogo de cerrar en todos aparece y lleva la acción en
  rojo.
- [x] **SC-005 / SC-006 / FR-025** en acceso, registro, Grupos y Perfil: comprobado con la sonda
  (ver arriba). No hay tests permanentes de SC-005 para estas pantallas (hallazgo 5).
- [x] **FR-026**: `git diff main...HEAD` vacío en `packages/`, `apps/api/src/db/`,
  `database.dart`, `domain/occurrences/`, `sync_engine.dart`, `sync_scheduler.dart` y
  `lib/data/generated/`. En `apps/api/src` solo hay dos ficheros. Los cambios en `lib/sync/`
  (`outbox.dart`, el indicador y el aviso) son de bloques anteriores y ya estaban aceptados.
- [x] **Sin `Icons.*`** en `apps/app/lib`: no aparece ninguno.
- [x] **Commits**: sin `Co-Authored-By` ni "Generated with". `.claude/settings.json` no está en
  ningún commit. Sin secretos en los diffs.
- [x] **Arreglo del hallazgo 1 del bloque 5 (0321d65)**: `editAnchorOccurrence` ancla en la primera
  pendiente con `occurrenceDate >= hoy` (R6). "Próxima" sigue usando `nextPendingOccurrence`.
  Hay tests de la ancla en la fecha original y de "solo queda una pasada movida". Ver el
  hallazgo 4.
- [x] **Arreglo del hallazgo 3 del bloque 5 (838c466)**: test del explicador sin router; devuelve
  `false` sin excepción.

### Diferencias 49 a 60

Las doce son aceptables como diferencias, no son fallos disfrazados, con dos matices:

- **51** ("Correo confirmado" pasa a un aviso azul): aceptable y además correcta. La API solo
  comprueba el código en `/auth/register/complete`, FR-026 impide añadir otra llamada, y decir
  "confirmado" sin saberlo sería falso. El servidor lo rechaza en el paso 3 y se vuelve al paso 2
  conservando los datos. La aceptación final es de Manuel en T033 (SC-001). Detalle menor: el
  botón "Comprobar código" de la lámina solo comprueba el formato; el aviso del paso 3 lo explica.
- **57** (cambiar de grupo en amplio descarta sin preguntar): **no es aceptable sin más**, porque se
  pierde lo escrito. Ver el hallazgo 2.

## Hallazgos

1. **[medio]** Al abrir una ruta del navegador raíz (editor de grupo, formulario de tarea) después
   de haber visitado dos pestañas con botón flotante, salta la aserción de Flutter "There are
   multiple heroes that share the same tag within a subtree" (`<default FloatingActionButton
   tag>`). Las ramas de `StatefulShellRoute` siguen montadas y sus FAB (Calendario, Cuadrante,
   Grupos, Sin fecha, Plantillas) usan todos la etiqueta Hero por defecto. **No es de este
   bloque**: también ocurre con Cuadrante → Calendario → "+", que no ha tocado ninguna tarea del
   bloque 6. Viene de la navegación por pestañas (T006/T012) y no lo detectó ningún QA anterior,
   porque los tests de Grupos montan la pantalla suelta y los de la app completa no visitan dos
   pestañas con FAB antes de abrir un editor. No se había anotado antes, así que no es repetido.
   - Pasos: app con sesión a 400 × 800, pestaña Grupos (con al menos un grupo), tocar una fila. O
     bien: pestaña Cuadrante, volver a Calendario y tocar "+".
   - Esperado: transición sin errores. Obtenido: `FlutterError` del `HeroController` en cada
     apertura en debug (`flutter run` lo vuelca en consola). En release la aserción no salta,
     pero el vuelo puede hacerlo el FAB de una rama oculta.
   - Corrección propuesta: dar a cada FAB un `heroTag` propio (o `null`) en `groups_screen.dart`,
     `calendar_screen.dart`, `day_screen.dart`, `undated_screen.dart` y `templates_screen.dart`.
     Lo asigna el Director; como el FAB de Grupos es de T026, puede ir como corrección de T026.
   - Guardia: un test con `montarApp` en `test/features/shell/` que visite todas las pestañas con
     FAB y abra después cada editor (tocar fila de grupo, "+" del Calendario, "Nuevo grupo"),
     comprobando `tester.takeException()` nulo tras el primer `pump`.

2. **[medio]** Diferencia 57: en Grupos amplio, si se tocan otro grupo o "Nuevo grupo" con cambios
   sin guardar en el panel, esos cambios se descartan sin preguntar. En compacto sí se pregunta al
   salir (`hayCambios`). Es pérdida de lo escrito e incoherente entre anchos.
   - Pasos: ventana de 1100 dp, Grupos con "Trabajo" y "Casa", cambiar el nombre de "Trabajo" a
     "Trabajo editado" en el panel, tocar "Casa" y volver a "Trabajo".
   - Esperado: confirmación ("¿Descartar los cambios?"), como en compacto. Obtenido: no sale ningún
     diálogo (`AlertDialog` = 0) y el nombre vuelve a ser "Trabajo".
   - Corrección propuesta (T026): antes de `select(...)` en `_amplio`, si el panel tiene cambios,
     mostrar el mismo diálogo de descartar que en compacto. Test en `groups_screen_test.dart`,
     grupo "amplio": cambiar de grupo con cambios pregunta, y "Seguir editando" conserva el texto.
     Si Manuel prefiere mantener la diferencia, que lo decida en T033 y quede anotado.

3. **[medio]** El test "completar se ve en menos de 100 ms (SC-002)" de
   `test/features/schedule/calendar_screen_test.dart` (línea 98) mide tiempo real con `Stopwatch`
   (`lessThan(100)`) dentro de un test de widget. Es frágil por diseño: con la batería cargada o
   en una CI lenta puede pasar de 100 ms sin que la app vaya peor. Desarrollo lo vio fallar una
   vez; aquí pasó. No había salido antes en ningún informe, así que no es repetido. Lo que tiene
   valor del test es que la casilla está marcada tras dos `pump()` sin esperar a la red, y eso es
   determinista.
   - Pasos: ejecutar la batería completa con la máquina ocupada. Falla de forma intermitente.
   - Esperado: un test determinista. Obtenido: depende del reloj de pared.
   - Guardia propuesto: quitar `expect(reloj.elapsedMilliseconds, lessThan(100))` y dejar solo la
     aserción de fotogramas: marcada tras exactamente dos `pump()`, sin `pumpAndSettle` ni avanzar
     el reloj simulado. Así se garantiza que no se espera a la red. La medida real en ms ya está
     en el banco de rendimiento (`benchmark/rendimiento_main.dart`; informes de la 004). Anotarlo
     en `reglas-de-errores.md` como "ningún test de widget compara con el reloj de pared". Lo
     mismo vale para `session_controller_test.dart:619` (`lessThan(2000)`), menos urgente porque el
     margen es amplio.

4. **[leve]** Arreglo del hallazgo 1 del bloque 5: si la única pendiente de una plantilla es una
   ocurrencia pasada movida al futuro, la tarjeta muestra "Próxima: …" pero no hace nada al
   tocarla. No tiene chevron ni explicación, y el lector solo lee el contenido. Es aceptable en
   cuanto a datos: no se abre una edición que `splitFrom` rechazaría (R6). Pero el usuario no
   sabe por qué no responde. Caso raro (serie con fin y una ocurrencia movida más allá del fin).
   - Propuesta: decidirlo en T033 entre (a) abrir esa ocurrencia con alcance "Solo esta" o (b) una
     línea de ayuda en la tarjeta: "Edítala desde el Calendario".

5. **[leve]** No hay tests permanentes de SC-005 (letra al 130 % a 360 dp) para el login, el
   registro, Grupos y Perfil. Sí los hay de Plantillas, del formulario y del Cuadrante. La sonda
   de QA pasó, pero nada impide que se rompa más adelante (principio IX).
   - Propuesta: añadir un caso a 360 dp y 130 % con `androidTapTargetGuideline` en
     `acceso_diseno_test.dart`, `register_screen_test.dart`, `groups_screen_test.dart` y
     `profile_screen_test.dart`. Puede ir con T033.

6. **[leve]** El HTML de los tres correos empieza por "Hola," y el texto plano también, así que
   coinciden. Pero el cuadro de la marca tiene una "T" blanca sobre `#5BB8F0`–`#2C82DC` (menos de
   3:1 en el extremo claro). Es un logotipo y WCAG lo exime; "Taskillo" va al lado en texto
   oscuro. Solo informativo: no requiere cambio.

## Condiciones abiertas

- Corregir los hallazgos 1 y 2 (o, el 2, que Manuel acepte la diferencia en T033) y el 3 antes de
  cerrar la spec. Son medios: no bloquean este PASS, pero el 1 ensucia la consola de depuración
  en cada apertura de un editor y el 3 puede romper la CI al azar.
- Diferencia 51 y hallazgo 4: los decide Manuel en T033.
- La CI de la rama sigue siendo condición (no hay push).
- No he visto las páginas de T029 en un navegador. He revisado el HTML, la CSP y los tests; la
  captura de Desarrollo es la evidencia visual.
