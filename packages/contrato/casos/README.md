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
