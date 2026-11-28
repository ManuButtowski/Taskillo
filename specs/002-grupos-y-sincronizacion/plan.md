# Implementation Plan: Grupos y sincronización

**Branch**: `002-grupos-y-sincronizacion` | **Date**: 2026-11-27 | **Spec**: [spec.md](spec.md)

**Input**: `specs/002-grupos-y-sincronizacion/spec.md`

**Modelo**: planificado por el Director con **Opus** (diseño de sincronización y esquema de
datos, autorizado por Manuel).

## Summary

Grupos (nombre, color, icono, orden) como primera entidad del motor de sincronización
local-first. La app escribe siempre en SQLite (`drift`) y en una cola de cambios en la misma
transacción; un motor genérico sube la cola con `POST /sync/push` y baja cambios con
`GET /sync/pull?since=` por cursor `server_seq`. En el servidor, un disparador común mantiene
`version`, `updated_at` y `server_seq`, y un cerrojo por usuario garantiza que el orden de
`server_seq` es el de confirmación (sin él, el cursor puede saltarse filas). Gana el último en
llegar sin fusionar; los borrados son lógicos y definitivos; la idempotencia se apoya en un
`changeId` por cambio. Purga diaria de borrados a 90 días con marca por usuario que obliga a
resincronizar a quien se quedó atrás. No hay API REST de grupos: la 003 solo añade entidades
al registro (FR-012).

## Technical Context

**Language/Version**: TypeScript 5.9 sobre Node 24 LTS (API); Dart 3 / Flutter 3.50 (app)

**Primary Dependencies**: API: Hono + `@hono/zod-openapi`, Drizzle ORM, `postgres` (sin
dependencias nuevas). App: `drift`, `drift_flutter`, `connectivity_plus` (nuevas, gratuitas,
research R15); `drift_dev` y `build_runner` en desarrollo; `dio`, Riverpod y `go_router` ya
existentes

**Storage**: PostgreSQL 16 (Neon / Docker Compose): `task_groups`, `sync_changes`,
`sync_purge_marks`, secuencia `sync_seq`, funciones `sync_lock_user()` y `sync_touch()`.
SQLite local: `task_groups`, `sync_outbox`, `sync_state` (data-model.md)

**Testing**: Vitest contra PostgreSQL real (`TEST_DATABASE_URL`), con conexiones concurrentes
para el cerrojo; `flutter test` con `NativeDatabase.memory()` y el adaptador falso de `dio`
de la 001

**Target Platform**: API en Linux (Docker, VPS IONOS); app en Windows 10/11 y Android

**Project Type**: monorepo app móvil/escritorio + API

**Performance Goals**: cambio visible en el otro dispositivo en < 30 s (SC-001, sondeo de
25 s); crear/editar un grupo responde en < 100 ms con o sin red (SC-004)

**Constraints**: local-first (nada bloquea esperando al servidor); sin FCM, WebSockets ni SSE;
0 €; PostgreSQL estándar (cerrojos de aviso de transacción, compatibles con el pooler de
Neon)

**Scale/Scope**: un usuario con pocos dispositivos y decenas de grupos; `push` ≤ 200 cambios,
`pull` de 500 filas por página

## Constitution Check

*GATE: antes de la investigación y repetido tras el diseño. Resultado: PASA, con una
interpretación justificada en "Complexity Tracking".*

| Principio | Cómo lo cumple el plan | Estado |
| :--- | :--- | :--- |
| I. Fricción cero | Crear un grupo: nombre y color (color con valor por defecto de la paleta); la interfaz lee de `drift` con `watch()` y nunca espera al servidor | ✅ |
| II. Privacidad soberana | Columnas de privacidad no se crean (FR-003). Toda consulta de `push`/`pull` filtra por el `user_id` del token; `user_id` nunca llega del cliente; un id ajeno da `rejected` sin revelar nada; tests sobre el cuerpo JSON de que no viajan filas de otro usuario. La base local se borra al cerrar sesión y si entra otro usuario | ✅ |
| III. Local-first | Escritura local + cola en una transacción; UUIDv7 en el cliente; indicador discreto de estado; la app abre y funciona sin red | ✅ |
| IV. Coste 0 € | Dependencias nuevas gratuitas (research R15); purga dentro del proceso de la API, sin cron ni servicio extra | ✅ |
| V. Portabilidad | Solo PostgreSQL estándar (`plpgsql`, `pg_advisory_xact_lock`, `hashtext`, secuencias); nada de Neon; `pg_dump` conserva `sync_seq`, y si una restauración la retrasa el `pull` lo detecta (`410`) | ✅ |
| VI. Alcance mínimo | Solo `task_groups` y lo que el motor necesita. Sin REST de grupos, sin columnas de Fase 2/4, sin pantalla de "borrar tareas del grupo" (no hay tareas); el comportamiento queda fijado para la 003 | ✅ |
| VII. Tests primero | Protocolo de sincronización con tests antes del código: idempotencia, conflictos, borrados con dispositivos sin conexión, paginación, cerrojo, purga y `410` (API); cola, compactación, cursor transaccional y protección de pendientes (app) | ✅ |
| VIII. Un contrato | Esquemas Zod → `openapi.json` → modelos Dart generados; campos tipados por entidad en vez de `oneOf` para que se generen bien (research R4). Cambio de contrato decidido aquí por el Director | ✅ |
| Reglas de datos y sincronización | Columnas `updated_at`, `deleted_at`, `version`, `server_seq` con disparador común y `sync_seq`; borrado lógico; purga a 90 días con resincronización; gana el último en llegar; sincroniza al abrir, al reconectar, tras cada cambio y periódicamente | ✅ (ver Complexity Tracking) |
| Secretos | Ninguna variable de entorno nueva; nada sensible en logs (los logs del `push` llevan recuentos y códigos, no filas) | ✅ |

**Re-check tras el diseño:** sin cambios; el diseño de `data-model.md` y `contracts/api.md`
mantiene todos los puntos.

## Project Structure

### Documentation (this feature)

```text
specs/002-grupos-y-sincronizacion/
├── spec.md
├── plan.md              # este fichero
├── research.md          # decisiones R1–R15
├── data-model.md        # SQL de referencia, esquema local, borrado de grupo, cola
├── quickstart.md        # verificación de extremo a extremo
├── contracts/api.md     # POST /sync/push, GET /sync/pull
└── tasks.md
```

### Source Code (repository root)

```text
apps/api/
├── drizzle/
│   ├── 0001_*.sql                 # generada: sync_seq, task_groups, sync_changes, sync_purge_marks
│   └── 0002_sync_triggers.sql     # personalizada: sync_lock_user(), sync_touch(), disparador
├── src/
│   ├── db/schema.ts               # + tablas y secuencia
│   ├── sync/
│   │   ├── entities.ts            # registro genérico de entidades (taskGroup)
│   │   ├── schemas.ts             # Zod: TaskGroupInput/Row, PushChange/Result, PullResponse
│   │   ├── lock.ts                # lockUserSync(tx, userId)
│   │   ├── push.ts                # aplicar cambios (R5, R6)
│   │   ├── pull.ts                # leer por cursor, 410 (R7, R8)
│   │   └── maintenance.ts         # purga diaria y dispositivos huérfanos (R8)
│   ├── routes/sync.ts             # rutas OpenAPI, límites (R14)
│   ├── lib/rate-limit.ts          # + LIMITS.syncPush / syncPull
│   ├── app.ts, index.ts           # montar rutas; programar mantenimiento
└── test/
    ├── db/sync-schema.test.ts
    ├── sync/{push,pull,maintenance,concurrency}.test.ts
    └── routes/{sync,sync-two-clients}.test.ts

apps/app/lib/
├── data/
│   ├── generated/                 # modelos de swagger_parser (regenerados)
│   └── local/
│       ├── database.dart (+ .g.dart)  # drift: task_groups, sync_outbox, sync_state
│       └── local_session.dart     # dueño, borrado, versión del esquema
├── sync/
│   ├── outbox.dart                # encolar con compactación
│   ├── sync_entities.dart         # registro de adaptadores (taskGroup)
│   ├── sync_engine.dart           # ciclo push → pull, aplicar, 410
│   ├── sync_scheduler.dart        # disparadores y temporizador
│   ├── sync_status.dart           # estados y clasificación de errores
│   └── sync_indicator.dart        # widget discreto
├── features/groups/
│   ├── groups_repository.dart
│   ├── groups_providers.dart
│   ├── groups_screen.dart
│   ├── group_form.dart
│   └── catalogo.dart              # paleta de colores e iconos
└── core/theme.dart                # + colorSinGrupo
```

**Structure Decision**: se mantiene el monorepo de la 001. La lógica de sincronización de la
API va en `src/sync/` (servicios puros que reciben `tx`), separada de las rutas, para
probarla contra la BD sin HTTP. En la app, `lib/sync/` es genérico y no conoce los grupos
salvo por su adaptador en el registro.

## Fases y bloques

Las tareas están en `tasks.md`, en 6 bloques que QA revisa uno a uno:

1. Base de datos de sincronización (API).
2. Protocolo `push`/`pull` en la API.
3. Base local y cola en la app.
4. Motor y estado de sincronización en la app.
5. Pantalla de grupos.
6. Verificación de extremo a extremo y cierre.

## Deuda y seguimiento de la 001 que entra aquí

| Punto del cierre de la 001 | Qué se hace en la 002 |
| :--- | :--- |
| 6. `device_id` nuevo en cada login | Purga de dispositivos huérfanos (research R8). El id estable por instalación se deja para la 005 (R12) |
| 7. Logout sin red con cola pendiente | Aviso y confirmación si quedan cambios sin sincronizar (R12) |
| 11. "Hace falta conexión" no distingue sin red de servidor caído | Estados `sin conexión` / `error` y textos nuevos (R11) |
| 10. Pulido de diseño de las pantallas de cuenta | **Fuera**: no lo pide la spec 002; se propone para una pasada de pulido tras la 004 |
| S3, S4, S6, S7 (seguimiento sin bloqueo) | **Fuera** de esta spec (principio VI); ver preguntas abiertas en `decisiones.md` |

## Complexity Tracking

| Desviación | Por qué | Alternativa más simple descartada |
| :--- | :--- | :--- |
| Sondeo cada **25 s** en vez de 30 s | Con 30 s exactos el peor caso de SC-001 es 30 s + latencia, que incumple "menos de 30 s". Se lee el "cada 30 s" de la constitución como período máximo. Confirmado por Manuel el 2026-11-27; es una constante (`kPullInterval`) | 30 s literal: SC-001 fallaría en el peor caso |
| Cerrojo de aviso por usuario en cada escritura sincronizable | Sin él, el cursor por `server_seq` puede perder filas con escrituras concurrentes (research R2) | Cursor sin cerrojo: pierde datos en silencio |
| Tabla `sync_changes` además de comparar contenido | SC-003 con reintentos tardíos (research R6) | Solo comparación: un reintento pisa una escritura posterior |
| El borrado no se revierte con una edición posterior (no es "último en llegar" puro) | US3-3 exige que el grupo borrado desaparezca del móvil al reconectar; resucitar grupos sin sus tareas en la 003 sería peor | LWW puro también para borrados |
