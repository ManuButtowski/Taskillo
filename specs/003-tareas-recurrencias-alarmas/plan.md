# Implementation Plan: Tareas, recurrencias y alarmas

**Branch**: `003-tareas-recurrencias-alarmas` | **Date**: 2026-11-28 | **Spec**: [spec.md](spec.md)

**Input**: `specs/003-tareas-recurrencias-alarmas/spec.md`

**Modelo**: planificado por el Director con **Opus** (esquema de datos, motor de
recurrencias y sincronización, pedido por Manuel).

## Summary

Tareas puntuales y plantillas recurrentes (diaria, días de la semana, mensual), excepciones
`SKIP`/`MOVE`, completados por ocurrencia y una alarma local por tarea. Tres tablas nuevas
(`tasks`, `task_exceptions`, `task_completions`) entran en el registro de sincronización de
la 002 sin tocar el protocolo; excepciones y completados usan **ids UUIDv5 derivados** de
`(tarea, fecha original)` y la política `revive`, lo que hace idempotente completar en dos
dispositivos sin conexión (SC-005). El servidor gana ganchos internos en el registro
(normalizar el grupo, validar la tarea padre, cascadas al borrar). Un motor de ocurrencias
puro en TypeScript y otro en Dart pasan la misma batería de casos en
`packages/contrato/casos/ocurrencias.json`. Las alarmas las planifica la app desde las
ocurrencias (14 días, máx. 400), con `zonedSchedule` en Android y un temporizador propio en
Windows, y se reconcilian por diferencias fuera del ciclo de sincronización. Incorpora lo
que dejó la 002: elección "borrar tareas o dejarlas sin grupo" con "Deshacer" (F1/D18) y
aviso de cambios rechazados (F2/D10).

## Technical Context

**Language/Version**: TypeScript 5.9 sobre Node 24 LTS (API); Dart 3 / Flutter 3.50 (app)

**Primary Dependencies**: API: Hono + `@hono/zod-openapi`, Drizzle, `postgres`, `uuid` (sin
dependencias nuevas). App: nuevas `flutter_local_notifications`, `timezone`, `workmanager`
(gratuitas, research R11); existentes `drift`, `uuid`, `flutter_timezone`, Riverpod,
`go_router`, `dio`

**Storage**: PostgreSQL 16: `tasks`, `task_exceptions`, `task_completions` (migraciones 0003
generada y 0004 personalizada) y `UNIQUE (id, user_id)` en `task_groups`. SQLite local:
mismas tres tablas + `scheduled_alarms` (solo local); `drift` esquema 3,
`kSyncSchemaVersion` 2

**Testing**: Vitest contra PostgreSQL real; `flutter test` con `NativeDatabase.memory()`, el
adaptador falso de `dio` y un `AlarmScheduler` falso; casos compartidos del motor leídos por
los dos lados

**Target Platform**: API en Linux (Docker, VPS IONOS); app en Windows 10/11 y Android

**Project Type**: monorepo app móvil/escritorio + API

**Performance Goals**: crear con solo título < 5 s (SC-001); interfaz inmediata con datos
locales; completar en el PC visible en el móvil < 30 s (§6.3, sin cambiar el sondeo de 25 s)

**Constraints**: local-first; protocolo de la 002 sin cambios (FR-013); no alargar el sondeo
ni añadir pasos al ciclo (D4); 0 €; PostgreSQL estándar (FK con `SET NULL (col)` de PG 15+)

**Scale/Scope**: un usuario con cientos de tareas y decenas de recurrentes; agenda de 60 días;
alarmas a 14 días, máx. 400

## Constitution Check

*GATE: antes de la investigación y repetido tras el diseño. Resultado: PASA, con dos
desviaciones justificadas en "Complexity Tracking".*

| Principio | Cómo lo cumple el plan | Estado |
| :--- | :--- | :--- |
| I. Fricción cero | Solo el título es obligatorio (FR-001); alta rápida con Intro; completar es un toque; borrar con "Deshacer" en vez de confirmación; la interfaz lee de `drift` y nunca espera al servidor | ✅ |
| II. Privacidad soberana | `user_id` siempre del token; FK compuestas `(task_id, user_id)` y `(group_id, user_id)` impiden referencias entre cuentas en la BD; `task_gone` igual para "no existe", "de otra cuenta" y "borrada"; un `groupId` ajeno se guarda como `null` sin revelar nada; tests sobre el cuerpo JSON de `push`/`pull`; al cerrar sesión se borran tareas y se cancelan alarmas; notificaciones con visibilidad `private` en Android. Sin columnas de la Fase 4 | ✅ |
| III. Local-first | Toda escritura en SQLite + cola en una transacción; UUIDv7 (tareas) y UUIDv5 (excepciones, completados) generados en el cliente; alarmas programadas desde los datos locales, también sin red | ✅ (ver Complexity Tracking) |
| IV. Coste 0 € | Dependencias nuevas gratuitas y registradas en `decisiones.md` (research R11); sin servicios nuevos; renovación diaria en el propio dispositivo | ✅ |
| V. Portabilidad | Solo PostgreSQL estándar (`ON DELETE SET NULL (group_id)` es PG 15+, Neon y Docker usan 16); ninguna variable de entorno nueva | ✅ |
| VI. Alcance mínimo | Sin copas, foto, comentario ni publicación (FR-014); sin índices de la Fase 3; pantalla de Tareas mínima que la 004 sustituye; sin bandeja del sistema en PC (confirmada); sin selector completo de zonas | ✅ |
| VII. Tests primero | Motor de ocurrencias con la batería compartida antes del código (meses cortos, día 31, cambio de hora, medianoche, `SKIP`/`MOVE`) en los dos lados; protocolo: idempotencia de completados entre dos clientes, conflictos, borrados y cascadas, ids derivados, con tests antes del código | ✅ |
| VIII. Un contrato | Entidades nuevas y `PATCH /me` ampliado en Zod → `openapi.json` → modelos Dart con `swagger_parser`; formas tipadas por entidad (como la 002). Cambio decidido por el Director | ✅ |
| Reglas de datos y sincronización | Hora de reloj `DATE` + `TIME` con `users.timezone`; `TIMESTAMPTZ` solo al programar alarmas; duración 1–1440; columnas y disparador común; borrado lógico; ocurrencias nunca guardadas; "solo esta" / "esta y las siguientes" sin reescribir el pasado; completar único por `(task_id, occurrence_date)`; alarmas a 14 días y máx. 400; cada consulta filtra por `user_id` | ✅ |
| Secretos | Ninguna variable nueva; logs del `push` con recuentos y códigos, sin títulos ni notas | ✅ |

**Re-check tras el diseño:** sin cambios; `data-model.md` y `contracts/api.md` mantienen todos
los puntos.

## Project Structure

### Documentation (this feature)

```text
specs/003-tareas-recurrencias-alarmas/
├── spec.md
├── plan.md              # este fichero
├── research.md          # decisiones R1–R14 (con las confirmadas por Manuel)
├── data-model.md        # SQL de referencia, motor, esquema local, escrituras
├── quickstart.md        # verificación de extremo a extremo
├── contracts/api.md     # entidades nuevas en push/pull, PATCH /me
└── tasks.md
```

### Source Code (repository root)

```text
packages/contrato/
├── openapi.json                     # regenerado
└── casos/ocurrencias.json           # batería compartida del motor (nuevo)

apps/api/
├── drizzle/0003_*.sql, 0004_tasks_sync.sql
├── src/
│   ├── db/schema.ts                 # + tasks, task_exceptions, task_completions
│   ├── occurrences/engine.ts        # motor TS (puro)
│   ├── sync/{ids,entities,schemas,push}.ts   # ids v5, registro y ganchos
│   └── routes/{sync,me}.ts          # contrato; PATCH /me con timezone
└── test/
    ├── db/tasks-schema.test.ts
    ├── occurrences/engine.test.ts   # lee casos/ocurrencias.json
    ├── sync/{tasks-push,ids}.test.ts
    └── routes/{sync,sync-two-clients,me}.test.ts

apps/app/lib/
├── domain/
│   ├── ids.dart                     # UUIDv5 derivados
│   └── occurrences/{local_date,engine}.dart
├── data/local/database.dart         # + 4 tablas, esquema 3
├── sync/{sync_entities,outbox,sync_rejections,sync_indicator}.dart
├── alarms/
│   ├── time_zones.dart              # toInstant, zona del usuario
│   ├── alarm_planner.dart           # puro
│   ├── alarm_scheduler.dart         # interfaz + Android + escritorio
│   ├── alarm_service.dart           # reconciliación y disparadores
│   └── background.dart              # workmanager (Android)
├── features/tasks/
│   ├── tasks_repository.dart, tasks_providers.dart
│   ├── tasks_screen.dart, task_tile.dart, task_form.dart
│   ├── edit_scope_dialog.dart
│   └── pending_deletions.dart       # "Deshacer" (también para grupos)
├── features/groups/groups_screen.dart  # diálogo de borrado con tareas
└── features/profile/profile_screen.dart  # zona horaria
```

**Structure Decision**: se mantiene el monorepo. El motor vive en `domain/` (Dart) y
`occurrences/` (TS), sin dependencias de BD ni de interfaz, para que los casos compartidos lo
prueben en aislamiento. Las alarmas son un módulo aparte que escucha la base local y no
conoce el motor de sincronización (D4).

## Fases y bloques

Las tareas están en `tasks.md`, en 6 bloques que QA revisa uno a uno:

1. Esquema y protocolo de tareas en la API (tests primero).
2. Motor de ocurrencias en TS y Dart con la batería compartida (tests primero).
3. Datos locales, sincronización y repositorio en la app (incluye aviso de rechazos).
4. Pantallas de tareas y borrado de grupo con "Deshacer".
5. Alarmas y zona horaria.
6. Diseño, verificación de extremo a extremo y cierre.

## Lo que entra de la 002

| Punto del cierre de la 002 | Qué se hace en la 003 |
| :--- | :--- |
| F1 / D18: borrar grupo con tareas y "Deshacer" | Diálogo con la elección y escritura diferida (research R7); servidor guarda `group_id = NULL` y cascada al borrar el grupo (R2) |
| F2 / D10: avisar de los `rejected` | `SyncRejections` + marca en el indicador + diálogo (R8) |
| D4: margen de SC-001 | Sin cambios en el sondeo ni pasos nuevos en el ciclo; nueva medida en T024 (R14) |
| A1 / D1 (`_renovar`) | **No entra**: pasada de pulido, salvo que se repita en uso real |
| D20: SC-004 de la 002 en Android | **No entra**: con la 004 |
| Protocolo: ampliar el registro, `revive`, `schema_version` | Entidades nuevas, `revive` en excepciones y completados, `kSyncSchemaVersion` 2 |

## Decisiones confirmadas por Manuel (2026-11-28)

Propuestas por el Director y confirmadas por Manuel; están en `decisiones.md` y en research con
"Cómo cambiarla":

1. **Zona horaria** (R10): cambiarla afecta a todas las tareas (mantienen la hora de reloj).
2. **Alarma en PC** (R9-c): basta con la app abierta o minimizada; sin bandeja del sistema.
3. **Borrar grupo** (R7): "Dejarlas sin grupo" preseleccionada.
4. **Esta y las siguientes** (R6-b): se hereda la alarma; las excepciones futuras no se
   arrastran (se borran).

## Complexity Tracking

| Desviación | Por qué | Alternativa más simple descartada |
| :--- | :--- | :--- |
| Ids **UUIDv5** derivados en excepciones y completados (la constitución dice UUIDv7) | Dos dispositivos sin conexión deben escribir la misma fila para que `UNIQUE (task_id, occurrence_date)` sea idempotente sin cambiar el protocolo (research R1). Siguen generándose en el cliente | UUIDv7 + fusión en el servidor: obliga a cambiar ids de filas locales (cambio de protocolo) |
| Cascadas en el servidor al borrar grupo o tarea (`onDeleted`) | Cubren filas que el dispositivo que borra no conocía; sin ellas quedan tareas apuntando a grupos borrados y excepciones vivas de tareas borradas (research R2) | Solo escrituras del cliente: deja datos incoherentes con dispositivos sin conexión |
| "Deshacer" retrasa la escritura 6 s en vez de escribir al momento | El borrado es definitivo en el servidor (tombstone, confirmado en la 002); deshacer después de subir no es posible sin recrear filas con otros ids (research R7) | Escribir y recrear: pierde las tareas borradas, sus excepciones y completados |
