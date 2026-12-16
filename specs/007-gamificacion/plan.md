# Implementation Plan: Gamificación personal (copas, rachas, gráficos y ranking de mis grupos)

**Branch**: `007-gamificacion` | **Date**: 2026-12-15 | **Spec**: [spec.md](spec.md)

**Input**: `specs/007-gamificacion/spec.md`. Fuente funcional: `docs/especificacion.md` M07, M01
("Estadísticas en el perfil"), §5.2 (completados) y §5.4.

Planificado con Opus (toca sincronización, esquema de datos y lógica con zonas horarias).

## Summary

Cada ocurrencia completada da una copa que decide el servidor. La copa vive en el propio
completado (`points_awarded`) junto a su **día de copas** (`cup_date`, fijado con la zona del
perfil). El servidor reparte las copas de cada día con una regla determinista (los `tope`
primeros completados vivos por hora, desempate por id) en una función SQL que el `push` llama
tras cada alta, revivir o desmarcado, bajo el cerrojo del usuario. Si el reparto cambia la copa de
otro completado, esa fila sube de `server_seq` y llega a los demás dispositivos por el `pull` de
siempre. Una migración rellena los completados anteriores con la misma función.

Rachas, gráficos y ranking los calcula **la app** sobre su base local (sin conexión), con las
copas del servidor y una estimación provisional (misma regla) para lo que aún no se ha
sincronizado. La racha no se guarda: se deriva de los totales por día, del historial de metas
(tabla nueva `streak_goals`, cambio con efecto al día siguiente) y de la fecha de hoy. No hay
proceso diario nuevo. La purga deja de borrar tareas que aún tienen completados, para no perder
copas. Pantallas: tarjeta "Tus copas" en el Perfil y pantalla `/perfil/estadisticas` con gráficos
hechos con widgets (sin dependencias). Detalle y alternativas: [research.md](research.md).

## Technical Context

**Language/Version**: TypeScript (Node 24 LTS) en la API; Dart 3 / Flutter 3.50.1 en la app.

**Primary Dependencies**: Hono + `@hono/zod-openapi`, Drizzle ORM, postgres-js (API); Riverpod,
drift, go_router, `timezone`, `shared_preferences`, `material_symbols_icons` (app). **Ninguna
dependencia nueva.**

**Storage**: PostgreSQL 16 (migración `0006_*`: dos columnas en `task_completions`, tabla
`streak_goals`, dos funciones); SQLite con drift (versión 5: dos columnas e índice).

**Testing**: Vitest con PostgreSQL real (API); `flutter test` (unitarios y de widget) y golden
tests en Linux con Docker (`scripts/goldens.sh`).

**Target Platform**: API en Docker (local y VPS); app en Windows y Android.

**Project Type**: monorepo móvil/escritorio + API.

**Performance Goals**: SC-004, estadísticas en < 1 s con 21 900 completados y sin conexión
(presupuesto de test: 300 ms en memoria). El recálculo de un día en el `push` toca decenas de
filas como mucho.

**Constraints**: local-first (todo se ve sin red); la copa solo la decide el servidor; 0 €;
PostgreSQL estándar; textos en español; 360 dp con letra al 130 %.

**Scale/Scope**: uso personal; 20 copas/día × 3 años por usuario. 4 historias de usuario, 1
pantalla nueva y una tarjeta.

## Constitution Check

*GATE: antes de la fase 0 y otra vez tras el diseño. Resultado: PASA, sin excepciones.*

| Principio | Cómo se cumple |
| :--- | :--- |
| I. Fricción cero | Completar sigue siendo un toque; la copa se ve al instante (provisional) y nada espera al servidor. Estadísticas desde la base local. Cambiar la meta exige red, como el resto del perfil (`PATCH /me`), y lo dice sin bloquear. |
| II. Privacidad soberana | Ningún dato de copas o rachas sale de la cuenta (FR-016): no hay endpoints de otros usuarios; `GET/PUT /me/gamification` y el `push`/`pull` filtran por el `user_id` del token, y el recálculo solo toca filas del usuario. No cambia §5.5. |
| III. Local-first | Completar escribe primero en drift con copa provisional; el `push` y el `pull` existentes la confirman. IDs del cliente sin cambios. |
| IV. Coste 0 € | Sin dependencias ni servicios nuevos. Gráficos con widgets. |
| V. Portabilidad | Funciones SQL en PL/pgSQL/SQL estándar, `AT TIME ZONE` con nombres IANA. Nada de Neon. `DAILY_CUP_CAP` por variable de entorno. |
| VI. Alcance mínimo | Sin caché de racha ni proceso diario, sin endpoint de estadísticas, sin campos para la 008 (`comment`, `photo_key`, `published_at` siguen fuera). Solo lo que piden los FR. |
| VII. Tests primero | Reparto de copas, día con zona y cambio de hora, desmarcados, concurrencia, idempotencia, purga y racha: tests escritos antes del código (bloques 1 a 3). |
| VIII. Un contrato, dos lenguajes | `TaskCompletionRow` y rutas nuevas en Zod → OpenAPI → modelos Dart generados. Regla de reparto y racha con casos compartidos en `packages/contrato/casos/` (`copas.json`, `rachas.json`). |
| IX. Errores → reglas | Guardias automáticos: el cliente no fija la copa, el total nunca pasa del tope (concurrencia), la purga no borra copas; anotados en `reglas-de-errores.md`. Pantallas con test de widget, golden y accesibilidad. |

Revisión tras el diseño: igual. Cambia el contrato y el esquema (decidido aquí, principio VIII y
"Lo que solo decide el Director"); no toca reglas de privacidad.

## Project Structure

### Documentation (this feature)

```text
specs/007-gamificacion/
├── spec.md
├── plan.md                     # este fichero
├── research.md                 # R1–R13: decisiones y alternativas
├── data-model.md               # columnas, tabla streak_goals, funciones, base local v5
├── quickstart.md               # guion de comprobación
├── contracts/
│   ├── api.md                  # TaskCompletionRow y /me/gamification
│   └── casos-compartidos.md    # copas.json y rachas.json
└── tasks.md
```

### Source Code (repository root)

```text
packages/contrato/
├── openapi.json                       # regenerado (pnpm contrato)
└── casos/
    ├── copas.json                     # nuevo (R11)
    ├── rachas.json                    # nuevo (R11)
    └── README.md                      # describe los dos nuevos

apps/api/
├── drizzle/0006_*.sql                 # columnas, índice, streak_goals, funciones y relleno
├── src/
│   ├── config.ts                      # DAILY_CUP_CAP
│   ├── db/schema.ts                   # pointsAwarded, cupDate, streakGoals
│   ├── cups/recompute.ts              # envoltorio de cups_recompute_day (nuevo)
│   ├── sync/entities.ts               # normalize con cupDate, gancho afterWrite, purgeGuard
│   ├── sync/push.ts                   # llama a afterWrite y relee la fila
│   ├── sync/maintenance.ts            # aplica purgeGuard
│   ├── sync/schemas.ts                # TaskCompletionRow
│   └── routes/gamification.ts         # GET /me/gamification y PUT …/streak-goal (nuevo)
└── test/
    ├── cups/                          # casos.test.ts, recompute.test.ts, push-cups.test.ts
    ├── db/gamification-schema.test.ts # esquema y relleno de la 0006
    ├── routes/gamification.test.ts
    └── sync/maintenance.test.ts       # purga que no borra copas

apps/app/lib/
├── domain/cups/
│   ├── cups.dart                      # localCupDate, allocateCups
│   └── streaks.dart                   # goalFor, computeStreak
├── data/local/database.dart           # v5
├── data/local/local_session.dart      # kSyncSchemaVersion 4
├── sync/sync_entities.dart            # pointsAwarded y cupDate del completado
├── features/tasks/                    # completado provisional, copa en fila y ficha
├── features/schedule/                 # "N copas" en la cabecera del día
├── features/stats/                    # nuevo: repositorio de ajustes, consultas, providers,
│   ├── gamification_repository.dart   #   pantalla, gráfico de barras, ranking y meta
│   ├── stats_queries.dart
│   ├── stats_providers.dart
│   ├── stats_screen.dart
│   ├── cup_bar_chart.dart
│   ├── group_ranking.dart
│   └── streak_goal_dialog.dart
├── features/profile/profile_screen.dart  # tarjeta "Tus copas"
├── core/router.dart                   # /perfil/estadisticas
└── shared/ui/app_icons.dart           # trophy, streak
```

**Structure Decision**: el monorepo existente. La lógica de copas del servidor va en
`apps/api/src/cups/` y en el registro de entidades; la de la app en `domain/cups/` (Dart puro,
sin Flutter) y `features/stats/`.

## Fases y bloques

Detalle en [tasks.md](tasks.md). Cinco bloques, en orden:

1. **`[QA]` Servidor: esquema, migración y reparto de copas** (US1, FR-017): casos compartidos de
   copas, migración 0006 con relleno, reparto en el `push`, purga que no borra copas y rutas de
   la meta. Contrato regenerado.
2. **`[QA]` App: base local, modelos y copa en la lista** (US1): drift v5, adaptador, completado
   provisional, `allocateCups`, copa en la fila, la ficha y el total del día.
3. **`[QA]` App: rachas y estadísticas (lógica)** (US2 a US4): casos de rachas, `computeStreak`,
   ajustes de gamificación, consultas y providers, con el test de rendimiento.
4. **Pantallas** (US2 a US4): tarjeta del Perfil, pantalla de estadísticas, gráfico, ranking y
   meta; accesibilidad y goldens.
5. **Documentación y cierre**: `CLAUDE.md`, `deploy/README.md`, reglas de errores, quickstart en
   dispositivos y batería completa.

## Riesgos

- **Reparto que cambia filas ajenas al cambio**: un completado offline con hora anterior puede
  mover una copa de otro completado del mismo día. Total intacto; documentado (R1).
- **Zona "al completar"**: el servidor usa la zona vigente al recibir (R2, supuesto).
- **Reloj del cliente** puede poner completados en días pasados (R13, aceptado).
- **Relleno**: sube el `server_seq` de todos los completados y fuerza una descarga completa en
  cada dispositivo (además, `kSyncSchemaVersion` sube). Con los datos actuales (sin desplegar),
  es inmediato.
- **Despliegue**: la API antes que la app.

## Complexity Tracking

Sin violaciones que justificar.
