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
