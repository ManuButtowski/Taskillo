# QA 006-widget-y-notificacion · cierre de la spec · 2026-12-15

**Resultado:** PASS (con condiciones abiertas de Manuel: T029, T031 y T032; ver abajo)

Rama `006-widget-y-notificacion`, `main..HEAD` (64 commits, HEAD `740f239`). Revisado también el bloque 7
(no `[QA]`), que los informes de bloque no cubrían.

## Tests ejecutados (todo en primer plano, en esta sesión)

| Comando | Resultado |
| :--- | :--- |
| `docker compose up -d postgres mailpit` | en marcha |
| `pnpm typecheck` | sin errores |
| `pnpm test` (API, Vitest) | 47 ficheros, **1038 aprobados**, 0 fallidos |
| `pnpm build` | OK |
| `pnpm contrato` | OK, `git status` sin diferencias (contrato al día) |
| `pnpm db:generate` | "No schema changes": la migración `0005_widget_push.sql` y el `_journal.json` son coherentes con `schema.ts` |
| `flutter pub get` + `dart run swagger_parser` + `dart run build_runner build` | sin diferencias en el árbol (modelos y drift al día) |
| `flutter analyze` | sin incidencias |
| `flutter test --exclude-tags golden` | **1421 aprobados**, 0 fallidos |
| `scripts/goldens.sh --check` | **38 aprobados** (Linux, Docker) |
| `./gradlew :app:testDebugUnitTest` | BUILD SUCCESSFUL (JUnit: 3 + 16 + 10 en los informes leídos, 0 fallos) |
| `flutter build apk --debug` sin `google-services.json` | OK (el fichero no existe en el árbol y está en `.gitignore`) |
| `flutter build windows --debug` | OK (FR-013: Windows sigue compilando) |
| actionlint (`rhysd/actionlint`) sobre `.github/workflows` | sin avisos; la CI ya incluye el paso `testDebugUnitTest` |
| Mutación del guardia del doble toque (comentar `if (!TodayStore.acceptsTap(context)) return` en `TodayActionReceiver.kt`) | `kotlin_contract_test.dart` falla ("el receptor filtra el doble toque antes de ocultar la tarea"); restaurado con `git checkout`, vuelve a pasar. Cierra la segunda revisión FAIL del bloque 6, que no tenía informe de tercera pasada |

## Secretos

Búsqueda en el diff `main..HEAD` (claves privadas, `AIza`, `ya29.`, `FCM_*=valor`, `client_secret`, cuentas de
prueba): solo aparecen valores falsos de tests (`proyecto-de-test`, `-----BEGIN PRIVATE KEY-----\nAAAA`,
`ya29.token-de-acceso-de-prueba`), `.env.example` con `FCM_*` vacías, y los dos correos
`verif006@example.com` / `verif006b@example.com` de `verificacion-emulador.md` (cuentas locales ya
borradas, sin contraseña). Ningún `google-services.json`, `.env` ni clave real en el repositorio.

## Informes de bloque

| Bloque | Último informe | Estado |
| :--- | :--- | :--- |
| 1 | qa-…-bloque-1 | PASS |
| 2 | qa-…-bloque-2 | PASS |
| 3 | bloque-3 FAIL, revisión | PASS |
| 4 | bloque-4 FAIL, revisión | PASS |
| 5 | bloque-5 FAIL, revisión | PASS |
| 6 | bloque-6 FAIL, revisión 2 FAIL (solo el guardia de cableado) | el guardia se implementó en `16e8aee`; lo verifiqué aquí con la mutación de arriba: **cerrado** |
| 7 | sin informe (no `[QA]`) | revisado aquí, PASS |
| 8 | qa-…-bloque-8 | PASS; su hallazgo medio (ttl 1 h) se corrigió en `0bdcff9` (24 h, contrato, research y test del cuerpo) |

## Bloque 7 (notificación) revisado ahora

- `TodayNotification.kt`: canal `today` con `IMPORTANCE_LOW` y `lockscreenVisibility = VISIBILITY_SECRET`;
  notificación `ongoing`, `onlyAlertOnce`, `VISIBILITY_SECRET`, etiqueta `taskillo_today`; se cancela si
  no está activada o no hay sesión (FR-006, FR-012). Un test de `kotlin_contract_test.dart` (líneas 146 y 149)
  fija las dos visibilidades.
- `Completar siguiente` solo existe con pendientes y lleva la ocurrencia concreta que era la primera al pintar
  (taskId, fecha y generación en la `data` del intent, de modo que `PendingIntent` no la confunda con otra);
  pasa por el mismo `TodayActionReceiver` y su filtro de doble toque. `TodayModelTest` comprueba que la URI cambia
  con tarea, fecha y generación; `kotlin_contract_test` comprueba el cableado (línea 160).
- Ajuste en Perfil (`notification_setting_test.dart`, caso en `accesibilidad_test.dart`, goldens de Perfil en
  verde): permiso concedido, denegado, desactivar y ausencia en Windows.
- Emulador (`verificacion-emulador.md` 9 a 11, capturas `e09-*`, `e11-bloqueo.png`): permiso, silenciosa, número y
  lista en el orden del widget, `Completar siguiente` sin abrir la app, doble toque completa una, `Añadir`,
  vuelve tras reiniciar, reaparece tras descartarla. La captura `e11-bloqueo.png` muestra la pantalla de
  bloqueo sin ninguna notificación de Taskillo; el informe dice que había PIN. La captura por sí sola no prueba
  que hubiera una notificación publicada ni que el bloqueo fuera seguro (ver hallazgo 3).

## Criterios de aceptación de `spec.md`

- [x] US1 (1 a 6): lista, orden, color, cambios de la app, abrir título y `+`, vacío, sin sesión, desplazable,
  medianoche (emulador, `dumpsys alarm`, JUnit y bloque 6). Matices: "editar" no se probó aparte (crear,
  completar y borrar sí) y el cambio de día llega hasta 10 min tarde (corregido en `4e72c02`).
- [x] US2 (1 a 4): completar con la app cerrada y sin red sin abrirla, recurrente solo la de hoy, alarma
  cancelada (`dumpsys alarm`), doble toque (emulador, JUnit y guardia). SC-001 (< 2 s) no medido con precisión:
  la tarea ya no estaba a los ~3 s, que es lo que resuelve el volcado.
- [x] US3 (1 a 6): ver bloque 7. Escenario 6 por visibilidad `SECRET` en notificación y canal.
- [ ] US4 (1 a 3): **no demostrado de extremo a extremo** (T029, sin proyecto de Firebase). Lo cubren los tests
  del servidor (1038) y de la app (servicio, canal, registro de token) y el servicio queda deshabilitado sin
  `google-services.json`. US4-4 (sesión cerrada): el servidor deja de enviar (`selectPushTargets`, tests);
  la parte visible en el móvil llega con retraso de hasta 15 min (ver pregunta S2).
- [x] US5 (1 y 2): ocultar grupo, `Completar siguiente` no lo toca, sigue en la app; la elección sincroniza
  (servidor, drift v4, emulador escenario 15).
- [x] FR-001 a FR-007, FR-009 a FR-013 con test o captura. FR-008 solo en servidor (ver US4).
- [x] FR-013: el APK de Windows compila y no se tocó nada de su código salvo el ajuste por grupo.
- [x] Casos límite: doble toque, mismo completado en PC y widget (idempotente, bloques 4 y 5), dos motores a la
  vez (arrendamientos, bloques 4 y 5), sesión perdida (bloque 5 revisión), cambio de cuenta (emulador escenario 7),
  descartar la notificación, sin servicios de Google, tarea que cruza la medianoche (no sale).
- [ ] SC-002 (< 1 min, 9 de 10), SC-003 (20 completados) y SC-005 (batería): son de Manuel (T031 y T032).
- [x] SC-004, SC-006 por diseño y por los escenarios del emulador (coste 0: Firebase Spark, sin dependencias de pago;
  sin columnas de fases futuras, las dos columnas nuevas son de esta spec).

## Pregunta a juzgar: "cerrar sesión en todos" y el widget (deuda S2)

**Veredicto: no empeora de forma material con la 006 y no bloquea el cierre.**

- La ventana es la misma que ya aceptó el Director en `pulido-tras-004/decisiones.md` (S2): hasta 15 min, la
  vida del token de acceso, porque el middleware solo valida el JWT. Medida en el emulador
  (`verificacion-emulador.md`, nota 1): tras `logout-all` la app siguió sincronizando y el widget con tareas
  hasta caducar el token; al primer sync después, "Tu sesión ha caducado", widget "Inicia sesión" y
  notificación retirada. No es un fallo nuevo de código.
- Lo que añade la 006 es un segundo lugar donde se ven títulos (pantalla de inicio) además de la app. Pero los
  datos ya estaban en el móvil (base local de la app, que tampoco se borra al instante) y el widget solo es
  visible con el móvil desbloqueado: la notificación, la parte que se vería con el móvil bloqueado, no sale en
  pantalla de bloqueo. Quien tenga el móvil desbloqueado puede abrir la app y ver lo mismo. El widget no ofrece más
  escritura que completar una tarea, que sigue exigiendo un token válido para subirse.
- Mitigaciones de la 006 ya hechas: `PUT/DELETE /me/push-token` exigen sesión viva, no se avisa a dispositivos
  con familia revocada (`selectPushTargets`) y el token FCM se anula al registrarlo otra cuenta.
- Lo que no mejora: un móvil sin red no se entera del `logout-all` (igual que la app) y nada vacía el widget por
  aviso remoto.
- Recomendación (no bloquea): al abordar S2 en su spec, añadir comprobar la familia en `sync/*` y, entonces,
  que el aviso de cierre vacíe el widget. Mientras tanto, dejar la deuda anotada en `specs/README.md` (ya lo
  está) y no prometer en documentación "vaciado inmediato" tras cerrar todas las sesiones.

## Hallazgos

1. **[medio]** Versiones de Android sin probar: solo Android 16 (API 36). Sin probar API 26 a 30 (sin
   `setExpedited`, trabajo normal), 31 y 32 (sin permiso de notificaciones), 33 (diálogo `POST_NOTIFICATIONS`),
   34 y 35 (notificación descartable, restricciones de arranque en segundo plano) ni el trampolín R7 de abrir
   desde la lista del widget (en API 36 se abre desde el receptor; puede fallar en otras). T021 y R7 pedían 26,
   31, 34 y la última. No bloquea (no hay imágenes de sistema instaladas), pero es el riesgo real del cierre.
   Guardia propuesto: que T031 incluya al menos un móvil con Android 12 a 14 y, si Manuel tiene otro, uno
   anterior a 13.
2. **[leve]** Escenario 12 (FCM del PC al móvil), 13 (alarmas reprogramadas por aviso) y 14 (completo) no
   probados: T029. Tampoco se probó una build con Firebase y sin servicios de Google, ni se simuló un aviso
   con `adb` contra `TaskilloMessagingService`.
3. **[leve]** `e11-bloqueo.png` no prueba por sí sola nada sobre la notificación: no se ve el interruptor ni hay
   notificación de Taskillo en el cajón. Ya hay un test de las dos visibilidades `SECRET`; que T031 repita la
   comprobación en el móvil de Manuel con "Mostrar todo el contenido".
4. **[leve]** Abiertos de bloques anteriores que no se han vuelto a medir: en 2×2 los títulos quedan en unos 5
   caracteres y la fecha se corta (bloque 6, hallazgo 4, sin reparar ni re-medir); si el cierre de sesión no
   llega al servidor sin red, el dispositivo conserva su token FCM hasta que otra cuenta lo registre (bloque 8,
   3); un arrendamiento `alarms` huérfano retrasa hasta 60 s la reconciliación (bloque 5, 2); `LeaseTimeoutException`
   muestra "El servidor tiene un problema" (bloque 4, 2); dos `PUT /me/push-token` simultáneos que se
   intercambian tokens se interbloquean (bloque 1, 2); `data-model.md` y el CHECK de `{1,4096}` (bloque 1, 4, comprobar
   que se corrigió; la migración actual usa `char_length <= 4096`).
5. **[leve]** SC-001 no medido con precisión y "editar" una tarea de hoy sin probar aparte en el emulador.
6. **[leve]** Sin informe de tercera pasada del bloque 6; queda sustituida por esta revisión (mutación del guardia).

Ningún hallazgo grave ni repetido sin guardia. Los repetidos de la spec ("cableado sin test") tienen su guardia
anotado en `reglas-de-errores.md` y la mutación de arriba demuestra que el último funciona.

## Es de Manuel (no bloquea el cierre, según `tasks.md`)

- **T029**: proyecto de Firebase (Spark), app `dev.devkomp.taskillo` con SHA-1 de debug y release,
  `google-services.json` en `apps/app/android/app/` (no se sube) y `FCM_PROJECT_ID`, `FCM_CLIENT_EMAIL`,
  `FCM_PRIVATE_KEY` en el `.env` local y en el del VPS. Desbloquea US4 en real.
- **T031**: verificación en su móvil, escenarios 1 a 11 y 13 a 18 de `quickstart.md`, con SC-001, SC-003 (20
  completados alternando red), SC-004 y SC-005 (batería); resultado en
  `.claude/informes/006-widget-y-notificacion/verificacion-manual.md` (aún no existe).
- **T032**: SC-002 con el servidor desplegado, 10 intentos con tiempos. Si el despliegue no está hecho, la
  spec se cierra con esta condición abierta.

## Versiones de Android sin probar

Solo se probó Android 16 (API 36, emulador `google_apis` x86_64). Sin probar: 8.0 (26) a 11 (30), 12/12L (31 y 32),
13 (33), 14 (34) y 15 (35); ningún móvil real ni fabricante con ahorro de batería agresivo.

## Para el Director

Con este informe y los de los bloques en PASS se puede cerrar la spec con T029, T031 y T032 como condiciones
abiertas y las versiones de Android del hallazgo 1 documentadas.
