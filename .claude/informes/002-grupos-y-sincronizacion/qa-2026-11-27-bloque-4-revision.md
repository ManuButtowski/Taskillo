# QA 002-grupos-y-sincronizacion · bloque 4 (re-revisión de los 2 hallazgos medios) · 2026-11-27

**Resultado:** PASS

## Tests ejecutados
- `flutter analyze` (apps/app): sin incidencias.
- `flutter test` (apps/app), batería completa: 252 aprobados, 0 fallidos.
- `dart run build_runner build`: 0 salidas escritas; `git status` limpio en lib y test.

## Hallazgo 1 (ensureOwner que falla): CERRADO
- [x] Restaurar, iniciar sesión y registrarse: `_activar` captura el fallo de `ensureOwner`; no activa la sesión, no arranca el programador, borra tokens y perfil, deja `SessionAnonymous(baseLocalFallida: true)` y lanza `AuthException('local_db')`. `iniciar()` lo absorbe y la app sale de la carga. El login muestra `textoBaseLocalFallida`, sin duplicarlo si ya hay un error.
- Tests de be72f5f (rojo) y c8b9519 (verde): el verde no toca tests (solo lib); los tests cubren los tres caminos.
- Logs: solo `debugPrint` con `e.runtimeType`; sin datos de usuario ni de la base.
- Desviación (al restaurar no se avisa al servidor): aceptable. Al restaurar no hay garantía de red y avisar bloquearía la salida de la carga; los tokens locales se borran, así que la sesión de servidor es inalcanzable desde el dispositivo y caduca sola. Tras login o registro sí hay red y se llama a `logout()`. Nota leve: queda una sesión de servidor huérfana hasta caducar, visible en "sesiones activas" si existe; documentada en el código.

## Hallazgo 2 (carrera de ciclo en vuelo con cierre y nueva entrada del mismo usuario): CERRADO
- [x] La generación (`sync_state.generation`, UUID v4) cambia en cada vaciado (primera vez, otro dueño, cambio de versión, `wipeAll` + entrada) y se conserva con el mismo dueño y versión. El motor captura (dueño, generación) al empezar y `_comprobarDueno` compara ambos en cada transacción que escribe (push, pull, resync, cursor).
- Los tests reproducen la carrera de verdad: antes de la corrección la comprobación solo miraba el dueño (`u1 == u1`), por lo que la página tardía se guardaba; ahora esperan `StateError`, base vacía y cursor 0. Cubren pull en vuelo (motor y sesión completa), push en vuelo y cambio de versión con pull en vuelo. f99049b no se debilitó en 1529dab: la corrección no modifica ningún test.
- Migración drift 1→2: el test crea una base con el esquema v1 y `user_version = 1`, con datos (grupo, dueño `u1`, cursor 7); tras abrir con `AppDatabase` conserva dueño, cursor y grupo, `generation` es null y se puede escribir. Una base migrada recibe generación en el siguiente `ensureOwner`; mientras tanto, un ciclo que empezó con null y ve una generación nueva se descarta (lado seguro).
- `data-model.md` actualizado.

## Hallazgos
Ninguno nuevo. No se reabren los leves anteriores.
