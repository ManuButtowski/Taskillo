# Casos compartidos

`ocurrencias.json` es la especificación ejecutable del motor de ocurrencias
(`specs/003-tareas-recurrencias-alarmas/data-model.md`, "Motor de ocurrencias" y "Casos
compartidos"). Lo leen **los dos lados**:

- API: `apps/api/test/occurrences/` (Vitest), contra `apps/api/src/occurrences/engine.ts`.
- App: `apps/app/test/domain/occurrences_engine_test.dart` (`flutter test`), contra
  `apps/app/lib/domain/occurrences/engine.dart`.

Un caso nuevo se añade **solo aquí**, nunca duplicado en los tests de un lado. Cada caso lleva
su `categoria` (1 a 8, las de `data-model.md`), el `modo` (`belongs` o `touches`), el `rango`
inclusive, las entradas vivas (`tareas`, `excepciones`, `completados`) y el `esperado` completo
en el orden fijado (fecha, hora con las "sin hora" al final, `taskId`, `occurrenceDate`). Las
horas son de reloj: el motor no conoce zonas horarias.

`uuidV5` son vectores de los ids deterministas de excepciones y completados (`ids.ts` e
`ids.dart`), generados con `apps/api/src/sync/ids.ts`.

`apps/api/test/occurrences/casos.test.ts` comprueba la forma del fichero y la coherencia de
cada `esperado` (fin, rango, orden), pero no sustituye a la revisión a mano.

## `copas.json` (spec 007)

Reparto de copas y día de copas (`specs/007-gamificacion/research.md`, R1 y R2;
`contracts/casos-compartidos.md`). Cada caso lleva su `categoria` (`tope`, `desmarcar`, `revivir`,
`empate`, `medianoche`, `cambio-hora`, `zona`, `varios-dias`), la `zona` IANA del perfil, el
`tope` diario, los `completados` (`id` UUID en minúsculas, `completedAt` en UTC con milisegundos y
`deleted`) en un orden cualquiera y el `esperado` de **todos** los ids (`cupDate` y
`pointsAwarded`). Una fila revivida se escribe con su `completedAt` nuevo (revivir reescribe la
hora).

La regla: el día de copas es la fecha de `completedAt` en la zona; en cada día, los `tope`
primeros completados vivos por `(completedAt, id)` valen 1 y el resto 0; los borrados valen 0. El
desempate por id compara el texto en minúsculas, que es el orden de `uuid` en PostgreSQL. Los
casos con tope 1 sirven para comprobar las fronteras de día: si dos filas cayeran en el mismo día,
una perdería la copa.

Lo leen:

- API: `apps/api/test/cups/casos.test.ts` (forma y coherencia: el día con `Intl` y el total de
  cada día = min(vivos, tope)), la función `cups_recompute_day` de PostgreSQL y el `push`.
- App: `apps/app/test/domain/cups/cups_test.dart`, contra `localCupDate` y `allocateCups`.

## `zonas.json` (QA del bloque 2 de la 007)

Las zonas horarias que el servidor puede guardar en el perfil: el nombre canónico de
`canonicalTimezone` (`apps/api/src/auth/registration.ts`) de cada zona de
`Intl.supportedValuesOf('timeZone')`, más `UTC` y los `Etc/GMT±N`. Lo genera
`packages/contrato/scripts/zonas.ts`; se regenera desde la raíz con `pnpm zonas`, con el Node de
`.nvmrc` (la lista sale de su ICU, que el fichero apunta). No se edita a mano.

Lo lee la app: `apps/app/test/alarms/zonas_del_servidor_test.dart` comprueba que su base de zonas
(`timezone/data/latest_all.dart`, cargada por `initTimeZones` y por `localCupDate`) las conoce
todas.

## `rachas.json` (spec 007)

Racha actual y máxima (`specs/007-gamificacion/research.md`, R3 y R4;
`contracts/casos-compartidos.md`). Cada caso lleva su `categoria` (`seguidos`, `hueco`,
`hoy-en-curso`, `meta`, `cambio-meta`, `desmarcado`, `futuro`, `calendario`), la fecha de `hoy` en
la zona del perfil, los `totales` de copas por día ya repartidos (un día ausente vale 0), el
historial de `metas` (`effectiveFrom` y `goal`, en orden ascendente; vacío = meta 1) y el
`esperado` (`current` y `longest`), revisado a mano.

La regla: la meta de un día es la de mayor `effectiveFrom` anterior o igual a ese día (sin ninguna,
1); un día cumple si su total llega a su meta. La racha actual cuenta días seguidos que cumplen
hacia atrás desde hoy si hoy cumple, o desde ayer si no (el día en curso no rompe). La máxima es la
serie más larga hasta hoy incluido. Los días posteriores a hoy no cuentan. Cambiar la meta no
reevalúa días cerrados: cada día usa la suya. Las fechas son de calendario, sin zona: los casos del
cambio de hora y de medianoche comprueban que la aritmética de días no depende de la hora.

Lo leen:

- API: `apps/api/test/cups/casos.test.ts` (forma: fechas que existen, metas ascendentes,
  `longest ≥ current`). La 008 lo usará contra su implementación TS.
- App: `apps/app/test/domain/cups/streaks_test.dart`, contra `computeStreak`.
