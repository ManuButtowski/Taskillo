# Decisiones técnicas · 006-widget-y-notificacion

Detalle de cada una en `specs/006-widget-y-notificacion/research.md` (R1-R16). Las marcadas
**(supuesto)** salen de suposiciones que Manuel no ha revisado.

| Fecha | Decisión | Por qué | Modelo |
| :--- | :--- | :--- | :--- |
| 2026-12-14 | Dart calcula una instantánea JSON de 7 días con el motor de ocurrencias y la guarda con `home_widget`; Kotlin solo pinta widget y notificación (R1) | Un único motor por lado; medianoche y reinicio sin arrancar Dart; la constitución fija Kotlin/XML con `home_widget` | Opus |
| 2026-12-14 | "Hoy" del widget en la zona del perfil, que viaja en la instantánea (R2) **(supuesto)** | SC-004 (coincidir con la lista de hoy de la app, que usa la zona del perfil); en uso normal es la del móvil, como dice la spec | Opus |
| 2026-12-14 | Arrendamientos entre aislados en una tabla local de SQLite (`refresh`, `sync`, `today`), adquiridos con un `UPDATE` atómico, con caducidad y latido; el refresh token se relee dentro (R4) | Dos motores de Flutter rotando el mismo refresh token harían que el servidor revocara la familia; no se toca la regla de reutilización del servidor (principio VII) | Opus |
| 2026-12-14 | Puerto `taskillo.db_changed` en `IsolateNameServer` + `markTablesUpdated` al recibir y al volver a primer plano (R5) | Los `watch()` de drift no ven las escrituras de otro motor | Opus |
| 2026-12-14 | Completar desde widget y notificación: Kotlin oculta al momento y encola un trabajo único de `workmanager` (`KEEP`) que en Dart completa de forma idempotente, reconcilia alarmas y encola la subida con red (R6) | SC-001 (< 2 s) sin esperar a arrancar Dart; doble toque sin duplicar; la cola de WorkManager es persistente | Opus |
| 2026-12-14 | `Completar siguiente` lleva la ocurrencia concreta que era la primera al pintar | Caso límite de la spec: el segundo toque no puede completar otra sin que la lista se haya actualizado | Opus |
| 2026-12-14 | Abrir desde la lista del widget con plantilla de difusión y receptor; trampolín transparente como alternativa si alguna versión de Android lo bloquea (R7) | Una lista de widget solo admite una plantilla de `PendingIntent`; se comprueba en 4 versiones de API | Opus |
| 2026-12-14 | Notificación con `VISIBILITY_SECRET` (R9) **(supuesto)** | Con `PRIVATE`, Android enseña los títulos si el usuario tiene "Mostrar todo el contenido" en la pantalla de bloqueo (FR-006) | Opus |
| 2026-12-14 | El ajuste de la notificación es del dispositivo y sobrevive al cierre de sesión (la notificación sí se quita) (R9) **(supuesto)** | La spec lo define "local de cada móvil" | Opus |
| 2026-12-14 | FCM HTTP v1 con `jose` tras la interfaz `PushSender`, sin `firebase-admin`; sin `FCM_*`, `NoopPushSender` (R11) | Principio V; `jose` ya es dependencia; FR-011 | Opus |
| 2026-12-14 | Aviso solo tras un push con `applied` o `conflict`, sin esperar y fuera de la transacción; mensaje exacto `{type: sync}` (test del cuerpo) | FR-008, FR-009, FR-011 | Opus |
| 2026-12-14 | Destinos: mismo `user_id`, `fcm_token` no nulo, sesión viva, sin la familia emisora; agrupación de 10 s por dispositivo (R11) | Cerrar todas, cambiar o recuperar contraseña y caducar no borran `devices`; FR-010; SC-005 | Opus |
| 2026-12-14 | `devices.fcm_token` único y solo en `android` (CHECK); `PUT/DELETE /me/push-token` exigen sesión viva; un token repetido se quita de la otra fila, aunque sea de otra cuenta (R12) | Ventana S2 de los tokens de acceso de una familia revocada; un móvil que cambia de cuenta sin cerrar sesión | Opus |
| 2026-12-14 | FCM en Android solo con Gradle (BoM + `firebase-messaging`) y un servicio Kotlin; plugin `google-services` solo si existe `google-services.json` (ignorado por Git) (R13) | `firebase_core` de Flutter arrastra el SDK de C++ al build de Windows (FR-013); la CI compila sin el fichero | Opus |
| 2026-12-14 | `task_groups.is_visible_in_widget` opcional y nulo-tolerante en `TaskGroupInput` (ausente = conservar); obligatorio en `TaskGroupRow`; drift v4 y `kSyncSchemaVersion` 3 (R14) | La cola enviada es inmutable y las apps sin actualizar envían la fila sin el campo; `ADD COLUMN` no cambia `server_seq` | Opus |
| 2026-12-14 | Lógica Kotlin pura con JUnit 4 y paso nuevo de CI `./gradlew :app:testDebugUnitTest`; el resto nativo con capturas de emulador (R15) | Principio IX: pruebas ejecutadas; Robolectric es pesado para la CI | Opus |
| 2026-12-14 | Código nativo en el módulo `app`, no en un plugin local | Dart ↔ Kotlin va por `home_widget` y `workmanager`, que ya están en todos los motores; el único canal propio solo se usa en el aislado principal | Opus |
| 2026-12-14 | SC-002 de extremo a extremo con el servidor desplegado es `[MANUEL]` y no bloquea el cierre | La Fase 1 aún no está desplegada; todo lo demás se prueba en local | Opus |
