# Cierre · 006-widget-y-notificacion · 2026-12-15

## Veredicto

**CERRADA CON CONDICIONES (PASS).** Los bloques `[QA]` (1 a 6 y 8) están en PASS tras sus revisiones y el
QA de cierre (`qa-cierre.md`) es PASS con T029, T031 y T032 abiertas. Hechas todas las tareas salvo esas
tres, que son de Manuel y no bloquean (según `tasks.md`). Rama `006-widget-y-notificacion`, sin push ni PR
(lo decide Manuel).

Batería del QA de cierre: API 1038/1038, app 1421 en verde (sin goldens), goldens 38/38 en Linux, JUnit
(`testDebugUnitTest`) verde, analyze, typecheck, build, contrato, `swagger_parser`, `build_runner` y
`db:generate` sin cambios, APK debug sin `google-services.json` y build de Windows (FR-013) correctos.

## Qué se entregó

- Widget de pantalla de inicio y notificación persistente "Tareas de hoy" en Android, nativos en Kotlin
  (no abren Flutter para pintarse), con la lista de hoy calculada por el motor de ocurrencias de Dart y
  publicada como instantánea JSON de 7 días.
- Completar desde el widget o la notificación sin abrir la app y sin red (oculta al instante, aplica en un
  aislado de `workmanager`, idempotente, cancela la alarma, filtro de doble toque con guardia automático).
- `Completar siguiente`, `Añadir` y abrir la tarea desde la lista; cambio de día por `setWindow` de 10 min.
- Ajuste de la notificación en Perfil (permiso, activar/desactivar) y ajuste por grupo
  `isVisibleInWidget` (columna nueva, sincronizada; drift v4, `kSyncSchemaVersion` 3).
- Avisos FCM sin contenido (`type = sync`, ttl 24 h) a los demás dispositivos de la cuenta tras un push de
  sincronización; `PUT/DELETE /me/push-token`; sin `FCM_*` el servidor usa un `NoopPushSender`.
- Arrendamientos entre aislados para que varios motores de Flutter no rompan el refresh token ni las alarmas.
- Guardias automáticos: `kotlin_contract_test.dart` (cableado, verificado con mutación), JUnit en CI.

## Condiciones abiertas (de Manuel)

| # | Condición | Plazo |
| :-- | :--- | :--- |
| 1 | **T029**: proyecto de Firebase (Spark), app `dev.devkomp.taskillo` con SHA-1 de debug y release, `google-services.json` en `apps/app/android/app/` (no se sube) y `FCM_PROJECT_ID`, `FCM_CLIENT_EMAIL`, `FCM_PRIVATE_KEY` en el `.env` local y en el del VPS. Sin esto US4 (avisos entre dispositivos) no está demostrada de extremo a extremo (escenarios 12, 13 y 14) | Antes de contar con los avisos |
| 2 | **T031**: verificación en móvil real, escenarios 1 a 11 y 13 a 18 de `quickstart.md` (SC-001, SC-003 con 20 completados alternando red, SC-004, SC-005 batería), resultado en `verificacion-manual.md`. **Con al menos un móvil con Android 12 a 14** (y, si hay otro, uno anterior a 13) y **repetir la captura de pantalla de bloqueo con la notificación visible en el cajón** y "Mostrar todo el contenido" activo (la `e11-bloqueo.png` actual no prueba nada: no hay notificación ni interruptor en pantalla) | Antes del primer despliegue |
| 3 | **T032**: SC-002 (< 1 min, 9 de 10) con el servidor desplegado, 10 intentos con tiempos (necesita T029 y despliegue) | Tras desplegar |

**Android solo probado en la 16 (API 36, emulador `google_apis`).** Sin probar 8.0 a 11 (26-30, sin
`setExpedited`), 12/12L (31-32), 13 (33, diálogo `POST_NOTIFICATIONS`), 14 y 15 (34-35, notificación
descartable, restricciones de arranque en segundo plano), el trampolín de abrir desde la lista del widget
(R7) fuera de la 36, ni fabricantes con ahorro de batería agresivo. Es el riesgo real del cierre.

## Hallazgos leves abiertos del QA de cierre y reparto

Salidas: **P** pasada de pulido tras la 006 · **S2** deuda de seguridad S2 de
`.claude/informes/pulido-tras-004/decisiones.md` · **M** Manuel · **A** aceptada.

| # | Punto | Salida |
| :-- | :--- | :--- |
| 1 | Versiones de Android sin probar (hallazgo 1, medio) | M (T031) |
| 2 | Escenarios 12 a 14 y build con Firebase sin servicios de Google (hallazgo 2) | M (T029) |
| 3 | `e11-bloqueo.png` no prueba la privacidad de la pantalla de bloqueo (hallazgo 3) | M (T031) |
| 4a | 2×2: títulos de ~5 caracteres y fecha cortada (bloque 6, 4) | P, con re-medida |
| 4b | Cierre de sesión sin red: el dispositivo conserva su token FCM hasta que otra cuenta lo registre (bloque 8, 3) | P |
| 4c | Arrendamiento `alarms` huérfano retrasa hasta 60 s la reconciliación (bloque 5, 2) | P |
| 4d | `LeaseTimeoutException` muestra "El servidor tiene un problema" (bloque 4, 2) | P |
| 4e | Dos `PUT /me/push-token` simultáneos que intercambian tokens se interbloquean (bloque 1, 2) | P (baja probabilidad; con test) |
| 4f | Comprobar que `data-model.md` coincide con el CHECK real (`char_length <= 4096`, bloque 1, 4) | P (comprobación de documento) |
| 5 | SC-001 sin medir con precisión; "editar" una tarea de hoy sin probar aparte | M (T031) |
| 6 | Tercera pasada del bloque 6 sustituida por la mutación del guardia | A |
| 7 | **El widget no se vacía por aviso remoto tras "cerrar sesión en todos"** (hasta 15 min, la vida del token; un móvil sin red tampoco se entera) | **S2**: al abordar S2 (comprobar la familia en `sync/*`), añadir que el aviso de cierre vacíe el widget. Mientras tanto no prometer "vaciado inmediato" en documentación. QA lo juzgó sin empeoramiento material |

## Decisiones tomadas por defecto durante la spec (Manuel puede querer revisarlas)

Marcadas **(supuesto)** en `decisiones.md`; Manuel no las ha revisado:

1. **"Hoy" del widget en la zona del perfil**, no la del móvil (R2); en uso normal coinciden.
2. **Notificación con `VISIBILITY_SECRET`** en notificación y canal (R9): nunca aparece en pantalla de
   bloqueo, ni con "Mostrar todo el contenido". Lo más restrictivo; si quiere ver el número en el bloqueo,
   sería `PRIVATE` con texto genérico.
3. **El ajuste de la notificación es del dispositivo** y sobrevive al cierre de sesión (la notificación sí
   se retira).
4. **Alcance**: solo widget y notificación. Google, foto de perfil y "Recomendar Taskillo" de M01 quedan fuera.
5. **FCM sin `firebase-admin` ni `firebase_core`** (R11, R13): HTTP v1 con `jose` y solo Gradle en Android,
   para no arrastrar el SDK de C++ al build de Windows.
6. **Cambio de día por `setWindow` de 10 min** (en vez de `setAndAllowWhileIdle`, que dejaba hasta 1 h de
   ventana; corregido en `4e72c02`, por lo que la fila T020 de `decisiones.md` queda resuelta) y **ttl del
   aviso a 24 h** (`0bdcff9`).
7. **SC-002 `[MANUEL]`** y no bloqueante, porque la Fase 1 no está desplegada.

## Qué debe saber Manuel antes de desplegar

- **Orden: API antes que la app.** La app nueva (drift v4, `kSyncSchemaVersion` 3) pide
  `isVisibleInWidget` al servidor; con la API antigua el pull falla con la base ya vaciada. La migración
  `0005_widget_push.sql` va con el despliegue de la API (`pnpm db:migrate`, nunca `push`).
- **Variables `FCM_PROJECT_ID`, `FCM_CLIENT_EMAIL` y `FCM_PRIVATE_KEY` en el `.env` del VPS** (las tres o
  ninguna; sin ellas los avisos están desactivados sin error). Los secretos van en `.env`, no en Git.
- **Dependencias nuevas, todas gratuitas** (principio IV): `home_widget` (Flutter), Firebase Cloud
  Messaging (Spark, vía BoM de Gradle y `firebase-messaging`) y JUnit (solo tests de Kotlin y CI). Sin
  coste ni riesgo de coste.
- **Actualizar la app sin conexión vacía temporalmente la base local** aunque no haya cambios pendientes:
  tareas y grupos reaparecen al sincronizar (ventana de milisegundos en el primer arranque; con la base
  vacía y sin red, el usuario ve la app vacía hasta recuperarla). Es el patrón de migración de la v4.
- **Sin `google-services.json` el APK compila y funciona**; solo faltan los avisos entre dispositivos.
- Siguen pendientes las condiciones previas de la 005, la pasada de pulido y la de seguridad
  (`specs/README.md`: T020, correo IONOS, T033, y las de los cierres anteriores).

## Documentos comprobados

`CLAUDE.md` (sección de widget y notificación: `setWindow` de 10 min, ttl 24 h, `FCM_*`, JUnit) y
`decisiones.md` coinciden con el código descrito en `qa-cierre.md`. El estado de `spec.md` pasa a
"Implemented"; `plan.md` y `tasks.md` solo tienen sin marcar T029, T031 y T032. Sin otras correcciones.
