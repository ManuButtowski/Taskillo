# QA 006-widget-y-notificacion · bloque 4 (segunda revisión) · 2026-12-14

**Resultado:** PASS

Alcance: solo la corrección del hallazgo 1 de `qa-2026-12-14-bloque-4.md` (commit `fd34e14`).
Revisión con Sonnet.

## Tests ejecutados

- `flutter analyze`: sin problemas.
- `flutter test --exclude-tags golden test/core test/sync test/data test/features/auth`: **413
  aprobados**, 0 fallidos.
- No se han ejecutado el resto de la batería, los goldens ni `pnpm typecheck`: el commit no toca la
  API ni ninguna pantalla.

## Mutaciones

Sobre una copia de `fd34e14` en el scratchpad (`git archive`), sin tocar el repositorio. Sin mutación,
`test/core/wiring_test.dart` da 3 aprobados, antes y después de la serie.

| Cambio que rompe el cableado | Guardia que falla |
| :--- | :--- |
| Quitar `lease:` de `dioProvider` | `flutter analyze`: `missing_required_argument` |
| Quitar `lease:` de `syncEngineProvider` | `flutter analyze`: `missing_required_argument` |
| `lease: CrossIsolateLease.none` en `dioProvider` | test de `dioProvider` ("refresh" tomado) |
| `lease: CrossIsolateLease.none` en `syncEngineProvider` | test de `syncEngineProvider` ("sync" tomado) |
| Quitar `ref.watch(dbChangeSignalProvider)` de `app.dart` | test del puerto registrado |
| `crossIsolateLeaseProvider` devuelve `none` | los dos tests de providers |

## Hallazgo 1 de la primera revisión

- [x] **Corregido.** `lease` es `required` en `crearApiClient` y `SyncEngine`; los providers reales y el
  registro del puerto `taskillo.db_changed` tienen test. El guardia está anotado en
  `.claude/informes/reglas-de-errores.md`.

## Hallazgos

Ninguno nuevo. Los hallazgos leves 2, 3 y 4 de la primera revisión no entraban en esta corrección y
siguen abiertos.

Para T016: `required` obliga a pasar un arrendamiento, pero no impide pasar `none`. La composición
`BackgroundServices` necesitará su propio test de cableado, como los de `wiring_test.dart`.
