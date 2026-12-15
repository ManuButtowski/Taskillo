# Cierre de la pasada de pulido tras la 006 · 2026-12-15

Rama `pulido-tras-006`. T001 a T010 hechas. Sin cambio de contrato, esquema ni reglas de privacidad.

## Qué se hizo
- **Bloque 1 (API):** cerrojo de `PUT /me/push-token`, conexión del emisor y caché OAuth, documento (T001-T003).
- **Bloque 2 (sesión, arrendamientos, token FCM), QA en PASS:** T004 a T007. Los dos hallazgos medios del
  QA de los bloques 1 y 2 están corregidos: el apunte de revocación pendiente es una lista (dos cierres sin
  red seguidos no pierden la primera), se reintenta tras iniciar sesión o registrarse y, con la sesión activa, al volver la red
  (`SyncScheduler.onRedRecuperada`; sin sesión activa, el reintento espera al siguiente inicio de sesión o arranque), y un test exige la llamada desde `iniciar()`. Sangrado de los dos tests
  corregido.
- **Bloque 3 (widget):** T008 fila estrecha para 2×2 (`today_row_narrow.xml`, `TodayLayoutRules`), re-medido
  en el emulador (capturas en `capturas/`); T009 fichero común `packages/contrato/widget/widget.json` leído por
  `widget_contrato_test.dart` y `TodayContractTest`.

## Batería (resultado real)
| Comando | Resultado |
| :--- | :--- |
| `pnpm typecheck` | sin errores |
| `pnpm test` (PostgreSQL y Mailpit en Docker) | 47 ficheros, 1041 tests aprobados |
| `pnpm build` | correcto |
| `pnpm contrato` | sin diferencias |
| `pnpm db:generate` | "No schema changes" |
| `flutter analyze` | sin problemas |
| `flutter test --exclude-tags golden` | 1580 aprobados |
| `dart run swagger_parser` / `dart run build_runner build` | sin diferencias en git |
| `scripts/goldens.sh --check` | 38 aprobados |
| `flutter build apk --debug` | correcto |
| `./gradlew :app:testDebugUnitTest` | sin fallos |

## Qué no se hizo (leves del QA sin tocar)
- Hallazgo 3: `revocarPendiente` conserva el apunte ante otros 4xx persistentes (se limpia al caducar el token).
- Hallazgo 4: `endLostSession` puede dejar la marca de sesión caducada tras un cierre voluntario en vuelo.
- Hallazgo 5: el mutex `Local\` no cubre una segunda sesión de Windows del mismo usuario (citar entre los riesgos aceptados).
- Lo descartado en `tasks.md` (S2, FCM real, T029/T031/T032 de Manuel).

## Deuda y notas
- El widget en 2×2 se midió solo en API 36 (única imagen instalada).
- La clave del apunte pasa de un token a una lista separada por saltos de línea; un valor antiguo de un solo
  token se lee igual (sin migración).
- T009 no cubre las claves de los extras de `Intent` internas de Kotlin.
