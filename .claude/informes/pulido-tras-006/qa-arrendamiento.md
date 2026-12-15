# QA pulido-tras-006 · arrendamiento (commit 8691191) · 2026-12-15

**Resultado:** PASS

## Tests ejecutados
- `flutter analyze` (apps/app): sin incidencias.
- `flutter test --exclude-tags golden` (Windows): 1582 aprobados, 0 fallidos.
- Linux (contenedor `taskillo-goldens:3.50.1`, `--cpus=0.4`): 6 pasadas de `test/core/cross_isolate_lease_test.dart` y `test/features/today_widget/today_publisher_test.dart`: 6/6 en verde (20 tests cada una). Estable bajo carga.
- Sin el arreglo (en la copia del contenedor, `cross_isolate_lease.dart` del commit anterior): el test nuevo "un bloqueo inmediato de la base..." falla las 3 veces (la excepción sale de `_acquire`). Con el arreglo pasa. El test detecta el error.

## Criterios de aceptación
- [x] Reintentar ante bloqueo no da dos dueños: el `UPDATE` de toma es una sola sentencia atómica en autocommit. Si falla por bloqueo no se aplica, así que no queda nada tomado, y solo `cambiadas == 1` concede el arrendamiento. Los tests de exclusión, caducidad y latido siguen en verde.
- [x] No bloquea indefinidamente: el límite `_maxWait` se comprueba tras cada fallo o intento sin éxito y lanza `LeaseTimeoutException`. Una sentencia concreta puede tardar hasta el `busy_timeout` (5 s, `database.dart`) por encima del límite, pero está acotado.
- [x] `_release` no suelta el de otro: el `WHERE` incluye `holder = <uuid propio>`, y reintentar lo mismo es idempotente. Máx. 20 intentos x 100 ms (~2 s); si no llega, el arrendamiento caduca solo (ttl 60 s). Un error que no sea bloqueo no se reintenta ni tapa el resultado del cuerpo.
- [x] Los tests ya no usan esperas fijas para saber quién tiene el arrendamiento (`_esperarTomado` espera al estado real, con tope de 10 s).

## Hallazgos
1. **[leve]** `_esBloqueo` detecta el bloqueo por texto (`'database is locked'`, `'(code 5)'`, `'(code 6)'`). Es frágil ante un cambio de versión de drift/sqlite3, y el texto es la única vía porque la excepción llega envuelta desde otro aislado. El test nuevo lo cubre hoy, así que un cambio de formato lo haría fallar. Sin acción necesaria.
2. **[leve]** Dos esperas fijas quedan en los tests: 300 ms (comprobar que B sigue esperando) y 150 ms en el test nuevo, antes de soltar la transacción. Son cotas negativas (nada debe ocurrir), así que no dan falsos fallos bajo carga. En el test nuevo, con mucha carga, 150 ms podrían no dar tiempo a que B choque con el bloqueo. Entonces el test pasaría sin ejercitar el arreglo, pero no fallaría en falso.
3. **[leve]** `_release` agotado en 20 intentos deja la fila tomada hasta 60 s en el peor caso (otro motor esperaría ese rato, `push` hasta 30 s y daría `LeaseTimeoutException`). Es un caso remoto y está acotado.

## Valoración: activar WAL en la base local (solo valoración, sin cambios)
- **Merece la pena, pero no ahora ni en este PR.** WAL elimina la causa raíz: lectores y escritor no se bloquean entre sí y desaparece el `database is locked` inmediato. También mejora el rendimiento de escritura. El arreglo actual, con reintentos, ya cubre el síntoma, y el diseño del arrendamiento seguiría siendo necesario (WAL no da exclusión entre motores, solo un único escritor a la vez).
- **Riesgos:**
  - Aparecen `taskillo.sqlite-wal` y `-shm`. `migrarBaseLocal` (spec 004) mueve ya `-wal` y `-shm`, pero esa ruta no se probó con una base realmente en WAL: habría que añadir un test de migración con ficheros -wal presentes y con checkpoint previo.
  - Copiar o hacer copia de seguridad del `.sqlite` sin sus `-wal`/`-shm` pierde datos recientes. Hay que hacer `wal_checkpoint(TRUNCATE)` antes de mover o copiar.
  - OneDrive: la base ya vive en el directorio de soporte de la app (fuera de Documentos), así que el riesgo es bajo. Si alguna instalación quedara sincronizada, OneDrive podría subir `-wal` y `-shm` a destiempo y corromper.
  - WAL no vale en sistemas de ficheros de red. No aplica a Windows local ni a Android.
  - `-shm` entre procesos distintos funciona (Android: app y `workmanager` son el mismo proceso, distintos motores). El modo se guarda en el fichero, así que una base existente cambia al ejecutar `PRAGMA journal_mode=WAL` una vez. No es reversible sin otra migración.
  - Los tests que crean `NativeDatabase` sin `setup` no usarían WAL: habría que unificar la configuración en `database.dart`.
- **Recomendación:** dejarlo como tarea propia, con un test de migración de la base de Windows y de Android con -wal/-shm, y medirlo en un dispositivo real. No mezclarlo con la corrección de la CI.
