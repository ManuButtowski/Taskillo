# QA 006-widget-y-notificacion · bloque 3, segunda revisión · 2026-12-14

**Resultado:** PASS

Alcance: solo la corrección del hallazgo 1 de `qa-2026-12-14-bloque-3.md` (commit `b97544f`). Revisión con
Sonnet.

## Tests ejecutados

- `flutter analyze`: sin problemas.
- `flutter test --exclude-tags golden test/data`: **36 aprobados**, 0 fallidos.
- Guardias nuevos contra el `database.dart` anterior (`f01afa8`, en una copia en el scratchpad): **fallan
  los dos** (`duplicate column name: is_visible_in_widget` y columna presente tras el corte). Detectan el
  fallo.
- Sonda de carrera sobre la copia, con dos y tres conexiones en segundo plano y 40 rondas por caso, con el
  modo de diario por defecto (el de la app): ficheros v1, v2, v3 y v3 con `sync_state` vacía, **0
  fallos**.
- La misma sonda activando WAL en la apertura da `database is locked` en la propia sentencia
  `PRAGMA journal_mode = WAL`. Es un efecto de la sonda: ni la app ni `drift_flutter` 0.3.1 fijan el modo
  de diario.
- v1, v2 y v3 llegan a `user_version = 4`; desde v3 el esquema es igual al de una base nueva. En v1 y v2
  solo faltan `idx_task_groups_order` e `idx_sync_outbox_row`, que sus datos de prueba no crean.

No se ha ejecutado la batería completa ni los goldens: el commit solo toca la migración y su test. Tampoco
se ha probado en Android ni con `driftDatabase` (necesita `path_provider`).

## Criterios de aceptación

- [x] T008, migración 3 a 4 con apertura simultánea: sonda de carrera sin fallos y test nuevo en verde.
- [x] T008, corte a medias: el esquema v3 queda intacto y el segundo intento abre (test nuevo).
- [x] T008, versiones antiguas: v1 y v2 migran a la 4, con sus tests de conservación de datos en verde.

## Hallazgo 1 de la primera revisión

**Corregido.** `onUpgrade` va entero en una transacción que toma el cerrojo de escritura, relee
`user_version` y lo fija antes de confirmar. El guardia está en `database_migration_test.dart` y anotado
en `reglas-de-errores.md`.

## Hallazgos

Sigue la numeración de la primera revisión. Los hallazgos 2 y 3 (leves) siguen abiertos.

4. **[medio]** La creación de una base nueva (`onCreate`) no es atómica ni se puede repetir. No lo
   introduce `b97544f` (es el `createAll` por defecto de drift) ni le afecta el cambio de `onUpgrade`.
   - Reproducir (carrera): dos `AppDatabase` abren a la vez un fichero que no existe. **40 de 40 rondas**
     fallan en una (`index idx_task_groups_order already exists`); con tres conexiones, fallan dos.
   - Reproducir (corte): crear la base, dejar `user_version = 0` (el estado si el proceso muere antes de
     fijar la versión) y reabrir. **No abre**: `createTable` lleva `IF NOT EXISTS`, `createIndex` no.
   - Esperado: se crea entera o nada, y una segunda conexión no falla.
   - Alcance: hoy el único segundo motor es `workmanager`, que se registra al iniciar sesión, con la base
     ya creada; la carrera no se alcanza. El corte exige que el proceso muera en los milisegundos del
     primer arranque, sin datos que perder, pero obliga a borrar los datos de la app. Los motores en
     segundo plano de los bloques 4 y 5 (widget y FCM) pueden hacer alcanzable la carrera: conviene
     corregirlo antes.
   - Corrección propuesta (no probada): envolver también `onCreate` (`m.createAll()`) en la misma
     transacción, con el cerrojo de escritura tomado antes (aquí aún no existe `sync_state`), releyendo
     `user_version` y fijándolo dentro.
   - Guardia propuesto: en `database_migration_test.dart`, dos conexiones abren a la vez un fichero
     inexistente y ninguna falla; una creación que falla a la mitad no deja objetos y el segundo intento
     abre.
   - Sobre "repetido": tiene la misma causa que el hallazgo 1, pero en un camino que aquel informe no
     señaló, así que no lo marco como repetido. Si el Director lo considera el mismo error, por la regla
     haría falta el guardia antes de dar el bloque por bueno.
