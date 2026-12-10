# Implementation Plan: Diseño de interfaz del MVP

**Branch**: `005-diseno-interfaz` | **Date**: 2026-12-10 | **Spec**: [spec.md](spec.md)

**Input**: `specs/005-diseno-interfaz/spec.md` y las láminas `mockups/lamina-01` a `lamina-15` (JPG o WebP) y la marca de `marca/`

**Modelo**: planificado por el Director con Sonnet. La spec no toca sincronización, privacidad,
esquema de datos ni el motor de recurrencias (FR-026), así que no hace falta Opus.

## Summary

Rediseño de la app Flutter para que coincida con los 15 mockups, más dos plantillas de la API
(correos y página de nueva contraseña). **No cambian el contrato OpenAPI, el esquema (ni el de
PostgreSQL ni el de `drift`), el motor de ocurrencias ni el ciclo de sincronización.**

La base es un sistema visual propio (tokens de color, Roboto empaquetada, logo vectorial dibujado
con `CustomPainter`, componentes compartidos) sobre Material 3. El armazón pasa de 3 a **5
destinos** (Calendario como inicio, Cuadrante, Grupos, Social y Perfil); la lista de "Hoy" se
integra en Calendario (modo Semana con hoy elegido) y "Sin fecha" y "Plantillas" cuelgan de él.
El detalle de tarea es **un estado, no una ruta**: la misma selección se pinta como hoja inferior
por debajo de 600 dp y como panel lateral desde ahí. Lo nuevo con lógica (cuadrante semanal,
textos de regla y "Próxima" de Plantillas, marca "Sin subir") se apoya en funciones puras con
tests primero y en consultas de solo lectura sobre la base local. Las pantallas se prueban con
widget tests y **golden tests** generados en Linux (principio IX).

## Technical Context

**Language/Version**: Dart 3 / Flutter 3.50.1 (app). TypeScript / Node 24 (API: solo
`src/mail/templates.ts` y `src/routes/reset-pages.ts`).

**Primary Dependencies**: las existentes (`material_ui`, Riverpod, `go_router` 18, `drift`).
Nuevas, todas gratuitas y sin riesgo de coste: **fuente Roboto** empaquetada como recurso
(Apache 2.0, no es un paquete), **`material_symbols_icons`** (Apache 2.0; los mockups usan
Material Symbols Rounded) y **`flutter_launcher_icons`** como `dev_dependency` (MIT, solo
genera los iconos en local; no viaja en la app). Sin `flutter_svg`: el logo es un `CustomPainter`
que reproduce el `logo.svg` original aportado por Manuel en `marca/` (research R7).

**Storage**: SQLite local existente, sin tablas ni migración. Dos consultas nuevas de solo
lectura: tareas recurrentes (Plantillas) e ids de tareas con cambios en la cola (marca "Sin
subir").

**Testing**: tests unitarios de funciones puras (tests primero: textos de regla, próxima
ocurrencia, reparto semanal); widget tests con base en memoria y adaptador falso; **golden tests**
(`@Tags(['golden'])`, referencias generadas en Linux con `scripts/goldens.sh` en Docker, igual que
la CI); un test barrido de desbordamiento al 130 % en 360 dp (SC-005); test de contraste de los
tokens (SC-006); en la API, Vitest de plantillas y página.

**Target Platform**: Windows 10/11 y Android.

**Project Type**: app móvil/escritorio + backend (monorepo).

**Performance Goals**: SC-004: cambiar de modo o periodo en Calendario y Cuadrante (semana con
50 recurrentes) sin frames por encima de 16 ms en Android de gama media; abrir el detalle y
completar, un toque (SC-002).

**Constraints**: local-first (nada espera al servidor); 0 €; sin recursos externos en correos ni
en la página web (CSP actual sin cambios); sin descargas de fuentes en tiempo de ejecución;
**no se toca** `packages/contrato/`, `apps/api/src/db/`, `apps/app/lib/data/local/database.dart`
(esquema), `lib/domain/occurrences/` ni el ciclo de `sync_engine.dart`/`sync_scheduler.dart`.

**Scale/Scope**: unas 20 pantallas y estados; 5 destinos; 3 anchos de ventana.

## Constitution Check

| Principio | Cómo lo cumple el plan | Estado |
| :--- | :--- | :--- |
| I. Fricción cero | Completar sigue siendo un toque desde Calendario (la pestaña de inicio); el detalle, otro toque (SC-002). El botón + abre el formulario con el título enfocado y el día elegido, e Intro guarda; solo el título es obligatorio | OK (ver pregunta 1 en research R2) |
| II. Privacidad soberana | Sin datos de otros usuarios ni endpoints nuevos. Social es una pantalla estática. Los correos y la página conservan los textos que no revelan si un correo existe (FR-019) | OK |
| III. Local-first | Todas las vistas leen `drift`; "Sin subir" y el aviso sin conexión salen de la cola local; nada bloquea esperando al servidor | OK |
| IV. Coste 0 € | Roboto (Apache 2.0) y `flutter_launcher_icons` (MIT, dev) son gratuitas; goldens con Docker local y la CI de GitHub Actions ya existente | OK |
| V. Portabilidad | La API solo cambia en plantillas HTML/texto; sin servicios ni variables nuevas | OK |
| VI. Alcance mínimo | Solo lo que piden spec y láminas. **Excepción: FR-016, pestaña Social como pantalla de aviso "Próximamente" sin funcionalidad, decidida por Manuel el 2026-12-10** (ver Complexity Tracking). Sin tablet propia, sin atajos de teclado nuevos más allá de los de la 004, sin abrir la tarea desde la notificación | OK con excepción justificada |
| VII. Tests primero | Textos de regla, "Próxima" y reparto semanal del cuadrante con tests antes del código. El motor de ocurrencias, la sincronización y la autenticación no se tocan (FR-026); sus baterías siguen en verde | OK |
| VIII. Un contrato | `openapi.json` y modelos Dart generados sin cambios; T035 lo comprueba (`pnpm contrato` sin diferencias, paso de CI existente) | OK |
| IX. Errores en reglas | Cada pantalla cambiada lleva widget test y, las principales, golden test generado en Linux. Guardias nuevos: test de contraste de tokens (SC-006), test barrido al 130 % (SC-005) y test de rutas ampliado con cada ruta nueva (deuda de la 004). Se anotan en `reglas-de-errores.md` | OK |
| Reglas de datos | Hora de reloj, duración 1-1440 y ocurrencias calculadas: se reutilizan repositorio y motor; asignar hora en la semana usa `assignStartTime` de la 004 | OK |

**Re-check tras el diseño**: sin cambios. La única excepción sigue siendo FR-016.

## Project Structure

### Documentation (this feature)

```text
specs/005-diseno-interfaz/
├── spec.md
├── plan.md              # este fichero
├── research.md          # decisiones R1-R16
├── data-model.md        # sin tablas; estado de interfaz y funciones puras
├── quickstart.md        # verificación de extremo a extremo
├── contracts/README.md  # sin cambios de API; rutas de la app y plantillas
├── checklists/requirements.md
├── mockups/lamina-01 … lamina-15 (.jpg o .webp)
├── marca/logo.svg, PNG del logo e iconos de la app (originales de Manuel)
└── tasks.md
```

### Source Code (repository root)

```text
apps/app/
├── assets/
│   ├── fonts/Roboto-{Regular,Medium,SemiBold,Bold}.ttf + LICENSE   # nuevo
│   └── marca/logo.svg y PNG de icono (copiados de specs/005/marca)  # nuevo
├── lib/
│   ├── core/
│   │   ├── theme.dart                # tokens, ColorScheme claro y oscuro, componentes Material
│   │   ├── breakpoints.dart          # nuevo: compacto < 600, medio 600-1099, amplio >= 1100
│   │   └── router.dart               # 5 ramas; /plantillas, /social; /calendario -> /
│   ├── shared/
│   │   ├── marca/taskillo_logo.dart  # nuevo: CustomPainter del logo
│   │   └── ui/                       # nuevo: etiqueta de grupo, avisos, estado vacío, cabeceras,
│   │                                 #        barra superior, selector de modo, avatar
│   ├── features/
│   │   ├── shell/app_shell.dart      # 5 destinos, logo en el raíl
│   │   ├── schedule/
│   │   │   ├── calendar_screen.dart  # inicio: semana/mes + lista del día + detalle
│   │   │   ├── week_strip.dart       # nuevo: tira de la semana
│   │   │   ├── week_layout.dart      # nuevo, puro: reparto semanal del cuadrante
│   │   │   ├── week_timeline.dart    # nuevo: cuadrante semanal
│   │   │   ├── day_screen.dart       # Día/Semana, bandeja a la izquierda en amplio
│   │   │   ├── undated_screen.dart   # rediseño
│   │   │   ├── today_screen.dart     # se elimina (pasa a calendar_screen)
│   │   │   └── calendar_week.dart    # se elimina (la semana es la tira)
│   │   ├── tasks/
│   │   │   ├── task_detail.dart      # nuevo: detalle (hoja / panel) por estado
│   │   │   ├── rule_text.dart        # nuevo, puro: regla en palabras y "Próxima"
│   │   │   ├── task_tile.dart, task_form.dart, edit_scope_dialog.dart   # rediseño
│   │   ├── templates/templates_screen.dart   # nuevo: Plantillas
│   │   ├── social/social_screen.dart         # nuevo: aviso "Próximamente"
│   │   ├── groups/ (lista + editor juntos en amplio), profile/ (dos columnas), auth/ (rediseño)
│   └── sync/
│       ├── outbox.dart               # + watchPendingTaskIds() (solo lectura)
│       └── sync_indicator.dart       # 4 estados, explicación al tocar, texto en amplio
├── test/…                            # widget, unitarios y goldens (test/goldens/)
apps/api/src/mail/templates.ts        # rediseño de los tres correos
apps/api/src/routes/reset-pages.ts    # rediseño de los tres estados
scripts/goldens.sh                    # nuevo: genera referencias golden en Linux con Docker
```

**Structure Decision**: los componentes visuales comunes van en `lib/shared/ui/` para que todas
las pantallas los compartan y los goldens los fijen una vez. La lógica nueva con reglas
(`rule_text.dart`, `week_layout.dart`) es Dart puro, sin Flutter, como `day_layout.dart`.

## Fases y bloques

Las tareas están en `tasks.md`, en 7 bloques que QA revisa uno a uno:

1. Base visual: tema, tipografía, goldens, logo, iconos y componentes.
2. Navegación de cinco pestañas, barra superior, Social y estado de la sincronización.
3. Calendario como inicio, fila y detalle de tarea, Sin fecha (tests primero en los textos de regla).
4. Cuadrante por día y por semana (tests primero en el reparto semanal).
5. Formulario de tarea, Plantillas y diálogos.
6. Acceso, Grupos, Perfil y API (correos y página de nueva contraseña).
7. Revisión de diseño, accesibilidad, rendimiento, comparación con las láminas, documentación y cierre.

## Complexity Tracking

| Desviación | Por qué hace falta | Alternativa más simple descartada |
| :--- | :--- | :--- |
| Pestaña Social sin funcionalidad (FR-016), contra el principio VI | **Decidida por Manuel el 2026-12-10**: la navegación de cinco destinos queda fija desde el MVP y la Fase 4 no la recoloca | Esconder la pestaña hasta la Fase 4: obligaría a rehacer la barra y el raíl y a reaprender la navegación |

Riesgos técnicos anotados:

| Riesgo | Mitigación |
| :--- | :--- |
| Arrastrar a cualquier día del cuadrante semanal (siete `DragTarget` + autodesplazamiento) | Reutiliza `minuteFromDy` y `assignStartTime`; el día sale de una función pura (`dayFromDx`) con test. Alternativa sin arrastre: tocar la tarea y elegir día y hora. **Si falla dos veces con Sonnet, se escala a Opus** |
| Los goldens se generan en Linux y Desarrollo trabaja en Windows | `scripts/goldens.sh` los genera en Docker con la misma versión de Flutter que la CI (3.50.1) y la fuente Roboto cargada; en Windows se excluyen con `--exclude-tags golden` |
| `task_form.dart` (959 líneas) y `day_screen.dart`/`day_timeline.dart` son grandes | El formulario se divide en dos tareas; el cuadrante reutiliza `day_layout.dart` sin cambiar su API |
| Logo en correos: Gmail no pinta SVG ni `data:` | Plan A dentro de FR-026: logotipo de texto con la marca dibujada en HTML; Plan B (CID) necesita tocar `mailer.ts` y los dos transportes: pregunta abierta a Manuel (research R9) |
