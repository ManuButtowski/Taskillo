# Implementation Plan: Asistente por texto y voz

**Branch**: `010-asistente` | **Date**: 2026-12-22 | **Spec**: [spec.md](spec.md)

**Input**: `specs/010-asistente/spec.md`. Fuente funcional: `docs/especificacion.md` M09 y M06 (botón `+`).

## Summary

Un paquete Dart puro (`packages/task_parser`) convierte una frase en español en campos de tarea, con el día y
la hora como parámetros. La ruta `/asistente` enseña el resultado en una tarjeta que se actualiza al escribir,
se corrige a mano y se crea con `TasksRepository.create`, como cualquier tarea. La voz solo rellena el campo:
en Android con `speech_to_text`, tras un aviso de privacidad; en Windows, con el dictado del sistema
(Windows + H), porque el plugin no admite español (research R4). El `+` del widget abre el asistente.

## Technical Context

**Language/Version**: Dart 3.14 / Flutter 3.50.1. La API no cambia.

**Primary Dependencies**: `speech_to_text` ^7.5.0 (nueva, BSD-3, gratis). Paquete propio por ruta; en
desarrollo, `test` y `lints`.

**Storage**: sin cambios. Una clave en `shared_preferences` (aviso de voz aceptado, por usuario).

**Testing**: `dart test` en el paquete (casos compartidos y propiedades), `flutter test`, goldens y
accesibilidad en Linux. Voz real, solo a mano.

**Target Platform**: Windows y Android.

**Project Type**: monorepo; solo app y paquete Dart nuevo.

**Performance Goals**: interpretar 500 caracteres en menos de 16 ms en un móvil de gama media (SC-003).

**Constraints**: sin red, 0 €, sin cambios de API, contrato ni esquema; ni audio ni frases en disco o logs.

**Scale/Scope**: 1 ruta, 2 botones, 1 paquete, 150 casos o más.

## Constitution Check

*GATE: antes de la fase 0 y tras el diseño. Resultado: PASA, sin excepciones.*

| Principio | Cómo se cumple |
| :--- | :--- |
| I. Fricción cero | Una frase y un toque; sin paso intermedio. El `+` del Calendario y del Cuadrante no cambia. |
| II. Privacidad soberana | Ni la frase ni el audio pasan por Taskillo ni por su API. El audio puede llegar a Google (Android) o Microsoft (dictado de Windows): se avisa antes del primer uso y junto al campo. Nada se publica. |
| III. Local-first | Parser local; escritura por el repositorio y la cola de siempre. |
| IV. Coste 0 € | Plugin gratuito y servicios del sistema; sin LLM. |
| V. Portabilidad | No toca el servidor. La voz va tras `SpeechInput`. |
| VI. Alcance mínimo | Sin LLM ni `assistant_llm_opt_in`, sin repeticiones nuevas ni pantalla de ajustes. |
| VII. Tests primero | No toca motor, sincronización, autenticación ni privacidad social. El parser se hace igualmente con los casos por delante. |
| VIII. Un contrato | Contrato intacto. Casos en `packages/contrato/casos/asistente.json`. |
| IX. Errores → reglas | Guardias de research R9; pantallas con test de widget, accesibilidad y goldens. |

## Project Structure

### Documentation (this feature)

```text
specs/010-asistente/
├── spec.md, plan.md, research.md, data-model.md, quickstart.md, tasks.md
├── contracts/gramatica.md          # reglas del parser
├── contracts/parser-y-casos.md     # API del paquete y formato de los casos
└── checklists/requirements.md
```

### Source Code (repository root)

```text
packages/
├── contrato/casos/asistente.json    # nuevo, con su sección en README.md
└── task_parser/                     # nuevo
    ├── lib/task_parser.dart         # API pública
    ├── lib/src/                     # tokens, números, fechas, horas, repetición, grupo, alarma, título
    └── test/

apps/app/
├── android/app/src/main/AndroidManifest.xml   # RECORD_AUDIO y queries
├── lib/core/router.dart                       # /asistente
├── lib/features/assistant/
│   ├── assistant_draft.dart         # borrador y conversión a TaskValues
│   ├── assistant_providers.dart
│   ├── assistant_screen.dart
│   ├── assistant_card.dart
│   ├── assistant_button.dart
│   └── speech/                      # speech_input.dart, android_speech_input.dart, voice_notice.dart
├── lib/features/tasks/task_overlap.dart       # extraído del formulario
├── lib/features/tasks/task_form.dart          # usa task_overlap; devuelve true al crear
└── lib/features/today_widget/widget_launch.dart

.github/workflows/ci.yml             # pasos del paquete
```

**Structure Decision**: la lógica de lenguaje, en un paquete sin Flutter; lo que depende de tareas, grupos y
pantallas, en `features/assistant`.

## Complexity Tracking

Sin excepciones.
