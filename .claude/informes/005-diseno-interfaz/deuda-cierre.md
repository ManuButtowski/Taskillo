# Comprobaciones y deuda para el cierre · 005-diseno-interfaz · 2026-12-11

Parte de T035 hecha por Desarrollo. **T035 queda sin marcar**: depende de T033 (comparación con
Manuel), de T032 (Android y la decisión sobre Día ↔ Semana) y de la CI del PR (no hay push).

## Comprobado

- API: `pnpm typecheck` correcto; `pnpm test` 39 ficheros y 917 tests en verde (PostgreSQL 16 de
  Docker); `pnpm build` correcto; `pnpm contrato` sin diferencias.
- App: `flutter analyze` sin avisos; `flutter test --exclude-tags golden` 1228 en verde (Windows);
  `scripts/goldens.sh --check` 38 de 38 (Linux, Docker); `dart run swagger_parser` y
  `dart run build_runner build` sin cambios.
- FR-026 / SC-007: `git diff origin/main --stat -- packages/contrato apps/api/src/db
  apps/app/lib/data/local/database.dart apps/app/lib/domain/occurrences apps/app/lib/sync/sync_engine.dart
  apps/app/lib/sync/sync_scheduler.dart apps/app/lib/data/generated` vacío (contra `origin/main`,
  hallazgo 5 del bloque 1).
- `.env.example` igual que en `origin/main`.
- Secretos: ningún patrón de clave, contraseña o token en el diff de la rama; sin líneas de
  atribución en los commits; `.claude/settings.json` en ningún commit.
- `apps/app/test/goldens/failures/` en `apps/app/.gitignore` (hallazgo 3 del bloque 1) y paso
  `actions/upload-artifact@v7` con `if: failure()` en `.github/workflows/ci.yml` (hallazgo 4);
  `actionlint` sin errores.

## Deuda (baja, para decidir al cerrar)

1. "Quitar animaciones" del sistema no se respeta en el `AnimatedContainer` de 150 ms de los
   círculos del formulario (revisión T030, P3).
2. Al cerrar con Escape la columna fija del detalle (1280 dp), el foco no vuelve a la fila (T030, P3).
3. Cuadrante Día ↔ Semana: dos fotogramas de 20-27 ms de `build` al cambiar de modo (T032).
4. El banco de rendimiento no termina solo en Windows tras `fin|ok` (T032).
5. `_cambioModal` del detalle tiene efectos en `build` (QA del bloque 3, leve 3; sin cambio pedido).
6. `session_controller_test.dart` compara con el reloj de pared (2 s de margen; test de unidad, fuera
   del guardia de `reglas_de_tests_test.dart`).
7. Lo que decida Manuel en T033 (ver `comparacion-laminas.md`).
