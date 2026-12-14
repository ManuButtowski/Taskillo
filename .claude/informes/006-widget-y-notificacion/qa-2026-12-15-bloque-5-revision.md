# QA 006 · bloque 5, segunda revisión (hallazgos 1-3) · 2026-12-15

**Resultado:** PASS

Commits revisados: `9cf7081`, `b13e8cb`, `9c637e8`. Los tres hallazgos de la primera revisión quedan
corregidos y sus guardias fallan al romper lo que vigilan. Quedan tres hallazgos leves; el primero es
una parte de la corrección del hallazgo 1 sin guardia.

## Tests ejecutados

- `flutter analyze` (en `apps/app`): sin incidencias.
- `flutter test --exclude-tags golden`: 1368 aprobados, 0 fallidos.
- `pnpm typecheck`: aprobado.
- Mutaciones sobre una copia de `HEAD` fuera del repositorio, con `test/alarms`, `test/background`,
  `test/features/today_widget`, `test/core` y `test/features/auth` (385 tests):

| Mutación | Tests que fallan |
| :--- | :--- |
| El publicador de la app lee el perfil sin recargar | 1 |
| El publicador de segundo plano lee sin recargar | 1 |
| `storedSessionUser` lee sin recargar | 1 |
| `AlarmService` no mira la sesión guardada | 4 |
| `alarmServiceProvider` con `CrossIsolateLease.none` | 1 |
| Alarmas de segundo plano sin arrendamiento | 1 |
| `cancelAll` sin arrendamiento | 2 |
| `TaskilloApp` sin `storedSessionWatcherProvider` | 1 |
| La app nunca ve sesión (las alarmas con sesión válida dejan de programarse) | 5 |
| El segundo plano nunca ve sesión | 5 |
| Enlace `today` sin preguntar | 4 |
| Enlace `occurrence` sin preguntar | 2 |
| `callbackDispatcher` sin `input` | 1 |
| `sesionCaducada` borra el perfil al final | **0** (leve 1) |
| `endLostSession` borra el perfil al final | **0** (leve 1) |

- Sondas temporales en la copia: alarma programada con sesión válida y el perfil en las preferencias
  reales (1 alarma, 1 fila); arrendamiento `alarms` huérfano (leve 2); vuelta a primer plano durante
  el cierre voluntario de sesión (no reproduce nada: queda anónima sin aviso de caducada).
- No ejecutados: goldens (no cambia ninguna pantalla), tests de la API (no cambia `apps/api`), APK,
  build de Windows y emulador (no cambian `android/`, `windows/` ni `pubspec.yaml`).

## Hallazgos de la primera revisión

- [x] **1 (grave), sesión perdida que reaparece:** corregido en los dos casos. El publicador y
  `AlarmService` releen el perfil dentro de su arrendamiento, y la app caduca la sesión al volver a
  primer plano.
- [x] **2 (medio, repetido), enlaces que descartan un formulario:** corregido para tarea y grupo, con
  las tres URIs del contrato.
- [x] **3 (medio, repetido), `callbackDispatcher` sin test:** el test entra por el canal de Pigeon y
  falla sin `input`.

## Arrendamiento `alarms` y relectura del perfil

- **Sin interbloqueos (por lectura de todos los usos).** Quien tiene `today` o `alarms` no espera
  otro arrendamiento (solo base, superficie y programador). `onSesionCaducada` no se espera dentro de
  `refresh`, `endLostSession` corre cuando `sync` ya está suelto, y `ensureOwner` y `wipeAll` llaman a
  `cancelAll` fuera de cualquier transacción de drift.
- **Alarmas con sesión válida:** se siguen programando (sonda, tests de cableado y mutaciones).
- **Windows:** no se ve cambio de comportamiento. La ruta de código sí cambia (arrendamiento sobre la
  base, relectura del perfil y comprobación al recuperar el foco), pero `reload()` en
  `shared_preferences_windows` devuelve su caché en memoria, y solo hay un motor. No se ha compilado
  ni probado la app de Windows.

## Hallazgos

1. **[leve]** El orden "borrar el perfil antes de cancelar y publicar", que
   `reglas-de-errores.md` da como parte de la regla, no tiene guardia.
   - Pasos: en `sesionCaducada` o en `endLostSession`, mover el borrado de tokens y perfil al final y
     ejecutar los tests de arriba.
   - Esperado: algún test falla. Obtenido: 385 aprobados en los dos casos. Los tests de los dos
     sentidos borran el perfil a mano, sin pasar por esas funciones.
   - Efecto si se rompiera: queda una ventana corta en la que otro motor reprograma o publica entre
     la cancelación y el borrado. El código actual es correcto.
   - Guardia propuesto: en `wiring_test.dart` o `background_tasks_test.dart`, un programador y una
     superficie que, en `cancelAll` y al publicar `signedOut`, exijan que el perfil ya no esté en el
     almacén; un caso para `sesionCaducada` y otro para `endLostSession`.
2. **[leve]** Un arrendamiento `alarms` ocupado o huérfano (proceso muerto, hasta 60 s) hace que la
   reconciliación se abandone sin reintento y que el cierre de sesión tarde 10 s más.
   - Pasos (sonda): dejar en `cross_isolate_leases` una fila `alarms` con dueño y caducidad a 60 s;
     llamar a `reconcile()` y a `cancelAll()`.
   - Esperado: la reconciliación se hace más tarde. Obtenido: `LeaseTimeoutException` a los 10 s y
     ninguna alarma programada; `cancelAll` cancela igual tras otros 10 s.
   - Se recupera con el siguiente cambio de la base, la vuelta a primer plano o a las 6 h.
3. **[leve]** (por lectura, no reproducido) Si la sesión se pierde en segundo plano con la app en
   primer plano, su token de acceso puede seguir valiendo (15 min). Cambiar el nombre o la zona en
   ese rato vuelve a escribir el perfil, y el widget y las alarmas darían la sesión por buena.

De la primera revisión: el leve 4 (`tokens.clear()` sin condición) sigue, con una ventana menor; el 5
(reconciliación de fondo sin arrendamiento) queda resuelto; el 6 (sin aviso de sesión caducada) sigue
solo en el arranque en frío.
