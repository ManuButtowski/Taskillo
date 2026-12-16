# Implementation Plan: Social y privacidad (amigos, cuadrante compartido y rankings)

**Branch**: `008-social-y-privacidad` | **Date**: 2026-12-16 | **Spec**: [spec.md](spec.md)

**Input**: `specs/008-social-y-privacidad/spec.md`. Fuente funcional: `docs/especificacion.md` M08
(sin timeline ni fotos), rankings entre amigos de M07, §5.2 (`users`, `friendships`), §5.3 y §5.5;
constitución, "Reglas de privacidad".

Planificado con Opus (contrato de privacidad, esquema de datos y autorización).

## Summary

Primera puerta hacia otras personas. Todo lo que un amigo puede ver lo decide **el servidor**, en
rutas REST con red (no por la sincronización): amistades con solicitud, aceptación, rechazo
silencioso, eliminación y bloqueo unilateral; invitaciones por enlace de un solo uso; cuadrante de
un amigo calculado con el motor de ocurrencias del servidor y filtrado ya en SQL (visible →
título, grupo y color; no visible `OCUPADO` → bloque gris con id aleatorio por petición; `OCULTO`
→ nada; sin grupo → `OCUPADO`); y ranking semanal, mensual y anual por copas con la racha de cada
uno y un desglose que solo nombra los grupos visibles.

Privacidad por construcción: un único 404 con cuerpo constante para "no existe" y "sin permiso",
resuelto en una sola consulta y con suelo de tiempo; tipos de salida propios en lista blanca y
validados en estricto antes de enviarse; un oráculo de tests que busca cualquier dato oculto en el
cuerpo HTTP en bruto. Contra el reloj manipulado, una copa solo cuenta para amigos si el servidor
la recibió en `RANKING_LATE_DAYS` (7) días desde su día (`received_on`, columna nueva).

Las columnas de privacidad de usuario y de grupo **no existían** (R0): la migración 0007 las crea,
junto a `friendships`, `user_blocks` y `friend_invites`. En la app: pestaña Social real, Privacidad
en el Perfil, sección "Amigos" en el editor de grupo y una copia local mínima (lista y último
ranking) que caduca y se borra con la sesión. Detalle y alternativas: [research.md](research.md).

## Technical Context

**Language/Version**: TypeScript (Node 24 LTS) en la API; Dart 3 / Flutter 3.50.1 en la app.

**Primary Dependencies**: Hono + `@hono/zod-openapi`, Drizzle ORM, postgres-js (API); Riverpod,
drift, go_router, dio, `shared_preferences`, `material_symbols_icons` (app). **Ninguna dependencia
nueva** (copiar al portapapeles con `Clipboard` de Flutter; App Links sin plugin).

**Storage**: PostgreSQL 16, migración `0007_social` (columnas en `users`, `task_groups` y
`task_completions`; tablas `friendships`, `user_blocks`, `friend_invites`). SQLite con drift v6
(dos columnas en `task_groups`). Copia social en `SharedPreferences`.

**Testing**: Vitest con PostgreSQL real (API), incluidos tests de concurrencia y el oráculo de
privacidad; `flutter test` (unitarios y de widget) y goldens en Linux (`scripts/goldens.sh`).

**Target Platform**: API en Docker (local y VPS); app en Windows y Android.

**Project Type**: monorepo móvil/escritorio + API.

**Performance Goals**: SC-005, ranking con 200 amigos < 2 s (presupuesto del servidor: 500 ms el
anual, banco `bench:ranking`). Cuadrante de un amigo: una consulta de acceso, una de tareas y una
de excepciones.

**Constraints**: filtrado siempre en el servidor (principio II); 404 indistinguible (SC-002); 0 €;
PostgreSQL estándar; textos en español; 360 dp con letra al 130 %, claro y oscuro.

**Scale/Scope**: uso personal; hasta cientos de amigos. 4 historias, 8 rutas de app nuevas, ~20
rutas de API.

## Constitution Check

*GATE: antes de la fase 0 y otra vez tras el diseño. Resultado: PASA, con una excepción justificada
al principio III (tabla final).*

| Principio | Cómo se cumple |
| :--- | :--- |
| I. Fricción cero | Crear y completar tareas no cambia. Lo social es opcional y está apagado. Las pantallas sociales muestran la copia al instante y refrescan en segundo plano; sin red, avisan sin bloquear. |
| II. Privacidad soberana (sin excepciones) | Todo filtro en el servidor (R2, R3, R4). Por defecto todo privado: social, compartir y visibilidad de grupo apagados, modo `OCUPADO`, sin grupo = `OCUPADO`. 404 uniforme en bytes y consultas; tipos de salida en lista blanca y validados en estricto; filtro de tareas en SQL; ids aleatorios por petición; ningún dato de grupos no visibles ni su existencia (FR-009). Copia local mínima que caduca y se borra (R6). Las reglas de §5.5 se aplican tal cual; las decisiones nuevas (bloqueo en tabla aparte, `declined`, plazo de FR-019) se toman aquí, con Opus. |
| III. Local-first | Tareas, grupos y completados siguen igual (drift + cola). Lo social necesita el estado del otro y va por red directa (R8). **Excepción:** la privacidad de un grupo se cambia con red (R5); ver "Complexity Tracking". |
| IV. Coste 0 € | Sin dependencias ni servicios nuevos. App Links con un fichero servido por la propia API. |
| V. Portabilidad | SQL estándar (`LEAST/GREATEST`, `pg_advisory_xact_lock`, `hashtext`, `AT TIME ZONE`); nada de Neon. `RANKING_LATE_DAYS` y `ANDROID_APP_LINK_SHA256` por variables de entorno. |
| VI. Alcance mínimo | Sin timeline, publicaciones, me gusta, comentarios ni fotos (`comment`, `photo_key`, `published_at`, `post_likes`, `post_comments` siguen fuera). Sin agregados ni cachés en el servidor. Sin notificaciones push sociales. Sin vista previa "como me ve un amigo" (basta el resumen por grupo). |
| VII. Tests primero (sin excepciones) | Privacidad con tests sobre el cuerpo JSON (oráculo), escritos antes del código: acceso, 404 uniforme, cuadrante, desglose, ranking con FR-019, estados de amistad y concurrencia, bloqueo, invitaciones y la sesión viva de R11 (autenticación). |
| VIII. Un contrato, dos lenguajes | Rutas y esquemas en Zod → OpenAPI → modelos Dart generados. Casos compartidos: `privacidad.json` (clasificación, leída por la API y la app) y `rachas.json` (ahora también en TS). |
| IX. Errores → reglas | Guardias de R13 (push que ignora la privacidad, respuesta estricta, oráculo, 404 idéntico, plan del ranking, copia que se borra, `cableado:`), anotados en `reglas-de-errores.md`. Pantallas con test de widget, accesibilidad y goldens. |

"Cada consulta del backend filtra por el `user_id` del token": las rutas sociales leen datos de
otra persona por diseño; la puerta es `resolveAccess` + `decideAccess`, que parte del `user_id` del
token, y los datos del otro se leen en la misma transacción que la comprobación.

Revisión tras el diseño: igual. Cambia el contrato (`User`, `TaskGroupRow`, rutas nuevas) y el
esquema (0007), decidido aquí por el Director.

## Project Structure

### Documentation (this feature)

```text
specs/008-social-y-privacidad/
├── spec.md
├── plan.md                     # este fichero
├── research.md                 # R0–R15: decisiones y alternativas
├── data-model.md               # 0007, tipos de salida, base local v6 y copia social
├── quickstart.md               # escenarios A–I, incluida la auditoría de privacidad
├── contracts/
│   ├── api.md                  # rutas, esquemas, 404 uniforme y textos
│   └── casos-compartidos.md    # privacidad.json y uso de rachas.json en TS
├── checklists/requirements.md
└── tasks.md
```

### Source Code (repository root)

```text
packages/contrato/
├── openapi.json                       # regenerado
└── casos/
    ├── privacidad.json                # nuevo (acceso, clasificación, cuadrante)
    └── README.md

apps/api/
├── drizzle/0007_social.sql            # columnas, tablas, relleno de received_on
├── scripts/                           # bench-ranking.ts, timing-404.ts (fuera de la CI)
├── src/
│   ├── config.ts                      # RANKING_LATE_DAYS, ANDROID_APP_LINK_SHA256
│   ├── db/schema.ts
│   ├── auth/live-session.ts           # requireLiveSession (R11)
│   ├── cups/streaks.ts                # computeStreak en TS (R4)
│   ├── lib/rate-limit.ts              # socialLookup, socialWrite, socialRead
│   ├── sync/entities.ts               # received_on en normalize; TaskGroupRow con privacidad
│   ├── sync/schemas.ts                # TaskGroupRow
│   ├── sync/maintenance.ts            # purga de invitaciones
│   ├── social/
│   │   ├── access.ts                  # resolveAccess (1 consulta) + decideAccess (puro)
│   │   ├── not-found.ts               # socialNotFound + respondStrict
│   │   ├── classify.ts                # classifyTask
│   │   ├── friendships.ts             # máquina de estados y bloqueos
│   │   ├── invites.ts
│   │   ├── schedule.ts                # cuadrante filtrado
│   │   ├── ranking.ts                 # ranking y desglose
│   │   └── schemas.ts                 # tipos de salida .strict()
│   └── routes/
│       ├── me.ts                      # socialEnabled, shareSchedule
│       ├── group-privacy.ts           # PATCH /groups/{id}/privacy
│       ├── social.ts                  # lookup, friends, blocks, schedule, ranking, cups
│       ├── invites.ts
│       └── invite-page.ts             # /invitacion y assetlinks.json
└── test/social/                       # acceso, 404, oráculo, estados, ranking, invitaciones…

apps/app/lib/
├── data/local/database.dart           # v6
├── data/local/local_session.dart      # kSyncSchemaVersion 5
├── sync/sync_entities.dart            # privacidad del grupo (solo bajada)
├── domain/social/classify.dart        # classifyTask (privacidad.json)
├── features/social/                   # repositorio, copia, providers y pantallas
│   ├── social_repository.dart
│   ├── social_cache.dart
│   ├── social_providers.dart
│   ├── invite_link.dart               # parseInviteToken
│   ├── social_screen.dart             # pestaña (sustituye "Próximamente")
│   ├── ranking_view.dart
│   ├── friends_view.dart
│   ├── add_friend_screen.dart
│   ├── requests_screen.dart
│   ├── friend_detail_screen.dart
│   └── friend_schedule_screen.dart
├── features/profile/privacy_screen.dart  # Privacidad y Bloqueados
├── features/groups/group_form.dart    # sección "Amigos"
├── features/shell/app_shell.dart      # insignia de solicitudes
└── core/router.dart                   # rutas nuevas
```

**Structure Decision**: el monorepo existente. Lo social del servidor va en `apps/api/src/social/`
(lógica) y `routes/` (HTTP); la regla de clasificación de la app en `domain/social/` (Dart puro).

## Fases y bloques

Detalle en [tasks.md](tasks.md). Seis bloques, en orden:

1. **`[QA]` Esquema, migración y ajustes de privacidad** (fundacional, US2): casos compartidos,
   0007, `received_on`, `PATCH /me` y privacidad de grupo.
2. **`[QA]` Amigos, bloqueos e invitaciones en la API** (US1): acceso y 404 uniforme, sesión viva,
   máquina de estados, bloqueos, invitaciones y la matriz de IDOR y enumeración.
3. **`[QA]` Cuadrante de un amigo y rankings en la API** (US3, US4): cuadrante filtrado con oráculo,
   racha en TS, ranking con FR-019, desglose y rendimiento.
4. **`[QA]` App: datos, copia local y ajustes** (US1, US2): drift v6, repositorio y copia social con
   limpieza, ajustes de privacidad, clasificación y token de invitación.
5. **Pantallas** (US1 a US4): Privacidad, Social, Añadir amigo, Solicitudes, detalle y cuadrante de
   un amigo; rutas, accesibilidad y goldens.
6. **Documentación, verificación y cierre**: documentación, verificación con medidas (SC-002,
   SC-005), App Links y lo de Manuel.

La revisión de cierre de QA es la **auditoría de privacidad de la Fase 4**, con Opus (quickstart
H).

## Riesgos

- **Enumeración residual por el registro** (`username_taken` en el paso 2): aceptado y anotado (R2).
- **Tiempos del 404**: el suelo y la consulta única los igualan; se mide fuera de la CI (escenario
  G). Un 404 de ruta inexistente de Hono no tiene suelo (no revela usuarios).
- **Rendimiento del ranking anual** con cientos de amigos: banco en T016; plan B, índice con
  `INCLUDE` o agregados (decisión del Director).
- **Ventana de 15 min tras "cerrar sesión en todos"**: cerrada en las rutas sociales (R11); sigue en
  `sync/*` (deuda S2).
- **Re-descarga completa** en cada dispositivo al subir `kSyncSchemaVersion` (como en la 007).
- **App Links** solo verificadas con el subdominio real (pendiente de Rafa): hasta entonces, pegar
  el enlace.
- **Despliegue**: la API antes que la app.

## Complexity Tracking

| Excepción | Por qué hace falta | Alternativa más simple descartada |
| :--- | :--- | :--- |
| Principio III: la privacidad de un grupo (`isVisibleToFriends`, `privateScheduleMode`) se cambia con una ruta directa con red, no escribiendo en drift y encolando | Con "gana el último en llegar", un dispositivo atrasado que edita el nombre del grupo subiría la fila con la visibilidad antigua y volvería a hacer visible un grupo ocultado desde otro dispositivo: una fuga de privacidad. La ruta directa impide que el `push` toque esos campos y confirma el cambio al usuario | Campos en la cola de sincronización como `isVisibleInWidget` (riesgo descrito); fusionar por campo (la constitución prohíbe fusionar campos en conflictos) |
