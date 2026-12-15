# QA pulido-tras-006 · cierre, segunda revisión de los hallazgos 1 y 2 · 2026-12-15

**Resultado:** PASS

Commit revisado: `98d8365`. Modelo: Sonnet. Código sin modificar (mutaciones revertidas con `git checkout`).

## Tests ejecutados
- `flutter analyze`: sin problemas.
- `flutter test --exclude-tags golden`: 1581 aprobados, 0 fallidos (incluye `sync_scheduler_wiring_test.dart`).

## Hallazgo 1 (guardia del cableado)
- [x] Mutación: sustituir `unawaited(ref.read(authRepositoryProvider).revocarPendiente())` por `null` en `syncSchedulerProvider`: `sync_scheduler_wiring_test.dart` falla («al volver la red, el proveedor real cierra la sesión pendiente»).
- [x] Mutación: `connectivity: () => const Stream.empty()`: el mismo test falla, así que también guarda el cableado de la conectividad.
- [x] El test usa el `syncSchedulerProvider` real, pendiente `R1`, ningún `logout` con la red en `none`, y exactamente una llamada a `/auth/logout` con apunte vacío tras `wifi`.
- [x] Cambio de producción: `connectivity: () => Connectivity().onConnectivityChanged` pasa a `ref.read(connectivityChangesProvider)`. Ese proveedor (`lib/core/fallo_de_red.dart`) por defecto devuelve exactamente `() => Connectivity().onConnectivityChanged`; `sync_status.dart` ya lo usa igual. Sin cambio de comportamiento real.
- [x] `reglas-de-errores.md`: la fila nombra el test, y que «se vio fallar al sustituir `onRedRecuperada` por `null`» es cierto (comprobado).

## Hallazgo 2 (frase de cierre.md)
- [x] `cierre.md` y `reglas-de-errores.md` ahora dicen «con la sesión activa» y que sin sesión el reintento espera al siguiente inicio de sesión o arranque, lo que coincide con el código (`cerrarSesion()` para el planificador).

## Hallazgos
Ninguno nuevo. Siguen los leves 3 a 5 del informe anterior (aceptados).
