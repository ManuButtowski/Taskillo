# Data model: Asistente

**Sin cambios** de base de datos (servidor o local), contrato ni sincronización. `assistant_llm_opt_in` está
en `docs/especificacion.md` pero **no** en el esquema real, y no se crea.

## ParsedTask (paquete, inmutable)

| Campo | Tipo | Regla |
| :--- | :--- | :--- |
| `title` | String | 0–200; vacío si toda la frase acabó en campos |
| `notes` | String? | la frase original, si el título pasa de 200 o si no se reconoció nada y se quitó la orden (G7) |
| `date` | String? | `YYYY-MM-DD`; `null` con repetición |
| `startMinute` | int? | 0–1439; exige `date` o `recurrence` |
| `durationMinutes` | int? | 1–1440; exige `startMinute` |
| `alternativeStartMinute` | int? | solo con `ambiguous_hour`: la otra lectura (17:00 → 05:00) |
| `recurrence` | ParsedRecurrence? | `type` daily/weekly/monthly, `days`, `start`, `end?` |
| `groupId` | String? | uno de los recibidos |
| `alarmOffsetMinutes` | int? | 0–1440; exige `startMinute` |
| `issues` | Set\<ParseIssue\> | códigos de `contracts/gramatica.md` |

Invariante probado: `toTaskValues(parsed)` con un título no vacío siempre pasa `_validate` de
`tasks_repository.dart`.

## AssistantDraft (app, en memoria)

| Campo | Regla |
| :--- | :--- |
| `text` | 0–500 caracteres |
| `parsed` | se recalcula en cada cambio de `text`, grupos o día |
| `overrides` | por campo: sin tocar / valor / quitado. Mandan sobre `parsed` |
| `defaultDate` | `LocalDate?`, solo desde el widget; se aplica si no hay fecha, hora ni repetición |
| `values` | derivado: `TaskValues` = `parsed` + `defaultDate` + `overrides` |
| `isPast` | derivado: fecha y hora efectivas anteriores a ahora; sin hora, fecha anterior a hoy |
| `overlaps` | derivado, asíncrono: títulos que se solapan; se descarta un resultado viejo |

Coherencia al editar, como el formulario: quitar la hora quita duración y alarma; quitar fecha y repetición
quita la hora; poner fecha quita la repetición, y al revés. Vaciar `text` borra `overrides`.

## Estado de la voz

`unsupported` · `idle` → `notice` (primer uso) → `starting` → `listening` → `idle` | `error(código)`.
Salir, segundo plano o 60 s: cancelar y volver a `idle`.

Único dato persistente: `assistant_voice_notice:<userId>` = `true` en `shared_preferences`.
