# Implementation Plan: Lista del día, calendario y cuadrante

**Branch**: `004-lista-calendario-cuadrante` | **Date**: 2026-11-30 | **Spec**: [spec.md](spec.md)

**Input**: `specs/004-lista-calendario-cuadrante/spec.md`

**Modelo**: planificado por el Director con Sonnet. No toca contrato, esquema, sincronización,
privacidad ni el motor de recurrencias, así que no hace falta Opus.

## Summary

Tres vistas sobre el motor de ocurrencias de la 003 y una escritura nueva (asignar hora desde la
bandeja "Sin hora"), todo en la app Flutter. **No hay cambios en la API, el contrato, el esquema ni
la sincronización.** Se sustituyen la pantalla provisional de Tareas y la de inicio por un armazón
de navegación (barra inferior en móvil, raíl lateral en Windows) con tres destinos: **Hoy** (lista
del día), **Cuadrante** (día seleccionado) y **Calendario** (mes/semana). La lógica de dibujo
(recorte por día con cruce de medianoche, columnas de solapamiento, marcas, puntos del calendario,
minuto de soltado) vive en funciones puras con tests; los widgets solo pintan. La asignación de
hora por arrastre reutiliza `TasksRepository.update`, `moveOnly` y `splitFrom` de la 003.

## Technical Context

**Language/Version**: Dart 3 / Flutter 3.50 (solo app). API sin cambios.

**Primary Dependencies**: las existentes (`drift`, Riverpod, `go_router` 18, `material_ui`).
**Ninguna dependencia nueva**: el arrastre usa `Draggable`/`DragTarget` del SDK y el calendario se
dibuja a mano (principios IV y VI).

**Storage**: SQLite local existente. Sin tablas ni migración (`drift` sigue en el esquema 3).

**Testing**: tests unitarios de las funciones puras (tests primero en recorte, columnas y
soltado); widget tests con la base en memoria y el adaptador falso; medidas de rendimiento en
`--profile`.

**Target Platform**: Windows 10/11 y Android (móvil de gama media).

**Project Type**: app móvil/escritorio (monorepo).

**Performance Goals**: lista del día < 1 s al abrir (SC-001); completar < 100 ms (SC-002); mes con
50 recurrentes a 60 fps en Android de gama media (SC-003).

**Constraints**: local-first; las vistas leen de `drift` y nunca esperan al servidor; **no alargar
el sondeo de 25 s ni añadir pasos al ciclo de sincronización** (D4 de la 002); 0 €.

**Scale/Scope**: cientos de tareas, decenas de recurrentes; el mes dibuja 42 días; el cuadrante, 1.

## Constitution Check

| Principio | Cómo lo cumple el plan | Estado |
| :--- | :--- | :--- |
| I. Fricción cero | Hoy abre en la lista con alta rápida (Intro); completar es un toque; arrastrar y tocar una franja evitan abrir formularios; el aviso de solapamiento nunca bloquea | OK |
| II. Privacidad soberana | Todo es local y de la propia cuenta; sin endpoints nuevos ni datos de otros usuarios; sin datos sociales (Fase 4) | OK |
| III. Local-first | Las vistas escuchan los `watch()` de `drift`; asignar hora escribe en SQLite + cola como el resto; nada espera al servidor | OK |
| IV. Coste 0 € | Sin dependencias nuevas ni servicios | OK |
| V. Portabilidad | Sin cambios de backend | OK |
| VI. Alcance mínimo | Sin arrastrar bloques existentes ni redimensionarlos, sin zoom, sin widget (Fase 2), sin tabla nueva; la semana es una lista de 7 días, no un segundo cuadrante | OK |
| VII. Tests primero | Recorte por día (cruce de medianoche, 28-3-2027), columnas, marcas y minuto de soltado: funciones puras con tests antes del código. El motor de recurrencias no se toca (FR-011) | OK |
| VIII. Un contrato | Sin cambios: ni `openapi.json` ni modelos Dart generados | OK |
| Reglas de datos | Hora de reloj, duración 1-1440, ocurrencias nunca guardadas (motor existente), completar idempotente (repositorio existente) | OK |

**Re-check tras el diseño**: sin cambios.

## Project Structure

### Documentation (this feature)

```text
specs/004-lista-calendario-cuadrante/
├── spec.md
├── plan.md              # este fichero
├── research.md          # decisiones R1-R12
├── data-model.md        # sin tablas; tipos y funciones puras
├── quickstart.md        # verificación de extremo a extremo
├── contracts/README.md  # sin cambios de contrato
└── tasks.md
```

### Source Code (repository root)

```text
apps/app/lib/
├── core/router.dart                 # StatefulShellRoute; /tareas desaparece; /sin-fecha, /cuadrante y /calendario nuevas
├── features/
│   ├── shell/app_shell.dart         # barra inferior (<600 dp) / raíl (>=600 dp), menú Sin fecha/Grupos/Perfil
│   ├── schedule/                    # nuevo
│   │   ├── day_layout.dart          # puro: recorte, columnas, marcas, solape, minuto de soltado
│   │   ├── calendar_grid.dart       # puro: cuadrícula de mes/semana y puntos por día
│   │   ├── schedule_providers.dart  # día seleccionado, modo/periodo del calendario, ocurrencias por rango
│   │   ├── today_screen.dart        # lista del día + alta rápida + acceso a "Sin fecha"
│   │   ├── undated_screen.dart      # bandeja "Sin fecha"
│   │   ├── day_screen.dart          # cuadrante + bandeja "Sin hora"
│   │   ├── day_timeline.dart        # eje, bloques, marcas, línea de "ahora", arrastre
│   │   └── calendar_screen.dart     # mes y semana
│   ├── tasks/
│   │   ├── task_actions.dart        # nuevo: completar, saltar, borrar, editar y asignar hora (salen de tasks_screen.dart)
│   │   ├── tasks_screen.dart        # se elimina
│   │   └── task_tile.dart           # se reutiliza
│   └── home/home_screen.dart        # se elimina (lo sustituye el armazón)
└── test/features/{schedule,shell,tasks}/
```

**Structure Decision**: las vistas viven en `features/schedule/`; las acciones sobre una tarea, que
hoy están dentro de `tasks_screen.dart`, pasan a `task_actions.dart` para que las compartan las
tres vistas. Las funciones puras no importan Flutter, para probarlas sin widgets.

## Fases y bloques

Las tareas están en `tasks.md`, en 5 bloques que QA revisa uno a uno:

1. Verificación en Windows (heredada) y lógica pura de las vistas (tests primero).
2. Armazón de navegación, lista del día y bandeja "Sin fecha".
3. Cuadrante diario con bandeja "Sin hora".
4. Calendario mensual y semanal.
5. Diseño, rendimiento, documentación, verificación y cierre.

## Lo que entra de la 003 y de la 002

| Punto | Qué se hace en la 004 |
| :--- | :--- |
| F1 / punto 18 de la 003: Windows sin verificar | T001, primera tarea; informe `verificacion-windows.md` |
| Punto 9: orden de "Sin fecha" | Ya es orden de creación: los ids son UUIDv7 y `undated()` ordena por `taskId`. T005 lo fija con un test y lo documenta; sin columna nueva |
| Puntos 19 (a) y (b) | FAB único "Nueva tarea" y lista a 720 dp máximo en Windows (T005, T006) |
| Punto 17, H4 (foco de la alta rápida) | Entra en T006 porque la alta rápida se reescribe |
| Punto 19 (h): letra al 130 % y tema oscuro | Entra en T017 para las vistas nuevas |
| D20 de la 002: SC-004 en Android | Se mide en T015 junto a SC-003 |
| D4 de la 002 | Sin cambios en sondeo ni ciclo; T015 lo comprueba |
| Resto de la deuda (1, 3, 11, 15, 16, 17 salvo H4, 19 c-g) | Se queda en la pasada de pulido tras la 004 (`specs/README.md`) |

## Complexity Tracking

Sin desviaciones de la constitución. Dos riesgos técnicos anotados:

| Riesgo | Mitigación |
| :--- | :--- |
| `Draggable` no desplaza el cuadrante al acercarse a un borde y el eje mide 24 h | Autodesplazamiento propio con un temporizador mientras dura el arrastre (T009). Siempre hay alternativa sin arrastrar: tocar la tarea de la bandeja y elegir la hora |
| Dibujo del mes con 50 recurrentes (SC-003) | Los puntos se calculan una vez por periodo en el proveedor (no en `build`), celdas ligeras con `RepaintBoundary`; medida en T015 |
