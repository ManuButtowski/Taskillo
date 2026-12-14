# Implementation Plan: Widget y notificación persistente (Android)

**Branch**: `006-widget-y-notificacion` | **Date**: 2026-12-14 | **Spec**: [spec.md](spec.md)

**Input**: `specs/006-widget-y-notificacion/spec.md`; `docs/especificacion.md` §3 (M02, M06), §4.5,
§5.2 (`devices`, `task_groups`) y §5.4.

**Modelo**: planificado por el Director con **Opus** (toca sincronización, autenticación, esquema,
contrato y privacidad).

**Suposiciones sin revisar**: Manuel eligió el alcance "widget y notificación" pero no ha revisado
las suposiciones de la spec. Este plan las toma como están y añade las suyas, marcadas
**(supuesto)** en [research.md](research.md) (R2, R9, R16). Si Manuel cambia alguna, se ajusta la
tarea correspondiente; ninguna toca el esquema ni el contrato.

## Summary

Widget de pantalla de inicio y notificación persistente "Tareas de hoy" en Android, al día aunque
el cambio venga del PC.

- **Dart calcula, Kotlin pinta** (R1): la app escribe con `home_widget` una instantánea JSON de las
  pendientes de 7 días, calculada con el motor de ocurrencias de siempre; el código Kotlin pinta
  widget y notificación, elige "hoy", sobrevive a la medianoche y al reinicio sin arrancar Dart.
- **Completar sin abrir la app** (R6): Kotlin oculta la tarea al instante (SC-001) y encola un
  trabajo de `workmanager` que, en Dart, escribe el completado en local y en la cola de
  sincronización (idempotente), reconcilia alarmas y sube el cambio cuando hay red.
- **Varios motores de Flutter a la vez** (R4, R5): arrendamientos en SQLite (`refresh`, `sync`,
  `today`) para que dos aislados no roten el mismo refresh token (revocaría la familia) ni
  sincronicen a la vez; un puerto de `IsolateNameServer` avisa a la app abierta de lo que escribió
  el segundo plano.
- **Avisos del servidor** (R11-R13): tras un push con cambios, la API envía por FCM HTTP v1 (con
  `jose`, sin `firebase-admin`) un mensaje de datos **sin contenido** a los otros móviles del
  usuario con sesión viva; el móvil sincroniza en segundo plano. FCM en Android es solo una
  dependencia de Gradle con un servicio Kotlin (sin `firebase_core` de Flutter: Windows no cambia).
  Sin configuración de Firebase, todo funciona igual salvo el refresco inmediato.
- **Grupos ocultos** (R14): `task_groups.is_visible_in_widget`, sincronizado, opcional en la
  entrada para no pisarlo con cambios antiguos de la cola.

## Technical Context

**Language/Version**: Dart 3 / Flutter 3.50.1 (app); Kotlin (JVM 17) en `apps/app/android`;
TypeScript / Node 24 (API).

**Primary Dependencies**:
- App, nuevas: **`home_widget`** (pub.dev, licencia BSD-3/MIT, gratis; la fija la constitución).
- Android (Gradle), nuevas: **Firebase BoM + `firebase-messaging`** (gratis; FCM está en la
  constitución), **plugin `com.google.gms.google-services`** aplicado solo si existe
  `google-services.json`, `androidx.work:work-runtime-ktx` (la misma versión que ya trae
  `workmanager`, ahora declarada para poder usarla desde Kotlin) y **JUnit 4** solo para tests.
- API: ninguna nueva (`jose` ya está).
- Sin coste ni riesgo de coste (principio IV): FCM es gratuito sin límite de mensajes de datos para
  este uso.

**Storage**: PostgreSQL: migración 0005 (`devices.fcm_token`, `task_groups.is_visible_in_widget`).
SQLite (drift): versión 4 (`task_groups.is_visible_in_widget`, tabla local
`cross_isolate_leases`); `kSyncSchemaVersion` 3. Preferencias compartidas con Kotlin para la
instantánea y el ajuste. Ver [data-model.md](data-model.md).

**Testing**: Vitest con PostgreSQL (migración, entidades, ruta `push-token`, destinos y agrupación
de avisos con temporizadores simulados, emisor FCM con `fetch` falso y cuerpo exacto); Dart: tests
unitarios (instantánea, arrendamiento con **dos conexiones reales al mismo fichero**, renovación
bajo arrendamiento sin reutilización, tareas de segundo plano con base temporal y falsos,
enlaces), widget tests (interruptor de grupo, ajuste de notificación) y `router_rutas_test.dart`;
Kotlin: JUnit de la lógica pura; emulador con capturas `adb` para lo nativo; móvil real
`[MANUEL]`.

**Target Platform**: Android (mínimo el actual de Flutter, API 24). Windows: solo el interruptor de
grupo (FR-013).

**Project Type**: app móvil/escritorio + backend (monorepo).

**Performance Goals**: SC-001 (< 2 s al completar desde el widget: lo hace Kotlin al momento);
SC-002 (< 1 min en 9 de 10, con aviso agrupado a 10 s por dispositivo); SC-005 (sin sondeo: solo
avisos agrupados, la renovación diaria existente y un aviso de medianoche inexacto).

**Constraints**: local-first (completar sin red); privacidad (el aviso no lleva contenido; solo
dispositivos del mismo usuario con sesión viva; título oculto en la pantalla de bloqueo); 0 €;
Windows sin cambios salvo el interruptor; la CI compila el APK sin `google-services.json`.

**Scale/Scope**: uso personal: 1-3 móviles por usuario, decenas de tareas al día.

## Constitution Check

*GATE: antes de la fase 0 y otra vez tras el diseño.*

| Principio | Cómo lo cumple | Estado |
| :--- | :--- | :--- |
| I. Fricción cero | Completar desde el widget y `Completar siguiente` es un toque, sin abrir la app; desaparece al instante (R6) | ✅ |
| II. Privacidad soberana | El aviso FCM solo lleva `{type: sync}` (test sobre el cuerpo exacto); destinos filtrados por el `user_id` del token y sesión viva, sin el emisor; el token FCM nunca sale en respuestas ni logs; `PUT /me/push-token` exige sesión viva; notificación `VISIBILITY_SECRET`; al cerrar sesión, widget y notificación se vacían; grupos ocultos fuera del widget | ✅ |
| III. Local-first | El completado del widget se escribe en SQLite y en la cola; el envío espera a la red con WorkManager; widget y notificación se pintan desde datos locales | ✅ |
| IV. Coste 0 € | `home_widget`, Firebase Messaging, plugin de Google Services y JUnit, todos gratis; FCM está en la constitución | ✅ |
| V. Portabilidad | Avisos tras la interfaz `PushSender` (FCM o nada), configurados por variables de entorno; sin funciones de Neon; SQL estándar | ✅ |
| VI. Alcance mínimo | Solo lo que pide la spec: sin Google, foto, "Recomendar" ni asistente; columnas de Fase 4 (`is_visible_to_friends`, `private_schedule_mode`) no se crean | ✅ |
| VII. Tests primero en lo crítico | Tests antes del código en: entidad de grupo con campo opcional (sincronización), destinos y disparo de avisos, `push-token` (autenticación), arrendamiento y renovación entre aislados (rotación sin reutilización), tareas de segundo plano (generación y sesión perdida), completado idempotente desde el widget | ✅ |
| VIII. Un contrato, dos lenguajes | Cambios del contrato decididos aquí ([contracts/api.md](contracts/api.md)); `pnpm contrato` y `swagger_parser` en la misma tarea; el contrato Dart ↔ Kotlin está escrito en [contracts/widget-snapshot.md](contracts/widget-snapshot.md) | ✅ |
| IX. Errores → reglas | JUnit de la lógica Kotlin en la CI; test que compara el cuerpo del aviso FCM; test de dos conexiones para el arrendamiento; `buildTaskInputData` del plugin en vez de cadenas copiadas (rompe la compilación si cambia); capturas del emulador como prueba en las tareas nativas | ✅ |

Sin excepciones: no hay tabla de Complexity Tracking.

**Re-check tras el diseño**: sin cambios. El único punto delicado fue la renovación desde varios
aislados; se resuelve en el cliente (R4) sin tocar la regla de reutilización del servidor.

## Project Structure

### Documentation (this feature)

```text
specs/006-widget-y-notificacion/
├── spec.md
├── plan.md              # este fichero
├── research.md          # R1-R16
├── data-model.md        # migración 0005, drift v4, preferencias compartidas
├── quickstart.md        # comprobaciones automáticas y en móvil
├── contracts/
│   ├── api.md               # grupo, PUT/DELETE /me/push-token, mensaje FCM, variables
│   └── widget-snapshot.md   # instantánea, acciones, enlaces, canal y puerto Dart ↔ Kotlin
├── checklists/requirements.md
└── tasks.md
```

### Source Code (repository root)

```text
apps/api/
├── drizzle/0005_*.sql                      # generada con pnpm db:generate
├── src/db/schema.ts                        # devices.fcmToken, taskGroups.isVisibleInWidget
├── src/sync/schemas.ts, entities.ts        # isVisibleInWidget opcional en la entrada
├── src/push/                               # NUEVO
│   ├── sender.ts            # interfaz PushSender + NoopPushSender
│   ├── fcm-sender.ts        # FCM HTTP v1 con jose
│   ├── targets.ts           # selectPushTargets, clearInvalidToken
│   ├── notifier.ts          # SyncNotifier: agrupación por dispositivo y envío
│   └── index.ts             # fábrica desde Config
├── src/routes/push-token.ts                # NUEVO: PUT/DELETE /me/push-token
├── src/routes/sync.ts                      # llama al notificador tras el push
├── src/app.ts, src/config.ts, src/lib/rate-limit.ts
└── test/push/, test/routes/push-token.test.ts, test/sync/…

packages/contrato/openapi.json              # regenerado

apps/app/
├── lib/data/local/database.dart            # v4: isVisibleInWidget, CrossIsolateLeases
├── lib/data/local/local_session.dart       # kSyncSchemaVersion 3
├── lib/data/local/db_change_signal.dart    # NUEVO: puerto taskillo.db_changed (R5)
├── lib/core/cross_isolate_lease.dart       # NUEVO (R4)
├── lib/core/api_client.dart                # _renovar bajo el arrendamiento refresh
├── lib/sync/sync_engine.dart               # ciclo bajo el arrendamiento sync
├── lib/sync/sync_entities.dart             # isVisibleInWidget del grupo
├── lib/background/background_tasks.dart    # NUEVO: callbackDispatcher y tareas (sustituye a alarms/background.dart)
├── lib/background/background_services.dart # NUEVO: composición sin Riverpod
├── lib/features/today_widget/              # NUEVO
│   ├── today_snapshot.dart      # construir y serializar la instantánea (puro)
│   ├── today_surface.dart       # interfaz; HomeWidgetTodaySurface (Android) y Noop
│   ├── today_publisher.dart     # publica bajo el arrendamiento today
│   ├── today_providers.dart     # publicador de la app abierta (vigila la base y el día)
│   ├── widget_actions.dart      # completar desde el widget (lado Dart)
│   ├── widget_launch.dart       # URIs taskillo:// → router
│   └── notification_setting.dart# ajuste y permiso
├── lib/push/push_registration.dart         # NUEVO: token FCM → PUT /me/push-token
├── lib/features/groups/group_form.dart     # interruptor "Mostrar en el widget y la notificación"
├── lib/features/profile/profile_screen.dart# sección de notificación (solo Android)
├── lib/data/generated/                     # regenerado
├── test/…                                  # tests de cada pieza
└── android/
    ├── settings.gradle.kts                 # plugin google-services (apply false)
    ├── app/build.gradle.kts                # Firebase, work-runtime, JUnit, placeholder fcmEnabled
    ├── app/src/main/AndroidManifest.xml    # provider, servicio, receptores, servicio FCM
    ├── app/src/main/kotlin/dev/devkomp/taskillo/
    │   ├── MainActivity.kt                 # canal taskillo/push, bandera de primer plano
    │   ├── today/TodayModel.kt             # puro: leer, hoy, ocultas, siguiente, medianoche
    │   ├── today/TodayTexts.kt             # puro: textos y plurales
    │   ├── today/TodayWidgetProvider.kt    # HomeWidgetProvider + repintado de la notificación
    │   ├── today/TodayListService.kt       # RemoteViewsService de la lista
    │   ├── today/TodayNotification.kt
    │   ├── today/TodayActionReceiver.kt    # completar / abrir
    │   ├── today/TodayRefreshReceiver.kt   # medianoche, hora, zona, arranque
    │   ├── today/BackgroundWork.kt         # encolar tareas de workmanager
    │   └── push/TaskilloMessagingService.kt
    ├── app/src/main/res/layout/today_*.xml, xml/today_widget_info.xml, values(-night)/…
    └── app/src/test/kotlin/…               # JUnit

.github/workflows/ci.yml                    # + ./gradlew :app:testDebugUnitTest
.env.example, deploy/README.md, CLAUDE.md   # variables FCM y guía
```

**Structure Decision**: monorepo existente. El código nativo va en el módulo `app` de Android (no
en un plugin local): los motores de `workmanager` no necesitan canales propios porque Dart habla con
Kotlin a través de `home_widget` (preferencias + `updateWidget`) y Kotlin con Dart a través de
`workmanager` (datos de entrada) y de URIs al abrir la app. El único canal propio (`taskillo/push`)
solo hace falta en el aislado principal.

## Fases y bloques

Orden: servidor (contrato y avisos) → base local y exclusión entre aislados → instantánea y widget →
notificación → FCM en Android → verificación. Detalle y criterios en [tasks.md](tasks.md).

## Riesgos

| Riesgo | Mitigación |
| :--- | :--- |
| Abrir la app desde la lista del widget bloqueado por las reglas de actividades en segundo plano en alguna versión | Comprobación en 4 versiones de API en la tarea; alternativa del trampolín transparente ya decidida (R7) |
| Android rebaja la prioridad de los avisos sin notificación visible | Aceptable para SC-002 (9/10); se mide en el móvil real y, si falla, se reabre con datos |
| Expedited work en Android < 12 necesita información de servicio en primer plano | El plugin `workmanager` 0.10 ya la gestiona; la tarea lo comprueba en API 26 |
| SC-002 de extremo a extremo necesita el servidor desplegado | `[MANUEL]` no bloqueante: la spec puede cerrarse con esa condición abierta, como la 004 |
