# Verificación en emulador de la spec 006 (T030)

Fecha: 2026-12-15. Rama `006-widget-y-notificacion`.

## Entorno

- AVD `Taskillo_Pixel` (Android 16, API 36, imagen `google_apis` x86_64, 1080x2400) en modo `-read-only`.
- API local con `docker compose up -d postgres mailpit api` (PostgreSQL 16 y Mailpit en marcha; el
  contenedor `api` ya estaba arrancado de antes y lo reconstruí; se deja en marcha, ver al final).
- APK de depuración con `--dart-define=API_BASE_URL=http://10.0.2.2:3000`, **sin** `google-services.json`
  (los avisos FCM no están activos en esta build, `fcmEnabled = false`).
- Dos cuentas de prueba locales (`verif006@example.com` y `verif006b@example.com`) creadas por la API
  con la contraseña en un fichero temporal; el "PC" lo hizo un cliente de Node que empuja cambios a
  `/sync/push` con una sesión de dispositivo `windows`. Todo borrado al acabar.
- Capturas en `.claude/informes/006-widget-y-notificacion/capturas/` (las `e*`; las `t0*` son de las
  tareas anteriores). La navegación se hizo con `adb` y volcados de `uiautomator` (texto y estado), y
  capturas solo donde el aspecto importa.

## Resultado por escenario

| # | Escenario | Resultado | Notas |
| :-- | :--- | :--- | :--- |
| 1 | Widget: lista | OK | Tareas de hoy con hora y en orden (09:00, 10:00 la recurrente, 11:00 la del grupo con barra morada), las sin hora después, la de ayer 23:00 que cruza la medianoche **no** sale. Claro y oscuro legibles (`e01-widget-lista.png`, `e01-widget-oscuro.png`). Redimensionar a 2x2 y 4x4 y desplazar la lista **no se repitió**: ya están en `t020-2x2.png`, `t020-4x4.png` y `t020-lista-desplazada.png` (T020). |
| 2 | Cambios en la app | OK | Completar, crear y borrar en la app cambian el widget sin tocarlo. **Editar** no se probó aparte. |
| 3 | Abrir | OK solo en API 36 | Título abre el detalle de esa ocurrencia (`e03-titulo-abre-detalle.png`); `+` abre "Nueva tarea" con la fecha de hoy. API 26, 31 y 34: no hay imagen instalada (ver abajo). |
| 4 | Completar sin abrir | OK | App cerrada (deslizada de recientes) y modo avión: la casilla quita la tarea y `MainActivity` no se abre (`e04-completada-sin-red-sin-abrir.png`). Al abrir la app sale completada y "Sin conexión · 1 cambio pendiente"; al quitar el modo avión el servidor la tiene. **Tiempo < 2 s (SC-001): no medido con precisión**; la tarea ya había desaparecido en el primer volcado, unos 3 s después del toque (el volcado tarda ~1 s). |
| 5 | Alarma | OK | Tarea con alarma a las 08:37: estaba en `dumpsys alarm`; al completarla desde el widget desapareció de `AlarmManager`, no puede sonar. |
| 6 | Doble toque | OK | Dos toques simultáneos en la misma casilla: una sola completada en el servidor, la siguiente tarea sigue pendiente. |
| 7 | Vacío y sin sesión | OK | Todo completado: "Nada pendiente hoy" (`e07-vacio.png`). Cerrar sesión: widget "Inicia sesión en Taskillo" y la notificación se retira (`e07-sin-sesion.png`). Con otra cuenta: solo sale su tarea. |
| 8 | Medianoche | OK | Con la app cerrada, hora del sistema a 23:58 (`adb root`, `date`): el widget pasó a "mié 16 dic" a las 00:01:16, dentro de la ventana de 10 min. Hora restaurada después. |
| 9 | Notificación | OK | Permiso de Android 13+: tras revocarlo, al activar sale el diálogo; "No permitir" deja el interruptor apagado con el texto de ayuda y sin notificación; "Permitir" la publica: silenciosa, "3 pendientes" y, desplegada, la lista en el orden del widget (`e09-notificacion.png`, `e09-notificacion-desplegada.png`, `e09-permiso.png`, `e09-denegado.png`). |
| 10 | Acciones | OK | `Completar siguiente` completa la primera y cambia notificación y widget sin abrir la app; dos toques rápidos completan solo una; `Añadir` abre el formulario. |
| 11 | Bloqueo y reinicio | OK | Con PIN y móvil bloqueado la notificación no aparece en la pantalla de bloqueo (visibilidad secreta; `e11-bloqueo.png`). Tras reiniciar el emulador la notificación vuelve. Descartada (Android 16) y tras un cambio, reaparece. |
| 12 | FCM desde el PC | **No probado** | Requiere T029 (proyecto de Firebase). |
| 13 | Alarmas por aviso | **No probado** | Requiere T029. |
| 14 | Sesión cerrada | Parcial (con retraso de hasta 15 min) | "Cerrar sesión en todos" desde el PC: ver la nota de abajo. La parte de "sin envíos" a ese dispositivo está cubierta por los tests de `selectPushTargets` (bloque 2); sin FCM no se puede ver en vivo. |
| 15 | Ocultar grupo | OK | Desmarcar "Privado" desde el "PC" (`isVisibleInWidget = false`): la tarea sale del widget, de la notificación y del número (3 a 2), sigue en la app, y `Completar siguiente` no la toca (completó la siguiente visible). |
| 16 | Sin servicios de Google | OK, con matiz | Se deshabilitó `com.google.android.gms` en el emulador: la app abre, sincroniza y el widget se actualiza. Matiz: esta build ya no lleva FCM (sin `google-services.json`), así que es la misma ruta de siempre; no se ha probado una build con Firebase sin los servicios. |
| 17, 18 | SC-003, SC-005 | Fuera de T030 | Son de Manuel (T031). |

## Notas y hallazgos

1. **Escenario 14, "al primer intento de sincronizar" (no es un fallo de código, sí del texto del
   quickstart).** El middleware de la API solo valida el JWT; tras `logout-all` el token de acceso
   sigue valiendo hasta caducar (15 min) y `GET /sync/pull` responde 200 mientras tanto. Medido: tras
   `logout-all` desde el PC la app siguió "Sincronizado" y el widget con tareas. Pasados los 15 min,
   el primer sync pidió renovar, el servidor rechazó el refresco y la app mostró "Tu sesión ha caducado",
   el widget pasó a "Inicia sesión en Taskillo" y la notificación se retiró. Es decir, el efecto llega
   en el primer sync **tras caducar el token de acceso** (hasta 15 min), no inmediatamente. Si se quiere
   inmediato, hay que comprobar la sesión en el servidor en cada petición (decisión del Director). Pasos: iniciar sesión en el emulador, `POST /auth/logout-all` con otra
   sesión de la misma cuenta, pulsar "Sincronizado" en la app.
2. En el seed de pruebas, una tarea recurrente con `scheduledDate` **y** `recurrenceType` la rechaza el
   servidor (`rejected`); las recurrentes van sin `scheduledDate`. Es una regla ya existente, no de la 006.

## Sin probar

- **Versiones de Android: solo la 16 (API 36).** Sin probar 8.0 (API 26), 12/12L (31), 14 (34) ni
  otras: hay una sola imagen de sistema instalada y no se descargan imágenes. Sobre todo faltan:
  - API 26 a 30: la tarea urgente (`setExpedited`) solo se usa desde Android 12; antes va como trabajo
    normal. No probado.
  - API 31 a 32: sin el permiso de notificaciones de Android 13.
  - API 33: permiso `POST_NOTIFICATIONS` con diálogo, igual que el probado, pero sin comprobar.
  - API 34 y 35: notificación descartable y restricciones de arranque en segundo plano.
- Escenarios 12, 13 y 14 (completo): FCM de extremo a extremo, pendientes de T029.
- Móvil real, batería y autonomía (SC-005) y SC-003 con 20 completados: T031.
- Servicio de mensajería (`TaskilloMessagingService`): sin `google-services.json` está deshabilitado en
  el manifiesto; no se simuló un aviso con `adb`.

## Re-medida del widget 2×2 (pulido tras la 006, T008)

Guion: instalar el APK de depuración, iniciar sesión con una cuenta de prueba local con tareas hoy
(títulos largos: "Llamar al fontanero por la fuga del baño"), pulsación larga en el escritorio,
Widgets, "taskillo", arrastrar "Tareas de hoy" y, con los tiradores, dejarlo en 2×2 (unos 172 dp de
ancho; los lanzadores dan entre 110 y 180 dp). Con menos de 200 dp (`TodayLayoutRules.NARROW_BELOW_DP`)
el widget usa `today_row_narrow.xml`: la hora encima y el título en dos líneas; y la fecha de la
cabecera baja a 12 sp. El resultado: `capturas/` de la pasada (`.claude/informes/pulido-tras-006/capturas/`),
`t008-2x2-despues.png` (se leen unos 24 caracteres del título y "mar 15 dic" entera) y
`t008-4x3-despues-edicion.png` (4×3 sin cambios: es la fila de siempre).
