# QA 007-gamificacion · bloque 2 (T006 a T009), segunda revisión · 2026-12-15

**Resultado:** PASS

Alcance: corrección de los hallazgos 1, 2, 4 y 6 de `qa-bloque-2.md` (commits `ac9d399`, `f80809b`, `28268fc`, `6fb7576`).

## Tests ejecutados
- `flutter analyze`: sin problemas.
- `flutter test --exclude-tags golden`: 1642 aprobados, 0 fallidos (antes 1633; los 9 nuevos son los de zonas y cableado).
- `scripts/goldens.sh --check` (Docker): 40 aprobados, exit 0.
- `pnpm typecheck`: API y contrato sin errores.
- `cd apps/app/android && ./gradlew :app:testDebugUnitTest`: BUILD SUCCESSFUL.
- `pnpm zonas`: 445 zonas, `git status` sin diferencias en `zonas.json` (está al día con Node 24).

## Comprobaciones por hallazgo
**H1 (cableado de la zona del perfil).** Mutación `timeZone: () => 'Asia/Tokyo'` en `tasks_providers.dart`: fallan los dos tests de `tasks_providers_zone_test.dart` (con sesión en Pago Pago y sin sesión). Revertida. El cambio extra `now: ref.watch(clockProvider)` no altera el comportamiento real: `clockProvider` es `DateTime.now` por defecto y el constructor ya usaba `DateTime.now` cuando `now` es nulo; solo hace que el repositorio use el mismo reloj que `todayProvider` y que los tests lo controlen. La batería completa (003, 004, 006 incluidas) sigue en verde.

**H2 (base completa de zonas).**
- `initTimeZones` y `localCupDate` usan `latest_all.dart`. `initTimeZones` se llama desde `main`, desde `runBackgroundTask` (aislado de `workmanager`, que también cubre las acciones del widget) y, por `toInstant`, `localDateIn` y `localMinuteIn`, desde las alarmas. `BackgroundServices` usa `localDateIn`, que inicializa por sí misma.
- Mutación a `latest.dart` en ambos ficheros: fallan `zonas_del_servidor_test.dart` ("conoce todas las del servidor" y "localCupDate carga la base completa").
- Conjunto del servidor: `canonicalTimezone` es lo único que valida (registro y `PATCH /me`) y guarda el nombre canónico. Probé además 50 alias y nombres heredados (`CET`, `EST5EDT`, `US/Pacific`, `Asia/Calcutta`, `Etc/GMT+12`, `GMT0`, `Zulu`, `europe/madrid`...): todos resuelven a un nombre que ya está en `zonas.json`. El script añade `UTC` y los `Etc/GMT±N`, que `Intl` acepta sin listarlos.
- Red de seguridad: `knownTimeZone` solo actúa si la zona no existe (con zonas válidas devuelve la misma, así que el resultado no cambia); avisa una sola vez por zona y sin el nombre (test). Mutación que la anula: fallan 4 tests (unitario, repositorio y `runWidgetAction`). No oculta errores reales: una zona válida con otro fallo sigue lanzando.
- Tamaño: `latest_all.dart` pesa 1,9 MB frente a 1,1 MB (`latest.dart`), unos 0,8 MB de código y unos 0,2 MB de datos más; sin medir el APK. Es aceptable y es el precio de aceptar lo mismo que el servidor. Sin medida de arranque; es una carga única por aislado.

**H4 (reglas-de-errores.md).** Las 7 entradas nuevas citan guardias que existen. Mutaciones (revertidas con `git checkout`): payload del push con un `cupDate` extra, fallan 4 tests (repositorio y widget); `kSyncSchemaVersion = 3`, falla `local_session_test.dart`; migración y casos compartidos de copas ya mutados en la primera revisión. Las entradas de zona (hallazgos 1 y 2) quedan cubiertas por las mutaciones de arriba.

**H6.** `database_migration_test.dart` línea 110: `=> AppDatabase(` con espacio.

## Hallazgos
Ninguno nuevo. Los leves 3, 5 y 7 de la primera revisión siguen anotados sin cambios (el 3 y el 5 son aceptados; el 5 se resuelve en T012).

## Notas
- Sin cambios en `.claude/settings.json` (su modificación previa no es mía). No se tocó el contenedor `api` ni `.env`. Todas las mutaciones se revirtieron; el árbol solo tiene `settings.json` modificado.
